import Foundation
import SkyCore
import simd

/// Whether every mission can be won, and begins only when the player is there to do something about it.
func balanceChecks() {
    // From the runway to the others, by the game's own autopilot, in the fighter that needs the longest to climb there.
    let climbs = Balance.all(where: { _ in true }, start: .runway, pilot: nil, untilOpening: true, choose: Balance.slowestToClimb)
    for mission in Mission.all {
        let these = climbs.filter { $0.mission.id == mission.id }.map(\.flown)
        let faults = these.compactMap { flown -> String? in
            guard let opening = flown.opening else { return "never opened" }
            var faults: [String] = []
            if opening.below > 800 { faults.append("\(Int(opening.below)) m below the others") }
            if opening.away > 9_000 { faults.append("\(Int(opening.away / 1_000)) km from the others") }
            if let ward = opening.toWard, ward > 9_000 { faults.append("\(Int(ward / 1_000)) km from those to be guarded") }
            if opening.toEnemy < 6_000 { faults.append("an enemy at \(Int(opening.toEnemy / 1_000)) km") }
            return faults.isEmpty ? nil : faults.joined(separator: ", ")
        }
        let minutes = these.compactMap { $0.opening?.time }.max() ?? 0
        check("opening \(mission.id): begins beside the others, at their height and in good time", !these.isEmpty && faults.isEmpty && minutes < 25 * 60,
              String(format: "after %.0f min  ", minutes / 60) + faults.joined(separator: "; "))
    }
    // Somebody who only follows the marker sees the bombers alive for a while, wherever the sortie began.
    for start in [SortieStart.air, .runway] {
        for (id, runs) in Balance.grouped(Balance.all(where: Balance.isEscort, start: start, pilot: nil)) {
            let first = runs.compactMap(\.flown.firstLoss).min() ?? .infinity
            check("escort \(id) from \(start): nobody is lost at once", first > 55, first.isFinite ? "first after \(Int(first)) s" : "none lost")
        }
    }
    // Most of the missions are to be won by most of the players: a beginner and a pilot of ordinary skill in every fighter that
    // can be chosen. Where luck was bad, or the player is warned, twice more.
    let pilots = [PilotSkill.novice, .regular]
    var fights = pilots.flatMap { Balance.all(where: { _ in true }, start: .air, pilot: $0) }
    func share(_ runs: [Balance.Run]) -> Double { Double(runs.filter { $0.flown.result == .won }.count) / Double(max(runs.count, 1)) }
    let again = Mission.all.filter { mission in
        share(fights.filter { $0.mission.id == mission.id }) < 0.7 || Roster.drawbacks[mission.id] != nil
    }.map(\.id)
    fights += pilots.flatMap { Balance.all(where: { again.contains($0.id) }, start: .air, seeds: 2...3, pilot: $0) }
    for (id, runs) in Balance.grouped(fights) {
        check("balance \(id): is won far more often than not", share(runs) >= 0.65, "\(runs.filter { $0.flown.result == .won }.count) of \(runs.count)")
        // The menu calls a fighter a poor match only where the others do better.
        let warned = runs.filter { $0.mission.drawback(of: $0.spec) != nil }, suited = runs.filter { $0.mission.drawback(of: $0.spec) == nil }
        guard !warned.isEmpty else { continue }
        check("balance \(id): the fighters warned about win less", share(warned) < 0.5 * share(suited),
              String(format: "%.0f%% against %.0f%%", 100 * share(warned), 100 * share(suited)))
    }
}

/// `CoreCheck balance [seeds] [mission]` prints how often each fighter wins each mission. A `!` stands after those the menu warns about.
enum Balance {
    enum Result { case won, lost, down, open }

    struct Opening {
        var time = 0.0, below = 0.0, away = 0.0, toEnemy = Double.infinity
        var toWard: Double?
    }

    struct Flown {
        var opening: Opening?
        var firstLoss: Double?          // s after the opening, of those to be guarded
        var result = Result.open
    }

    typealias Run = (mission: Mission, spec: AircraftSpec, flown: Flown)

    static func isEscort(_ mission: Mission) -> Bool { !wards(of: mission).isEmpty }

    static func grouped(_ runs: [Run]) -> [(String, [Run])] {
        Mission.all.compactMap { mission in
            let these = runs.filter { $0.mission.id == mission.id }
            return these.isEmpty ? nil : (mission.id, these)
        }
    }

    static func run(seeds: Int, only: String) {
        for (name, pilot) in [("A new", PilotSkill.novice), ("An ordinary", .regular), ("A skilled", .veteran)] {
            print("\(name) pilot, from the air")
            for (id, runs) in grouped(all(where: { $0.id.hasPrefix(only) }, start: .air, seeds: 1...seeds, pilot: pilot)) {
                func count(_ result: Result) -> Int { runs.filter { $0.flown.result == result }.count }
                var specs: [AircraftSpec] = []
                for run in runs where !specs.contains(where: { $0.id == run.spec.id }) { specs.append(run.spec) }
                let each = specs.map { spec in
                    "\(spec.id)\(runs[0].mission.drawback(of: spec) == nil ? "" : "!") \(runs.filter { $0.spec.id == spec.id && $0.flown.result == .won }.count)"
                }.joined(separator: "  ")
                print("  \(id.padding(toLength: 14, withPad: " ", startingAt: 0)) won \(count(.won)) of \(runs.count), lost \(count(.lost)), shot down \(count(.down)), undecided \(count(.open))   \(each)")
            }
        }
    }

