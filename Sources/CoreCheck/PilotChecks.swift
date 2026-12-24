import Foundation
import simd
import SkyCore

// Checks of the computer pilots. Gunnery is judged on paper: shells are taken out of the air before they
// hit, so that a duel shows flying alone, and a shell worked out here tells whether the aim was right.

private let tick = 1.0 / 120

func pilotChecks() {
    print("\nComputer pilots")
    checkGunPosition()
    checkAim()
    checkSkill()
    checkDoctrine()
    checkLowDuels()
    checkDives()
    checkStallRecovery()
    checkEyes()
    checkMissiles()
    checkFormation()
    checkBomberRoute()
    checkOrders()
    checkCost()
}

func fightChecks() {
    print("\nFights between computer pilots")
    checkRealFights()
    checkRepeatability()
}

// MARK: - Tools

/// Steep country: from 0 to 700 m within a kilometre or two.
private struct HillCountry: TerrainSource {
    var theater = Theater.europe
    let airfields: [Airfield] = []

    func height(x: Double, z: Double) -> Double {
        max(0, 350 + 220 * sin(x / 900) * cos(z / 1_100) + 130 * sin(x / 370 + 1) * sin(z / 430))
    }

    func surface(x: Double, z: Double) -> Surface { .forest }
}

/// Holds a speed, a height and, if wanted, a steady turn. Never looks at anyone.
struct Drone: PilotBrain {
    var speed: Double
    var height: Double
    var bank = 0.0       // rad, to the right

    mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand {
        let flight = view.combatants[id].flight
        let right = flight.state.attitude.act(BodyAxis.right), up = flight.state.attitude.act(BodyAxis.up)
        let climb = ((height - flight.state.position.y) * 0.1).clamped(-10, 10)
        let load = (1 + (climb - flight.state.velocity.y) * 0.1).clamped(0, 2) / max(cos(bank), 0.2)
        var command = PilotCommand()
        command.flight.throttle = (0.6 + (speed - flight.readout.airspeed) * 0.05).clamped(0, 1)
        command.flight.roll = ((bank - atan2(-right.y, up.y)) * 1.5).clamped(-1, 1)
        command.flight.pitch = ((load - flight.readout.loadFactor) * 0.15 + (load - 1) * 0.12).clamped(-0.5, 0.8)
        return command
    }
}

/// Notes what another brain does, and how long it takes to decide.
private final class Diary: @unchecked Sendable {
    var command = PilotCommand()
    var pilot: FighterPilot?
    var seconds = 0.0
}

private struct Observed: PilotBrain {
    var inner: any PilotBrain
    let diary: Diary

    mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand {
        let start = DispatchTime.now().uptimeNanoseconds
        diary.command = inner.command(for: id, in: view, dt: dt)
        diary.seconds += Double(DispatchTime.now().uptimeNanoseconds - start) * 1e-9
        diary.pilot = inner as? FighterPilot
        return diary.command
    }

    mutating func receive(_ order: MissionOrder) { inner.receive(order) }
}

private func degrees(_ a: Vec3, _ b: Vec3) -> Double {
    acos((simd_dot(a, b) / (simd_length(a) * simd_length(b))).clamped(-1, 1)) * 180 / .pi
}

private func bank(of craft: Combatant) -> Double {
    abs(atan2(craft.attitude.act(BodyAxis.right).y, craft.attitude.act(BodyAxis.up).y)) * 180 / .pi
}

func clearance(of craft: Combatant, over terrain: any TerrainSource) -> Double {
    craft.position.y - terrain.height(x: craft.position.x, z: craft.position.z)
}

private final class Box<T>: @unchecked Sendable { var results: [Int: T] = [:] }

/// Runs the body for 0 ..< count on all cores and returns the results in order.
func inParallel<T: Sendable>(_ count: Int, _ body: @escaping @Sendable (Int) -> T) -> [T] {
    let box = Box<T>(), lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: count) { index in
        let result = body(index)
        lock.withLock { box.results[index] = result }
    }
    return (0..<count).map { box.results[$0]! }
}

/// How far a shell fired now along the guns passes from a target, m. Integrated in small steps with
/// gravity and air drag. `track` says where the target is some seconds from now.
private func paperMiss(from shooter: Combatant, track: (Double) -> Vec3?) -> Double {
    let gun = shooter.spec.guns[0]
    let fall = 0.5 * 9.81 * gun.convergence / (gun.muzzleVelocity * gun.muzzleVelocity)
    let bore = simd_normalize(shooter.attitude.act(BodyAxis.forward) + shooter.attitude.act(BodyAxis.up) * fall)
    let area = Double.pi * pow(gun.caliber / 2_000, 2)
    // International Standard Atmosphere, troposphere.
    let density = 1.225 * pow(1 - 2.2558e-5 * shooter.position.y, 4.2559)
    var place = shooter.position, velocity = shooter.velocity + bore * gun.muzzleVelocity
    var closest = Double.infinity, time = 0.0
    let step = 1.0 / 480
    while time < 2, let target = track(time) {
        // Closest approach within the step: the shell covers metres in it.
        let gap = target - place, motion = velocity * step
        let share = (simd_dot(gap, motion) / simd_length_squared(motion)).clamped(0, 1)
        closest = min(closest, simd_length(gap - motion * share))
        let drag = 0.5 * density * 0.3 * area * simd_length(velocity) / gun.projectileMass
        velocity += (velocity * -drag + Vec3(0, -9.81, 0)) * step
        place += velocity * step
        time += step
    }
    return closest
}

