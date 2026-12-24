import Foundation
import simd
import SkyCore

// Situations in which the computer pilots once did something foolish.

private let tick = 1.0 / 120
private let openSea = OpenSea(theater: .europe)

func pilotSituationChecks() {
    checkUnderFire()
    checkJudgedTurn()
    checkWingOrder()
    checkEscortWithoutCharges()
    checkLostLeader()
    checkTightRoute()
    checkTornWing()
    checkBlindSeeker()
    checkStiffAilerons()
    checkMountains()
}

private extension Battle {
    mutating func fly(until end: Double, _ watch: (inout Battle) -> Void = { _ in }) {
        while time < end {
            step(player: PilotCommand(), dt: tick)
            watch(&self)
        }
    }

    func pilot(_ id: CombatantID) -> FighterPilot? { brain(of: id) as? FighterPilot }
}

private func levelDistance(_ a: Vec3, _ b: Vec3) -> Double { simd_length((a - b) * Vec3(1, 0, 1)) }

/// An attacker hides low behind and hits a little on every single step.
private func checkUnderFire() {
    for (level, limit) in [(0.0, 2.5), (1, 1.2)] {
        let times = inParallel(8) { index -> Double in
            var battle = Battle(terrain: openSea, seed: 1)
            battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 120,
                       brain: FighterPilot(skill: PilotSkill(level: level), seed: UInt64(index),
                                           order: .patrol(center: Vec3(0, 3_000, 0), radius: 50_000)))
            battle.add(.drillProp, callsign: "", side: .opponent, position: Vec3(0, 2_900, 300), heading: 0, speed: 120)
            while battle.time < 20 {
                let state = battle.combatants[0].flight.state
                battle.combatants[1].flight.state = state
                battle.combatants[1].flight.state.position = state.position + state.attitude.act(Vec3(0, -40, 300))
                if battle.time > 1 { battle.combatants[0].damage.structure -= 1e-5 }
                battle.step(player: PilotCommand(), dt: tick)
                if battle.pilot(0)?.manoeuvre == .breakTurn { return battle.time - 1 }
            }
            return .infinity
        }
        check("pilots: under steady fire a pilot at level \(Int(level)) breaks away", times.allSatisfy { $0 < limit }, "after \(text(times.max()!)) s at the latest")
    }
}

/// Pilots keep looking away and back. That must never look like a turn that no aircraft can make.
private func checkJudgedTurn() {
    let results = inParallel(12) { index -> (guess: Double, real: Double) in
        var battle = Battle(terrain: openSea, seed: UInt64(index))
        for side in 0..<2 {
            battle.add(.drillJet, callsign: "", side: side == 0 ? .unitedStates : .opponent, position: Vec3(Double(index) * 50, 2_500, side == 0 ? 1_500 : -1_500),
                       heading: side == 0 ? 0 : .pi, speed: 150, brain: FighterPilot(skill: .ace, seed: UInt64(index * 2 + side)))
        }
        var guess = 0.0, real = 0.0, before = battle.combatants.map(\.velocity)
        battle.fly(until: 90) { battle in
            battle.shells.removeAll()
            for id in 0..<2 {
                real = max(real, simd_length(battle.combatants[id].velocity - before[id]) / tick)
                let judged = battle.pilot(id).flatMap { Mirror(reflecting: $0).descendant("hisAcceleration") as? Vec3 }
                guess = max(guess, judged.map(simd_length) ?? .infinity)
            }
            before = battle.combatants.map(\.velocity)
        }
        return (guess, real)
    }
    check("pilots: judge no turn to be harder than it can be", results.allSatisfy { $0.guess > 20 && $0.guess < 1.1 * $0.real },
          "hardest guess \(text(results.map(\.guess).max()!)) m/s2, hardest turn flown \(text(results.map(\.real).max()!))")
}

