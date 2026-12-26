import Foundation
import SkyCore
import simd

/// Ground runs at normal weight without wind, m: take-off and landing, the latter with the chute where there is one.
private let bookRuns: [String: (takeOff: Double, landing: Double)] = [
    "p51d": (317, 463), "p47d": (600, 550), "bf109g": (429, 504), "fw190d9": (375, 600),
    "f6f5": (230, 350), "f4u1d": (225, 390), "a6m5": (297, 300), "ki84": (445, 450),
    "f86f": (790, 730), "f80c": (850, 1_000), "f9f2": (750, 800), "mig15bis": (475, 670), "la11": (535, 600), "yak9p": (380, 550),
    "f4e": (610, 900), "f8e": (750, 1_200), "f105d": (900, 780), "mig17f": (590, 820), "mig19": (515, 610), "mig21": (800, 550),
]
/// The Navy measured its aircraft with the flaps fully down.
private let usesFullFlaps: Set<String> = ["f6f5", "f4u1d"]

/// Standing, taking off and landing.
func groundChecks() {
    let terrains = Dictionary(uniqueKeysWithValues: Theater.allCases.map { ($0, MappedTerrain.of($0.home)) })
    let fighters = Roster.all.map(\.spec).filter { GearPlan.plan(for: $0.id) != nil }
    check("ground: every fighter has wheels", fighters.count == 20, "\(fighters.count)")
    for spec in fighters {
        guard let terrain = terrains[spec.theater] else { continue }
        for helps in [true, false] { checkField(FieldTrial(spec, terrain: terrain, helps: helps)) }
        checkKeys(spec, terrain)
    }
    for id in ["p51d", "mig15bis", "f8e"] {
        guard let spec = Roster.aircraft(id)?.spec, let terrain = terrains[spec.theater] else { continue }
        checkMishaps(FieldTrial(spec, terrain: terrain, helps: true))
        checkCircuit(FieldTrial(spec, terrain: terrain, helps: true))
    }
    checkMission()
    checkPractice()
}

/// From the runway into the fight and back to the runway.
private func checkMission() {
    guard let mission = Mission.all.first(where: { $0.id == "vietnam-vn-2" }), let spec = Roster.aircraft("mig21")?.spec else {
        return check("mission from the runway: exists", false)
    }
    // The computer does not win every fight, so it may try again.
    let terrain = MappedTerrain.of(mission.region)
    var flight = RunwayLab.fly(mission, spec, on: terrain, seed: 1)
    for seed in 2...8 where !(flight.sortie.isComplete && flight.sortie.report.succeeded) { flight = RunwayLab.fly(mission, spec, on: terrain, seed: UInt64(seed)) }
    let report = flight.sortie.report
    check("mission from the runway: the others join on the way", flight.openedAt > 30 && flight.isTidy && flight.nearest > 5_000 && flight.sortie.wingmen.count > 0,
          String(format: "after %.0f s, opponents %.0f km away", flight.openedAt, flight.nearest / 1_000))
    check("mission from the runway: nothing is judged before", flight.isPatient)
    check("mission from the runway: goals reached, landed at home, ended by itself",
          report.succeeded && report.fate == .landed && report.landing?.field?.side == mission.side && report.landing?.isOnWheels == true
              && flight.sortie.isComplete,
          "\(report.fate) after \(Int(report.duration)) s, \(report.landing.map { "\($0.grade)" } ?? "no") landing")
    check("mission from the runway: the tower and the wingmen speak",
          ["이륙을 허가", "합류", "임무 개시", "착륙 확인"].allSatisfy { text in flight.calls.contains { $0.contains(text) } })
}

/// Free flight that begins on the approach.
private func checkPractice() {
    for id in ["bf109g", "f86f", "f105d"] {
        guard let spec = Roster.aircraft(id)?.spec else { continue }
        var sortie = Sortie(.freeFlight(for: spec), fighter: spec, terrain: MappedTerrain.of(spec.theater.home), start: .approach, seed: 1)
        guard var pilot = SortiePilot(sortie), let end = sortie.mission.approachEnd(in: sortie.battle.terrain) else {
            check("\(id), approach: exists", false)
            continue
        }
        let (along, across) = end.place(sortie.player.position), height = sortie.player.position.y - end.field.center.y
        let path = atan2(height, -along).degrees
        check("\(id), approach: begins 7 km out on the centre line, wheels and flaps up", abs(along + 7_000) < 10 && abs(across) < 1 && path > 3 && path < 4
                && sortie.player.flight.state.gear == 0 && sortie.player.flight.state.flaps == 0 && sortie.battle.combatants.count == 1,
              String(format: "%.1f km, %.1f degrees", -along / 1_000, path))
        for _ in 0..<Int(400 / dt) where !sortie.isComplete && sortie.playerIsFlying { sortie.step(player: pilot.command(for: sortie, dt: dt)) }
        let landing = sortie.report.landing
        check("\(id), approach: lands, is judged and ends by itself", sortie.isComplete && sortie.report.fate == .landed
                && landing?.isOnRunway == true && (landing?.grade == .smooth || landing?.grade == .good) && !sortie.report.failed,
              "\(sortie.report.fate), \(landing.map { String(format: "%.1f m/s, %.0f m in, %.1f m off", $0.sink, $0.along ?? -1.0, $0.across ?? -1.0) } ?? "no landing")")
    }
}

