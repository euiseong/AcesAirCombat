import Foundation
import simd
import SkyCore

// Checks of guns, missiles and damage, all with invented weapons.

private let step = 1.0 / 120

func runWeaponChecks() {
    checkRateOfFire()
    checkBarrels()
    checkShellFlight()
    checkSlopingGround()
    checkShellHits()
    checkPartsStruck()
    checkHitsToCripple()
    checkDamagedFlight()
    checkFireAndCrew()
    checkOverstress()
    checkVictoryCredit()
    checkLaunchAdvice()
    checkMissileFlight()
    checkMissileGuidance()
    checkRepeatability()
    checkStepTime()
}

// MARK: Helpers

/// Holds the same command for as long as the battle lasts.
private struct Steady: PilotBrain {
    var held = PilotCommand()

    init(throttle: Double = 0.6, pitch: Double = 0, roll: Double = 0) {
        held.flight.throttle = throttle
        held.flight.pitch = pitch
        held.flight.roll = roll
    }

    mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand { held }
}

/// Tries to hold the wings level and the height steady.
private struct Leveller: PilotBrain {
    let height: Double

    mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand {
        let me = view.combatants[id]
        var command = PilotCommand()
        command.flight.throttle = 1
        command.flight.roll = atan2(me.attitude.act(BodyAxis.right).y, me.attitude.act(BodyAxis.up).y) * 3 + me.flight.state.rates.z * 0.5
        let climb = ((height - me.position.y) * 0.1).clamped(-10, 10)
        command.flight.pitch = (climb - me.velocity.y) * 0.05 + 0.05
        return command
    }
}

private func trigger() -> PilotCommand {
    var command = PilotCommand()
    command.firesGuns = true
    return command
}

private func launch(at target: CombatantID?) -> PilotCommand {
    var command = PilotCommand()
    command.launchesMissile = true
    command.target = target
    return command
}

private func openSky(seed: UInt64 = 1) -> Battle {
    Battle(terrain: OpenSea(theater: .europe), seed: seed)
}

/// One aircraft flying north at 130 m/s, under the player's control.
private func lone(_ spec: AircraftSpec, altitude: Double = 2_000, speed: Double = 130, seed: UInt64 = 1) -> Battle {
    var battle = openSky(seed: seed)
    battle.player = battle.add(spec, callsign: "Lone", side: .unitedStates, position: Vec3(0, altitude, 0), heading: 0, speed: speed)
    return battle
}

/// Holds the trigger until there is a shell in the air, for 2 s at most.
private func fireOne(_ battle: inout Battle) -> Shell? {
    for _ in 0..<240 where battle.shells.isEmpty { battle.step(player: trigger(), dt: step) }
    return battle.shells.first
}

private func isIntact(_ damage: Damage) -> Bool {
    damage.structure == 1 && damage.engine == 1 && damage.controls == 1 && damage.leftWing == 1
        && damage.rightWing == 1 && damage.pilot == 1 && damage.fuelLeak == 0 && !damage.onFire
}

// MARK: Guns

private func checkRateOfFire() {
    // Expected: barrels * rounds per minute / 6.
    let cases: [(GunMount, Int)] = [(.testMachineGuns, 800), (.testCannon, 200), (.testRotary, 3_000)]
    for (mount, expected) in cases {
        var battle = lone(.testProp.carrying(guns: [mount]))
        let loaded = battle.combatants[0].roundsLeft[0]
        var firingSteps = 0
        for _ in 0..<1_200 {
            battle.step(player: trigger(), dt: step)
            for case .gunFired(0, 0) in battle.events { firingSteps += 1 }
        }
        let fired = loaded - battle.combatants[0].roundsLeft[0]
        check("guns: \(mount.name) fires \(expected) rounds in 10 s", abs(fired - expected) <= 1,
              "\(fired) rounds in \(firingSteps) steps with fire")
    }

    // Rounds that leave within one step are strung out like the others: 1,000 m/s at 300 rounds a second is 3.33 m.
    var rotary = lone(.testProp.carrying(guns: [.testRotary]))
    for _ in 0..<12 { rotary.step(player: trigger(), dt: step) }
    let nose = rotary.combatants[0].position
    let distances = rotary.shells.map { simd_distance($0.position, nose) }.sorted()
    let gaps = zip(distances.dropFirst(), distances).map { $0 - $1 }
    check("guns: a rotary cannon spaces its rounds evenly", (gaps.min() ?? 0) > 3.0 && (gaps.max() ?? 9) < 3.6,
          "\(gaps.count) gaps from \(text(gaps.min() ?? 0)) to \(text(gaps.max() ?? 0)) m")

    // Holding the trigger past the last round.
    var dry = lone(.testProp.carrying(guns: [.testCannon, .testRotary]))
    var lowest = Int.max
    var shellsSeen = 0
    for _ in 0..<Int(30 / step) {
        let before = dry.combatants[0].roundsLeft.reduce(0, +)
        dry.step(player: trigger(), dt: step)
        lowest = min(lowest, dry.combatants[0].roundsLeft.min() ?? -1)
        shellsSeen += before - dry.combatants[0].roundsLeft.reduce(0, +)
    }
    dry.step(player: trigger(), dt: step)
    let silent = !dry.events.contains { if case .gunFired = $0 { return true } else { return false } }
    check("guns: ammunition stops at zero", lowest == 0 && shellsSeen == 4_400 && silent, "\(shellsSeen) of 4400 fired, lowest count \(lowest)")

    // One round in five is a tracer.
    var tracers = lone(.testProp.carrying(guns: [.testMachineGuns]))
    for _ in 0..<240 { tracers.step(player: trigger(), dt: step) }
    let share = Double(tracers.shells.filter(\.isTracer).count) / Double(tracers.shells.count)
    check("guns: one round in five is a tracer", close(share, 0.2, within: 0.05), text(share))
}