private func checkWingOrder() {
    var battle = Battle(terrain: openSea, seed: 1)
    let far = Vec3(8_000, 3_000, 0)
    battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 120,
               brain: RoutePilot(waypoints: [Vec3(0, 3_000, -90_000)], speed: 120))
    battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(200, 3_000, 100), heading: 0, speed: 120,
               brain: FighterPilot(skill: .veteran, seed: 4, leader: 0))
    battle.add(.drillBomber, callsign: "", side: .opponent, position: far, heading: 0, speed: 90,
               brain: RoutePilot(waypoints: [far - Vec3(0, 0, 90_000)], speed: 90))
    battle.fly(until: 20)
    let before = simd_distance(battle.combatants[0].position, battle.combatants[1].position)
    battle.order(.intercept([2]), to: 1)
    var firedAt: Double?
    battle.fly(until: 420) { battle in
        for case .gunFired(1, _) in battle.events where firedAt == nil { firedAt = battle.time }
    }
    let after = simd_distance(battle.combatants[0].position, battle.combatants[1].position)
    check("pilots: a wingman sent after a distant target leaves the leader, attacks and comes back",
          before < 400 && firedAt != nil && battle.combatants[2].status != .flying && after < 400,
          "\(Int(before)) m from the leader before, fired after \(text((firedAt ?? 0) - 20)) s, \(Int(after)) m from him at the end")
}

private func checkEscortWithoutCharges() {
    var battle = Battle(terrain: openSea, seed: 1)
    battle.add(.drillBomber, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 95)
    battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(0, 3_300, 300), heading: 0, speed: 120,
               brain: FighterPilot(skill: .veteran, seed: 1, order: .escort([0])))
    battle.add(.drillProp, callsign: "", side: .opponent, position: Vec3(500, 3_300, -9_000), heading: 0, speed: 100,
               brain: Drone(speed: 100, height: 3_300))
    battle.combatants[0].status = .destroyed
    var picked: Double?
    battle.fly(until: 240) { battle in if picked == nil, battle.pilot(1)?.target == 2 { picked = battle.time } }
    check("pilots: an escort that lost its charges goes hunting", picked != nil, "after \(text(picked ?? -1)) s")
}

private func checkLostLeader() {
    let route = RoutePilot(waypoints: [Vec3(0, 3_000, -8_000), Vec3(0, 3_000, -30_000)], speed: 95)
    var battle = Battle(terrain: openSea, seed: 1)
    battle.add(.drillBomber, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 95, brain: route)
    for slot in [Vec3(-48, 8, 48), Vec3(48, -8, 48), Vec3(-96, -14, 96), Vec3(96, 14, 96)] {
        battle.add(.drillBomber, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0) + slot, heading: 0, speed: 95,
                   brain: FormationPilot(leader: 0, slot: slot, route: route))
    }
    battle.fly(until: 130)
    let lostAt = battle.combatants[0].position.z
    battle.combatants[0].status = .abandoned
    var nearest = Double.infinity, furthestBack = -Double.infinity
    // At 95 m/s the last waypoint is some 200 s away. Stop short of it, before they circle.
    battle.fly(until: 300) { battle in
        for a in 1..<5 {
            furthestBack = max(furthestBack, battle.combatants[a].position.z)
            for b in 1..<a { nearest = min(nearest, simd_distance(battle.combatants[a].position, battle.combatants[b].position)) }
        }
    }
    let lines = battle.combatants[1...].map(\.position.z)
    check("pilots: a bomber box that loses its leader flies on", lostAt < -8_500 && furthestBack < lostAt + 150 && lines.allSatisfy { $0 < lostAt - 14_000 },
          "leader lost at \(Int(lostAt / -100)) hm, 170 s later the last of them is at \(Int(lines.max()! / -100)) hm")
    check("pilots: and keeps its spacing", nearest > 40, "never closer than \(text(nearest)) m")
}

/// The second waypoint lies inside the turning circle, which has a radius of 2 km at this speed.
private func checkTightRoute() {
    let waypoints = [Vec3(0, 3_000, -6_000), Vec3(3_000, 3_000, -6_000), Vec3(3_000, 3_000, -26_000)]
    var battle = Battle(terrain: openSea, seed: 1)
    battle.add(.drillBomber, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 95,
               brain: RoutePilot(waypoints: waypoints, speed: 95))
    var arrival: Double?
    battle.fly(until: 700) { battle in
        if arrival == nil, levelDistance(battle.combatants[0].position, waypoints[2]) < 600 { arrival = battle.time }
    }
    // Flown straight from point to point the route takes 305 s.
    check("pilots: a bomber does not circle a waypoint it cannot turn tightly enough for", (arrival ?? .infinity) < 1.3 * 305, "\(text(arrival ?? -1)) s")
}

