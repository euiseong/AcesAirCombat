import Dispatch
import Foundation
import SkyCore
import simd

/// Every flight plan, the pilot that follows it, and what is drawn on the map.
func routeChecks() {
    func fighters(_ theater: Theater, _ side: Side) -> [AircraftSpec] {
        Roster.fighters(era: theater.era, side: side).map(\.spec).filter { $0.theater == theater }
    }
    let quick = Theater.allCases.flatMap { theater in
        Side.allCases.compactMap { fighters(theater, $0).first }.flatMap { [Mission.skirmish(for: $0), Mission.freeFlight(for: $0)] }
    }

    // One region after the other: only a few are kept at a time.
    for mission in (Mission.all + quick).sorted(by: { $0.region.rawValue < $1.region.rawValue }) {
        let ground = MappedTerrain.of(mission.region)
        for start in [SortieStart.air, .runway, .approach] {
            // The names of the points come in the language of the moment.
            let faults = Language.allCases.flatMap { language in
                Language.current = language
                return faults(in: mission.route(from: start, terrain: ground), of: mission, from: start, over: ground)
                    .map { "\($0) (\(language))" }
            }
            Language.current = .korean
            check("route \(mission.id) \(mission.region.rawValue) \(mission.side.rawValue) from \(start): sensible", faults.isEmpty, faults.joined(separator: "; "))
        }
        let drawn = places(on: mission.mapSymbols(on: ground))
        let hidden = mission.flights.filter { flight in
            if flight.side == mission.side, case .route = flight.duty { return false }
            return drawn.contains { simd_distance($0, SIMD2(flight.start.east, flight.start.south) * 1_000) < 300 }
        }
        check("map \(mission.id) \(mission.region.rawValue) \(mission.side.rawValue): nobody in the air is on it", hidden.isEmpty,
              hidden.map(\.id).joined(separator: ", "))
    }
    checkNames()
    checkMapStandsStill()
    checkProgress()
    checkSwitches()
    flyLongestRoutes(fighters)
    checkPursuit()
    checkRescues(Theater.allCases.map { MappedTerrain.of($0.home) })
}

private func places(on symbols: [MapSymbol]) -> [SIMD2<Double>] { symbols.flatMap(\.places).map { SIMD2($0.x, $0.z) } }

private func length(_ route: [RoutePoint]) -> Double {
    zip(route, route.dropFirst()).reduce(0) { $0 + hypot($1.0.position.x - $1.1.position.x, $1.0.position.z - $1.1.position.z) }
}

private func faults(in route: [RoutePoint], of mission: Mission, from start: SortieStart, over terrain: MappedTerrain) -> [String] {
    var faults: [String] = []
    for point in route {
        if max(abs(point.position.x), abs(point.position.z)) > 95_000 { faults.append("\(point.name) is off the map") }
        let room = point.position.y - terrain.height(x: point.position.x, z: point.position.z)
        if point.kind != .takeOff, room < 390 { faults.append("\(point.name) is \(Int(room)) m above the ground") }
        // Korean letters are twice as wide.
        if point.name.isEmpty || point.name.count > (Language.current == .korean ? 14 : 28) { faults.append("name \"\(point.name)\"") }
    }
    if route.last?.kind != .home { faults.append("it does not end at home") }
    let kinds = route.map(\.kind), middle = kinds.filter { $0 == .objective || $0 == .turn }
    switch start {
    case .air: if kinds.first != .assembly { faults.append("it does not begin at the assembly point") }
    case .runway: if kinds.prefix(2) != [.takeOff, .assembly] { faults.append("it does not begin on the runway") }
    case .approach: if kinds != [.home] { faults.append("there is more to it than landing") }
    }
    if start != .approach {
        if mission.goals.isEmpty ? middle.count != 3 : !(1...4).contains(middle.count) { faults.append("\(middle.count) points on the way") }
        if Set(route.map(\.name)).count < route.filter({ $0.kind != .takeOff }).count { faults.append("two points share a name") }
        if length(route) > 330_000 { faults.append("\(Int(length(route) / 1_000)) km long") }
        for (a, b) in zip(route, route.dropFirst()) where a.kind != .assembly {
            if simd_distance(a.position, b.position) < 5_000 { faults.append("\(a.name) and \(b.name) are one place") }
        }
        for goal in mission.goals {
            guard case .reach(let place, _) = goal else { continue }
            if !route.contains(where: { hypot($0.position.x - place.position.x, $0.position.z - place.position.z) < 3_000 }) { faults.append("it misses the place to reach") }
        }
    }
    return faults
}