private func checkBarrels() {
    let spec = AircraftSpec.testProp
    let wing = GunMount.testMachineGuns, nose = GunMount.testCannon
    let wingOffsets = (0..<6).map { wing.muzzle($0, on: spec).x }
    let noseOffsets = (0..<2).map { nose.muzzle($0, on: spec).x }
    check("guns: wing guns sit well out, nose guns near the centre",
          wingOffsets.allSatisfy { abs($0) > 1.5 && abs($0) < 5.65 } && noseOffsets.allSatisfy { abs($0) < 0.5 }
              && abs(wingOffsets.reduce(0, +)) < 1e-9 && Set(wingOffsets).count == 6,
          "wing \(wingOffsets.map(text).joined(separator: " "))")

    // Follow each barrel's straight line to 300 m: it must cross the centre line there and be wide of it at 600 m.
    var atRange = 0.0, beyond = Double.infinity
    for barrel in 0..<6 {
        let start = wing.muzzle(barrel, on: spec), bore = wing.bore(barrel, on: spec)
        atRange = max(atRange, abs(start.x + bore.x * (300 + start.z) / -bore.z))
        beyond = min(beyond, abs(start.x + bore.x * (600 + start.z) / -bore.z))
    }
    check("guns: wing guns converge at 300 m", atRange < 0.01 && beyond > 1.5, "\(text(atRange)) m off at 300 m, at least \(text(beyond)) m at 600 m")

    // Level flight, so x is the sideways direction. The spec asks for 1.5 milliradians.
    var battle = lone(spec.carrying(guns: [.testRotary]))
    var angles: [Double] = []
    for _ in 0..<1_200 {
        let known = battle.shells.count
        battle.step(player: trigger(), dt: step)
        for shell in battle.shells.suffix(max(battle.shells.count - known, 0)) { angles.append(shell.velocity.x / 1_000) }
    }
    let spread = (angles.reduce(0) { $0 + $1 * $1 } / Double(angles.count)).squareRoot() * 1_000
    check("guns: dispersion is what the mount says", close(spread, 1.5, within: 0.1), "\(text(spread)) of 1.50 mrad over \(angles.count) rounds")
}

private func checkShellFlight() {
    // A 10 kg ball is hardly slowed by the air, so it must fall by g t^2 / 2 from its first line of flight.
    var battle = lone(.testProp.carrying(guns: [.testIronBall]))
    guard let first = fireOne(&battle) else { return check("shells: a shell leaves the gun", false) }
    check("shells: the aircraft's speed is added to the muzzle velocity", close(-first.velocity.z, 800 + 130, within: 0.003),
          "\(text(-first.velocity.z)) of 930 m/s")
    for _ in 0..<240 { battle.step(player: PilotCommand(), dt: step) }
    guard let last = battle.shells.first else { return check("shells: a shell is still flying after 2 s", false) }
    let elapsed = last.age - first.age
    let drop = first.position.y + first.velocity.y * elapsed - last.position.y
    let byHand = 9.80665 * elapsed * elapsed / 2
    check("shells: drop after 2 s matches g t^2 / 2", close(drop, byHand, within: 0.02), "\(text(drop)) m, by hand \(text(byHand)) m")

    // Drag on a real-sized 12.7 mm bullet: v = v0 exp(-k x) with k = rho Cd A / 2 m and Cd about 0.30 near Mach 2.5.
    var bullet = lone(.testProp.carrying(guns: [.testMarksman]), altitude: 300)
    guard let start = fireOne(&bullet) else { return check("shells: a bullet leaves the gun", false) }
    var slowed = start
    while let shell = bullet.shells.first, simd_distance(slowed.position, start.position) < 500 {
        slowed = shell
        bullet.step(player: PilotCommand(), dt: step)
    }
    let travelled = simd_distance(slowed.position, start.position)
    let k = 1.190 * 0.30 * (Double.pi * 0.00635 * 0.00635) / (2 * 0.045)
    let expected = simd_length(start.velocity) * exp(-k * travelled)
    check("shells: a 12.7 mm bullet slows as drag says", close(simd_length(slowed.velocity), expected, within: 0.03) && travelled > 490,
          "\(text(simd_length(slowed.velocity))) m/s after \(text(travelled)) m, by hand \(text(expected))")

    // 30 degrees nose down from 500 m: 500 = 465 t + g t^2 / 2 gives t = 1.063 s, so 856 m ahead, and 9 m more
    // for the nose and for barrels that point up a little.
    var diving = lone(.testProp.carrying(guns: [.testIronBall]), altitude: 500)
    let down = Quat(angle: -30.0.radians, axis: BodyAxis.right)
    diving.combatants[0].flight.state.attitude = down
    diving.combatants[0].flight.state.velocity = down.act(BodyAxis.forward) * 130
    diving.combatants[0].gunHeat = [1]
    var splash: Vec3?
    for tick in 0..<240 {
        diving.step(player: tick == 0 ? trigger() : PilotCommand(), dt: step)
        for case .shellHitGround(let place) in diving.events { splash = place }
    }
    check("shells: hit the ground where they should", splash.map { abs($0.y) < 0.01 && close(-$0.z, 865, within: 0.02) } ?? false,
          splash.map { "\(text(-$0.z)) m ahead at height \(text($0.y))" } ?? "no splash")
    check("shells: a shell that hit the ground is gone", diving.shells.isEmpty)
}

/// Flat for 2 km north of the origin, then rising at 45 degrees. Counts how often it is asked.
private final class Ramp: TerrainSource, @unchecked Sendable {
    let theater = Theater.korea
    let airfields: [Airfield] = []
    var questions = 0

    func height(x: Double, z: Double) -> Double {
        questions += 1
        return max(0, -z - 2_000)
    }
    func surface(x: Double, z: Double) -> Surface { .rock }
}

private func checkSlopingGround() {
    // Fired level at 500 m: it leaves 2.3 mrad upward and falls g t^2 / 2, so with s metres flown north
    // the height is 500 + 0.0023 s - 4.9 (s / 925)^2, which meets s - 2,000 at s = 2,470.
    let ramp = Ramp()
    var battle = Battle(terrain: ramp, seed: 1)
    battle.player = battle.add(.testProp.carrying(guns: [.testIronBall]), callsign: "S", side: .unitedStates,
                               position: Vec3(0, 500, 0), heading: 0, speed: 130)
    battle.combatants[0].gunHeat = [1]
    var place: Vec3?
    var steps = 0
    for tick in 0..<480 where place == nil {
        battle.step(player: tick == 0 ? trigger() : PilotCommand(), dt: step)
        steps += 1
        for case .shellHitGround(let position) in battle.events { place = position }
    }
    check("shells: hit a hillside where they should", place.map { close(-$0.z, 2_470, within: 0.01) && abs($0.y - (-$0.z - 2_000)) < 0.1 } ?? false,
          place.map { "\(text(-$0.z)) m ahead, \(text($0.y)) m up" } ?? "no hit")
    // The aircraft itself asks once per step.
    check("shells: seldom ask the terrain", ramp.questions - steps < 60, "\(ramp.questions - steps) times in \(steps) steps")
}

