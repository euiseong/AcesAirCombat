import Foundation
import simd

/// Works out a flight plan the way a briefing officer would: from where everybody starts, where they are going, and
/// how soon the player can be there. Places over the ground are metres east and south of the middle of the map.
struct RoutePlanner {
    let mission: Mission
    let lead: Flight
    let base: Airfield?
    let terrain: any TerrainSource
    /// Where the player really is as the mission begins, and how fast the fighter goes there, m/s. Nil before that is known.
    var departure: (place: Vec3, speed: Double)?

    private typealias Place = SIMD2<Double>

    private var origin: Place { Self.place(departure?.place ?? lead.start.position) }

    /// Where two flights are likely to meet.
    private struct Meeting {
        var name: String
        var place: Place
        var altitude: Double
        var time: Double        // s after the start
        var canWait = false     // they come looking for the player, wherever that is
    }

    /// Points nearer to each other than this are one point.
    private static let apart = 9_000.0
    /// Room to turn in before the edge of the map.
    private static let edge = 94_000.0

    func route(from start: SortieStart) -> [RoutePoint] {
        var points: [RoutePoint] = []
        if start == .runway, let base { points.append(RoutePoint(kind: .takeOff, name: base.name, position: base.center)) }
        if start != .approach {
            points.append(point(.assembly, tr("집결점", "Assembly point"), Self.place(lead.start), height: lead.start.altitude))
            points += mission.goals.isEmpty ? tour() : objectives()
        }
        if let base { points.append(point(.home, base.name, Self.place(base.center), height: base.center.y + 800)) }
        return points
    }

    private func point(_ kind: RoutePoint.Kind, _ name: String, _ place: Place, height: Double) -> RoutePoint {
        RoutePoint(kind: kind, name: name, position: Vec3(place.x, max(height, highestGround(around: place) + 400), place.y))
    }

    /// Within a few kilometres, enough for a turn overhead.
    private func highestGround(around place: Place) -> Double {
        var highest = terrain.height(x: place.x, z: place.y)
        for ring in 1...4 {
            for step in 0..<12 {
                let angle = Double(step) * .pi / 6, radius = Double(ring) * 1_000
                highest = max(highest, terrain.height(x: place.x + sin(angle) * radius, z: place.y + cos(angle) * radius))
            }
        }
        return highest
    }

    private static func place(_ point: Waypoint) -> Place { place(point.position) }
    private static func place(_ point: Vec3) -> Place { Place(point.x, point.z) }

    // MARK: Where the fight will be

    private func objectives() -> [RoutePoint] {
        var meetings: [Meeting] = [], ends: [Meeting] = []
        for goal in mission.goals {
            switch goal {
            case .shootDown(let ids, let count):
                // Those who go looking for the player can wait, unless there are enough of them to do without the rest.
                let hunters = flights(ids).filter { if case .route = $0.duty { return false } else { return true } }.reduce(0) { $0 + $1.count }
                meetings += flights(ids).map { flight in
                    var meeting = meeting(with: flight)
                    meeting.canWait = meeting.canWait && count > hunters
                    return meeting
                }
            case .stop(let id, _):
                meetings += flights([id]).map(meeting)
                ends += flights([id]).compactMap { end(of: $0, name: tr("저지선", "Stop line")) }
            case .protect(let id, _):
                meetings += mission.flights.filter { if case .attack(id) = $0.duty { return true } else { return false } }.map(meeting)
                ends += flights([id]).compactMap { end(of: $0, name: tr("호위 끝", "End of escort")) }
            case .reach(let point, _):
                ends.append(Meeting(name: tr("귀환 지점", "Return point"), place: Self.place(point), altitude: lead.start.altitude, time: .infinity))
            }
        }
        // In the order they will happen, but whoever can wait comes last.
        // What happens in the same place needs only one point.
        var planned: [Meeting] = []
        for meeting in meetings.sorted(by: { $0.canWait == $1.canWait ? $0.time < $1.time : $1.canWait }) where !planned.contains(where: { simd_distance($0.place, meeting.place) < Self.apart }) {
            planned.append(meeting)
        }
        planned.removeAll { meeting in ends.contains { simd_distance($0.place, meeting.place) < Self.apart } }
        return Self.numbered(planned + ends).map {
            let place = simd_clamp($0.place, Place(repeating: -Self.edge), Place(repeating: Self.edge))
            return point(.objective, $0.name, place, height: max($0.altitude, lead.start.altitude))
        }
    }

    /// Tells two points of the same name apart.
    private static func numbered(_ meetings: [Meeting]) -> [Meeting] {
        let words = [Phrase("첫", "First"), Phrase("둘째", "Second"), Phrase("셋째", "Third"), Phrase("넷째", "Fourth")]
        return meetings.indices.map { index in
            var meeting = meetings[index]
            guard meetings.filter({ $0.name == meeting.name }).count > 1 else { return meeting }
            let before = meetings[..<index].filter { $0.name == meeting.name }.count
            let name = tr(meeting.name, meeting.name.prefix(1).lowercased() + meeting.name.dropFirst())
            meeting.name = "\(words[min(before, words.count - 1)].wrappedValue) \(name)"
            return meeting
        }
    }

    private func flights(_ ids: [String]) -> [Flight] { ids.compactMap { id in mission.flights.first { $0.id == id } } }

