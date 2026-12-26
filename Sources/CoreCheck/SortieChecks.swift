import Foundation
import SkyCore
import simd

/// Flies every mission with a computer pilot in the player's seat and prints how it went.
/// `CoreCheck sorties [seed]`
enum SortieLab {
    struct Outcome {
        var line = ""
        var failure: String?
    }

    /// `only` picks the missions whose id begins with it.
    static func run(seed: UInt64, only: String, terrain: (Region) -> any TerrainSource) -> Bool {
        var jobs: [(mission: Mission, fighter: AircraftSpec)] = []
        for mission in Mission.all where mission.id.hasPrefix(only) {
            for craft in Roster.fighters(era: mission.theater.era, side: mission.side) where craft.spec.theater == mission.theater {
                jobs.append((mission, craft.spec))
            }
        }
        let grounds = Dictionary(uniqueKeysWithValues: Set(jobs.map(\.mission.region)).map { ($0, terrain($0)) })
        var outcomes = [Outcome](repeating: Outcome(), count: jobs.count)
        outcomes.withUnsafeMutableBufferPointer { buffer in
            nonisolated(unsafe) let slots = buffer
            let work = jobs
            DispatchQueue.concurrentPerform(iterations: work.count) { index in
                slots[index] = fly(work[index].mission, work[index].fighter, on: grounds[work[index].mission.region]!, seed: seed)
            }
        }
        for outcome in outcomes { print(outcome.line) }
        let failures = outcomes.compactMap(\.failure)
        failures.forEach { print("FAIL  \($0)") }
        return failures.isEmpty
    }

    /// Two against two with equal pilots, meeting head-on at the same height, for the rivals of each war.
    /// `CoreCheck matchups`
    static func matchups(only: String) {
        let all: [(String, String, Double)] = [
            ("p51d", "bf109g", 6_000), ("p51d", "fw190d9", 6_000), ("p47d", "bf109g", 6_000), ("p47d", "fw190d9", 6_000),
            ("f6f5", "a6m5", 4_500), ("f4u1d", "a6m5", 4_500), ("f6f5", "ki84", 4_500), ("f4u1d", "ki84", 4_500),
            ("f86f", "mig15bis", 9_000), ("f86f", "mig15bis", 5_000), ("f80c", "mig15bis", 7_000), ("f9f2", "mig15bis", 7_000),
            ("f80c", "yak9p", 4_000), ("f86f", "la11", 5_000),
            ("f4e", "mig21", 6_000), ("f4e", "mig17f", 4_000), ("f8e", "mig17f", 4_000), ("f8e", "mig21", 6_000), ("f105d", "mig17f", 3_000), ("f4e", "mig19", 5_000),
        ]
        let pairs = all.filter { only.isEmpty || $0.0 == only || $0.1 == only }
        for (ours, theirs, height) in pairs.flatMap({ pair in only.isEmpty ? [pair] : [(pair.0, pair.1, 0), (pair.0, pair.1, 2_000), pair] }) {
            for name in [ours, theirs] {
                let table = Performance(spec: Roster.aircraft(name)!.spec, altitude: height, boost: true)
                let turns = [150.0, 200, 250, 280].map { String(format: "%.1f", table.instantaneousTurnRate(speed: $0)) }.joined(separator: " ")
                print(String(format: "  %@ at %.0f m: top %.0f m/s, climb %.1f m/s, holds %.1f deg/s at %.0f m/s, hardest turn at 150 200 250 280 m/s: %@",
                             name, height, table.maxLevelSpeed, table.bestClimbRate, table.bestSustainedTurn.rate, table.bestSustainedTurn.speed, turns))
            }
        }
        let fights = 12
        var losses = [(Int, Int)](repeating: (0, 0), count: pairs.count * fights)
        losses.withUnsafeMutableBufferPointer { buffer in
            nonisolated(unsafe) let slots = buffer
            DispatchQueue.concurrentPerform(iterations: slots.count) { index in
                let (ours, theirs, height) = pairs[index / fights]
                var battle = Battle(terrain: OpenSea(theater: .europe), seed: UInt64(index + 1))
                for (side, name) in [(Side.unitedStates, ours), (.opponent, theirs)] {
                    let craft = Roster.aircraft(name)!
                    let south = side == .unitedStates ? 1.0 : -1.0
                    for wing in 0..<2 {
                        battle.add(craft.spec, callsign: "", side: side, position: Vec3(Double(wing) * 300 + south * 400, height, south * 5_000),
                                   heading: side == .unitedStates ? 0 : .pi, speed: Performance(spec: craft.spec, altitude: height).maxLevelSpeed * 0.8,
                                   brain: FighterPilot(skill: .veteran, seed: UInt64(index * 4 + wing) + (side == .opponent ? 2 : 0), order: .attackAnything))
                    }
                }
                for _ in 0..<Int(300 / Sortie.tick) {
                    battle.step(player: PilotCommand(), dt: Sortie.tick)
                    let left = Set(battle.combatants.filter { $0.status == .flying }.map(\.side))
                    if left.count < 2 { break }
                }
                func lost(_ side: Side) -> Int { battle.combatants.filter { $0.side == side && $0.status != .flying }.count }
                slots[index] = (lost(.unitedStates), lost(.opponent))
            }
        }
        for (index, pair) in pairs.enumerated() {
            let these = losses[index * fights..<(index + 1) * fights]
            print(String(format: "%@ %3d lost   %@ %3d lost   of %d each, at %.0f m",
                         pair.0.padding(toLength: 8, withPad: " ", startingAt: 0), these.reduce(0) { $0 + $1.0 },
                         pair.1.padding(toLength: 8, withPad: " ", startingAt: 0), these.reduce(0) { $0 + $1.1 }, fights * 2, pair.2))
        }
    }

