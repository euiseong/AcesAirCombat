import Foundation
import SkyCore
import simd

/// What players do on and near the ground: keys held too long, taps that come too late, runs off the end, wheels up too early.
func keyboardChecks() {
    let terrains = Dictionary(uniqueKeysWithValues: Theater.allCases.map { ($0, MappedTerrain.of($0.home)) })
    for spec in Roster.all.map(\.spec) {
        guard let plan = GearPlan.plan(for: spec.id), let terrain = terrains[spec.theater] else { continue }
        checkHelp(FieldTrial(spec, terrain: terrain, helps: true))
        checkPedals(FieldTrial(spec, terrain: terrain, helps: false), isTailWheel: plan.isTailWheel)
    }
    guard let mustang = Roster.aircraft("p51d")?.spec, let zero = Roster.aircraft("a6m5")?.spec,
          let europe = terrains[.europe], let pacific = terrains[.pacific] else { return check("keyboard: aircraft and terrain exist", false) }
    checkCountry(FieldTrial(mustang, terrain: europe, helps: true))
    checkShore(FieldTrial(zero, terrain: pacific, helps: true))
    checkEndings(mustang, europe)
}

/// Fingers on the keys, and controls that follow them as in PilotInput of the game.
private struct Fingers {
    enum Key { case pull, push, left, right, leftPedal, rightPedal, power, idle, brake }

    var down: Set<Key> = []
    private(set) var input: ControlInput

    init(throttle: Double, flaps: Double) {
        input = ControlInput()
        (input.throttle, input.flaps, input.gearDown) = (throttle, flaps, true)
    }

    mutating func hold(_ key: Key, _ isDown: Bool) { if isDown { down.insert(key) } else { down.remove(key) } }

    mutating func move() -> PilotCommand {
        func axis(_ plus: Key, _ minus: Key) -> Double { (down.contains(plus) ? 1 : 0) - (down.contains(minus) ? 1 : 0) }
        func eased(_ value: Double, _ target: Double) -> Double {
            let step = dt * (target == 0 ? 6 : 3.5)
            return value + (target - value).clamped(-step, step)
        }
        input.pitch = eased(input.pitch, axis(.pull, .push))
        input.roll = eased(input.roll, axis(.right, .left))
        input.yaw = eased(input.yaw, axis(.rightPedal, .leftPedal))
        input.throttle = (input.throttle + 0.5 * dt * axis(.power, .idle)).clamped(0, 1)
        input.airbrake = down.contains(.brake)
        var command = PilotCommand()
        command.flight = input
        return command
    }
}

/// One aircraft in the hands of someone at the keyboard.
private struct KeyTrial {
    let way: RunwayEnd
    let plan: GearPlan
    var battle: Battle
    var fingers: Fingers
    var time = 0.0
    var hasCollapsed = false
    var highest = -Double.infinity, widest = 0.0

    init(_ trial: FieldTrial, at way: RunwayEnd, battle: Battle, throttle: Double, flaps: Double) {
        (self.way, plan, self.battle) = (way, trial.plan, battle)
        fingers = Fingers(throttle: throttle, flaps: flaps)
        self.battle.combatants[0].flight.leadsStick = true
    }

    var craft: Combatant { battle.combatants[0] }
    var gear: Undercarriage? { craft.flight.undercarriage }
    var speed: Double { simd_length(craft.velocity) }
    /// Of the wheels above the runway, m.
    var height: Double { craft.position.y - way.field.center.y - plan.standingHeight }
    var isLost: Bool { craft.status != .flying }
    var isWhole: Bool { !isLost && !hasCollapsed && craft.damage.isNone }
    /// To the right of the runway's, rad.
    var heading: Double {
        let nose = craft.attitude.act(BodyAxis.forward)
        return remainder(atan2(nose.x, -nose.z) - way.heading, 2 * .pi)
    }

    mutating func step() {
        battle.step(player: fingers.move(), dt: dt)
        time += dt
        for case .gearCollapsed in battle.events { hasCollapsed = true }
        highest = max(highest, height)
        widest = max(widest, abs(way.place(craft.position).across))
    }

    /// Until the script says it is over, or time is up.
    mutating func run(_ seconds: Double, _ script: (inout KeyTrial) -> Bool) {
        let end = time + seconds
        while time < end, !isLost, script(&self) { step() }
    }

    var text: String {
        String(format: "%@%@ after %.0f s, structure %.2f, %.0f m wide, %.0f m high", isLost ? "lost" : "whole", hasCollapsed ? ", legs gone" : "", time,
               craft.damage.structure, widest, highest)
    }
}

// MARK: With help