    /// Every fighter in each of these missions. Without a `pilot` nobody fights: the autopilot follows the marker.
    static func all(
        where isWanted: (Mission) -> Bool, start: SortieStart, seeds: ClosedRange<Int> = 1...1, pilot: PilotSkill?, untilOpening: Bool = false,
        choose: (Mission, [AircraftSpec]) -> [AircraftSpec] = { $1 }
    ) -> [Run] {
        var jobs: [(mission: Mission, spec: AircraftSpec, seed: UInt64)] = []
        for mission in Mission.all where isWanted(mission) {
            let fighters = Roster.fighters(era: mission.theater.era, side: mission.side).map(\.spec).filter { $0.theater == mission.theater }
            for spec in choose(mission, fighters) {
                for seed in seeds { jobs.append((mission, spec, UInt64(seed))) }
            }
        }
        let grounds = Dictionary(uniqueKeysWithValues: Set(jobs.map(\.mission.region)).map { ($0, MappedTerrain.of($0)) })
        var flown = [Flown](repeating: Flown(), count: jobs.count)
        flown.withUnsafeMutableBufferPointer { buffer in
            nonisolated(unsafe) let slots = buffer
            let work = jobs
            DispatchQueue.concurrentPerform(iterations: work.count) { index in
                let job = work[index]
                slots[index] = fly(job.mission, job.spec, start: start, seed: job.seed, pilot: pilot, untilOpening: untilOpening, over: grounds[job.mission.region]!)
            }
        }
        return zip(jobs, flown).map { ($0.mission, $0.spec, $1) }
    }

    static func slowestToClimb(_ mission: Mission, _ fighters: [AircraftSpec]) -> [AircraftSpec] {
        func climb(_ spec: AircraftSpec) -> Double { Performance(spec: spec, altitude: mission.flights[0].start.altitude / 2).bestClimbRate }
        return fighters.min { climb($0) < climb($1) }.map { [$0] } ?? []
    }

    private static func wards(of mission: Mission) -> [String] {
        mission.goals.compactMap { if case .protect(let id, _) = $0 { return id } else { return nil } }
    }

    private static func fly(
        _ mission: Mission, _ spec: AircraftSpec, start: SortieStart, seed: UInt64, pilot: PilotSkill?, untilOpening: Bool, over terrain: MappedTerrain
    ) -> Flown {
        var flown = Flown(), sortie = Sortie(mission, fighter: spec, terrain: terrain, start: start, seed: seed)
        var takeOff = start == .runway ? SortiePilot(sortie) : nil
        var autopilot: Autopilot?, fighter: FighterPilot?
        for step in 0..<Int(2_400 / Sortie.tick) {
            var command = PilotCommand()
            if takeOff != nil {
                command = takeOff!.command(for: sortie, dt: Sortie.tick)
                if takeOff!.phase == nil, sortie.player.flight.state.gear < 0.01 { takeOff = nil }
            } else {
                if let pilot, fighter == nil, sortie.hasOpened, Autopilot.nearestEnemy(in: sortie) < 8_000 {
                    fighter = FighterPilot(skill: pilot, seed: seed &+ 77, order: sortie.ordersForPlayer)
                }
                if fighter != nil {
                    command = fighter!.command(for: sortie.playerID, in: sortie.battle.view, dt: Sortie.tick)
                } else if let aim = sortie.aim {
                    if autopilot == nil { autopilot = Autopilot(for: sortie.player) }
                    let speed = sortie.formation == nil ? Vec3.zero : sortie.ward?.velocity ?? .zero
                    command.flight = autopilot!.fly(sortie.player, to: aim.position, moving: speed, circles: sortie.circlesAim, in: sortie.battle, dt: Sortie.tick)
                }
            }
            sortie.step(player: command)
            if !sortie.playerIsFlying { flown.result = .down; break }
            guard sortie.hasOpened else { continue }
            if flown.opening == nil { flown.opening = opening(of: sortie) }
            if untilOpening { break }
            let since = sortie.battle.time - flown.opening!.time
            if step % 12 == 0, flown.firstLoss == nil,
               wards(of: mission).flatMap({ sortie.groups[$0] ?? [] }).contains(where: { sortie.battle.combatants[$0].status != .flying }) { flown.firstLoss = since }
            if sortie.report.succeeded { flown.result = .won; break }
            if sortie.report.goals.contains(where: { $0.status == .lost }) { flown.result = .lost; break }
            if since > 700 { break }
        }
        return flown
    }

    private static func opening(of sortie: Sortie) -> Opening {
        let me = sortie.player.position, craft = sortie.battle.combatants
        var opening = Opening(time: sortie.battle.time)
        let friends = (sortie.groups["lead"] ?? []).filter { $0 != sortie.playerID }.map { craft[$0].position }
        opening.below = (friends.map(\.y).max() ?? me.y) - me.y
        opening.away = friends.map { simd_distance($0, me) }.min() ?? 0
        opening.toEnemy = craft.filter { $0.side != sortie.mission.side }.map { simd_distance($0.position, me) }.min() ?? .infinity
        opening.toWard = wards(of: sortie.mission).flatMap { sortie.groups[$0] ?? [] }.map { simd_distance(craft[$0].position, me) }.min()
        return opening
    }
}