/// Behind the other, close, and with the guns within `miss` metres of him if he flies straight on.
private func isInGunPosition(_ me: Combatant, on him: Combatant, within miss: Double = 12) -> Bool {
    let line = him.position - me.position
    guard simd_length(line) < 450, degrees(him.velocity, line) < 60 else { return false }
    return paperMiss(from: me) { him.position + him.velocity * $0 } < miss
}

// MARK: - Duels on paper

private struct DuelResult: Sendable {
    var gunTime = [0.0, 0.0]            // s in gun position
    var meanSpeed = [0.0, 0.0]
    var impacts = 0
    var lowest = Double.infinity

    /// Nobody has won with less than a second in it.
    var winner: Int? { abs(gunTime[0] - gunTime[1]) < 1 ? nil : gunTime[0] > gunTime[1] ? 0 : 1 }
}

private func duel(
    _ specs: [AircraftSpec], levels: [Double], seed: UInt64, seconds: Double,
    height: Double = 2_500, terrain: any TerrainSource = OpenSea(theater: .europe)
) -> DuelResult {
    var random = SeededRandom(seed: seed)
    var battle = Battle(terrain: terrain, seed: seed)
    let range = Double.random(in: 1_500...3_000, using: &random)
    let heading = Double.random(in: 0...(2 * .pi), using: &random)
    let other = Vec3(sin(heading) * range, Double.random(in: -200...200, using: &random), -cos(heading) * range)
    let turned = heading + .pi + Double.random(in: -0.6...0.6, using: &random)
    let start = Vec3(0, height, 0)
    for (index, spec) in specs.enumerated() {
        battle.add(
            spec, callsign: "", side: index == 0 ? .unitedStates : .opponent, position: index == 0 ? start : start + other,
            heading: index == 0 ? heading : turned, speed: 0.8 * Performance(spec: spec, altitude: height).maxLevelSpeed,
            brain: FighterPilot(skill: PilotSkill(level: levels[index]), seed: seed * 2 + UInt64(index))
        )
    }
    var result = DuelResult()
    let steps = Int(seconds / tick)
    for step in 0..<steps {
        battle.step(player: PilotCommand(), dt: tick)
        battle.shells.removeAll()
        battle.missiles.removeAll()
        for case .groundImpact(_, _) in battle.events { result.impacts += 1 }
        guard result.impacts == 0 else { break }
        for index in 0..<2 {
            result.lowest = min(result.lowest, clearance(of: battle.combatants[index], over: terrain))
            result.meanSpeed[index] += simd_length(battle.combatants[index].velocity) / Double(steps)
            if step % 12 == 0 && isInGunPosition(battle.combatants[index], on: battle.combatants[1 - index]) {
                result.gunTime[index] += 12 * tick
            }
        }
    }
    return result
}

private struct Score {
    var wins = 0, losses = 0, open = 0
    var gunTime = [0.0, 0.0]

    init(_ results: [DuelResult]) {
        for result in results {
            switch result.winner {
            case 0: wins += 1
            case 1: losses += 1
            default: open += 1
            }
            for index in 0..<2 { gunTime[index] += result.gunTime[index] }
        }
    }

    var words: String {
        "won \(wins), lost \(losses), undecided \(open), gun position \(Int(gunTime[0])) s to \(Int(gunTime[1])) s"
    }
}

// MARK: - Fighting

/// From behind, abeam and head-on, an ace has to be shooting within a minute.
private func checkGunPosition() {
    let starts: [(name: String, offset: Vec3, heading: Double)] = [
        ("2 km behind", Vec3(0, 0, 2_000), 0), ("2.5 km abeam", Vec3(2_500, 300, 0), 0), ("3 km head-on", Vec3(0, 0, -3_000), .pi),
    ]
    for spec in [AircraftSpec.drillProp, .drillJet] {
        let times = inParallel(starts.count) { index -> Double in
            let start = starts[index]
            var battle = Battle(terrain: OpenSea(theater: .europe), seed: 1)
            battle.add(spec, callsign: "", side: .unitedStates, position: Vec3(0, 2_500, 0) + start.offset, heading: start.heading,
                       speed: 130, brain: FighterPilot(skill: .ace, seed: 5))
            battle.add(spec, callsign: "", side: .opponent, position: Vec3(0, 2_500, 0), heading: 0, speed: 110,
                       brain: Drone(speed: 110, height: 2_500))
            while battle.time < 90 {
                battle.step(player: PilotCommand(), dt: tick)
                battle.shells.removeAll()
                if isInGunPosition(battle.combatants[0], on: battle.combatants[1], within: 6) { return battle.time }
            }
            return .infinity
        }
        let words = zip(starts, times).map { "\($0.name) \(text($1)) s" }.joined(separator: ", ")
        check("pilots: ace in a \(spec.id) gets behind a straight-flying target within a minute", times.allSatisfy { $0 < 60 }, words)
    }
}

