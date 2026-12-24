import Foundation
import SkyCore
import simd

/// One aircraft with an airfield to itself, and a pilot who flies by the book.
struct FieldTrial {
    struct Departure {
        var speed = 0.0          // indicated when the wheels left the runway, m/s
        var run = 0.0            // m
        var widest = 0.0         // largest distance from the middle line, m
        var isSafe = false       // reached 150 m undamaged
    }

    struct Arrival {
        var landing: [Undercarriage.Touchdown] = []
        var along = 0.0          // of the first touch, m past the threshold
        var roll = 0.0           // from there to standing still, m
        var widest = 0.0
        var stopped = false
        var end: Combatant
        var isOnRunway = false
    }

    let spec: AircraftSpec
    let terrain: TheaterTerrain
    let helps: Bool
    /// Flies with keys that are either down or up, as most players do.
    var usesKeys = false
    let plan: GearPlan
    /// The runways of its own side with the lowest hills behind and before them.
    let wayOut, wayIn: RunwayEnd

    init(_ spec: AircraftSpec, terrain: TheaterTerrain, helps: Bool) {
        self.spec = spec
        self.terrain = terrain
        self.helps = helps
        plan = GearPlan.plan(for: spec.id)!
        let ends = terrain.airfields.filter { $0.side == spec.side }.flatMap(\.ends)
        wayOut = ends.min { $0.departureSlope(over: terrain) < $1.departureSlope(over: terrain) }!
        wayIn = ends.min { $0.approachSlope(over: terrain) < $1.approachSlope(over: terrain) }!
    }

    /// Standing on the runway, fuelled up.
    func standing(at end: RunwayEnd) -> Battle {
        let place = end.threshold + end.direction * 40 + Vec3(0, plan.standingHeight, 0)
        var battle = flying(at: place, heading: end.heading, speed: 0, fuel: 1, stands: true)
        var state = battle.combatants[0].flight.state
        state.attitude *= Quat(angle: plan.standingPitch, axis: BodyAxis.right)
        (state.gear, state.flaps) = (1, 0.5)
        battle.combatants[0].flight.state = state
        return battle
    }

    func flying(at place: Vec3, heading: Double, speed: Double, fuel: Double = 0.35, stands: Bool = false) -> Battle {
        var battle = Battle(terrain: terrain, seed: 1)
        battle.add(spec, callsign: "", side: spec.side, position: place, heading: heading, speed: speed, fuelFraction: fuel)
        battle.player = 0
        battle.combatants[0].flight.stallLimiter = helps
        battle.combatants[0].flight.undercarriage = Undercarriage(spec, mass: battle.combatants[0].flight.mass, stands: stands)
        return battle
    }

    func takeOff(flaps: Double = 0.5) -> Departure {
        var battle = standing(at: wayOut), departure = Departure()
        guard var pilot = FieldPilot(spec, runway: wayOut, begins: .run, terrain: terrain) else { return departure }
        pilot.leaves = true
        pilot.takeOffFlaps = flaps
        var keys = Keys(throttle: 0)
        let start = battle.combatants[0].position
        for _ in 0..<Int(80 / dt) {
            let craft = battle.combatants[0]
            let wish = pilot.command(for: craft.flight, dt: dt)
            battle.step(player: command(usesKeys ? keys.press(toward: wish) : wish), dt: dt)
            guard battle.combatants[0].status == .flying else { return departure }
            if departure.speed == 0 {
                departure.widest = max(departure.widest, abs(wayOut.place(craft.position).across))
                if craft.flight.undercarriage?.airTime ?? 0 > 0.5 {
                    departure.speed = craft.flight.readout.indicatedAirspeed
                    departure.run = simd_length((craft.position - start) * Vec3(1, 0, 1))
                }
            } else if craft.position.y > wayOut.field.center.y + 150 {
                departure.isSafe = craft.damage.isNone
                return departure
            }
        }
        return departure
    }

