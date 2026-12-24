import Foundation
import simd

/// Takes an aircraft off, round the field and down again by the book. Nobody meets this pilot in the game: it flies the checks
/// and the test pictures, with the same stick and keys a player has.
public struct FieldPilot: Sendable {
    public enum Phase: Sendable {
        case run, climb, circuit, final, flare, rollOut, stopped
    }

    public private(set) var phase: Phase
    public let runway: RunwayEnd
    /// Keeps climbing straight ahead after the take-off instead of coming back.
    public var leaves = false
    public var takeOffFlaps = 0.5
    /// Where the wheels should meet the runway, m past the threshold.
    public var aim = 150.0

    private let plan: GearPlan
    private let pattern: [Vec3]
    private let turnRadius: Double
    private var next: Int
    private let terrain: any TerrainSource
    private var watch = GroundWatch()
    private var steps = 0
    private var hands = Hands()
    private var usedChute = false
    private var steepness = 3.3.radians

    /// Begins by taking off (`run`), by joining the circuit from anywhere (`circuit`), or lined up with the runway (`final`).
    public init?(_ spec: AircraftSpec, runway: RunwayEnd, begins: Phase, terrain: any TerrainSource) {
        guard let plan = GearPlan.plan(for: spec.id) else { return nil }
        self.plan = plan
        self.runway = runway
        self.terrain = terrain
        phase = begins
        next = begins == .circuit ? 1 : 0

        // Out along the runway, back beside it at a comfortable height, and round again 7 km before it.
        let speed = 1.45 * plan.approachSpeed
        let radius = speed * speed / (standardGravity * tan(28.0.radians))
        let field = runway.field, ahead = runway.direction, right = Bearing.right(of: ahead)
        let half = field.length / 2
        turnRadius = radius
        func corners(_ side: Double) -> [Vec3] {
            [(half + 1_500 + radius, 2.3 * radius), (-half - 6_500, 2.3 * radius), (-half - 6_500 - radius, 0.2 * radius)].map { along, across in
                let place = field.center + ahead * along + right * (side * across)
                let ground = [-1_500.0, 0, 1_500].map { terrain.height(x: place.x + $0, z: place.z + $0) }.max() ?? 0
                return Vec3(place.x, max(field.center.y + 420, ground + 250), place.z)
            }
        }
        let left = corners(-1), other = corners(1)
        pattern = (left.map(\.y).max() ?? 0) <= (other.map(\.y).max() ?? 0) ? left : other
    }

    public mutating func command(for flight: FlightModel, dt: Double) -> ControlInput {
        let me = OwnShip(flight)
        let speed = flight.readout.indicatedAirspeed
        let height = me.position.y - runway.field.center.y - plan.standingHeight
        let (along, across) = runway.place(me.position)
        let isDown = flight.undercarriage?.isOnGround == true
        var input = ControlInput()
        if phase == .circuit || phase == .climb {
            if steps % 15 == 0 { watch.look(me, spec: flight.spec, terrain: terrain, time: Double(steps) * dt, margin: 100) }
            steps += 1
        }

        switch phase {
        case .run:
            input = roll(flight, across: across)
            input.throttle = 1
            input.emergencyPower = flight.spec.engine.emergencyLimit == .infinity
            input.gearDown = true
            input.flaps = takeOffFlaps
            if speed > (plan.isTailWheel ? 0.92 : 0.82) * plan.liftOffSpeed {
                let nose = asin(flight.state.attitude.act(BodyAxis.forward).y.clamped(-1, 1))
                let highest = min(plan.strikePitch - 2.5.radians, 10.0.radians)
                input.pitch = flight.stallLimiter || plan.isTailWheel ? 0.9 : (12 * (highest - nose)).clamped(0, 0.7)
            }
            if height > 0.5, flight.undercarriage?.isOnGround == false { phase = .climb }
            return input
        case .climb:
            var goal = FlightGoal()
            let slope = min(0.8 * me.steadyClimb, 7.0.radians, 0.02 + 0.01 * height)
            goal.turn = me.easyTurn(onto: toward(across: across, along: along), slope: slope, maxBank: 15.0.radians)
            goal.emergencyPower = flight.spec.engine.emergencyLimit == .infinity && speed < 1.4 * plan.liftOffSpeed
            input = me.controls(for: goal)
            input.gearDown = height < 12
            input.flaps = height < 60 || speed < 1.25 * plan.liftOffSpeed ? takeOffFlaps : 0
            if !leaves, along > runway.field.length + 1_200, height > 120 { phase = .circuit }
        case .circuit:
            let away = (pattern[next] - me.position) * Vec3(1, 0, 1)
            if simd_length(away) < max(900, 1.15 * turnRadius) { next += 1 }
            if next == pattern.count { phase = .final }
            // On the long way home there may be hills to climb over.
            let pace = max(1.45 * plan.approachSpeed, simd_length(away) > 10_000 ? 1.7 * me.stallSpeed : 0)
            var goal = me.navigate(to: pattern[min(next, pattern.count - 1)], over: watch, speed: pace, maxBank: 28.0.radians)
            goal.throttle = min(goal.throttle, 1)
            input = me.controls(for: goal)
        case .final:
            input = descend(me, height: height, along: along, across: across, speed: speed)
            if height < 2.6 * max(-me.velocity.y, 1.5) { phase = .flare }
        case .flare:
            // Lets the aircraft sink ever more slowly until it touches.
            var goal = FlightGoal()
            let soon = max(height + 0.8 * me.velocity.y, 0)
            // Carrier aircraft are flown onto the ground rather than held off it.
            let isFirm = plan.touchdownSpeed > 0.93 * plan.approachSpeed
            let sink = isFirm ? max(0.32 * soon, 2) : 0.32 * soon + (speed > 1.06 * plan.touchdownSpeed ? 0.1 : 0.5)
            goal.turn = me.easyTurn(onto: toward(across: across, along: along), slope: -asin(min(sink / me.speed, 0.2)), maxBank: 5.0.radians, gain: 1.3)
            goal.throttle = 0
            input = me.controls(for: goal)
            input.gearDown = true
            input.flaps = 1
            if isDown { phase = .rollOut }
        case .rollOut, .stopped:
            input = roll(flight, across: across)
            input.gearDown = true
            input.flaps = 1
            input.airbrake = speed < 1.2 * plan.touchdownSpeed && flight.undercarriage?.footing == 1
                && (flight.stallLimiter || flight.undercarriage?.isThirdWheelDown == true)
            if let gear = flight.undercarriage, gear.hasChute, !usedChute, speed < 0.93 * plan.chuteLimit, gear.isOnMains {
                input.dragChute = true
                usedChute = true
            }
            if height > 1, !isDown { phase = .flare }
            if me.speed < 1.01, simd_length(flight.state.velocity) < 0.05 { phase = .stopped }
            return input
        }
        return hands.move(toward: input, lag: 0.08, dt: dt)
    }