/// Every burst is flown on paper against the path that the target really took afterwards.
private func checkAim() {
    let turns = [0.0, 45, 60]
    let shots = inParallel(turns.count) { index -> (misses: [Double], ranges: [Double]) in
        let spec = AircraftSpec.drillProp
        var battle = Battle(terrain: OpenSea(theater: .europe), seed: 1)
        let diary = Diary()
        battle.add(spec, callsign: "", side: .unitedStates, position: Vec3(0, 2_500, 700), heading: 0, speed: 125,
                   brain: Observed(inner: FighterPilot(skill: .ace, seed: 9), diary: diary))
        battle.add(spec, callsign: "", side: .opponent, position: Vec3(0, 2_500, 0), heading: 0, speed: 115,
                   brain: Drone(speed: 115, height: 2_500, bank: turns[index].radians))
        var path: [Vec3] = [], bursts: [(step: Int, shooter: Combatant)] = []
        for step in 0..<Int(60 / tick) {
            // The path is noted before the step, as the pilot sees it when it presses the trigger.
            let before = battle.combatants
            path.append(before[1].position)
            battle.step(player: PilotCommand(), dt: tick)
            battle.shells.removeAll()
            if diary.command.firesGuns && step % 12 == 0 { bursts.append((step, before[0])) }
        }
        var misses: [Double] = [], ranges: [Double] = []
        for burst in bursts {
            misses.append(paperMiss(from: burst.shooter) { time in
                let place = Double(burst.step) + time / tick
                guard Int(place) + 1 < path.count else { return nil }
                return path[Int(place)] + (path[Int(place) + 1] - path[Int(place)]) * (place - place.rounded(.down))
            })
            ranges.append(simd_distance(burst.shooter.position, path[burst.step]))
        }
        return (misses, ranges)
    }
    for (turn, shot) in zip(turns, shots) {
        let near = shot.misses.filter { $0 < 10 }.count
        check("pilots: ace fires only when the shells pass close, target banked \(Int(turn)) deg",
              shot.misses.count >= 50 && Double(near) >= 0.85 * Double(shot.misses.count) && shot.ranges.allSatisfy { $0 < 600 },
              "\(shot.misses.count) samples, \(near) within 10 m, median \(text(shot.misses.sorted()[shot.misses.count / 2])) m, "
                + "longest range \(text(shot.ranges.max() ?? 0)) m")
    }
}

private func checkSkill() {
    let count = 24
    for (spec, seconds) in [(AircraftSpec.drillProp, 120.0), (.drillJet, 180), (.drillNimble, 120), (.drillHeavy, 180)] {
        let score = Score(inParallel(count) { duel([spec, spec], levels: [1, 0], seed: UInt64($0 + 1), seconds: seconds) })
        check("pilots: ace beats novice in most duels, both in a \(spec.id)", score.wins * 2 > count && score.losses <= 1, score.words)
    }
    let steps = Score(inParallel(count) { duel([.drillProp, .drillProp], levels: [1, 0.4], seed: UInt64($0 + 1), seconds: 120) })
    check("pilots: ace beats a regular pilot in the same aircraft", steps.wins > 3 * steps.losses && steps.wins * 2 > count, steps.words)
}

/// A heavy fighter that turns with a nimble one has lost. It has to keep its speed instead.
private func checkDoctrine() {
    let specs = [AircraftSpec.drillHeavy, .drillNimble]
    let results = inParallel(16) { duel(specs, levels: [1, 1], seed: UInt64($0 + 1), seconds: 120) }
    let score = Score(results)
    let speed = (0..<2).map { index in results.reduce(0) { $0 + $1.meanSpeed[index] } / Double(results.count) }
    let turning = specs.map { Performance(spec: $0, altitude: 2_500).bestSustainedTurn.speed }
    check("pilots: a heavy fighter keeps its speed against a nimble one", speed[0] > 1.2 * turning[0] && speed[0] > 1.1 * speed[1],
          "flies \(text(speed[0])) m/s, turns best at \(text(turning[0])); the nimble one \(text(speed[1])) and \(text(turning[1]))")
    // 5 % of the time in front of his guns, between equal pilots.
    check("pilots: and stays out of its gun sight", score.gunTime[1] < 0.05 * 16 * 120, score.words)
}

// MARK: - Staying alive

private func checkLowDuels() {
    let types: [AircraftSpec] = [.drillProp, .drillJet, .drillHeavy, .drillNimble]
    let count = 80
    let results = inParallel(count) { index in
        // Every mix of skills and types, starting 150 to 450 m above the highest hill.
        duel([types[index % 4], types[index / 4 % 4]], levels: [Double(index % 5) / 4, Double(index / 5 % 5) / 4],
             seed: UInt64(1_000 + index), seconds: 90, height: 850 + Double(index % 4) * 100, terrain: HillCountry())
    }
    let impacts = results.reduce(0) { $0 + $1.impacts }
    let clearances = results.map(\.lowest).sorted()
    check("pilots: nobody hits the ground in \(count) low duels over hills", impacts == 0,
          "\(impacts) impacts, least height above ground \(text(clearances[0])) m, middle duel \(text(clearances[count / 2])) m")
    // Without this the first check could pass because nobody ever comes near the ground.
    check("pilots: those duels do go down among the hills", clearances[count / 4] < 300, "a quarter come below \(text(clearances[count / 4])) m")
}