private func checkHelp(_ trial: FieldTrial) {
    let name = trial.spec.id, plan = trial.plan
    let rotation = (plan.isTailWheel ? 0.92 : 0.85) * plan.liftOffSpeed

    func takeOff(_ extra: (inout KeyTrial) -> Void) -> KeyTrial {
        var run = KeyTrial(trial, at: trial.wayOut, battle: trial.standing(at: trial.wayOut), throttle: 0, flaps: 0.5)
        run.fingers.hold(.power, true)
        run.run(60) { run in
            run.fingers.hold(.pull, run.craft.flight.readout.indicatedAirspeed > rotation)
            extra(&run)
            return run.height < 30
        }
        return run
    }
    let pulled = takeOff { _ in }
    check("\(name): the pull key held from rotation on takes it off", pulled.isWhole && pulled.height >= 30, pulled.text)
    let leaning = takeOff { $0.fingers.hold(.right, $0.speed > 15) }
    check("\(name): an arrow key held in the run does not put a wing in the ground", leaning.isWhole && leaning.height >= 30, leaning.text)

    /// Just above the runway, sinking a little, engine idling.
    func arrival(height: Double, sink: Double) -> KeyTrial {
        let end = trial.wayIn
        let place = end.threshold + end.direction * 100 + Vec3(0, plan.standingHeight + height, 0)
        var battle = trial.flying(at: place, heading: end.heading, speed: 1.12 * plan.touchdownSpeed)
        var state = battle.combatants[0].flight.state
        state.velocity.y = -sink
        (state.gear, state.flaps, state.power) = (1, 1, 0.1)
        battle.combatants[0].flight.state = state
        return KeyTrial(trial, at: end, battle: battle, throttle: 0, flaps: 1)
    }
    var held = arrival(height: 9, sink: 3)
    held.fingers.hold(.pull, true)
    held.run(40) { $0.gear?.isOnGround != true }
    check("\(name): the pull key held in the flare sets it down", !held.isLost && !held.hasCollapsed && held.highest < 11
            && held.craft.damage.structure > 0.8, held.text)
    var pushed = arrival(height: 5, sink: 0)
    pushed.fingers.hold(.push, true)
    pushed.run(20) { run in
        run.fingers.hold(.push, run.time < 0.8)
        run.fingers.hold(.pull, run.time >= 0.8)
        return run.gear?.isOnGround != true
    }
    check("\(name): a push over the runway is survived", !pushed.isLost && !pushed.hasCollapsed, pushed.text)
}

// MARK: Without

/// Sees everything a fifth of a second late and decides six times a second.
private struct SlowFeet {
    private var seen: [(heading: Double, rate: Double, across: Double)] = []
    private var clock = 0.0

    mutating func steer(_ run: inout KeyTrial) {
        seen.append((run.heading.degrees, -run.craft.flight.state.rates.y.degrees, run.way.place(run.craft.position).across))
        if seen.count > 24 { seen.removeFirst() }
        clock -= dt
        guard clock <= 0 else { return }
        clock = 0.16
        let off = seen[0].heading + 0.8 * seen[0].rate - (-0.15 * seen[0].across).clamped(-5, 5)
        run.fingers.hold(.rightPedal, off < -1.2)
        run.fingers.hold(.leftPedal, off > 1.2)
    }
}

private func checkPedals(_ trial: FieldTrial, isTailWheel: Bool) {
    let name = "\(trial.spec.id), no help"

    var rolling = trial.standing(at: trial.wayOut)
    rolling.combatants[0].flight.state.velocity = trial.wayOut.direction * 20
    var tap = KeyTrial(trial, at: trial.wayOut, battle: rolling, throttle: 0, flaps: 0.5)
    tap.fingers.hold(.rightPedal, true)
    tap.run(1.4) { $0.fingers.hold(.rightPedal, $0.time < 0.4); return true }
    check("\(name): a tap on the pedal turns the nose a little", tap.isWhole && tap.heading.degrees > 0.5 && tap.heading.degrees < 8,
          String(format: "%.1f degrees", tap.heading.degrees))

    guard isTailWheel else { return }
    var feet = SlowFeet()
    var run = KeyTrial(trial, at: trial.wayOut, battle: trial.standing(at: trial.wayOut), throttle: 0, flaps: 0.5)
    run.fingers.hold(.power, true)
    run.run(60) { run in
        feet.steer(&run)
        run.fingers.hold(.pull, run.craft.flight.readout.indicatedAirspeed > 0.92 * trial.plan.liftOffSpeed)
        return run.height < 0.5
    }
    check("\(name): keys hold it on the runway", run.isWhole && run.height >= 0.5 && run.widest < trial.wayOut.field.width / 2, run.text)

    // Full power against the brakes, which then let go.
    var spin = KeyTrial(trial, at: trial.wayOut, battle: trial.standing(at: trial.wayOut), throttle: 1, flaps: 0.5)
    spin.fingers.hold(.rightPedal, true)
    var fastest = 0.0
    spin.run(25) { run in
        run.fingers.hold(.brake, run.time < 12)
        fastest = max(fastest, abs(run.craft.flight.state.rates.y))
        return true
    }
    check("\(name): it does not whirl round on the spot", fastest < 0.8, String(format: "%.2f rad/s", fastest))

    var braking = trial.standing(at: trial.wayOut)
    braking.combatants[0].flight.state.velocity = trial.wayOut.direction * 25
    var stop = KeyTrial(trial, at: trial.wayOut, battle: braking, throttle: 0, flaps: 1)
    stop.fingers.down = [.brake]
    stop.run(30) { $0.speed > 0.1 }
    check("\(name): standing on the brakes is survived", !stop.isLost, stop.text)
}