private func checkShellHits() {
    // Closing at about 2,100 m/s a shell moves 17 m per step, and the target is only 10 m long. Looking once
    // per step would miss it four times in ten, so try every phase.
    var hits = 0
    var fastest = 0.0
    for metre in 0..<20 {
        var battle = openSky()
        let shooter = battle.add(.testJet.carrying(guns: [.testIronBall]), callsign: "S", side: .unitedStates,
                                 position: Vec3(0, 3_000, 0), heading: 0, speed: 650)
        let target = battle.add(.testJet, callsign: "T", side: .opponent,
                                position: Vec3(0, 3_000, -160 - Double(metre)), heading: .pi, speed: 650)
        battle.player = shooter
        battle.combatants[shooter].gunHeat = [1]
        battle.step(player: trigger(), dt: step)
        if let shell = battle.shells.first {
            fastest = max(fastest, simd_length(shell.velocity - battle.combatants[target].velocity))
        }
        for _ in 0..<14 {
            for case .shellHit(target, shooter, _, _) in battle.events { hits += 1 }
            battle.step(player: PilotCommand(), dt: step)
        }
    }
    check("shells: none passes through a target between steps", hits == 20 && fastest * step > 15,
          "\(hits) of 20 hit, moving \(text(fastest * step)) m per step")

    // A pilot who flies into his own shell is not hit by it. Anyone else in the same place is.
    for (name, isOwn) in [("the shooter's own shells pass him by", true), ("another aircraft in the same place is hit", false)] {
        var battle = openSky()
        let shooter = battle.add(.testProp.carrying(guns: [.testIronBall]), callsign: "S", side: .unitedStates,
                                 position: Vec3(0, 3_000, 0), heading: 0, speed: 130)
        let other = battle.add(.testProp, callsign: "O", side: .opponent, position: Vec3(3_000, 3_000, 0), heading: 0, speed: 130)
        battle.player = shooter
        guard let shell = fireOne(&battle) else { return check("shells: \(name)", false, "no shell") }
        battle.combatants[isOwn ? shooter : other].flight.state.position = shell.position + Vec3(0, 0, -12)
        var struck = 0
        for _ in 0..<12 {
            battle.step(player: PilotCommand(), dt: step)
            for case .shellHit in battle.events { struck += 1 }
        }
        check("shells: \(name)", struck == (isOwn ? 0 : 1), "\(struck) hit(s)")
    }
}

private func checkPartsStruck() {
    /// Exact fire from 100 m, `side` metres to the right of the target's centre line, from behind or from ahead.
    func damage(side: Double, fromAhead: Bool, hits wanted: Int) -> Damage {
        var battle = openSky(seed: 2)
        let target = battle.add(.testProp, callsign: "T", side: .opponent, position: Vec3(0, 3_000, 0), heading: 0, speed: 130, brain: Steady())
        let shooter = battle.add(.testProp.carrying(guns: [.testMarksman]), callsign: "S", side: .unitedStates,
                                 position: Vec3(0, 3_000, 500), heading: 0, speed: 130)
        battle.player = shooter
        var hits = 0
        for _ in 0..<Int(40 / step) where hits < wanted {
            battle.combatants[shooter].flight.state.position = battle.combatants[target].position + Vec3(side, 0, fromAhead ? -100 : 100)
            // Sinks with the target, so that the shells do not pass over it.
            let sink = battle.combatants[target].velocity.y
            battle.combatants[shooter].flight.state.velocity = Vec3(0, sink, fromAhead ? 130 : -130)
            battle.combatants[shooter].flight.state.attitude = Quat(angle: fromAhead ? .pi : 0, axis: BodyAxis.up)
            battle.combatants[shooter].flight.state.rates = .zero
            battle.step(player: trigger(), dt: step)
            for case .shellHit(target, shooter, _, _) in battle.events { hits += 1 }
        }
        check("damage: \(wanted) shells land as aimed (\(text(side)) m aside, from \(fromAhead ? "ahead" : "behind"))", hits == wanted, "\(hits)")
        return battle.combatants[target].damage
    }
    let left = damage(side: -3, fromAhead: false, hits: 8), right = damage(side: 3, fromAhead: false, hits: 8)
    // A hit may light a fire, which singes both wings a little.
    check("damage: fire at one wing hurts that wing", left.leftWing < left.rightWing - 0.15 && right.rightWing < right.leftWing - 0.15,
          "left \(text(left.leftWing))/\(text(left.rightWing)), right \(text(right.leftWing))/\(text(right.rightWing))")
    let front = damage(side: 0, fromAhead: true, hits: 8), rear = damage(side: 0, fromAhead: false, hits: 8)
    check("damage: the engine is hit from ahead, the tail from behind", front.engine < 0.95 && front.engine < rear.engine && rear.controls < 0.95
              && front.leftWing == 1 && front.rightWing == 1,
          "ahead: engine \(text(front.engine)), controls \(text(front.controls)); behind: engine \(text(rear.engine)), controls \(text(rear.controls))")
}

// MARK: Damage

/// Fires from 200 m dead astern of a target in level flight until it is crippled. Returns the hits it took.
private func hitsToCripple(_ target: AircraftSpec, with mount: GunMount, seed: UInt64) -> Double {
    var battle = openSky(seed: seed)
    let victim = battle.add(target, callsign: "T", side: .opponent, position: Vec3(0, 3_000, 0), heading: 0, speed: 130, brain: Steady())
    let shooter = battle.add(.testProp.carrying(guns: [mount]), callsign: "S", side: .unitedStates,
                             position: Vec3(0, 3_000, 200), heading: 0, speed: 130)
    battle.player = shooter
    var hits = 0
    for _ in 0..<Int(60 / step) {
        let velocity = battle.combatants[victim].velocity
        let ahead = simd_normalize(velocity)
        battle.combatants[shooter].flight.state.position = battle.combatants[victim].position - ahead * 200
        battle.combatants[shooter].flight.state.velocity = velocity
        battle.combatants[shooter].flight.state.attitude = Quat(from: BodyAxis.forward, to: ahead)
        battle.combatants[shooter].roundsLeft = [1_000]
        battle.step(player: trigger(), dt: step)
        for case .shellHit(victim, shooter, _, _) in battle.events { hits += 1 }
        let damage = battle.combatants[victim].damage
        let worst = min(damage.structure, damage.engine, damage.controls, damage.leftWing, damage.rightWing, damage.pilot)
        if battle.combatants[victim].status != .flying || worst < 0.3 { return Double(hits) }
    }
    return .infinity
}

private func checkHitsToCripple() {
    func average(_ target: AircraftSpec, _ mount: GunMount) -> Double {
        (0..<30).map { hitsToCripple(target, with: mount, seed: UInt64($0)) }.reduce(0, +) / 30
    }
    let half = average(.testProp, .testMachineGuns)
    let twenty = average(.testProp, .testCannon)
    let heavy = average(.testProp, .testHeavyCannon)
    let bomberHalf = average(.testBomber, .testMachineGuns)
    let bomberTwenty = average(.testBomber, .testCannon)
    check("damage: a few cannon hits cripple a fighter", (2...6).contains(twenty) && (1...3).contains(heavy),
          "on average \(text(twenty)) of 20 mm or \(text(heavy)) of 37 mm")
    check("damage: 12.7 mm needs many more hits", (15...45).contains(half) && half >= 4 * twenty, text(half))
    check("damage: a bomber takes far more than a fighter", bomberTwenty >= 2 * twenty && bomberHalf >= 2 * half && bomberTwenty < 40,
          "\(text(bomberTwenty)) of 20 mm or \(text(bomberHalf)) of 12.7 mm")
}