    /// The direction that leads back to the middle line of the runway.
    private func toward(across: Double, along: Double) -> Vec3 {
        let back = (across / 500).clamped(-0.35, 0.35)
        return Vec3(sin(runway.heading - back), 0, -cos(runway.heading - back))
    }

    private func descend(_ me: OwnShip, height: Double, along: Double, across: Double, speed: Double) -> ControlInput {
        let isClose = along > -4_000
        let target = lerp(min(1.12 * plan.touchdownSpeed, plan.approachSpeed), plan.approachSpeed, smoothstep(height, edge0: 10, edge1: 90))
        let wanted = (aim - 60 - along) * tan(steepness)
        let slope = (-steepness + (wanted - height) * 0.004).clamped(-6.5.radians, 1.5.radians)
        var goal = FlightGoal()
        goal.turn = me.easyTurn(onto: toward(across: across, along: along), slope: along < aim ? slope : -steepness, maxBank: 25.0.radians, gain: 0.8)
        goal.throttle = min(me.throttle(forSpeed: me.speed + (isClose ? target : 1.2 * plan.approachSpeed) - speed, gain: 0.25), 1)
        goal.staysUpright = true
        goal.airbrake = speed > 1.5 * plan.approachSpeed
        var input = me.controls(for: goal)
        input.gearDown = along > -5_500 && speed < 1.5 * plan.approachSpeed
        input.flaps = isClose ? 1 : speed < 1.4 * plan.approachSpeed ? 0.5 : 0
        return input
    }

    /// Feet on the rudder, along the middle of the runway.
    private func roll(_ flight: FlightModel, across: Double) -> ControlInput {
        var input = ControlInput()
        let nose = flight.state.attitude.act(BodyAxis.forward)
        let wanted = runway.heading - (across * 0.012).clamped(-0.08, 0.08)
        let error = remainder(atan2(nose.x, -nose.z) - wanted, 2 * .pi)
        input.yaw = (-6 * error + 5 * flight.state.rates.y).clamped(-1, 1)
        if abs(input.yaw) < 0.04 { input.yaw = 0 }
        input.roll = (3 * asin(flight.state.attitude.act(BodyAxis.right).y.clamped(-1, 1))).clamped(-1, 1)
        if !flight.stallLimiter, plan.isTailWheel {
            let pitch = asin(nose.y.clamped(-1, 1))
            let speed = flight.readout.indicatedAirspeed
            let wanted = flight.state.power > 0.4 ? 5.0.radians
                : lerp(plan.standingPitch, 3.0.radians, smoothstep(speed / plan.touchdownSpeed, edge0: 0.7, edge1: 0.9))
            input.pitch = (4 * (wanted - pitch) - 1.5 * flight.state.rates.x).clamped(-1, 1)
        }
        return input
    }
}