/// Every place on the maps has a name of its own in both languages.
private func checkNames() {
    defer { Language.current = .korean }
    var faults: [String] = []
    for region in Region.allCases {
        let ground = MappedTerrain.of(region)
        for language in Language.allCases {
            Language.current = language
            let fields = ground.airfields.map(\.name), places = Landmark.all(in: ground).map(\.name)
            faults += (fields + places).filter { $0.isEmpty || $0.hasHangul != (language == .korean) }.map { "\(region): \"\($0)\"" }
            // An airfield may well be called after its town.
            if Set(fields).count < fields.count || Set(places).count < places.count { faults.append("\(region): two places of one name") }
        }
    }
    check("map: every place has its name, in both languages", faults.isEmpty, faults.joined(separator: ", "))
}

/// The map is the same sheet at the end of a fight as before it.
private func checkMapStandsStill() {
    let mission = Mission.all.first { $0.id == "europe-us-1" }!, terrain = MappedTerrain.of(mission.region), fighter = Roster.fighters(era: .ww2, side: .unitedStates)[0].spec
    var sortie = Sortie(mission, fighter: fighter, terrain: terrain, autopilot: true, seed: 5)
    let before = (places(on: mission.mapSymbols(on: terrain)), sortie.route.map(\.position))
    for _ in 0..<Int(20 / Sortie.tick) { sortie.step(player: PilotCommand()) }
    let after = places(on: mission.mapSymbols(on: terrain))
    check("map: does not change while aircraft move", before.0 == after && before.1 == sortie.route.map(\.position))
    let aircraft = sortie.battle.combatants.filter { $0.id != sortie.playerID }.map { SIMD2($0.position.x, $0.position.z) }
    // The formation it escorts flies along the planned route, but only its corners are on the map.
    check("map: no symbol stands where an aircraft is", !aircraft.contains { craft in after.contains { simd_distance($0, craft) < 100 } }, "\(aircraft.count) aircraft")
}

private func checkProgress() {
    let mission = Mission.all.first { $0.id == "europe-us-2" }!, terrain = MappedTerrain.of(mission.region), fighter = Roster.fighters(era: .ww2, side: .unitedStates)[0].spec
    var sortie = Sortie(mission, fighter: fighter, terrain: terrain, seed: 5)
    for _ in 0..<60 { sortie.step(player: PilotCommand()) }
    check("progress: the assembly point is behind a flight that starts there", sortie.nextPoint == 1)
    for _ in 1..<sortie.route.count - 1 { sortie.chooseNextPoint() }
    check("progress: K leads to the last point", sortie.nextPoint == sortie.route.count - 1 && sortie.staysAtNextPoint)
    sortie.chooseNextPoint()
    check("progress: and round to the first", sortie.nextPoint == 0)

    // Flown by the computer until it is decided, one way or the other. Not every fight is, so there are several.
    let intercept = Mission.all.first { $0.id == "europe-de-1" }!, interceptor = Roster.aircraft("bf109g")!.spec
    var isDecided = false, leadsHome = false, noticesHits = true
    for seed in 1...5 as ClosedRange<UInt64> where !isDecided {
        var fight = Sortie(intercept, fighter: interceptor, terrain: MappedTerrain.of(intercept.region), autopilot: true, seed: seed)
        let watchful = Autopilot(for: fight.player)
        for _ in 0..<240 * 120 where !isDecided && fight.playerIsFlying {
            fight.step(player: PilotCommand())
            let damage = fight.player.damage
            let isHit = min(damage.structure, damage.engine, damage.controls, damage.leftWing, damage.rightWing, damage.pilot) < 1
            if (watchful.objection(in: fight) == .hit) != isHit { noticesHits = false }
            isDecided = fight.report.succeeded || fight.report.goals.contains { $0.status == .lost }
        }
        leadsHome = fight.route[fight.nextPoint].kind == .home
    }
    check("progress: once the mission is decided the way leads home", isDecided && leadsHome)
    check("autopilot: gives up after a hit, and only then", noticesHits)
}