/// Holds every fighter of the game in a dive until its pilot takes notice, and watches the pull-out.
private func checkDives() {
    struct Dive: Sendable { let spec: AircraftSpec, share: Double, angle: Double, bank: Double }
    var dives: [Dive] = []
    for spec in Roster.all.map(\.spec) where !spec.guns.isEmpty {
        for (share, angle, bank) in [(0.6, 30.0, 0.0), (0.85, 50, 135), (1.05, 30, 180), (1.05, 75, 135), (0.6, 75, 0), (1.05, 10, 70)] {
            dives.append(Dive(spec: spec, share: share, angle: angle, bank: bank))
        }
    }
    let all = dives
    let lowest = inParallel(all.count) { index -> Double in
        let dive = all[index], terrain = HillCountry(theater: all[index].spec.theater)
        let speed = dive.share * Performance(spec: dive.spec, altitude: 500).maxLevelSpeed
        var battle = Battle(terrain: terrain, seed: 1)
        // High enough for the pilot to notice in time, low enough to get there in time.
        let height = 1_500 + 25 * speed * sin(dive.angle.radians)
        battle.add(dive.spec, callsign: "", side: .unitedStates, position: Vec3(Double(index) * 137, height, 0), heading: 0, speed: speed,
                   brain: FighterPilot(skill: .regular, seed: UInt64(index)))
        let attitude = Quat(angle: -dive.angle.radians, axis: BodyAxis.right) * Quat(angle: dive.bank.radians, axis: BodyAxis.forward)
        var noticedAt: Double?, lowest = Double.infinity
        while battle.time < 120 {
            if noticedAt == nil {
                battle.combatants[0].flight.state.attitude = attitude
                battle.combatants[0].flight.state.velocity = attitude.act(BodyAxis.forward) * speed
                battle.combatants[0].flight.state.rates = .zero
            }
            battle.step(player: PilotCommand(), dt: tick)
            guard battle.combatants[0].status == .flying else { return -1 }
            if noticedAt == nil, (battle.brain(of: 0) as? FighterPilot)?.manoeuvre == .avoidGround { noticedAt = battle.time }
            if let noticedAt {
                lowest = min(lowest, clearance(of: battle.combatants[0], over: terrain))
                if battle.time > noticedAt + 15 { break }
            }
        }
        return noticedAt == nil ? -2 : lowest
    }
    let worst = lowest.indices.min { lowest[$0] < lowest[$1] }!
    check("pilots: every fighter pulls out of dives over hills", lowest[worst] > 5,
          "\(all.count) dives, closest \(text(lowest[worst])) m in the \(all[worst].spec.name)")
}

private func checkStallRecovery() {
    var losses: [Double] = [], recovered = true
    for (index, spec) in [AircraftSpec.drillProp, .drillJet, .drillHeavy].enumerated() {
        let stall = Performance(spec: spec, altitude: 2_500).stallSpeed
        for bank in [0.0, 100, 180] {
            var battle = Battle(terrain: OpenSea(theater: .europe), seed: 1)
            battle.add(spec, callsign: "", side: .unitedStates, position: Vec3(0, 2_500, 0), heading: 0, speed: 0.5 * stall,
                       brain: FighterPilot(skill: .regular, seed: UInt64(index)))
            // Half the stalling speed, nose 60 degrees up, the wing far past the stall and no limiter to help.
            let climb = Quat(angle: 60.0.radians, axis: BodyAxis.right), nose = Quat(angle: 85.0.radians, axis: BodyAxis.right)
            battle.combatants[0].flight.stallLimiter = false
            battle.combatants[0].flight.state.velocity = climb.act(BodyAxis.forward) * (0.5 * stall)
            battle.combatants[0].flight.state.attitude = nose * Quat(angle: bank.radians, axis: BodyAxis.forward)
            var lowest = 2_500.0
            while battle.time < 30 {
                battle.step(player: PilotCommand(), dt: tick)
                lowest = min(lowest, battle.combatants[0].position.y)
            }
            let end = battle.combatants[0].flight
            recovered = recovered && end.readout.separation < 0.1 && end.readout.airspeed > 1.3 * stall && end.state.velocity.y > -15
            losses.append(2_500 - lowest)
        }
    }
    check("pilots: recover from a stall with the nose high", recovered && losses.max()! < 900, "worst loss of height \(text(losses.max()!)) m")
}

// MARK: - Eyes