private func checkDamagedFlight() {
    // An hour of flight time without a shot: sixteen aircraft on random sticks must stay exactly as built.
    var peaceful = openSky()
    var random = SeededRandom(seed: 5)
    for index in 0..<8 {
        for spec in [AircraftSpec.testProp, .testJet] {
            var brain = Steady(throttle: .random(in: 0.5...1, using: &random), pitch: .random(in: -1...1, using: &random),
                               roll: .random(in: -1...1, using: &random))
            brain.held.flight.yaw = .random(in: -1...1, using: &random)
            peaceful.add(spec, callsign: "P\(index)", side: .unitedStates, position: Vec3(Double(index) * 500, 8_000, 0),
                         heading: 0, speed: 180, brain: brain)
        }
    }
    for tick in 0..<Int(225 / step) {
        peaceful.step(player: PilotCommand(), dt: step)
        if tick % 60 == 0 {
            for id in peaceful.combatants.indices where peaceful.combatants[id].position.y < 1_500 {
                peaceful.combatants[id].flight.state.position.y = 8_000
            }
        }
    }
    check("damage: hard flying alone hurts nothing", peaceful.combatants.allSatisfy {
        isIntact($0.damage) && $0.flight.impairment == FlightImpairment() && $0.status == .flying
    })

    // A dead engine gives no thrust, a half-dead one less than a good one.
    func thrust(engine: Double) -> Double {
        var battle = lone(.testProp)
        battle.combatants[0].damage.engine = engine
        battle.combatants[0].flight.state.power = 1
        var command = PilotCommand()
        command.flight.throttle = 1
        for _ in 0..<12 { battle.step(player: command, dt: step) }
        return battle.combatants[0].flight.readout.thrust
    }
    let full = thrust(engine: 1), half = thrust(engine: 0.5), dead = thrust(engine: 0)
    check("damage: a hit engine loses thrust", dead == 0 && half < 0.8 * full && half > 0.4 * full, "\(text(full)), \(text(half)), \(text(dead)) N")

    // 2 kg/s for 10 s through a tank that seals with a time constant of 60 s: 2 * 60 * (1 - exp(-1/6)) = 18.42 kg.
    var leaking = lone(.testProp)
    leaking.combatants[0].damage.fuelLeak = 2
    let fuel = leaking.combatants[0].flight.state.fuel
    for _ in 0..<1_200 { leaking.step(player: PilotCommand(), dt: step) }
    let lost = fuel - leaking.combatants[0].flight.state.fuel - 0.04   // idling uses 0.004 kg/s
    check("damage: a holed tank drains", close(lost, 18.42, within: 0.01), "\(text(lost)) of 18.42 kg")

    // Left wing at 36 %: it lifts 1 - 0.4 * 0.64^1.5 = 0.795 of normal. At 130 m/s and 2,000 m the 3,500 kg aircraft
    // (60 % fuel) flies at CL = 34,323 N / (0.5 * 1.0065 * 130^2 * 22) = 0.1834, so
    // pb/2V = 0.1834 * 0.2048 / 2 * 0.21 / 0.45 = 0.00877 and p = 0.00877 * 260 / 11.3 = 0.202 rad/s to the left.
    var wounded = lone(.testProp)
    wounded.combatants[0].damage.leftWing = 0.36
    for _ in 0..<240 { wounded.step(player: PilotCommand(), dt: step) }   // 2 s, for the nose and the roll to settle
    let roll = wounded.combatants[0].flight.state.rates.z
    check("damage: a wounded left wing rolls it left", close(roll, 0.202, within: 0.1) && wounded.combatants[0].attitude.act(BodyAxis.right).y > 0.05,
          "\(text(roll.degrees)) of 11.6 deg/s")

    var lifts: [Double] = []
    for health in [1.0, 0.36] {
        var battle = lone(.testProp)
        battle.combatants[0].damage.leftWing = health
        battle.combatants[0].damage.rightWing = health
        for _ in 0..<240 { battle.step(player: PilotCommand(), dt: step) }
        lifts.append(battle.combatants[0].flight.readout.loadFactor)
    }
    check("damage: wounded wings lift less", close(lifts[1] / lifts[0], 0.795, within: 0.06), "\(text(lifts[1])) g against \(text(lifts[0])) g")

    func rollRate(controls: Double, pilot: Double = 1) -> Double {
        var battle = lone(.testProp)
        battle.combatants[0].damage.controls = controls
        battle.combatants[0].damage.pilot = pilot
        var command = PilotCommand()
        command.flight.roll = 1
        for _ in 0..<120 { battle.step(player: command, dt: step) }
        return -battle.combatants[0].flight.state.rates.z
    }
    check("damage: hit controls answer weakly, and cut ones not at all",
          close(rollRate(controls: 0.5) / rollRate(controls: 1), 0.625, within: 0.05) && abs(rollRate(controls: 0)) < 0.02,
          "\(text(rollRate(controls: 0.5).degrees)) of \(text(rollRate(controls: 1).degrees)) deg/s")

    check("damage: a wounded pilot flies weakly", close(rollRate(controls: 1, pilot: 0.5) / rollRate(controls: 1), 0.7, within: 0.05),
          "\(text(rollRate(controls: 1, pilot: 0.5).degrees)) of \(text(rollRate(controls: 1).degrees)) deg/s")

    // With a wing gone there is no saving it, though the pilot tries. With both wings he holds his height.
    for (spec, speed) in [(AircraftSpec.testProp, 130.0), (.testJet, 260)] {
        var heights: [Double] = []
        for health in [1.0, 0.0] {
            var battle = openSky()
            battle.add(spec, callsign: "W", side: .opponent, position: Vec3(0, 3_000, 0), heading: 0, speed: speed, brain: Leveller(height: 3_000))
            battle.combatants[0].damage.rightWing = health
            for _ in 0..<Int(60 / step) { battle.step(player: PilotCommand(), dt: step) }
            heights.append(battle.combatants[0].position.y)
        }
        check("damage: \(spec.name) without a wing falls, whatever the pilot does", abs(heights[0] - 3_000) < 100 && heights[1] < 5,
              "after 60 s at \(text(heights[0])) m with both wings, \(text(heights[1])) m with one")
    }
}