// MARK: Off the airfield

private func slope(_ terrain: MappedTerrain, _ x: Double, _ z: Double) -> Double {
    hypot(terrain.height(x: x + 6, z: z) - terrain.height(x: x - 6, z: z), terrain.height(x: x, z: z + 6) - terrain.height(x: x, z: z - 6)) / 12
}

/// On its wheels in open country, pointing north and rolling.
private func country(_ trial: FieldTrial, at place: Vec3, speed: Double, heading: Double = 0) -> KeyTrial {
    var battle = trial.flying(at: place + Vec3(0, trial.plan.standingHeight, 0), heading: heading, speed: speed, stands: true)
    var state = battle.combatants[0].flight.state
    state.attitude *= Quat(angle: trial.plan.standingPitch, axis: BodyAxis.right)
    state.gear = 1
    battle.combatants[0].flight.state = state
    return KeyTrial(trial, at: trial.wayIn, battle: battle, throttle: 0, flaps: 0)
}

private func search(_ isWanted: (Double, Double) -> Bool) -> Vec3? {
    for ring in 1..<80 {
        for corner in 0..<(8 * ring) {
            let angle = Double(corner) / Double(8 * ring) * 2 * .pi, radius = Double(ring) * 500
            if isWanted(radius * sin(angle), -radius * cos(angle)) { return Vec3(radius * sin(angle), 0, -radius * cos(angle)) }
        }
    }
    return nil
}

private func checkCountry(_ trial: FieldTrial) {
    let terrain = trial.terrain
    func isField(_ x: Double, _ z: Double) -> Bool {
        stride(from: 0.0, through: 120, by: 20).allSatisfy {
            terrain.surface(x: x, z: z - $0) == .farmland && slope(terrain, x, z - $0) < 0.05
        } && terrain.airfields.allSatisfy { hypot($0.center.x - x, $0.center.z - z) > 5_000 }
    }
    // Along the runway, the taxiway 150 m to its right, and the grass between them.
    let field = trial.wayIn.field, ahead = Vec3(sin(field.heading), 0, -cos(field.heading)), right = Vec3(cos(field.heading), 0, sin(field.heading))
    let rolls = [0.0, 150, 75].map { across in
        var roll = country(trial, at: field.center + ahead * 200 + right * across, speed: 15, heading: field.heading)
        roll.run(10) { _ in true }
        return roll.speed
    }
    check("\(trial.spec.id): rolls as well on the taxiway as on the runway, not on grass", abs(rolls[0] - rolls[1]) < 0.01 && rolls[2] < rolls[0] - 2,
          rolls.map { String(format: "%.1f", $0) }.joined(separator: ", ") + " m/s after 10 s")

    // Over open fields and up a hill to the north.
    func isHill(_ x: Double, _ z: Double) -> Bool {
        guard slope(terrain, x, z) < 0.05, terrain.surface(x: x, z: z) == .farmland else { return false }
        let slopes = stride(from: 0.0, through: 1_000, by: 25).map { slope(terrain, x, z - $0) }, steep = slopes.max() ?? 0
        return steep > 0.10 && steep < 0.18 && terrain.height(x: x, z: z - 1_000) > terrain.height(x: x, z: z) + 20
            && stride(from: 0.0, through: 1_100, by: 20).allSatisfy { away in [-60.0, 0, 60].allSatisfy { terrain.surface(x: x + $0, z: z - away) == .farmland } }
    }
    guard var hill = search(isHill) else { return check("\(trial.spec.id): finds a hill to roll up", false) }
    hill.y = terrain.height(x: hill.x, z: hill.z)
    var roll = country(trial, at: hill, speed: 20), steepest = 0.0
    roll.run(48) { run in
        run.fingers.hold(.power, run.speed < 20 && run.fingers.input.throttle < 0.6)
        run.fingers.hold(.idle, run.speed > 20)
        steepest = max(steepest, slope(terrain, run.craft.position.x, run.craft.position.z))
        return true
    }
    let place = roll.craft.position, clearance = place.y - terrain.height(x: place.x, z: place.z) - trial.plan.standingHeight
    check("\(trial.spec.id): rolls up a hill without sinking in", steepest > 0.09 && roll.isWhole && abs(clearance) < 0.2,
          roll.text + String(format: ", %.2f m off the ground, slope %.2f", clearance, steepest))

    if var field = search(isField) {
        field.y = terrain.height(x: field.x, z: field.z)
        var run = country(trial, at: field, speed: 40)
        run.run(0.5) { _ in true }
        check("\(trial.spec.id): wheels dig in when they roll into a field too fast", run.hasCollapsed && !run.isLost, run.text)
    } else { check("\(trial.spec.id): there are fields", false) }
}