/// How many of 20 pilots notice an enemy that keeps its place beside them for some seconds.
private func noticed(offset: Vec3, level: Double, seconds: Double) -> Int {
    inParallel(20) { index -> Bool in
        var battle = Battle(terrain: OpenSea(theater: .europe), seed: 1)
        battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 120,
                   brain: FighterPilot(skill: PilotSkill(level: level), seed: UInt64(index + 1),
                                       order: .patrol(center: Vec3(0, 3_000, 0), radius: 50_000)))
        battle.add(.drillProp, callsign: "", side: .opponent, position: Vec3(0, 3_000, 0) + offset, heading: 0, speed: 120)
        while battle.time < seconds {
            battle.combatants[1].flight.state = battle.combatants[0].flight.state
            battle.combatants[1].flight.state.position += offset
            battle.step(player: PilotCommand(), dt: tick)
            if (battle.brain(of: 0) as? FighterPilot)?.target == 1 { return true }
        }
        return false
    }.filter { $0 }.count
}

private func checkEyes() {
    // Same distance each time.
    let front = noticed(offset: Vec3(200, 200, -650), level: 0, seconds: 8)
    let below = noticed(offset: Vec3(0, -250, 660), level: 0, seconds: 8)
    let aceBelow = noticed(offset: Vec3(0, -250, 660), level: 1, seconds: 8)
    let far = noticed(offset: Vec3(500, 500, -16_000), level: 1, seconds: 20)
    check("pilots: a novice sees an enemy ahead", front >= 18, "\(front) of 20")
    check("pilots: a novice is easily surprised from below and behind", below <= 6, "\(below) of 20 notice in 8 s")
    check("pilots: an ace looks around more", aceBelow > below, "\(aceBelow) of 20")
    check("pilots: nobody sees a fighter 16 km away", far == 0, "\(far) of 20")
}

// MARK: - Missiles

private func checkMissiles() {
    // Starts too far away and 40 degrees off: it has to manoeuvre into the envelope first.
    let seeker = MissileSpec.drillHeatSeeker
    let launches = inParallel(8) { index -> (range: Double, off: Double, aspect: Double)? in
        var battle = Battle(terrain: OpenSea(theater: .vietnam), seed: 1)
        battle.add(.drillMissileJet, callsign: "", side: .unitedStates, position: Vec3(Double(index - 4) * 700, 3_000, 5_500),
                   heading: 40.0.radians, speed: 230, brain: FighterPilot(skill: PilotSkill(level: 0.7), seed: UInt64(index)))
        battle.add(.drillJet, callsign: "", side: .opponent, position: Vec3(0, 3_000, 0), heading: 0, speed: 190,
                   brain: Drone(speed: 190, height: 3_000))
        while battle.time < 90 {
            let before = battle.combatants
            battle.step(player: PilotCommand(), dt: tick)
            for case .missileLaunched(shooter: 0, target: _) in battle.events {
                let line = before[1].position - before[0].position
                return (simd_length(line), degrees(before[0].attitude.act(BodyAxis.forward), line), degrees(before[1].velocity, line))
            }
        }
        return nil
    }
    let shots = launches.compactMap { $0 }
    let good = shots.filter { $0.range > seeker.minRange && $0.range < seeker.maxRange * 1.5 && $0.off <= seeker.seekerHalfAngle && $0.aspect <= 45 }
    check("pilots: work their way into the missile envelope before they launch", shots.count == 8 && good.count == 8,
          "\(shots.count) of 8 launched, \(good.count) inside; range \(shots.map { String(Int($0.range)) }.joined(separator: " ")) m, "
            + "worst \(text(shots.map(\.off).max() ?? 0)) deg off the nose, \(text(shots.map(\.aspect).max() ?? 0)) deg off the tail")

    // A missile comes in from somewhere behind. An ace that saw it break has to do better than one that flies on.
    struct Reply: Sendable { var broke = false, load = 0.0, hit = false }
    func attacked(by brain: @escaping @Sendable (Int) -> any PilotBrain) -> [Reply] {
        inParallel(16) { index in
            var battle = Battle(terrain: OpenSea(theater: .vietnam), seed: UInt64(index + 1))
            battle.add(.drillJet, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 230, brain: brain(index))
            battle.add(.drillJet, callsign: "", side: .opponent, position: Vec3(0, 3_000, 40_000), heading: 0, speed: 200)
            let angle = (Double(index) / 15 * 100 - 50).radians
            let place = Vec3(sin(angle), 0.1, cos(angle)) * 2_600
            battle.missiles.append(.drill(position: Vec3(0, 3_000, 0) + place, velocity: simd_normalize(-place) * 500, shooter: 1, target: 0))
            var reply = Reply()
            while battle.time < 12, battle.combatants[0].status == .flying {
                battle.step(player: PilotCommand(), dt: tick)
                reply.load = max(reply.load, battle.combatants[0].flight.readout.loadFactor)
                if (battle.brain(of: 0) as? FighterPilot)?.manoeuvre == .evadeMissile { reply.broke = true }
            }
            reply.hit = battle.combatants[0].damage.structure < 0.999 || battle.combatants[0].status != .flying
            return reply
        }
    }
    let aces = attacked { FighterPilot(skill: .ace, seed: UInt64($0), order: .goHome(Vec3(0, 3_000, -90_000))) }
    let drones = attacked { _ in Drone(speed: 230, height: 3_000) }
    let broke = aces.filter { $0.broke && $0.load > 4 }.count
    let hits = (aces.filter(\.hit).count, drones.filter(\.hit).count)
    check("pilots: break hard against a missile", broke >= 13, "\(broke) of 16 aces")
    check("pilots: which saves some of them", hits.0 < hits.1, "\(hits.0) of 16 hit, against \(hits.1) of 16 that fly straight on")
}