private func checkFireAndCrew() {
    // Sixty burning fighters: some fires go out, others bring the aircraft down.
    var burning = openSky(seed: 3)
    for index in 0..<60 {
        let id = burning.add(.testProp, callsign: "B\(index)", side: .opponent, position: Vec3(Double(index) * 200, 5_000, 0),
                             heading: 0, speed: 130, brain: Steady())
        burning.combatants[id].damage.onFire = true
    }
    var halfway = 0.0
    for tick in 0..<Int(60 / step) {
        burning.step(player: PilotCommand(), dt: step)
        if tick == Int(10 / step) { halfway = burning.combatants.map(\.damage.structure).min() ?? 0 }
    }
    let out = burning.combatants.filter { $0.status == .flying && !$0.damage.onFire }.count
    let lost = burning.combatants.filter { $0.status != .flying }.count
    check("damage: fire eats an aircraft, or goes out", out >= 15 && lost >= 5 && halfway < 0.8 && halfway > 0.6,
          "of 60 fires \(out) went out and \(lost) were fatal within a minute; worst structure after 10 s \(text(halfway))")

    // No crew: the aircraft is abandoned at once and comes down by itself.
    var empty = lone(.testJet, altitude: 3_000, speed: 220)
    empty.combatants[0].damage.pilot = 0
    empty.step(player: PilotCommand(), dt: step)
    let left = empty.combatants[0].status == .abandoned
    var seconds = 0.0
    var destroyed = 0
    while empty.combatants[0].status != .destroyed, seconds < 300 {
        empty.step(player: PilotCommand(), dt: step)
        seconds += step
        for case .destroyed(0, _) in empty.events { destroyed += 1 }
    }
    check("damage: an aircraft without a crew comes down", left && destroyed == 1 && seconds < 90, "after \(text(seconds)) s")

    var leaving = lone(.testProp)
    var eject = PilotCommand()
    eject.ejects = true
    var ejections = 0
    for _ in 0..<120 {
        leaving.step(player: eject, dt: step)
        for case .crewEjected(0) in leaving.events { ejections += 1 }
    }
    check("damage: the crew ejects once", ejections == 1 && leaving.combatants[0].status == .abandoned, "\(ejections) ejection(s)")
}

private func checkOverstress() {
    // Holding full stick keeps within maxG and does no harm.
    var pulling = lone(.testJet, altitude: 1_500, speed: 280)
    var pull = PilotCommand()
    pull.flight.pitch = 1
    pull.flight.throttle = 1
    for _ in 0..<600 { pulling.step(player: pull, dt: step) }
    let gentle = isIntact(pulling.combatants[0].damage)

    // The same pull on a wing that has been shot up tears it off.
    var weakened = lone(.testJet, altitude: 1_500, speed: 280)
    weakened.combatants[0].damage.leftWing = 0.3
    for _ in 0..<600 { weakened.step(player: pull, dt: step) }
    let after = weakened.combatants[0]
    check("damage: pulling hard finishes off a wounded wing", after.damage.leftWing == 0 || after.status == .destroyed, "left wing \(text(after.damage.leftWing))")

    // Thrown 14 degrees nose-up at 300 m/s the wing reaches CL 0.98: 0.5 * 1.112 * 300^2 * 25 * 0.98 = 1.22 MN on 5,400 kg, 23 g
    // against a limit of 7.5.
    var snapped = lone(.testJet, altitude: 1_000, speed: 300)
    let up = Quat(angle: 14.0.radians, axis: BodyAxis.right)
    snapped.combatants[0].flight.state.attitude = up
    snapped.step(player: PilotCommand(), dt: step)
    let load = snapped.combatants[0].flight.readout.loadFactor
    for _ in 0..<60 { snapped.step(player: PilotCommand(), dt: step) }
    check("damage: only loads far beyond maxG break the airframe", gentle && load > 15 && snapped.combatants[0].status == .destroyed,
          "\(text(load)) g on a \(text(AircraftSpec.testJet.aero.maxG)) g airframe")
}

private func checkVictoryCredit() {
    /// Each shooter in turn puts `hits` shells into the target from close astern, then the target dives into the sea.
    func scores(_ turns: [(side: Side, mount: GunMount, hits: Int)]) -> (victories: [Int], destroyedBy: [CombatantID?], byGround: Bool) {
        var battle = openSky(seed: 9)
        let target = battle.add(.testBomber, callsign: "T", side: .opponent, position: Vec3(0, 800, 0), heading: 0, speed: 130, brain: Steady())
        let shooters = turns.enumerated().map { index, turn in
            battle.add(.testProp.carrying(guns: [turn.mount]), callsign: "S\(index)", side: turn.side,
                       position: Vec3(5_000 + 200 * Double(index), 3_000, 0), heading: 0, speed: 130, brain: Steady())
        }
        for (shooter, turn) in zip(shooters, turns) {
            battle.player = shooter
            var hits = 0
            for _ in 0..<Int(20 / step) where hits < turn.hits {
                battle.combatants[shooter].flight.state.position = battle.combatants[target].position + Vec3(0, 0, 100)
                battle.combatants[shooter].flight.state.velocity = battle.combatants[target].velocity
                battle.combatants[shooter].flight.state.attitude = Quat(angle: 0, axis: BodyAxis.up)
                battle.step(player: trigger(), dt: step)
                for case .shellHit(target, shooter, _, _) in battle.events { hits += 1 }
            }
            battle.combatants[shooter].flight.state.position += Vec3(3_000, 2_000, 0)
            battle.shells.removeAll()
        }
        battle.player = nil
        let down = Quat(angle: -50.0.radians, axis: BodyAxis.right)
        battle.combatants[target].flight.state.attitude = down
        battle.combatants[target].flight.state.velocity = down.act(BodyAxis.forward) * 130
        var destroyedBy: [CombatantID?] = []
        var byGround = false
        for _ in 0..<Int(20 / step) {
            battle.step(player: PilotCommand(), dt: step)
            for case .destroyed(target, let by) in battle.events { destroyedBy.append(by) }
            for case .groundImpact(target, _) in battle.events { byGround = true }
        }
        return (shooters.map { battle.combatants[$0].victories }, destroyedBy, byGround)
    }

    let last = scores([(.unitedStates, .testCannon, 5), (.unitedStates, .testCannon, 5)])
    check("credit: goes to the last who did real damage, though the victim crashed",
          last.victories == [0, 1] && last.destroyedBy == [2] && last.byGround, "victories \(last.victories)")
    let scratch = scores([(.unitedStates, .testCannon, 5), (.unitedStates, .testMarksman, 1)])
    check("credit: one stray bullet does not steal a victory", scratch.victories == [1, 0] && scratch.destroyedBy == [1], "victories \(scratch.victories)")
    let friend = scores([(.opponent, .testCannon, 5)])
    check("credit: shooting down a friend is no victory", friend.victories == [0] && friend.destroyedBy == [1], "victories \(friend.victories)")
    // Nearly broken already, by nobody's doing. The hit that ends it costs hardly any health, but it is a victory.
    var finished = 0, credited = 0
    for seed in 0..<20 {
        var battle = openSky(seed: UInt64(seed))
        let shooter = battle.add(.testProp.carrying(guns: [.testCannon]), callsign: "S", side: .unitedStates,
                                 position: Vec3(0, 3_000, 100), heading: 0, speed: 130)
        let wreck = battle.add(.testProp, callsign: "T", side: .opponent, position: Vec3(0, 3_000, 0), heading: 0, speed: 130, brain: Steady())
        battle.player = shooter
        battle.combatants[wreck].damage.structure = 0.02
        for _ in 0..<240 where battle.combatants[wreck].status == .flying { battle.step(player: trigger(), dt: step) }
        if battle.combatants[wreck].status != .flying { finished += 1 }
        credited += battle.combatants[shooter].victories
    }
    check("credit: finishing off an unclaimed wreck is a victory", finished == 20 && credited == 20, "\(credited) victories for \(finished) losses")
    let nobody = scores([])
    check("credit: a plain crash belongs to nobody", nobody.destroyedBy == [nil], "\(nobody.destroyedBy.count) loss reported")
}

