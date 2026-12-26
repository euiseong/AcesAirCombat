import Foundation

/// A place on the mission map: kilometres east and south of the middle of the region, metres above the sea.
public struct Waypoint: Sendable {
    public let east: Double
    public let south: Double
    public let altitude: Double

    public init(_ east: Double, _ south: Double, _ altitude: Double) {
        self.east = east
        self.south = south
        self.altitude = altitude
    }

    public var position: Vec3 { Vec3(east * 1_000, altitude, south * 1_000) }
}

public enum Skill: Int, CaseIterable, Sendable {
    case novice, regular, veteran, ace
}

/// What the computer pilots of a flight have been told to do.
public enum Duty: Sendable {
    case followPlayer
    /// Attack whatever enemy they find.
    case hunt
    case attack(String)
    case escort(String)
    /// Hold course through these points at a true airspeed in m/s, then leave the area.
    case route([Waypoint], speed: Double)
}

/// Up to four aircraft, or a bomber formation, that act together.
public struct Flight: Sendable {
    public let id: String
    @Phrase public var callsign: String
    /// Nil: the type the player chose.
    public let aircraft: String?
    public let side: Side
    public let count: Int
    public let start: Waypoint
    public let heading: Double       // degrees clockwise from north
    public let duty: Duty
    public let skill: Skill
    public let arrival: Double       // s after the start
}

public enum Goal: Sendable {
    case shootDown([String], count: Int)
    /// At least this many must finish their route.
    case protect(String, atLeast: Int)
    /// No more than this many may finish their route.
    case stop(String, atMost: Int)
    case reach(Waypoint, within: Double)   // m, measured over the ground
}

public struct GroundSite: Sendable {
    public enum Kind: Sendable { case lightGuns, heavyGuns, missiles }

    public let kind: Kind
    public let east: Double
    public let south: Double
    public let side: Side
}

public struct Mission: Sendable, Identifiable {
    public let id: String
    public let region: Region
    public let side: Side
    @Phrase public var title: String
    @Phrase public var date: String
    @Phrase public var place: String
    @Phrase public var background: String
    @Phrase public var orders: String
    public let hour: Double                // local time, sets the light
    public let goals: [Goal]
    /// The first flight is the player's, and its leader is the player.
    public let flights: [Flight]
    public let sites: [GroundSite]

    public var theater: Theater { region.theater }

    public static func available(theater: Theater, side: Side) -> [Mission] {
        all.filter { $0.theater == theater && $0.side == side }
    }
}

public extension Roster {
    static func aircraft(_ id: String) -> HistoricalAircraft? {
        all.first { $0.spec.id == id }
    }

    static func fighters(era: Era, side: Side) -> [HistoricalAircraft] {
        (europe + pacific + korea + vietnam).filter { $0.spec.theater.era == era && $0.spec.side == side }
    }
}

// MARK: Sorties made to order

public extension Mission {
    /// Two against two, level and out of gun range, with an opponent of the same theater.
    static func skirmish(for spec: AircraftSpec) -> Mission {
        let enemy = spec.side == .unitedStates ? Side.opponent : .unitedStates
        let rivals = Roster.fighters(era: spec.theater.era, side: enemy).map(\.spec).filter { $0.theater == spec.theater }
        // The best match: the rival whose sustained turn is closest to the player's.
        func turn(_ spec: AircraftSpec) -> Double {
            Performance(spec: spec, altitude: 3_000, boost: true).bestSustainedTurn.rate
        }
        let own = turn(spec)
        let rival = rivals.min { abs(turn($0) - own) < abs(turn($1) - own) }
        let isJet = spec.theater.era != .ww2
        let altitude = isJet ? 5_000.0 : 3_500
        let gap = isJet ? 10.0 : 5
        return Mission(
            id: "skirmish", region: spec.theater.home, side: spec.side,
            title: Phrase("바로 교전", "Quick Fight"), date: Phrase("", ""), place: Phrase("", ""), background: Phrase("", ""),
            orders: Phrase("적기 두 대를 떨어뜨리십시오.", "Shoot down two enemy aircraft."), hour: 13,
            goals: [.shootDown(["rivals"], count: 2)],
            flights: [
                Flight(id: "lead", callsign: Phrase("편대", "Flight"), aircraft: nil, side: spec.side, count: 2,
                       start: Waypoint(0, gap, altitude), heading: 0, duty: .followPlayer, skill: .regular, arrival: 0),
                Flight(id: "rivals", callsign: .bandit, aircraft: rival?.id, side: enemy, count: 2,
                       start: Waypoint(0.6, -gap, altitude), heading: 180, duty: .hunt, skill: .regular, arrival: 0),
            ],
            sites: []
        )
    }