    /// From 6 km out, a little fast, wheels and flaps up.
    func land() -> Arrival {
        let place = wayIn.threshold - wayIn.direction * 6_000 + Vec3(0, 6_000 * tan(3.3.radians) + 10, 0)
        return comeDown(flying(at: place, heading: wayIn.heading, speed: 1.35 * plan.approachSpeed), begins: .final)
    }

    /// Off the runway, round the field and back onto it.
    func circuit() -> Arrival { comeDown(standing(at: wayIn), begins: .run) }

    private func comeDown(_ start: Battle, begins: FieldPilot.Phase) -> Arrival {
        var battle = start
        var arrival = Arrival(end: battle.combatants[0])
        let way = wayIn
        guard var pilot = FieldPilot(spec, runway: way, begins: begins, terrain: terrain) else { return arrival }
        var first: Vec3?
        var keys = Keys(throttle: begins == .run ? 0 : 0.35)
        for _ in 0..<Int(700 / dt) {
            let wish = pilot.command(for: battle.combatants[0].flight, dt: dt)
            battle.step(player: command(usesKeys ? keys.press(toward: wish) : wish), dt: dt)
            let craft = battle.combatants[0]
            for case .touchedDown(_, let touch) in battle.events {
                arrival.landing.append(touch)
                if first == nil {
                    first = craft.position
                    arrival.along = way.place(touch.position).along
                }
            }
            if first != nil { arrival.widest = max(arrival.widest, abs(way.place(craft.position).across)) }
            arrival.end = craft
            if craft.status != .flying { break }
            if pilot.phase == .stopped {
                arrival.stopped = true
                break
            }
        }
        let place = arrival.end.position
        arrival.isOnRunway = way.field.isRunway(x: place.x, z: place.z)
        arrival.roll = first.map { simd_length((place - $0) * Vec3(1, 0, 1)) } ?? 0
        return arrival
    }

    func command(_ input: ControlInput) -> PilotCommand {
        var command = PilotCommand()
        command.flight = input
        return command
    }
}

/// Fingers on the arrow keys, ten decisions a second: taps that add up to what the pilot wants. The controls follow the keys
/// as in PilotInput of the game.
private struct Keys {
    private var pitch = 0.0, roll = 0.0, yaw = 0.0, throttle: Double
    private var stick = SIMD3<Double>.zero, lever = 0.0
    private var owed = SIMD3<Double>.zero     // of stick movement, times seconds
    private var clock = 0.0

    init(throttle: Double) { self.throttle = throttle }

    mutating func press(toward wish: ControlInput) -> ControlInput {
        clock -= dt
        owed += (SIMD3(wish.pitch, wish.roll, wish.yaw) - SIMD3(pitch, roll, yaw)) * dt
        owed = simd_clamp(owed, SIMD3(repeating: -0.05), SIMD3(repeating: 0.05))
        if clock <= 0 {
            clock += 0.1
            func key(_ owed: Double) -> Double { owed > 0.02 ? 1 : owed < -0.02 ? -1 : 0 }
            stick = SIMD3(key(owed.x), key(owed.y), key(owed.z))
            let more = wish.throttle - throttle
            lever = wish.throttle == 0 || more < -0.05 ? -1 : more > 0.05 ? 1 : 0
        }
        pitch = Self.eased(pitch, toward: stick.x)
        roll = Self.eased(roll, toward: stick.y)
        yaw = Self.eased(yaw, toward: stick.z)
        throttle = (throttle + lever * 0.5 * dt).clamped(0, 1)
        var input = wish
        (input.pitch, input.roll, input.yaw, input.throttle) = (pitch, roll, yaw, throttle)
        return input
    }

    private static func eased(_ value: Double, toward target: Double) -> Double {
        let step = dt * (target == 0 ? 6 : 3.5)
        return value + (target - value).clamped(-step, step)
    }
}

extension Damage {
    var isNone: Bool { min(structure, engine, min(controls, leftWing, rightWing), pilot) >= 1 }
}