// MARK: Missiles

/// A launcher flying north, and a target `range` metres ahead of it. Both at 250 m/s unless told otherwise.
private struct Range {
    var battle: Battle
    let launcher: CombatantID
    let target: CombatantID

    init(_ missile: MissileSpec, count: Int = 1, range: Double, altitude: Double = 3_000, height: Double = 0,
         targetHeading: Double = 0, targetPitch: Double = 0, targetBank: Double = 0, launcherBrain: Steady = Steady(),
         terrain: any TerrainSource = OpenSea(theater: .vietnam), seed: UInt64 = 1) {
        battle = Battle(terrain: terrain, seed: seed)
        launcher = battle.add(.testJet.carrying(missiles: [(missile, count)]), callsign: "L", side: .unitedStates,
                              position: Vec3(0, altitude, 0), heading: 0, speed: 250, brain: launcherBrain)
        target = battle.add(.testJet, callsign: "T", side: .opponent, position: Vec3(0, altitude + height, -range),
                            heading: targetHeading, speed: 250, brain: Steady(throttle: 1, pitch: targetPitch))
        let bank = Quat(angle: targetBank, axis: BodyAxis.forward)
        battle.combatants[target].flight.state.attitude = battle.combatants[target].attitude * bank
        battle.combatants[target].flight.state.power = 1
    }

    var shot: MissileShot { battle.missileShot(by: launcher, index: 0, at: target) }

    /// Fires on the first step and follows the missile to its end. The launcher's brain flies it meanwhile.
    /// The sun can jump to another place one second after launch.
    mutating func fire(laterSun: Vec3? = nil) -> (burst: Double?, closest: Double, isHurt: Bool) {
        battle.player = launcher
        battle.step(player: launch(at: target), dt: step)
        battle.player = nil
        var closest = Double.infinity
        var burst: Double?
        while let missile = battle.missiles.first {
            closest = min(closest, simd_distance(missile.position, battle.combatants[target].position))
            if let laterSun, missile.age > 1 { battle.sunDirection = laterSun }
            battle.step(player: PilotCommand(), dt: step)
            for case .missileExploded(let place) in battle.events { burst = simd_distance(place, battle.combatants[target].position) }
        }
        return (burst, closest, !isIntact(battle.combatants[target].damage))
    }
}

/// Sea, and 60 m high ground from 1,850 m north of the origin.
private struct Plateau: TerrainSource {
    let theater = Theater.vietnam
    let airfields: [Airfield] = []
    func height(x: Double, z: Double) -> Double { z < -1_850 ? 60 : 0 }
    func surface(x: Double, z: Double) -> Surface { .forest }
}

private func checkLaunchAdvice() {
    // Every reason, each from a situation that is otherwise fine or nearly so.
    var overG = Range(.testHeatSeeker, range: 1_500)
    overG.battle.player = overG.launcher
    var pull = PilotCommand()
    pull.flight.pitch = 0.5
    for _ in 0..<60 { overG.battle.step(player: pull, dt: step) }
    var noneLeft = Range(.testHeatSeeker, range: 1_500)
    noneLeft.battle.combatants[noneLeft.launcher].missilesLeft = [0]
    var gone = Range(.testHeatSeeker, range: 1_500)
    gone.battle.combatants[gone.target].status = .destroyed
    var sunny = Range(.testHeatSeeker, range: 1_500)
    sunny.battle.sunDirection = simd_normalize(Vec3(0.05, 0.05, -1))   // 4 degrees from the target
    var aside = Range(.testHeatSeeker, range: 1_500)
    aside.battle.combatants[aside.target].flight.state.position.x = 200   // 7.6 degrees, the seeker sees 5

    let cases: [(String, MissileShot, MissileRefusal?)] = [
        ("from behind at 1500 m", Range(.testHeatSeeker, range: 1_500).shot, nil),
        ("nothing on the rails", noneLeft.shot, .noMissile),
        ("target destroyed", gone.shot, .noTarget),
        ("a target that does not exist", gone.battle.missileShot(by: gone.launcher, index: 0, at: 99), .noTarget),
        ("pulling hard", overG.shot, .tooMuchG),
        ("nose off target", aside.shot, .outsideSeeker),
        ("target coming head-on", Range(.testHeatSeeker, range: 1_500, targetHeading: .pi).shot, .wrongAspect),
        ("sun behind the target", sunny.shot, .sunInSeeker),
        ("target just above the sea", Range(.testHeatSeeker, range: 1_500, altitude: 60, height: -20).shot, .groundClutter),
        ("600 m away", Range(.testHeatSeeker, range: 600).shot, .tooClose),
        ("6 km away", Range(.testHeatSeeker, range: 6_000).shot, .tooFar),
        ("radar, head-on at 5 km", Range(.testRadarMissile, range: 5_000, targetHeading: .pi).shot, nil),
        ("radar, target at 200 m", Range(.testRadarMissile, range: 3_000, altitude: 200).shot, .groundClutter),
    ]
    let wrong = cases.filter { $0.1.refusal != $0.2 }
    check("missiles: the cockpit is told whether a shot is good, and why not", wrong.isEmpty,
          wrong.isEmpty ? "\(cases.count) situations"
              : wrong.map { "\($0.0): \($0.1.refusal?.rawValue ?? "valid"), should be \($0.2?.rawValue ?? "valid")" }.joined(separator: "; "))
    let good = cases[0].1
    check("missiles: and what the geometry is", close(good.range, 1_500, within: 0.001) && good.aspect < 1 && good.offBoresight < 1,
          "\(text(good.range)) m, limits \(text(good.minRange)) to \(text(good.maxRange)) m")
}