private func checkShore(_ trial: FieldTrial) {
    let terrain = trial.terrain
    guard var shore = search({ x, z in
        terrain.surface(x: x, z: z) == .beach && slope(terrain, x, z) < 0.09 && stride(from: 100.0, through: 300, by: 50).allSatisfy { terrain.surface(x: x, z: z - $0) == .water }
    }) else { return check("\(trial.spec.id): there are beaches", false) }
    shore.y = terrain.height(x: shore.x, z: shore.z)
    var roll = country(trial, at: shore, speed: 9)
    roll.fingers.hold(.power, true)
    roll.run(60) { $0.fingers.hold(.power, $0.speed < 9); return true }
    check("\(trial.spec.id): nobody rolls out over the sea", roll.isLost, roll.text)
}

// MARK: How it ends

private func checkEndings(_ spec: AircraftSpec, _ terrain: MappedTerrain) {
    // Wheels up a moment after lift-off and power off: down on the belly, seconds into the flight.
    var hop = Sortie(.freeFlight(for: spec), fighter: spec, terrain: terrain, start: .runway, seed: 1)
    var fingers = Fingers(throttle: 0, flaps: 0.5), hasLeft = false
    fingers.hold(.power, true)
    for _ in 0..<Int(90 / dt) where !hop.isComplete && hop.playerIsFlying {
        var command = fingers.move()
        if hop.player.flight.undercarriage.map({ $0.airTime > 0.3 }) == true { hasLeft = true }
        if hasLeft {
            fingers.down = (hop.player.flight.undercarriage?.airTime ?? 0) < 0.9 ? [.idle, .push] : [.idle]
            command.flight.gearDown = false
        } else {
            fingers.hold(.pull, hop.player.flight.readout.indicatedAirspeed > 45)
        }
        hop.step(player: command)
    }
    check("wheels up too early: ends on the belly and is judged", hop.isComplete && hop.report.fate == .forcedDown && hop.report.landing?.isOnWheels == false,
          "\(hop.report.fate), \(hop.report.landing == nil ? "no landing" : "a landing"), \(Int(hop.report.duration)) s")

    /// Landed and standing on the runway.
    func landed() -> Sortie? {
        var sortie = Sortie(.freeFlight(for: spec), fighter: spec, terrain: terrain, start: .approach, seed: 1)
        guard var pilot = SortiePilot(sortie) else { return nil }
        for _ in 0..<Int(400 / dt) where sortie.report.fate != .landed && sortie.playerIsFlying { sortie.step(player: pilot.command(for: sortie, dt: dt)) }
        return sortie.report.fate == .landed ? sortie : nil
    }
    guard var wreck = landed(), var empty = landed() else { return check("landed", false) }

    var idle = PilotCommand()
    (idle.flight.gearDown, idle.flight.throttle) = (true, 1)
    for _ in 0..<Int(40 / dt) where simd_length(wreck.player.velocity) < 48 { wreck.step(player: idle) }
    wreck.tilt(pitch: 0, bank: 50.0.radians)
    for _ in 0..<Int(5 / dt) { wreck.step(player: idle) }
    check("an aircraft lost after the landing counts as lost", !wreck.playerIsFlying && wreck.report.fate == .crashed, "\(wreck.report.fate)")

    idle.flight.throttle = 0
    var leaving = idle
    leaving.ejects = true
    empty.step(player: leaving)
    for _ in 0..<Int(20 / dt) { empty.step(player: idle) }
    let place = empty.player.position, height = place.y - terrain.height(x: place.x, z: place.z)
    check("left standing on the runway, an aircraft stays there", empty.player.status == .abandoned && height > 1 && empty.report.fate == .bailedOut,
          String(format: "%@, %.2f m high", "\(empty.player.status)", height))
}