/// One wing badly torn: at full pull the aircraft rolls faster than the ailerons can stop.
private func checkTornWing() {
    let results = inParallel(24) { index -> (impact: Bool, steepest: Double) in
        var battle = Battle(terrain: openSea, seed: UInt64(index))
        for side in 0..<2 {
            battle.add(.drillProp, callsign: "", side: side == 0 ? .unitedStates : .opponent, position: Vec3(0, 1_500, side == 0 ? 0 : 500), heading: 0,
                       speed: 140, brain: FighterPilot(skill: .veteran, seed: UInt64(index * 2 + side)))
        }
        battle.combatants[0].damage.leftWing = index % 2 == 0 ? 0.25 : 0.85
        battle.combatants[0].damage.rightWing = index % 2 == 0 ? 0.85 : 0.25
        battle.combatants[0].damage.controls = 0.75
        var steepest = 0.0
        while battle.time < 90 {
            battle.step(player: PilotCommand(), dt: tick)
            battle.shells.removeAll()
            guard battle.combatants[0].status == .flying else { return (true, 90) }
            let velocity = battle.combatants[0].velocity
            steepest = max(steepest, asin((-velocity.y / simd_length(velocity)).clamped(-1, 1)).degrees)
        }
        return (false, steepest)
    }
    check("pilots: with a torn wing they fight on without spinning in", !results.contains { $0.impact },
          "\(results.filter(\.impact).count) of \(results.count) lost, steepest dive \(text(results.map(\.steepest).max()!)) deg")
}

/// Low over the sea a radar missile cannot tell its target from the water.
private func checkBlindSeeker() {
    let shots = inParallel(12) { index -> (launches: Int, blind: Int) in
        var battle = Battle(terrain: OpenSea(theater: .vietnam), seed: UInt64(index))
        battle.add(Roster.aircraft("f4e")!.spec, callsign: "", side: .unitedStates, position: Vec3(Double(index - 6) * 300, 750, 6_000), heading: 0.1,
                   speed: 270, brain: FighterPilot(skill: .veteran, seed: UInt64(index)))
        battle.add(Roster.aircraft("mig17f")!.spec, callsign: "", side: .opponent, position: Vec3(0, 150, 0), heading: 0, speed: 220,
                   brain: Drone(speed: 220, height: 150))
        var launches = 0, blind = 0
        while battle.time < 90, battle.combatants[1].status == .flying {
            battle.step(player: PilotCommand(), dt: tick)
            for case .missileLaunched(shooter: 0, target: _) in battle.events {
                launches += 1
                // Below 300 m and looking down at it: the rule for radar in MissileShot.swift.
                let line = battle.combatants[1].position - battle.combatants[0].position
                let isRadar = battle.missiles.last.map { if case .semiActiveRadar = $0.spec.guidance { return true } else { return false } } ?? false
                if isRadar && battle.combatants[1].position.y < 300 && line.y < 0 { blind += 1 }
            }
        }
        return (launches, blind)
    }
    let launches = shots.reduce(0) { $0 + $1.launches }, blind = shots.reduce(0) { $0 + $1.blind }
    check("pilots: a veteran wastes no radar missiles on a target lost in the sea", launches >= 12 && blind == 0, "\(blind) of \(launches) launches")
}

/// Fast dives with the wings banked, in the fighter whose ailerons stiffen the most. It has to level the
/// wings to get out: in the turn less than two thirds of the lift points up.
private func checkStiffAilerons() {
    let spec = Roster.aircraft("bf109g")!.spec
    // A level pull at the 3.5 g that the elevator still gives costs 330, 450 and 580 m from these dives. Add two
    // seconds or so to roll out, and there is room to spare.
    let starts: [(dive: Double, height: Double)] = [(30, 650), (35, 850), (40, 1_050)]
    let lowest = inParallel(24) { index -> Double in
        var battle = Battle(terrain: openSea, seed: UInt64(index))
        let dive = starts[index % 3].dive.radians, height = starts[index % 3].height, bank = (index % 2 == 0 ? 50.0 : -50).radians
        battle.add(spec, callsign: "", side: .opponent, position: Vec3(0, height, 0), heading: 0, speed: 247,
                   brain: FighterPilot(skill: .regular, seed: UInt64(index), order: .patrol(center: Vec3(0, 1_000, 0), radius: 20_000)))
        battle.combatants[0].flight.state.attitude = Quat(angle: -dive, axis: Vec3(1, 0, 0)) * Quat(angle: -bank, axis: Vec3(0, 0, 1))
        battle.combatants[0].flight.state.velocity = Vec3(0, -sin(dive), -cos(dive)) * 247
        var lowest = height
        while battle.time < 20 {
            battle.step(player: PilotCommand(), dt: tick)
            guard battle.combatants[0].status == .flying else { return -1 }
            lowest = min(lowest, battle.combatants[0].position.y)
        }
        return lowest
    }
    check("pilots: a fast dive in a turn does not end in the sea, however stiff the ailerons", !lowest.contains { $0 < 0 },
          "\(lowest.filter { $0 < 0 }.count) of \(lowest.count) crashed, closest \(text(lowest.min()!)) m")
}