// MARK: - Orders

private func checkFormation() {
    // A leader who flies north, then turns gently east.
    let route = RoutePilot(waypoints: [Vec3(0, 3_000, -9_000), Vec3(30_000, 3_000, -12_000)], speed: 105)
    let slot = Vec3(60, 5, 50)
    let places = [("formation pilot", 20.0), ("fighter on the leader's wing", 40.0)]
    for (index, place) in places.enumerated() {
        var battle = Battle(terrain: OpenSea(theater: .europe), seed: 1)
        battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 105, brain: route)
        let brain: any PilotBrain = index == 0 ? FormationPilot(leader: 0, slot: slot, route: route)
            : FighterPilot(skill: .regular, seed: 3, leader: 0, slot: slot)
        battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(200, 2_950, 300), heading: 0, speed: 105, brain: brain)
        var worst = 0.0, closest = Double.infinity, turned = 0.0
        while battle.time < 180 {
            battle.step(player: PilotCommand(), dt: tick)
            let lead = battle.combatants[0], wing = battle.combatants[1]
            closest = min(closest, simd_distance(lead.position, wing.position))
            turned = max(turned, degrees(lead.velocity * Vec3(1, 0, 1), Vec3(0, 0, -1)))
            guard battle.time > 40 else { continue }
            let ahead = simd_normalize(lead.velocity * Vec3(1, 0, 1)), right = Vec3(-ahead.z, 0, ahead.x)
            let wanted = lead.position + right * slot.x + Vec3(0, slot.y, 0) - ahead * slot.z
            worst = max(worst, simd_distance(wing.position, wanted))
        }
        check("pilots: \(place.0) holds its place through a gentle turn", worst < place.1 && closest > 25 && turned > 80,
              "at most \(text(worst)) m from it while the leader turned \(Int(turned)) deg, never closer than \(text(closest)) m")
    }
}

private func checkBomberRoute() {
    let waypoints = [Vec3(0, 4_000, -12_000), Vec3(9_000, 4_400, -20_000), Vec3(22_000, 4_000, -18_000)]
    var battle = Battle(terrain: HillCountry(), seed: 1)
    battle.add(.drillBomber, callsign: "", side: .unitedStates, position: Vec3(0, 3_800, 0), heading: 0, speed: 90,
               brain: RoutePilot(waypoints: waypoints, speed: 95))
    // It must not mind the fighter that hangs behind it all the way.
    battle.add(.drillProp, callsign: "", side: .opponent, position: Vec3(0, 3_800, 500), heading: 0, speed: 95)
    var next = 0, misses: [Double] = [], nearest = Double.infinity, heights: [Double] = [], steepest = 0.0, load = 1.0, speeds: [Double] = []
    while battle.time < 520 && next < waypoints.count {
        battle.combatants[1].flight.state = battle.combatants[0].flight.state
        battle.combatants[1].flight.state.position -= simd_normalize(battle.combatants[0].velocity) * 300
        battle.step(player: PilotCommand(), dt: tick)
        let craft = battle.combatants[0]
        steepest = max(steepest, bank(of: craft))
        load = max(load, craft.flight.readout.loadFactor)
        if battle.time > 60 { speeds.append(craft.flight.readout.airspeed) }
        let away = simd_length((craft.position - waypoints[next]) * Vec3(1, 0, 1))
        nearest = min(nearest, away)
        // Past the closest point: note it and look at the next one.
        if nearest < 1_000 && away > nearest + 50 {
            misses.append(nearest)
            heights.append(abs(craft.position.y - waypoints[next].y))
            (next, nearest) = (next + 1, .infinity)
        }
    }
    check("pilots: a bomber reaches its waypoints", next == 3 && misses.allSatisfy { $0 < 500 } && heights.allSatisfy { $0 < 60 },
          "\(next) of 3 after \(Int(battle.time)) s, passed at \(misses.map { String(Int($0)) }.joined(separator: " ")) m, "
            + "height off by \(heights.map { String(Int($0)) }.joined(separator: " ")) m")
    check("pilots: and flies steadily with a fighter behind it", steepest < 28 && load < 1.35 && speeds.allSatisfy { abs($0 - 95) < 8 },
          "bank up to \(text(steepest)) deg, \(text(load)) g, speed \(text(speeds.min() ?? 0)) to \(text(speeds.max() ?? 0)) m/s")
}