private func checkMissileFlight() {
    // Rocket equation, high up where drag is small: exhaust speed 16,000 N * 2.5 s / 25 kg = 1,600 m/s,
    // times ln(75 / 50) = 649 m/s gained, less about 15 m/s of drag.
    var high = Range(.testHeatSeeker, range: 20_000, altitude: 12_000)
    high.battle.player = high.launcher
    high.battle.step(player: launch(at: nil), dt: step)
    var fastest = 0.0
    while let missile = high.battle.missiles.first, missile.age < 3 {
        fastest = max(fastest, simd_length(missile.velocity))
        high.battle.step(player: PilotCommand(), dt: step)
    }
    check("missiles: the motor gives what the rocket equation says", close(fastest - 250, 634, within: 0.04),
          "gained \(text(fastest - 250)) of about 634 m/s")

    // Held down for 2.5 s the button lets go at 0, 1 and 2 s, and no more than there are.
    var held = Range(.testHeatSeeker, count: 4, range: 2_000)
    var few = Range(.testHeatSeeker, count: 2, range: 2_000)
    held.battle.player = held.launcher
    few.battle.player = few.launcher
    for _ in 0..<300 {
        held.battle.step(player: launch(at: held.target), dt: step)
        few.battle.step(player: launch(at: few.target), dt: step)
    }
    check("missiles: one a second while the button is held, and never more than there are",
          held.battle.combatants[0].missilesLeft == [1] && few.battle.combatants[0].missilesLeft == [0],
          "\(held.battle.combatants[0].missilesLeft[0]) of 4 and \(few.battle.combatants[0].missilesLeft[0]) of 2 left")
    check("missiles: launching lightens the aircraft", held.battle.combatants[0].flight.storesMass == 75,
          "\(text(held.battle.combatants[0].flight.storesMass)) kg still carried")
}

private func checkMissileGuidance() {
    // From behind against a target that flies straight on, near both ends of the envelope.
    for range in [900.0, 1_600, 2_400] {
        var course = Range(.testHeatSeeker, range: range)
        let advice = course.shot
        let result = course.fire()
        check("missiles: heat seeker hits a straight-flying target from \(Int(range)) m behind",
              advice.isValid && (result.burst ?? 99) < 12 && result.isHurt && result.closest < 25,
              result.burst.map { "burst \(text($0)) m from its centre" } ?? "no burst")
    }
    var crossing = Range(.testHeatSeeker, range: 1_600, targetHeading: 25.0.radians)
    let crossingResult = crossing.fire()
    check("missiles: heat seeker leads a target that crosses at 25 degrees", (crossingResult.burst ?? 99) < 12 && crossingResult.isHurt,
          crossingResult.burst.map { "burst \(text($0)) m from its centre" } ?? "no burst")

    // That same crossing shot fails when any one of the seeker's or the fins' limits is made very tight.
    let limited: [(String, MissileSpec)] = [
        ("1 g", .testHeatSeeker.with(maxG: 1)), ("0.5 deg/s tracking", .testHeatSeeker.with(trackingRate: 0.5)),
        ("3 deg gimbal", .testHeatSeeker.with(gimbalLimit: 3)),
    ]
    let unlimited = limited.filter { var range = Range($0.1, range: 1_600, targetHeading: 25.0.radians); return range.fire().isHurt }
    check("missiles: g, tracking and gimbal limits each make it miss", unlimited.isEmpty, unlimited.map(\.0).joined(separator: ", "))

    // The same shot from 900 m, the closest allowed being 800 m, but now the target breaks at launch.
    var results: [String] = []
    var escapes = 0
    for side in [-1.0, 1.0] {
        var breaking = Range(.testHeatSeeker, range: 900, targetPitch: 1, targetBank: side * 80.0.radians)
        let advice = breaking.shot
        let result = breaking.fire()
        if advice.isValid && !result.isHurt && result.closest > 12 { escapes += 1 }
        results.append("\(text(result.closest)) m")
    }
    check("missiles: a hard turn near minimum range defeats it", escapes == 2, "missed by " + results.joined(separator: " and "))

    // Fired from 300 m it has not armed. It may bump into the target but does not go off.
    var close = Range(.testHeatSeeker, range: 300)
    let early = close.shot.refusal
    let near = close.fire()
    check("missiles: inside minimum range the fuze is not armed", early == .tooClose && (near.burst ?? 99) > 12 && close.battle.combatants[close.target].status == .flying)

    // Semi-active radar: hits head-on as long as the launcher keeps pointing at the target.
    var steady = Range(.testRadarMissile, range: 6_000, targetHeading: .pi)
    let kept = steady.fire()
    var leaving = Range(.testRadarMissile, range: 6_000, targetHeading: .pi, launcherBrain: Steady(throttle: 1, pitch: 1))
    let left = leaving.fire()
    check("missiles: radar missile needs the launcher's nose on the target", kept.isHurt && !left.isHurt && left.closest > 20,
          "held: \(kept.burst.map(text) ?? "no") m burst, turned away: missed by \(text(left.closest)) m")

    // Distractions, 30 good launches each at 1,600 m, which takes about 4 s to fly. One second out the sun appears
    // 3 degrees from the target. At 4 chances a second a lock all but never lasts the other 3 s.
    let beside = simd_normalize(Vec3(0.03, 0.04, -1))
    var allGood = true
    func hits(terrain: any TerrainSource = OpenSea(theater: .vietnam), altitude: Double = 3_000, laterSun: Vec3? = nil) -> Int {
        (0..<30).filter { seed in
            var range = Range(.testHeatSeeker, range: 1_600, altitude: altitude, terrain: terrain, seed: UInt64(seed))
            if !range.shot.isValid { allGood = false }
            return range.fire(laterSun: laterSun).isHurt
        }.count
    }
    let clear = hits(), sun = hits(laterSun: beside)
    check("missiles: the sun draws a heat seeker away in flight", allGood && clear == 30 && sun <= 2, "\(clear) of 30 hit without it, \(sun) with it")
    // The target flies level at 100 m, over the sea and then 40 m above a plateau from 1 s after launch. At 1.5 chances
    // a second for some 3 s about one lock in ninety lasts.
    let high = hits(altitude: 100), low = hits(terrain: Plateau(), altitude: 100)
    check("missiles: flying low shakes a heat seeker off in flight", allGood && high >= 28 && low <= 4, "\(high) of 30 hit over the sea, \(low) over the plateau")

    // 200 launches that work half the time: 100 hits, give or take three standard deviations of 7.
    let reliable = (0..<200).filter { seed in
        var range = Range(MissileSpec.testHeatSeeker.with(reliability: 0.5), range: 1_200, seed: UInt64(seed))
        return range.fire().burst.map { $0 < 12 } ?? false
    }.count
    check("missiles: reliability is the share that works", abs(reliable - 100) <= 21, "\(reliable) of 200 at 50 %")
}