/// Low among the real mountains of the game: alone on an order, as a bomber, and in duels.
private func checkMountains() {
    let grounds = Dictionary(uniqueKeysWithValues: Theater.allCases.map { ($0, TheaterTerrain(theater: $0)) })
    /// 300 m above the highest ground within 3 km, in the most broken country out of twelve places.
    @Sendable func start(_ terrain: TheaterTerrain, _ random: inout SeededRandom) -> Vec3 {
        var best = Vec3.zero, relief = -1.0
        for _ in 0..<12 {
            let place = Vec3(.random(in: -45_000...45_000, using: &random), 0, .random(in: -45_000...45_000, using: &random))
            var high = 0.0, low = Double.infinity
            for x in stride(from: -3_000.0, through: 3_000, by: 600) {
                for z in stride(from: -3_000.0, through: 3_000, by: 600) {
                    let height = terrain.height(x: place.x + x, z: place.z + z)
                    (high, low) = (max(high, height), min(low, height))
                }
            }
            if high - low > relief { (relief, best) = (high - low, place + Vec3(0, high + 300, 0)) }
        }
        return best
    }
    let all = Roster.all.map(\.spec)
    let runs = 8
    let lowest = inParallel(all.count * runs) { index -> Double in
        let spec = all[index / runs], terrain = grounds[spec.theater]!
        var random = SeededRandom(seed: UInt64(index + 1))
        let place = start(terrain, &random)
        // Told to fly at 100 m, far below the peaks. The pilot has to know better.
        let goal = place * Vec3(1, 0, 1) + Vec3(.random(in: -25_000...25_000, using: &random), 100, .random(in: -25_000...25_000, using: &random))
        let speed = 0.7 * Performance(spec: spec, altitude: 1_000).maxLevelSpeed
        var battle = Battle(terrain: terrain, seed: UInt64(index))
        let isDuel = !spec.guns.isEmpty && index % 2 == 0
        let brain: any PilotBrain = spec.guns.isEmpty ? RoutePilot(waypoints: [goal, place, goal], speed: speed)
            : FighterPilot(skill: PilotSkill(level: Double(index % 5) / 4), seed: UInt64(index),
                           order: isDuel ? .attackAnything : index % 4 == 1 ? .goHome(goal) : .patrol(center: goal, radius: 6_000))
        battle.add(spec, callsign: "", side: .unitedStates, position: place + Vec3(0, 0, 1_200), heading: 0, speed: speed, brain: brain)
        if isDuel {
            let rivals = all.filter { $0.theater == spec.theater && $0.side != spec.side && !$0.guns.isEmpty }
            battle.add(rivals[index / 2 % rivals.count], callsign: "", side: .opponent, position: place - Vec3(0, 0, 1_200), heading: .pi, speed: speed,
                       brain: FighterPilot(skill: .regular, seed: UInt64(index + 500)))
        }
        var lowest = Double.infinity
        while battle.time < 150 {
            battle.step(player: PilotCommand(), dt: tick)
            battle.shells.removeAll()
            battle.missiles.removeAll()
            for craft in battle.combatants {
                guard craft.status == .flying else { return -1 }
                lowest = min(lowest, clearance(of: craft, over: terrain))
            }
        }
        return lowest
    }
    check("pilots: nobody flies into the mountains of the game", !lowest.contains { $0 < 0 },
          "\(lowest.filter { $0 < 0 }.count) of \(lowest.count) flights crashed, least height above ground \(text(lowest.min()!)) m")
    check("pilots: though they do fly among them", lowest.sorted()[lowest.count / 4] < 250, "a quarter come below \(text(lowest.sorted()[lowest.count / 4])) m")
}