private func checkField(_ trial: FieldTrial) {
    let name = "\(trial.spec.id)\(trial.helps ? "" : ", no help")", plan = trial.plan
    let book = bookRuns[trial.spec.id] ?? (0, 0)

    var battle = trial.standing(at: trial.wayOut)
    let place = battle.combatants[0].position
    var command = PilotCommand()
    (command.flight.gearDown, command.flight.flaps) = (true, 0.5)
    var restless = 0.0
    for step in 0..<Int(60 / dt) {
        battle.step(player: command, dt: dt)
        if step > 240 { restless = max(restless, simd_length(battle.combatants[0].flight.state.rates)) }
    }
    let moved = simd_length(battle.combatants[0].position - place)
    check("\(name): stands still for a minute", moved < 0.02 && restless < 0.001 && battle.combatants[0].damage.isNone,
          String(format: "moved %.3f m, turned %.5f rad/s", moved, restless))

    let off = trial.takeOff(flaps: usesFullFlaps.contains(trial.spec.id) ? 1 : 0.5)
    check("\(name): takes off", off.isSafe && (!trial.helps || close(off.speed, plan.liftOffSpeed, within: 0.10) && close(off.run, book.takeOff, within: 0.30))
            && off.widest < trial.wayOut.field.width / 2,
          String(format: "%.0f km/h (%.0f) after %.0f m (%.0f), %.1f m off the middle", off.speed * 3.6, plan.liftOffSpeed * 3.6, off.run,
                 book.takeOff, off.widest))

    let on = trial.land()
    let sinks = on.landing.map { String(format: "%.1f", $0.sink) }.joined(separator: " ")
    let speed = on.landing.first.map { simd_length($0.velocity) } ?? 0
    check("\(name): lands", on.stopped && on.isOnRunway && on.end.damage.isNone && on.landing.allSatisfy(\.onWheels)
            && (!trial.helps || close(speed, plan.touchdownSpeed, within: 0.15) && close(on.roll, book.landing, within: 0.30)),
          String(format: "%.0f km/h (%.0f), sink %@, %.0f m in, rolls %.0f m (%.0f), %.1f m off", speed * 3.6, plan.touchdownSpeed * 3.6, sinks,
                 on.along, on.roll, book.landing, on.widest))
}

/// The same with keys, which only know all or nothing, and the help of the easier levels.
private func checkKeys(_ spec: AircraftSpec, _ terrain: MappedTerrain) {
    var trial = FieldTrial(spec, terrain: terrain, helps: true)
    trial.usesKeys = true
    let off = trial.takeOff(flaps: usesFullFlaps.contains(spec.id) ? 1 : 0.5), on = trial.land()
    check("\(spec.id), arrow keys: takes off and lands", off.isSafe && off.widest < 15 && on.stopped && on.isOnRunway && on.end.damage.isNone,
          String(format: "off at %.0f km/h, %.1f m off the middle; down with %@ m/s, %.0f m in, %.1f m off", off.speed * 3.6, off.widest,
                 on.landing.map { String(format: "%.1f", $0.sink) }.joined(separator: " "), on.along, on.widest))
}

private func checkCircuit(_ trial: FieldTrial) {
    let first = trial.circuit(), again = trial.circuit()
    check("\(trial.spec.id): flies round the field and lands", first.stopped && first.isOnRunway && first.end.damage.isNone,
          String(format: "sink %.1f, %.0f m in", first.landing.first?.sink ?? -1.0, first.along))
    check("\(trial.spec.id): the same circuit again", first.end.position == again.end.position && first.end.attitude == again.end.attitude)
}

// MARK: Accidents