private func checkOrders() {
    func alone(_ order: MissionOrder, seconds: Double, _ watch: (Combatant, Double) -> Void) {
        var battle = Battle(terrain: HillCountry(), seed: 1)
        battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(0, 2_500, 0), heading: 0, speed: 120,
                   brain: FighterPilot(skill: .regular, seed: 1))
        battle.order(order, to: 0)
        while battle.time < seconds {
            battle.step(player: PilotCommand(), dt: tick)
            watch(battle.combatants[0], battle.time)
        }
    }
    var arrival: Double?
    let home = Vec3(15_000, 1_800, 6_000)
    alone(.goHome(home), seconds: 240) { craft, time in
        if arrival == nil && simd_distance(craft.position, home) < 1_500 { arrival = time }
    }
    check("pilots: goHome gets there", arrival != nil, "\(text(arrival ?? -1)) s for 16 km")

    var farthest = 0.0
    let post = Vec3(6_000, 3_000, -6_000)
    alone(.patrol(center: post, radius: 5_000), seconds: 400) { craft, time in
        if time > 120 { farthest = max(farthest, simd_length((craft.position - post) * Vec3(1, 0, 1))) }
    }
    check("pilots: a patrol stays in its area", farthest > 0 && farthest < 5_000, "at most \(Int(farthest)) m from the middle of 5000")

    // Two targets, the nearer one not on the list.
    let picks = inParallel(8) { index -> CombatantID? in
        var battle = Battle(terrain: OpenSea(theater: .europe), seed: 1)
        battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(0, 2_500, 0), heading: 0, speed: 130,
                   brain: FighterPilot(skill: .veteran, seed: UInt64(index), order: .intercept([2])))
        for (id, away) in [(1, 2_000.0), (2, 4_500.0)] {
            battle.add(.drillBomber, callsign: "", side: .opponent, position: Vec3(Double(id - 1) * 900, 2_500, -away), heading: 0, speed: 85,
                       brain: Drone(speed: 85, height: 2_500))
        }
        while battle.time < 90 {
            battle.step(player: PilotCommand(), dt: tick)
            for case .gunFired(0, _) in battle.events { return (battle.brain(of: 0) as? FighterPilot)?.target }
        }
        return nil
    }
    check("pilots: intercept goes past others for its own target", picks.allSatisfy { $0 == 2 },
          "fired at \(picks.map { $0.map(String.init) ?? "nobody" }.joined(separator: " "))")

    var battle = Battle(terrain: OpenSea(theater: .europe), seed: 1)
    battle.add(.drillBomber, callsign: "", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 90,
               brain: RoutePilot(waypoints: [Vec3(0, 3_000, -60_000)], speed: 90))
    battle.add(.drillProp, callsign: "", side: .unitedStates, position: Vec3(600, 3_300, 400), heading: 0, speed: 120,
               brain: FighterPilot(skill: .regular, seed: 1, order: .escort([0])))
    farthest = 0
    while battle.time < 200 {
        battle.step(player: PilotCommand(), dt: tick)
        farthest = max(farthest, simd_distance(battle.combatants[0].position, battle.combatants[1].position))
    }
    check("pilots: an escort stays with its slower charge", farthest < 2_000, "at most \(Int(farthest)) m away")
    battle.add(.drillProp, callsign: "", side: .opponent, position: battle.combatants[0].position + Vec3(300, 400, 3_000), heading: 0, speed: 130,
               brain: FighterPilot(skill: .regular, seed: 2, order: .intercept([0])))
    var reaction: Double?
    let start = battle.time
    while battle.time < start + 60 && reaction == nil {
        battle.step(player: PilotCommand(), dt: tick)
        if (battle.brain(of: 1) as? FighterPilot)?.target == 2 { reaction = battle.time - start }
    }
    check("pilots: and goes for whoever attacks it", reaction != nil, "after \(text(reaction ?? -1)) s")
}

// MARK: - The game's own aircraft and weapons