/// Somebody who only follows the marker never circles over an empty place while the bombers fly on.
private func checkPursuit() {
    for (id, craft) in [("europe-de-1", "bf109g"), ("korea-op-2", "la11"), ("pacific-us-3", "f6f5")] {
        let mission = Mission.all.first { $0.id == id }!, spec = Roster.aircraft(craft)!.spec, target = mission.flights.first { if case .route = $0.duty { return true } else { return false } }!
        guard case .route(let path, let pace) = target.duty, let last = path.last?.position else { continue }
        var sortie = Sortie(mission, fighter: spec, terrain: MappedTerrain.of(mission.region), seed: 3), autopilot = Autopilot(for: sortie.player)
        var changes = 0, isEarly = true, isTold = true, staysOnThem = true
        for _ in 0..<Int(300 / Sortie.tick) where sortie.playerIsFlying {
            guard let aim = sortie.aim else { break }
            var command = PilotCommand()
            command.flight = autopilot.fly(sortie.player, to: aim.position, circles: sortie.circlesAim, in: sortie.battle, dt: Sortie.tick)
            let next = sortie.nextPoint
            sortie.step(player: command)
            guard !sortie.report.goals.contains(where: { $0.status != .open }) else { break }
            // Not on to the next place while they still fly.
            if changes > 0, sortie.nextPoint != next { staysOnThem = false }
            guard sortie.nextPoint == next, let now = sortie.aim, simd_distance(now.position, aim.position) > 1 else { continue }
            changes += 1
            if sortie.calls.isEmpty { isTold = false }
            // The player gets there first, or it is the end of their way: a slow fighter that is behind cannot head them off.
            func away(_ from: Vec3) -> Double { simd_length((now.position - from) * Vec3(1, 0, 1)) }
            let leader = (sortie.groups[target.id] ?? []).map { sortie.battle.combatants[$0] }.filter { $0.status == .flying }.map { away($0.position) }.min() ?? .infinity
            let mine = away(sortie.player.position) / (0.75 * Performance(spec: spec, altitude: sortie.player.position.y).maxLevelSpeed)
            if mine > leader / pace + 5, away(last) > 1_000 { isEarly = false }
        }
        check("pursuit \(id): the marker goes after those who have passed", changes > 0 && isEarly && isTold && staysOnThem, "\(changes) times")
    }
}

private func checkSwitches() {
    let fighter = Roster.fighters(era: .ww2, side: .unitedStates)[0].spec, terrain = MappedTerrain.of(fighter.theater.home)
    let free = Sortie(.freeFlight(for: fighter), fighter: fighter, terrain: terrain, seed: 5)
    check("autopilot: can be switched on in free flight", Autopilot.objection(in: free) == nil && Autopilot.nearestEnemy(in: free) == .infinity)

    var command = PilotCommand(), lowered = free
    command.flight.gearDown = true
    for _ in 0..<240 { lowered.step(player: command) }
    check("autopilot: not with the gear down", Autopilot.objection(in: lowered) == .gearDown)
    var dry = free.player, dead = free.player, burning = free.player
    dry.flight.state.fuel = 0
    dead.damage.engine = 0
    burning.damage.onFire = true
    check("autopilot: not without an engine", Autopilot.objection(to: free.player) == nil && [dry, dead].allSatisfy { Autopilot.objection(to: $0) == .engineOut })
    check("autopilot: not on fire", Autopilot.objection(to: burning) == .fire)

    var diving = Sortie(.trial(for: fighter, altitude: 600, heading: 0), fighter: fighter, terrain: terrain, seed: 5), height = Double.infinity
    diving.tilt(pitch: -0.4, bank: 0)
    let isAllowedHigh = Autopilot.objection(in: diving) == nil
    while height > 95, diving.playerIsFlying {
        diving.step(player: PilotCommand())
        let place = diving.player.position
        height = place.y - terrain.height(x: place.x, z: place.z)
    }
    check("autopilot: not close to the ground", isAllowedHigh && Autopilot.objection(in: diving) == .tooLow, "\(Int(height)) m")

    var skirmish = Sortie(.skirmish(for: fighter), fighter: fighter, terrain: terrain, seed: 5), agrees = true, nearest = Double.infinity
    for _ in 0..<60 * 120 where nearest > 7_000 {
        skirmish.step(player: PilotCommand())
        nearest = Autopilot.nearestEnemy(in: skirmish)
        if (Autopilot.objection(in: skirmish) == .enemyNear) != (nearest < 8_000) { agrees = false }
    }
    check("autopilot: not with an enemy within 8 km", agrees && nearest < 8_000, "\(Int(nearest)) m")
}