    /// How close the missiles of a site come to an aircraft that flies straight on, and what that does to it.
    /// `CoreCheck sam`
    static func missileSite() {
        let spec = Roster.aircraft("f4e")!.spec
        var kills = 0, misses: [Double] = []
        for seed in 1...60 {
            var battle = Battle(terrain: OpenSea(theater: .vietnam), seed: UInt64(seed))
            let id = battle.add(spec, callsign: "", side: .unitedStates, position: Vec3(0, 5_000, 24_000), heading: 0, speed: 260,
                                brain: RoutePilot(waypoints: [Vec3(0, 5_000, -60_000)], speed: 260))
            battle.addBattery(.missiles, x: 2_000, z: 0, side: .opponent)
            var closest: [Double] = []
            for _ in 0..<Int(80 / Sortie.tick) where battle.combatants[id].status == .flying {
                let before = battle.missiles
                battle.step(player: PilotCommand(), dt: Sortie.tick)
                if battle.missiles.count < before.count || !before.isEmpty {
                    for case .missileExploded(let place) in battle.events { closest.append(simd_distance(place, battle.combatants[id].position)) }
                }
            }
            misses += closest
            if battle.combatants[id].status != .flying { kills += 1 }
        }
        misses.sort()
        print("missiles \(misses.count), kills \(kills) of 60 flights; burst distances", misses.map { Int($0) })
    }

    private static func fly(_ mission: Mission, _ fighter: AircraftSpec, on terrain: any TerrainSource, seed: UInt64) -> Outcome {
        var sortie = Sortie(mission, fighter: fighter, terrain: terrain, autopilot: true, seed: seed)
        let limit = Int(480 / Sortie.tick)
        var decided = 0.0, crashes = 0, groundKills = 0, slowest = 0.0
        var hitBy: [String: Int] = [:]
        let start = DispatchTime.now().uptimeNanoseconds
        var steps = 0
        for _ in 0..<limit {
            let before = DispatchTime.now().uptimeNanoseconds
            sortie.step(player: PilotCommand())
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - before) / 1e6)
            steps += 1
            for case .shellHit(target: sortie.playerID, shooter: let shooter, position: _, caliber: _) in sortie.battle.events {
                hitBy[sortie.battle.combatants.indices.contains(shooter) ? sortie.battle.combatants[shooter].spec.id : "ground", default: 0] += 1
            }
            for case .destroyed(_, by: let killer) in sortie.battle.events {
                if killer == nil { crashes += 1 }
                if killer == Battle.groundFire { groundKills += 1 }
            }
            if sortie.battle.combatants.contains(where: { !$0.position.x.isFinite || !$0.velocity.y.isFinite }) {
                return Outcome(line: mission.id, failure: "\(mission.id) \(fighter.id): position is not a number")
            }
            if decided == 0, sortie.report.succeeded || sortie.report.failed { decided = sortie.battle.time; break }
        }
        let perStep = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6 / Double(steps)
        let craft = sortie.battle.combatants
        let friends = craft.filter { $0.side == mission.side }, foes = craft.filter { $0.side != mission.side }
        func lost(_ side: [Combatant]) -> Int { side.filter { $0.status != .flying }.count }
        let report = sortie.report
        let word = report.succeeded ? "won " : report.failed ? "lost" : "open"
        let line = String(
            format: "%@ %@ %@ %4.0f s  friends lost %d/%d  enemies lost %2d/%2d  crashes %d  by ground fire %d  player %@ kills %d hits %d/%d  %.3f ms/step (worst %.1f)",
            word, mission.id.padding(toLength: 13, withPad: " ", startingAt: 0), fighter.id.padding(toLength: 9, withPad: " ", startingAt: 0),
            sortie.battle.time, lost(friends), friends.count, lost(foes), foes.count, crashes, groundKills,
            "\(report.fate)", report.victories, report.hits, report.roundsFired, perStep, slowest
        )
        let hits = hitBy.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        return Outcome(line: hits.isEmpty ? line : line + "  hit by " + hits, failure: nil)
    }
}