private func checkRealFights() {
    struct Fight: Sendable { let types: [String], count: Int, levels: [Double], height: Double, seconds: Double, runs: Int }
    struct Outcome: Sendable { var losses = [0, 0], undamagedImpacts = 0, nearestFriends = Double.infinity }
    func fly(_ fight: Fight) -> Outcome {
        let specs = fight.types.map { Roster.aircraft($0)!.spec }
        let outcomes = inParallel(fight.runs) { run -> Outcome in
            let terrain = HillCountry(theater: specs[0].theater)
            var battle = Battle(terrain: terrain, seed: UInt64(run + 1))
            for (side, spec) in specs.enumerated() {
                let speed = 0.75 * Performance(spec: spec, altitude: fight.height).maxLevelSpeed
                for place in 0..<fight.count {
                    let id = battle.combatants.count
                    battle.add(
                        spec, callsign: "", side: side == 0 ? .unitedStates : .opponent,
                        position: Vec3(Double(place) * 250 + Double(run) * 90, 600 + fight.height + Double(place) * 30, side == 0 ? 3_000 : -3_000),
                        heading: side == 0 ? 0 : .pi, speed: speed,
                        brain: FighterPilot(skill: PilotSkill(level: fight.levels[side]), seed: UInt64(run * 100 + id),
                                            leader: place % 2 == 1 ? id - 1 : nil)
                    )
                }
            }
            var outcome = Outcome()
            for step in 0..<Int(fight.seconds / tick) {
                battle.step(player: PilotCommand(), dt: tick)
                for case .groundImpact(let id, _) in battle.events where battle.combatants[id].damage.structure > 0.999 { outcome.undamagedImpacts += 1 }
                guard step % 4 == 0 else { continue }
                for a in battle.combatants.indices where battle.combatants[a].status == .flying {
                    for b in battle.combatants.indices where b > a && battle.combatants[b].status == .flying
                        && battle.combatants[a].side == battle.combatants[b].side {
                        outcome.nearestFriends = min(outcome.nearestFriends, simd_distance(battle.combatants[a].position, battle.combatants[b].position))
                    }
                }
            }
            for craft in battle.combatants where craft.status != .flying { outcome.losses[craft.side == .unitedStates ? 0 : 1] += 1 }
            return outcome
        }
        return outcomes.reduce(into: Outcome()) { sum, one in
            for side in 0..<2 { sum.losses[side] += one.losses[side] }
            sum.undamagedImpacts += one.undamagedImpacts
            sum.nearestFriends = min(sum.nearestFriends, one.nearestFriends)
        }
    }

    // The better pilots must win from either cockpit. Many duels between equal jets are still open after four
    // minutes, so what counts is that hardly any ace is lost while novices are.
    for (types, levels) in [(["p51d", "bf109g"], [1.0, 0.0]), (["p51d", "bf109g"], [0, 1]), (["f86f", "mig15bis"], [1, 0]), (["f86f", "mig15bis"], [0, 1])] {
        let outcome = fly(Fight(types: types, count: 1, levels: levels, height: 3_500, seconds: 240, runs: 12))
        let better = levels[0] > levels[1] ? 0 : 1
        check("pilots: an ace in the \(types[better]) shoots down novices in the \(types[1 - better])",
              outcome.losses[1 - better] >= 3 + 2 * outcome.losses[better] && outcome.losses[better] <= 1,
              "12 duels, \(outcome.losses[1 - better]) novices and \(outcome.losses[better]) aces lost")
    }
    let fights = [
        Fight(types: ["f4u1d", "ki84"], count: 4, levels: [0.4, 0.4], height: 700, seconds: 150, runs: 6),
        Fight(types: ["f9f2", "mig15bis"], count: 4, levels: [0.4, 0.4], height: 900, seconds: 150, runs: 6),
        Fight(types: ["f105d", "mig17f"], count: 4, levels: [0.4, 0.4], height: 900, seconds: 150, runs: 6),
    ]
    var total = Outcome()
    for outcome in fights.map(fly) {
        for side in 0..<2 { total.losses[side] += outcome.losses[side] }
        total.undamagedImpacts += outcome.undamagedImpacts
        total.nearestFriends = min(total.nearestFriends, outcome.nearestFriends)
    }
    check("pilots: in low battles of eight only damaged aircraft fall", total.undamagedImpacts == 0,
          "18 battles, \(total.losses[0] + total.losses[1]) of 144 aircraft lost, \(total.undamagedImpacts) of them undamaged")
    check("pilots: friends keep clear of each other", total.nearestFriends > 12, "never closer than \(text(total.nearestFriends)) m")
}

// MARK: - Repeatable and cheap

private func melee(seed: UInt64, perSide: Int, wrap: (any PilotBrain) -> any PilotBrain = { $0 }) -> Battle {
    var battle = Battle(terrain: HillCountry(), seed: seed)
    for id in 0..<(2 * perSide) {
        let side = id % 2, place = Double(id / 2)
        battle.add(side == 0 ? .drillProp : .drillJet, callsign: "", side: side == 0 ? .unitedStates : .opponent,
                   position: Vec3(place * 200, 2_000 + place * 40, side == 0 ? 2_500 : -2_500), heading: side == 0 ? 0 : .pi, speed: 140,
                   brain: wrap(FighterPilot(skill: .regular, seed: seed * 100 + UInt64(id), leader: id >= 2 && id / 2 % 2 == 1 ? id - 2 : nil)))
    }
    return battle
}

private func checkRepeatability() {
    let ends = inParallel(3) { index -> [Vec3] in
        var battle = melee(seed: index == 2 ? 8 : 7, perSide: 4)
        while battle.time < 90 { battle.step(player: PilotCommand(), dt: tick) }
        return battle.combatants.flatMap { [$0.position, $0.velocity] }
    }
    check("pilots: the same seed flies the same battle to the last bit", ends[0] == ends[1])
    check("pilots: another seed flies another", ends[0] != ends[2])
}

private func checkCost() {
    let diary = Diary()
    var battle = melee(seed: 3, perSide: 8) { Observed(inner: $0, diary: diary) }
    // The first step looks up every aircraft type once.
    battle.step(player: PilotCommand(), dt: tick)
    let first = diary.seconds
    diary.seconds = 0
    var slowest = 0.0, steps = 0
    while battle.time < 30 {
        let before = diary.seconds
        battle.step(player: PilotCommand(), dt: tick)
        battle.shells.removeAll()
        slowest = max(slowest, diary.seconds - before)
        steps += 1
    }
    let mean = diary.seconds / Double(steps)
    let share = mean / tick
    check("pilots: 16 of them take a small part of one core", share < 0.05,
          "\(text(mean * 1e6)) microseconds a step, \(text(share * 100)) % of a core; slowest step \(text(slowest * 1e3)) ms, first \(text(first * 1e3)) ms")
}