/// From the home field round the longest route of each side, with the slowest and the fastest fighter it has.
private func flyLongestRoutes(_ fighters: (Theater, Side) -> [AircraftSpec]) {
    struct Trip {
        let name: String
        let spec: AircraftSpec
        let home: Airfield
        let route: [RoutePoint]
        let terrain: MappedTerrain
    }
    let trips = Theater.allCases.flatMap { theater in
        Side.allCases.flatMap { side -> [Trip] in
            let (mission, _) = Mission.available(theater: theater, side: side).map { ($0, length($0.route(from: .runway, terrain: MappedTerrain.of($0.region)))) }.max { $0.1 < $1.1 }!
            let terrain = MappedTerrain.of(mission.region)
            let bySpeed = fighters(theater, side).sorted { topSpeed($0) < topSpeed($1) }
            return Set([bySpeed.first!.id, bySpeed.last!.id]).sorted().map { id in
                Trip(name: "\(mission.id) \(id)", spec: bySpeed.first { $0.id == id }!, home: mission.homeBase(in: terrain)!,
                     route: mission.route(from: .runway, terrain: terrain), terrain: terrain)
            }
        }
    }
    let results = Results(count: trips.count)
    DispatchQueue.concurrentPerform(iterations: trips.count) { index in
        let trip = trips[index], step = 1.0 / 120
        var battle = Battle(terrain: trip.terrain, seed: 1)
        battle.add(trip.spec, callsign: "", side: trip.spec.side, position: trip.home.center + Vec3(0, 300, 0), heading: trip.home.heading,
                   speed: 1.6 * Performance(spec: trip.spec, altitude: 0).stallSpeed)
        battle.player = 0
        var pilot = Autopilot(for: battle.combatants[0]), next = 0, lowest = Double.infinity, steps = 0, overhead = 0, command = PilotCommand()
        while overhead < 60 * 120, steps < 2_400 * 120, battle.combatants[0].status == .flying {
            let me = battle.combatants[0]
            while next < trip.route.count - 1, trip.route[next].isReached(by: me, over: trip.terrain) { next += 1 }
            command.flight = pilot.fly(me, to: trip.route[next].position, circles: next == trip.route.count - 1, in: battle, dt: step)
            battle.step(player: command, dt: step)
            if steps % 24 == 0 { lowest = min(lowest, me.position.y - trip.terrain.height(x: me.position.x, z: me.position.z)) }
            let away = me.position - trip.home.center
            if next == trip.route.count - 1, hypot(away.x, away.z) < 9_000 { overhead += 1 }
            steps += 1
        }
        let me = battle.combatants[0], share = me.flight.state.fuel / me.spec.mass.fuelCapacity
        results.put(index, (me.status == .flying && overhead == 60 * 120 && lowest > 100 && share > 0.1,
                            "\(steps / 120) s, lowest \(Int(lowest)) m, \(Int(share * 100)) % fuel left"))
    }
    for (trip, result) in zip(trips, results.all) { check("autopilot: \(trip.name) gets home", result.passed, result.note) }
}

/// A moment at which somebody switches it on, 105 m or more above the ground. Angles in degrees.
private struct Plight {
    /// Any attitude and speed on the way down.
    static let dive = Plight(height: 105...1_500, speed: 1.3...3.5, path: -85 ... -5, bank: -180...180, hill: nil)
    /// Hardly faster than the stall, with steep ground within 3 km.
    static let slow = Plight(height: 105...300, speed: 1.05...1.5, path: -6...4, bank: -30...30, hill: (slope: 0.2, over: 100, within: 3_000))
    /// Faster, over ground that rises more gently.
    static let rising = Plight(height: 105...800, speed: 1.3...3, path: -25...5, bank: -60...60, hill: (slope: 0.12, over: 200, within: 5_000))

    let height: ClosedRange<Double>
    let speed: ClosedRange<Double>          // times the stalling speed, but not much beyond level top speed
    let path: ClosedRange<Double>
    let bank: ClosedRange<Double>
    let hill: (slope: Double, over: Double, within: Double)?

