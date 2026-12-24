import Foundation
import simd
import SkyCore

/// The air, the flight model and the bare rules of a battle.
func basicChecks() {
    // Atmosphere against the published ISA values.
    let tropopause = Atmosphere.at(altitude: 11_000)
    check("ISA density at sea level", close(Atmosphere.seaLevel.density, 1.225, within: 0.001), text(Atmosphere.seaLevel.density))
    check("ISA density at 11 km", close(tropopause.density, 0.3639, within: 0.005), String(format: "%.4f", tropopause.density))
    check("ISA speed of sound at sea level", close(Atmosphere.seaLevel.speedOfSound, 340.3, within: 0.001))

    // Heading convention: 90 degrees is east, +x.
    let eastbound = FlightModel(spec: .testJet, position: .zero, heading: 90.0.radians, speed: 100)
    check("heading 90 flies east", eastbound.state.velocity.x > 99.9)

    for spec in articles {
        let cruise = spec.id == "test-prop" ? 130.0 : 220.0

        // Control directions.
        var pulled = airborne(spec, altitude: 2_000, speed: cruise)
        fly(&pulled, seconds: 0.7) { _ in var c = ControlInput(); c.throttle = 1; c.pitch = 0.5; return c }
        check("\(spec.name): pull raises the nose", pulled.state.attitude.act(BodyAxis.forward).y > 0.02)

        var rolled = airborne(spec, altitude: 2_000, speed: cruise)
        fly(&rolled, seconds: 0.5) { _ in var c = ControlInput(); c.throttle = 1; c.roll = 1; return c }
        check("\(spec.name): right stick drops the right wing", rolled.state.attitude.act(BodyAxis.right).y < -0.1)

        var yawed = airborne(spec, altitude: 2_000, speed: cruise)
        fly(&yawed, seconds: 0.7) { _ in var c = ControlInput(); c.throttle = 1; c.yaw = 1; return c }
        check("\(spec.name): right rudder swings the nose right", yawed.state.attitude.act(BodyAxis.forward).x > 0.01)

        // The flown top speed must agree with the closed-form one.
        let predicted = Performance(spec: spec, altitude: 2_000).maxLevelSpeed
        var level = airborne(spec, altitude: 2_000, speed: predicted * 0.92)
        level.state.power = 1
        fly(&level, seconds: 240) { model in
            var c = ControlInput()
            c.throttle = 1
            let wantedClimb = ((2_000 - model.state.position.y) * 0.1).clamped(-10, 10)
            c.pitch = ((wantedClimb - model.state.velocity.y) * 0.02).clamped(-0.3, 0.3)
            return c
        }
        check("\(spec.name): level flight holds height", abs(level.state.position.y - 2_000) < 20, text(level.state.position.y))
        check("\(spec.name): flown top speed matches prediction", close(level.readout.airspeed, predicted, within: 0.02),
              "flown \(text(level.readout.airspeed)), predicted \(text(predicted)) m/s")

        // Load factor stays inside the structural limit and is actually reachable.
        var hardest = 0.0
        var turning = airborne(spec, altitude: 1_000, speed: predicted * 0.95)
        turning.state.power = 1
        for _ in 0..<Int(3 / dt) {
            var c = ControlInput(); c.throttle = 1; c.pitch = 1
            turning.step(c, dt: dt)
            hardest = max(hardest, turning.readout.loadFactor)
        }
        check("\(spec.name): full pull respects the g limit", hardest < spec.aero.maxG * 1.08 && hardest > spec.aero.maxG * 0.5,
              "peak \(text(hardest)) g, limit \(text(spec.aero.maxG))")

        // Too slow to fly: the wing must let go when the limiter is off.
        var stalled = airborne(spec, altitude: 3_000, speed: Performance(spec: spec, altitude: 3_000).stallSpeed * 1.1)
        stalled.stallLimiter = false
        var worst = 0.0
        fly(&stalled, seconds: 8) { model in
            worst = max(worst, model.readout.separation)
            var c = ControlInput(); c.pitch = 1; return c
        }
        check("\(spec.name): holding the stick back at low speed stalls", worst > 0.02 && stalled.state.position.y < 3_000,
              "separation \(text(worst))")

        // Ten minutes of random stick: nothing may blow up.
        var random = SeededRandom(seed: 42)
        var wild = airborne(spec, altitude: 6_000, speed: cruise)
        wild.stallLimiter = false
        var input = ControlInput()
        var sane = true
        var fastest = 0.0
        for tick in 0..<Int(600 / dt) {
            if tick % 60 == 0 {
                input.pitch = .random(in: -1...1, using: &random)
                input.roll = .random(in: -1...1, using: &random)
                input.yaw = .random(in: -1...1, using: &random)
                input.throttle = .random(in: 0...1, using: &random)
                input.airbrake = .random(using: &random)
            }
            if wild.state.position.y < 500 { wild.state.position.y = 6_000 }
            wild.step(input, dt: dt)
            let speed = wild.readout.airspeed
            fastest = max(fastest, speed)
            if !speed.isFinite || !wild.state.position.y.isFinite || simd_length(wild.state.rates) > 12 { sane = false; break }
        }
        check("\(spec.name): survives random input", sane && fastest < 700, "fastest \(text(fastest)) m/s")

        let sea = Performance(spec: spec, altitude: 0)
        let turn = sea.bestSustainedTurn
        print("      \(spec.name) at sea level: top \(text(sea.maxLevelSpeed * 3.6)) km/h, stall \(text(sea.stallSpeed * 3.6)) km/h, "
            + "climb \(text(sea.bestClimbRate)) m/s, sustained turn \(text(turn.rate)) deg/s at \(text(turn.speed * 3.6)) km/h")
    }

    // A battle moves everyone, and flying into the sea ends a flight exactly once.
    var battle = Battle(terrain: OpenSea(theater: .pacific), seed: 1)
    let diver = battle.add(.testProp, callsign: "Diver", side: .unitedStates, position: Vec3(0, 300, 0), heading: 0, speed: 130)
    let cruiser = battle.add(.testJet, callsign: "Cruiser", side: .opponent, position: Vec3(0, 3_000, 0), heading: 0, speed: 220)
    let nosedive = Quat(angle: -60.0.radians, axis: BodyAxis.right)
    battle.combatants[diver].flight.state.attitude = nosedive
    battle.combatants[diver].flight.state.velocity = nosedive.act(BodyAxis.forward) * 130
    var impacts = 0
    for _ in 0..<Int(6 / dt) {
        battle.step(player: PilotCommand(), dt: dt)
        for case .groundImpact(diver, _) in battle.events { impacts += 1 }
    }
    check("battle: hitting the sea destroys an aircraft once", impacts == 1 && battle.combatants[diver].status == .destroyed,
          "\(impacts) impact(s), last height \(text(battle.combatants[diver].position.y)) m")
    check("battle: the other aircraft flies on", battle.combatants[cruiser].status == .flying && battle.combatants[cruiser].position.z < -1_000)
}