    static func freeFlight(for spec: AircraftSpec) -> Mission { trial(for: spec, altitude: 2_000, heading: 45) }

    /// Alone in the air, nothing to do.
    static func trial(for spec: AircraftSpec, altitude: Double, heading: Double, hour: Double = 15, over region: Region? = nil, at place: SIMD2<Double> = .zero) -> Mission {
        Mission(
            id: "free", region: region ?? spec.theater.home, side: spec.side,
            title: Phrase("자유 비행", "Free Flight"), date: Phrase("", ""), place: Phrase("", ""), background: Phrase("", ""),
            orders: Phrase("", ""), hour: hour, goals: [],
            flights: [
                Flight(id: "lead", callsign: Phrase("편대", "Flight"), aircraft: nil, side: spec.side, count: 1,
                       start: Waypoint(place.x, place.y, altitude), heading: heading, duty: .followPlayer, skill: .regular, arrival: 0),
            ],
            sites: []
        )
    }
}

// MARK: Laid out on the real map

/// From the kilometres a sortie was written down in to those of the region's map.
private struct Placing {
    let middle: SIMD2<Double>
    let turn: Double     // degrees clockwise

    func moved(_ east: Double, _ south: Double) -> SIMD2<Double> {
        let s = sin(turn.radians), c = cos(turn.radians)
        return middle + SIMD2(east * c - south * s, east * s + south * c)
    }

    func moved(_ point: Waypoint) -> Waypoint {
        let place = moved(point.east, point.south)
        return Waypoint(place.x, place.y, point.altitude)
    }
}

extension Mission {
    /// The same sortie with its middle, which it was written down around, on a real place, and turned clockwise by some degrees.
    func placed(at latitude: Double, _ longitude: Double, turned turn: Double = 0) -> Mission {
        let placing = Placing(middle: region.place(latitude: latitude, longitude: longitude) / 1_000, turn: turn)
        return Mission(
            id: id, region: region, side: side, title: _title, date: _date, place: _place, background: _background, orders: _orders, hour: hour,
            goals: goals.map { goal in
                guard case .reach(let point, let distance) = goal else { return goal }
                return .reach(placing.moved(point), within: distance)
            },
            flights: flights.map { $0.placed(placing) },
            sites: sites.map { site in
                let place = placing.moved(site.east, site.south)
                return GroundSite(kind: site.kind, east: place.x, south: place.y, side: site.side)
            }
        )
    }
}

private extension Flight {
    func placed(_ placing: Placing) -> Flight {
        var duty = duty
        if case .route(let points, let speed) = duty { duty = .route(points.map { placing.moved($0) }, speed: speed) }
        return Flight(id: id, callsign: _callsign, aircraft: aircraft, side: side, count: count, start: placing.moved(start),
                      heading: heading + placing.turn, duty: duty, skill: skill, arrival: arrival)
    }
}

// MARK: Honest about dates

public extension Mission {
    /// Year and month as a fraction, read from the Korean date.
    var year: Double? {
        let numbers = _date.korean.split { !$0.isNumber }.compactMap { Double($0) }
        guard let year = numbers.first else { return nil }
        return year + ((numbers.count > 1 ? numbers[1] : 6) - 1) / 12
    }