    private func meeting(with flight: Flight) -> Meeting {
        switch flight.duty {
        case .route:
            // Somebody who circled over the assembly point has to turn round first.
            return caught(flight, from: origin, leaving: departure == nil ? 0 : 50, at: departure?.speed ?? fightingSpeed, name: tr("요격점", "Intercept point"))
        case .escort(let id):
            if let ward = flights([id]).first { return meeting(with: ward) }
        case .attack(let id):
            if let ward = flights([id]).first {
                return caught(ward, from: Self.place(flight.start), leaving: flight.arrival, at: fightingSpeed, name: tr("적기 예상 구역", "Expected bandits"))
            }
        case .hunt, .followPlayer:
            break
        }
        // Both sides go looking for each other and meet halfway.
        let ours = origin, theirs = Self.place(flight.start)
        return Meeting(name: tr("교전 구역", "Combat area"), place: (ours + theirs) / 2, altitude: flight.start.altitude + 300,
                       time: flight.arrival + simd_distance(ours, theirs) / (2 * fightingSpeed), canWait: true)
    }

    /// Typical for the war, m/s: the type that the player flies is not known yet.
    private var fightingSpeed: Double {
        switch mission.theater.era {
        case .ww2: return 150
        case .korea: return 240
        case .vietnam: return 320
        }
    }

    /// The first place on a flight's route where somebody who takes the shortest way can be as early as it is.
    private func caught(_ flight: Flight, from start: Place, leaving: Double, at speed: Double, name: String) -> Meeting {
        var here = Self.place(flight.start), altitude = flight.start.altitude, time = flight.arrival
        if case .route(let route, let pace) = flight.duty {
            for corner in route {
                let to = Self.place(corner), steps = max(1, Int(simd_distance(here, to) / 500)), from = here
                for step in 1...steps {
                    if simd_distance(here, start) <= speed * (time - leaving) {
                        return Meeting(name: name, place: here, altitude: altitude + 500, time: time)
                    }
                    here = simd_mix(from, to, Place(repeating: Double(step) / Double(steps)))
                    time += simd_distance(from, to) / Double(steps) / pace
                }
                altitude = corner.altitude
            }
        }
        return Meeting(name: name, place: here, altitude: altitude + 500, time: time)
    }

    /// Where to catch a flight that has come as far as `place` on its route, for somebody who sets out now.
    func interception(of flight: Flight, now place: Vec3) -> RoutePoint? {
        guard case .route(let route, let pace) = flight.duty else { return nil }
        // The leg it is on: the one it is nearest to.
        let here = Self.place(place), corners = [Self.place(flight.start)] + route.map { Self.place($0) }
        func detour(_ leg: Int) -> Double {
            simd_distance(corners[leg], here) + simd_distance(here, corners[leg + 1]) - simd_distance(corners[leg], corners[leg + 1])
        }
        let leg = route.indices.min { detour($0) < detour($1) } ?? 0
        let rest = Flight(id: flight.id, callsign: Phrase("", ""), aircraft: flight.aircraft, side: flight.side, count: flight.count,
                          start: Waypoint(here.x / 1_000, here.y / 1_000, place.y), heading: flight.heading,
                          duty: .route(Array(route[leg...]), speed: pace), skill: flight.skill, arrival: 0)
        let meeting = caught(rest, from: origin, leaving: 15, at: departure?.speed ?? fightingSpeed, name: tr("요격점", "Intercept point"))
        let edge = Place(repeating: Self.edge)
        return point(.objective, meeting.name, simd_clamp(meeting.place, -edge, edge), height: meeting.altitude)
    }

    private func end(of flight: Flight, name: String) -> Meeting? {
        guard case .route(let route, _) = flight.duty, let last = route.last else { return nil }
        return Meeting(name: name, place: Self.place(last), altitude: last.altitude + 500, time: .infinity)
    }

    // MARK: Nothing to do but look

    /// A round of about a hundred kilometres past three landmarks.
    private func tour() -> [RoutePoint] {
        let start = Self.place(lead.start), end = base.map { Self.place($0.center) } ?? start
        let sights = Landmark.all(in: terrain).filter { landmark in
            let place = Self.place(landmark.position)
            return landmark.kind != .river && max(abs(place.x), abs(place.y)) < 80_000 && simd_distance(place, end) > 12_000
        }
        var best = (cost: Double.infinity, stops: [Landmark]())
        for first in sights {
            for second in sights where second.name != first.name {
                for third in sights where third.name != first.name && third.name != second.name {
                    let cost = dullness(of: [first, second, third], from: start, to: end)
                    if cost < best.cost { best = (cost, [first, second, third]) }
                }
            }
        }
        return best.stops.map { point(.turn, $0.name, Self.place($0.position), height: lead.start.altitude) }
    }

    /// Low for even legs, gentle turns and sights of different kinds.
    private func dullness(of stops: [Landmark], from start: Place, to end: Place) -> Double {
        let path = [start] + stops.map { Self.place($0.position) } + [end]
        var cost = 0.0, before: Place?
        for (from, to) in zip(path, path.dropFirst()) {
            let leg = to - from, length = simd_length(leg)
            guard length > 15_000 else { return .infinity }
            cost += abs(length - 28_000) / 28_000
            if let before { cost += (1 - simd_dot(before, leg / length)) * 0.8 }
            before = leg / length
        }
        return cost + Double(stops.count - Set(stops.map(\.kind)).count) * 0.6
    }
}