private func checkMishaps(_ trial: FieldTrial) {
    // The help makes the legs a little stronger.
    let id = trial.spec.id, limit = 1.35 * trial.plan.sinkLimit, slow = 1.05 * trial.plan.touchdownSpeed
    let runway = trial.wayIn.threshold + trial.wayIn.direction * 300

    func test(_ name: String, _ drop: Drop, _ isRight: (Drop.Result) -> Bool) {
        let result = drop.run(trial)
        check("\(id): \(name)", isRight(result), result.text)
    }
    test("a firm touchdown does no harm", Drop(place: runway, speed: slow, sink: 0.85 * limit)) { $0.hasStopped && $0.end.damage.isNone }
    test("a hard one strains the airframe", Drop(place: runway, speed: slow, sink: 1.35 * limit)) {
        $0.hasStopped && !$0.hasCollapsed && $0.end.damage.structure < 0.95
    }
    test("a harder one breaks the legs", Drop(place: runway, speed: slow, sink: 1.8 * limit)) { $0.hasStopped && $0.hasCollapsed }
    test("falling onto the runway is the end", Drop(place: runway, speed: slow, sink: 16)) { $0.isLost }
    test("a flat belly landing is survived", Drop(place: runway, speed: slow, sink: 0.5, gear: 0)) {
        $0.hasStopped && $0.hasScraped && $0.end.damage.pilot == 1 && $0.end.damage.structure < 1
    }
    test("a fast one is not", Drop(place: runway, speed: 2.2 * trial.plan.touchdownSpeed, sink: 2, gear: 0, pitch: 0)) { $0.isLost }
    test("a wing tip in the ground is the end", Drop(place: runway, speed: slow, sink: 2, bank: 50.0.radians)) { $0.isLost }
    test("nose first is the end", Drop(place: runway, speed: slow, sink: 15, pitch: -20.0.radians)) { $0.isLost }

    if let field = place(on: trial.terrain, where: { $0 == .farmland }) {
        test("a belly landing in a field is survived", Drop(place: field, speed: slow, sink: 0.5, gear: 0)) { $0.hasStopped && !$0.isLost }
        test("wheels do not last in a field", Drop(place: field, speed: slow, sink: 1)) { $0.hasCollapsed }
    }
    if let sea = place(on: trial.terrain, where: { $0 == .water }) {
        test("the sea is the end", Drop(place: sea, speed: slow, sink: 1, gear: 0)) { $0.isLost }
    }
    if let wood = place(on: trial.terrain, where: { $0 == .forest }) {
        test("a forest is the end", Drop(place: wood, speed: slow, sink: 1, gear: 0)) { $0.isLost }
    }
}

/// The first place, going outward from the middle, with the same kind of level ground for a kilometre northward.
private func place(on terrain: MappedTerrain, where isWanted: (Surface) -> Bool) -> Vec3? {
    for ring in 1..<60 {
        for corner in 0..<(8 * ring) {
            let angle = Double(corner) / Double(8 * ring) * 2 * .pi, radius = Double(ring) * 700
            let x = radius * sin(angle), z = -radius * cos(angle), height = terrain.height(x: x, z: z)
            let isLevel = stride(from: 0.0, through: 1_000, by: 50).allSatisfy {
                isWanted(terrain.surface(x: x, z: z - $0)) && abs(terrain.height(x: x, z: z - $0) - height) < 0.02 * $0 + 1
            }
            if isLevel, terrain.airfields.allSatisfy({ hypot($0.center.x - x, $0.center.z - z) > 5_000 }) { return Vec3(x, height, z) }
        }
    }
    return nil
}

/// Something brought down onto the ground from just above it, northward or along the runway, with nobody touching the stick.
private struct Drop {
    struct Result {
        var end: Combatant
        var hasStopped = false, hasCollapsed = false, hasScraped = false
        var slide = 0.0

        var isLost: Bool { end.status == .destroyed }
        var text: String {
            String(format: "%@%@ after %.0f m, structure %.2f, engine %.0f", isLost ? "lost" : hasStopped ? "stopped" : "still moving",
                   hasCollapsed ? ", legs gone" : "", slide, end.damage.structure, end.damage.engine)
        }
    }

    let place: Vec3
    let speed: Double
    let sink: Double
    var gear = 1.0
    var bank = 0.0
    var pitch: Double?

    func run(_ trial: FieldTrial) -> Result {
        let isRunway = trial.wayIn.field.isRunway(x: place.x, z: place.z)
        let height = gear > 0 ? trial.plan.standingHeight + 0.4 : 2.2
        var battle = trial.flying(at: place + Vec3(0, height + (bank == 0 ? 0 : 2.5), 0), heading: isRunway ? trial.wayIn.heading : 0, speed: speed)
        var state = battle.combatants[0].flight.state
        state.velocity.y = -sink
        state.attitude *= Quat(angle: pitch ?? (gear > 0 ? 2 : 8).radians, axis: BodyAxis.right) * Quat(angle: -bank, axis: Vec3(0, 0, 1))
        (state.gear, state.flaps) = (gear, 1)
        battle.combatants[0].flight.state = state
        var input = ControlInput()
        (input.gearDown, input.flaps, input.airbrake) = (gear > 0, 1, true)
        var result = Result(end: battle.combatants[0])
        for _ in 0..<Int(60 / dt) {
            battle.step(player: trial.command(input), dt: dt)
            result.end = battle.combatants[0]
            result.hasScraped = result.hasScraped || result.end.flight.undercarriage?.isScraping == true
            if battle.events.contains(where: { if case .gearCollapsed = $0 { return true } else { return false } }) { result.hasCollapsed = true }
            result.slide = simd_length((result.end.position - place) * Vec3(1, 0, 1))
            result.hasStopped = simd_length(result.end.velocity) < 0.05 && result.end.flight.undercarriage?.isOnGround == true
            if result.isLost || result.hasStopped { break }
        }
        return result
    }
}