    /// Twenty fighters cover three wars, so some fly a little before their time. The briefing says which.
    func historyNotes(flying fighter: AircraftSpec) -> [String] {
        guard let year else { return [] }
        let present = [fighter.id] + flights.compactMap(\.aircraft)
        var seen: Set<String> = []
        return present.filter { seen.insert($0).inserted }.compactMap { id in
            guard let arrival = Roster.arrivals[id], year < arrival.year - 0.01, let craft = Roster.aircraft(id) else { return nil }
            return "\(craft.spec.name): \(arrival.note.wrappedValue)"
        }
    }
}

extension Roster {
    /// When each type reached its front, for those that came after its campaign had begun.
    static let arrivals: [String: (year: Double, note: Phrase)] = [
        "p51d": (1944 + 4.0 / 12, Phrase("1944년 봄부터 배치되었습니다. 그 전에는 P-51B가 날았습니다.", "In service from spring 1944. Before that the P-51B flew here.")),
        "fw190d9": (1944 + 8.0 / 12, Phrase("1944년 가을부터 배치되었습니다.", "In service from fall 1944.")),
        "f4u1d": (1944 + 3.0 / 12, Phrase("1944년 봄부터 배치되었습니다. 그 전에는 F4U-1A가 날았습니다.", "In service from spring 1944. Before that the F4U-1A flew here.")),
        "f6f5": (1944 + 6.0 / 12, Phrase("1944년 여름부터 배치되었습니다. 그 전에는 F6F-3이 날았습니다.", "In service from summer 1944. Before that the F6F-3 flew here.")),
        "ki84": (1944 + 7.0 / 12, Phrase("1944년 8월에 실전에 나섰습니다.", "First in combat in August 1944.")),
        "f86f": (1952 + 5.0 / 12, Phrase("1952년 여름부터 배치되었습니다. 그 전에는 F-86A와 E가 날았습니다.", "In service from summer 1952. Before that the F-86A and E flew here.")),
        "f9f2": (1950 + 6.0 / 12, Phrase("1950년 7월에 실전에 나섰습니다.", "First in combat in July 1950.")),
        "mig15bis": (1951 + 4.0 / 12, Phrase("1951년 봄 무렵부터 배치되었습니다. 그 전에는 초기형 MiG-15가 날았습니다.", "In service from about spring 1951. Before that the early MiG-15 flew here.")),
        "la11": (1951 + 6.0 / 12, Phrase("1951년부터 전투 기록이 있습니다.", "Its combat record begins in 1951.")),
        "f4e": (1968 + 10.0 / 12, Phrase("1968년 11월부터 배치되었습니다. 그 전에는 기관포가 없는 F-4C와 D가 날았습니다.", "In service from November 1968. Before that the F-4C and D flew here, without a built-in gun.")),
        "mig19": (1969, Phrase("J-6이라는 이름으로 1969년부터 배치되었습니다.", "In service from 1969, under the name J-6.")),
        "mig21": (1970, Phrase("이 게임의 기체는 1970년 이후의 후기형입니다. 그 전에는 초기형 MiG-21이 날았습니다.", "This game has the later type of 1970 onward. Before that earlier MiG-21s flew here.")),
    ]
}

// MARK: Light

public extension Mission {
    /// Toward the sun, or toward the moon at night.
    var sunDirection: Vec3 {
        let isDay = (6.0...18).contains(hour)
        let height = (isDay ? max(62 * sin(.pi * (hour - 6) / 12), 9) : 42).radians
        // Up in the east, over the south at noon, down in the west.
        let bearing = (isDay ? 90 + (hour - 6) * 15 : 140).radians
        return Vec3(sin(bearing) * cos(height), sin(height), -cos(bearing) * cos(height))
    }

    /// 0 by day ... 1 in the middle of the night.
    var darkness: Double { max(1 - smoothstep(hour, edge0: 4.5, edge1: 7), smoothstep(hour, edge0: 17.5, edge1: 20)) }
}