// MARK: Whole battles

/// Turns toward the nearest enemy and shoots when it is in front. Only good enough to make a melee.
private struct Chaser: PilotBrain {
    mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand {
        var command = PilotCommand()
        command.flight.throttle = 1
        let me = view.combatants[id]
        let enemies = view.combatants.filter { $0.side != me.side && $0.status == .flying }
        guard let enemy = enemies.min(by: { simd_distance($0.position, me.position) < simd_distance($1.position, me.position) }) else { return command }
        let range = simd_distance(enemy.position, me.position)
        let aim = enemy.position + (enemy.velocity - me.velocity) * (range / 900)
        var local = simd_normalize(me.attitude.inverse.act(aim - me.position))
        // Low or diving steeply: forget the enemy and climb.
        let isLow = me.position.y + me.velocity.y * 10 < 1_000
        if isLow { local = me.attitude.inverse.act(BodyAxis.up) }
        let turn = atan2(local.x, local.y)
        command.flight.roll = (turn * 1.5).clamped(-1, 1)
        command.flight.pitch = abs(turn) < 0.8 ? (hypot(local.x, local.y) * 8).clamped(0, 1) : 0
        guard !isLow else { return command }
        command.firesGuns = local.z < -0.995 && range < 700
        command.target = enemy.id
        let shot = view.missileShot(by: id, index: 0, at: enemy.id)
        command.launchesMissile = shot.isValid || shot.refusal == .tooClose
        return command
    }
}

private func melee(seed: UInt64) -> Battle {
    var battle = Battle(terrain: OpenSea(theater: .korea), seed: seed)
    let armed = AircraftSpec.testJet.carrying(guns: [.testMachineGuns, .testCannon], missiles: [(.testHeatSeeker, 2)])
    for index in 0..<16 {
        let isBlue = index < 8
        battle.add(armed, callsign: "\(index)", side: isBlue ? .unitedStates : .opponent,
                   position: Vec3(Double(index % 8) * 150, 4_000 + Double(index % 3) * 100, isBlue ? 1_500 : -1_500),
                   heading: isBlue ? 0 : .pi, speed: 220, brain: Chaser())
    }
    return battle
}

/// Folds every bit of the battle's state into one number.
private func digest(_ battle: Battle) -> UInt64 {
    var sum: UInt64 = 14_695_981_039_346_656_037
    func add(_ value: Double) { sum = (sum ^ value.bitPattern) &* 1_099_511_628_211 }
    func add(_ value: Vec3) { add(value.x); add(value.y); add(value.z) }
    for combatant in battle.combatants {
        add(combatant.position); add(combatant.velocity)
        add(combatant.damage.structure); add(combatant.damage.leftWing); add(combatant.damage.engine)
        add(combatant.flight.state.fuel); add(Double(combatant.victories)); add(Double(combatant.roundsLeft[0]))
    }
    for shell in battle.shells { add(shell.position); add(shell.velocity) }
    for missile in battle.missiles { add(missile.position) }
    return sum
}

private func checkRepeatability() {
    var first = melee(seed: 77), second = melee(seed: 77), other = melee(seed: 78)
    var matches = true
    var shellHits = 0, launches = 0, losses = 0
    for tick in 0..<Int(60 / step) {
        first.step(player: PilotCommand(), dt: step)
        second.step(player: PilotCommand(), dt: step)
        other.step(player: PilotCommand(), dt: step)
        for event in first.events {
            switch event {
            case .shellHit: shellHits += 1
            case .missileLaunched: launches += 1
            case .destroyed: losses += 1
            default: break
            }
        }
        if tick % 60 == 0, digest(first) != digest(second) { matches = false }
    }
    let same = digest(first) == digest(second) && matches
    let victories = first.combatants.map(\.victories).reduce(0, +)
    check("battle: the same seed gives the same minute of fighting", same && digest(first) != digest(other) && shellHits > 20 && launches > 0,
          "digest \(String(digest(first), radix: 16)); \(shellHits) shell hits, \(launches) missiles, \(losses) destroyed, \(victories) victories")
    let sound = first.combatants.allSatisfy {
        $0.roundsLeft.allSatisfy { $0 >= 0 } && $0.missilesLeft.allSatisfy { $0 >= 0 }
            && $0.position.x.isFinite && $0.velocity.y.isFinite && $0.damage.structure >= 0 && $0.damage.structure <= 1
    }
    check("battle: ammunition and state stay sound through it", sound && victories <= losses + first.combatants.filter { $0.status == .abandoned }.count)
}

private func checkStepTime() {
    // Sixteen aircraft on converging courses with their triggers held, and exactly 3,000 shells at each step.
    var battle = Battle(terrain: OpenSea(theater: .korea), seed: 4)
    var brain = Steady(throttle: 1)
    brain.held.firesGuns = true
    let armed = AircraftSpec.testJet.carrying(guns: [.testMachineGuns])
    for index in 0..<16 {
        let isBlue = index < 8
        battle.add(armed, callsign: "\(index)", side: isBlue ? .unitedStates : .opponent,
                   position: Vec3(Double(index % 8) * 60, 3_000, isBlue ? 2_500 : -2_500), heading: isBlue ? 0 : .pi, speed: 200, brain: brain)
    }
    for _ in 0..<Int(10 / step) where battle.shells.count < 3_000 { battle.step(player: PilotCommand(), dt: step) }
    guard battle.shells.count >= 3_000 else { return check("battle: 3,000 shells in the air to time", false) }

    let clock = ContinuousClock()
    var times: [Double] = []
    for _ in 0..<400 {
        battle.shells.removeLast(max(battle.shells.count - 3_000, 0))
        let took = clock.measure { battle.step(player: PilotCommand(), dt: step) }
        times.append(Double(took.components.attoseconds) / 1e15)
    }
    var quiet = battle
    for id in quiet.combatants.indices { quiet.combatants[id].roundsLeft = [0] }
    quiet.shells.removeAll()
    let empty = clock.measure { for _ in 0..<400 { quiet.step(player: PilotCommand(), dt: step) } }
    let median = times.sorted()[200], slowest = times.max() ?? 0
    // The step has 8.33 ms at most, and the renderer wants nearly all of it.
    let detail = String(format: "median %.3f ms, slowest %.3f ms, without shells %.3f ms", median, slowest,
                        Double(empty.components.attoseconds) / 1e15 / 400)
    #if DEBUG
    print("      a step with 16 aircraft and 3,000 shells: \(detail). Not judged in a debug build.")
    #else
    check("battle: a step with 16 aircraft and 3,000 shells takes under 0.6 ms", median < 0.6, detail)
    #endif
}