    /// The aircraft at a random place where it is so.
    func craft(_ spec: AircraftSpec, over terrain: MappedTerrain, limiter: Bool, _ random: inout SeededRandom) -> Battle {
        var place = Vec3(), heading = 0.0, way = Vec3(), steepest = 0.0
        repeat {
            place = Vec3(.random(in: -80_000...80_000, using: &random), 0, .random(in: -80_000...80_000, using: &random))
            place.y = max(terrain.height(x: place.x, z: place.z), 0)
            heading = .random(in: 0...(2 * .pi), using: &random)
            way = Vec3(sin(heading), 0, -cos(heading))
            guard let hill else { break }
            steepest = stride(from: 600, through: hill.within, by: 200).reduce(0) { steepest, distance in
                let ahead = place + way * distance
                return max(steepest, (terrain.height(x: ahead.x, z: ahead.z) - place.y - hill.over) / distance)
            }
        } while steepest < hill!.slope
        place.y += .random(in: height, using: &random)

        let performance = Performance(spec: spec, altitude: place.y)
        let speed = min(performance.stallSpeed * .random(in: self.speed, using: &random), 1.25 * performance.maxLevelSpeed)
        var battle = Battle(terrain: terrain, seed: 1)
        battle.add(spec, callsign: "", side: spec.side, position: place, heading: heading, speed: speed, fuelFraction: 0.6)
        battle.player = 0
        var state = battle.combatants[0].flight.state
        state.attitude = state.attitude * Quat(angle: .random(in: path, using: &random).radians, axis: BodyAxis.right)
        state.velocity = state.attitude.act(BodyAxis.forward) * speed
        state.attitude = state.attitude * Quat(angle: .random(in: bank, using: &random).radians, axis: BodyAxis.forward)
        battle.combatants[0].flight.state = state
        battle.combatants[0].flight.stallLimiter = limiter
        battle.combatants[0].flight.leadsStick = true
        return battle
    }
}

/// Switched on when there is hardly time left, it says no or it comes through. Those that it turned away are flown as well:
/// nearly all of them have to be beyond help.
private func checkRescues(_ grounds: [MappedTerrain]) {
    let count = 120
    let fighters = [Era.ww2, .korea, .vietnam].flatMap { era in Side.allCases.flatMap { Roster.fighters(era: era, side: $0).map(\.spec) } }
    var refusals = 0, inVain = 0
    for (name, plight, answer) in [("in a dive", Plight.dive, Autopilot.Objection.tooSteep), ("low and slow before a hill", .slow, .hillsAhead),
                                   ("over rising ground", .rising, nil)] {
        var random = SeededRandom(seed: 7)
        // There is hardly a hill to run into in Europe.
        let candidates = plight.hill == nil ? fighters : fighters.filter { $0.theater != .europe }
        let starts = (0..<count).map { index -> Battle in
            let spec = candidates[index % candidates.count]
            return plight.craft(spec, over: grounds.first { $0.theater == spec.theater }!, limiter: index % 4 != 0, &random)
        }
        let results = Results(count: count), answers = starts.map { Autopilot.danger(to: $0.combatants[0], over: $0.terrain) }
        DispatchQueue.concurrentPerform(iterations: count) { index in
            var battle = starts[index], command = PilotCommand()
            let start = battle.combatants[0], step = 1.0 / 120
            var pilot = Autopilot(for: start)
            let aim = start.position + simd_normalize(start.flight.state.velocity * Vec3(1, 0, 1)) * 40_000 + Vec3(0, 1_000, 0)
            for _ in 0..<45 * 120 where battle.combatants[0].status == .flying {
                command.flight = pilot.fly(battle.combatants[0], to: aim, circles: false, in: battle, dt: step)
                battle.step(player: command, dt: step)
            }
            results.put(index, (battle.combatants[0].status == .flying, start.spec.id))
        }
        let outcomes = zip(answers, results.all), crashed = outcomes.filter { $0 == nil && !$1.passed }.map(\.1.note)
        let refused = answers.filter { $0 != nil }.count
        refusals += refused
        inVain += outcomes.filter { $0 != nil && $1.passed }.count
        check("autopilot: switched on \(name), it says no or gets out of it", crashed.isEmpty && refused > 0 && refused * 2 < count,
              "\(count) starts, \(refused) refused, \(crashed.count) crashed \(crashed.joined(separator: " "))")
        if let answer { check("autopilot: \(name), it gives the right reason", answers.allSatisfy { $0 == nil || $0 == answer }) }
    }
    check("autopilot: hardly anybody that it turned away could have been saved", inVain * 8 < refusals, "\(inVain) of \(refusals)")
}

private func topSpeed(_ spec: AircraftSpec) -> Double { Performance(spec: spec, altitude: 4_000).maxLevelSpeed }

private final class Results: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var all: [(passed: Bool, note: String)]

    init(count: Int) { all = Array(repeating: (false, "not flown"), count: count) }

    func put(_ index: Int, _ result: (Bool, String)) {
        lock.lock()
        all[index] = result
        lock.unlock()
    }
}
