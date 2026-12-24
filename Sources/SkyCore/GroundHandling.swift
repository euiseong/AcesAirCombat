import Foundation
import simd

/// Flying close to the ground and rolling on it. All of this is for aircraft with an undercarriage only.
extension FlightModel {
    /// How far flaps and the wing's setting angle turn the lift curve, rad. In a fight it would only change where the nose
    /// points, so it comes in with the wheels.
    var landingCamber: Double {
        let aero = spec.aero
        let tilt = undercarriage?.plan.wingTilt ?? 0
        return state.gear * (0.045 + state.flaps * (aero.flapLift / aero.liftSlope + tilt))
    }

    /// Close to the ground the wing leaves a weaker wake behind, and a little more lift stays under it.
    func feelGroundEffect(lift: inout Double, drag: inout Double) {
        guard let height = undercarriage?.height(of: state.position), height < 1.5 * spec.aero.span else { return }
        let ratio = 16 * max(height, 0.5) / spec.aero.span
        drag -= spec.aero.inducedDragFactor * lift * lift / (1 + ratio * ratio)
        lift *= 1 + 0.10 * exp(-4 * max(height, 0) / spec.aero.span)
    }

    /// Above the wheels' resting place while the helping hand has a grip on the stick, m. Keys are either up or down, and close to
    /// the runway a full stick would throw the aircraft back into the air, onto its nose or onto a wing tip.
    private var heightUnderHelp: Double? {
        guard stallLimiter, state.gear > 0.97, let gear = undercarriage else { return nil }
        return gear.height(of: state.position).map { max($0 - gear.plan.standingHeight, 0) }
    }

    /// How far the stick turns the wing beyond `trim`, rad, where `level` would carry the weight. Close to the ground with the wheels
    /// down that is no more than a flare needs, and with the engine idling only as long as the aircraft sinks.
    func easedReach(_ reach: Double, pulls: Bool, trim: Double, level: Double) -> Double {
        guard let height = heightUnderHelp else { return reach }
        let isIdling = 1 - smoothstep(state.power, edge0: 0.3, edge1: 0.6)
        let floats = isIdling * (1 - smoothstep(-state.velocity.y, edge0: 0.5, edge1: 2))
        let widest = pulls ? level - trim + 0.35 * level * (1 - floats) : 0.35 * level
        return min(reach, lerp(widest, reach, smoothstep(height, edge0: 12, edge1: 35)))
    }

    /// The wanted roll rate, rad/s to the right, as far as it leaves the wing tips clear of the ground.
    func easedRoll(_ roll: Double) -> Double {
        guard let height = heightUnderHelp else { return roll }
        let bank = -asin(state.attitude.act(BodyAxis.right).y.clamped(-1, 1)), steepest = (4 + height).radians
        return roll.clamped(min(-2 * (steepest + bank), 0.4), max(2 * (steepest - bank), -0.4))
    }

    mutating func moveGear(_ input: ControlInput, dt: Double) {
        if let undercarriage, undercarriage.isBroken {
            state.gear = approach(state.gear, 0, step: dt / 0.5)
        } else {
            // A switch on the leg keeps it from folding under the weight.
            let stays = state.gear > 0.97 && undercarriage?.isOnWheels == true
            state.gear = approach(state.gear, input.gearDown || stays ? 1 : 0, step: dt / 5)
        }
    }

    mutating func touchGround(_ input: ControlInput, mass: Double, thrust: Double, dt: Double) -> Undercarriage.Reaction? {
        guard var gear = undercarriage else { return nil }
        // Working on a copy would double the arrays inside.
        undercarriage = nil
        defer { undercarriage = gear }
        let speed = simd_length(state.velocity)
        gear.operate(input, speed: speed, dt: dt)
        guard gear.ground != nil || gear.footing > 0 || gear.chute > 0 else {
            return gear.react(state, mass: mass, turn: 0, helps: stallLimiter, slowSpeed: 0, dt: dt)
        }
        // Fastest touch that a belly landing can survive.
        let slowSpeed = 1.35 * (2 * mass * standardGravity / (1.225 * spec.aero.wingArea * spec.aero.maxLift)).squareRoot()
        let turn = steeringAngle(input, gear, speed: speed)
        var reaction = gear.react(state, mass: mass, turn: turn, helps: stallLimiter, slowSpeed: slowSpeed, dt: dt)
        reaction.force += BodyAxis.forward * (thrust * (gear.plan.pull - 1) * gear.footing)
        if gear.chute > 0, let area = gear.plan.chuteDragArea, speed > 1 {
            let air = Atmosphere.at(altitude: state.position.y)
            reaction.force -= state.attitude.inverse.act(state.velocity) * (0.5 * air.density * speed * area * gear.chute)
        }
        return reaction
    }

    /// Turn rate the helping hand aims for, rad/s to the left.
    private func wantedTurn(_ input: ControlInput, _ gear: Undercarriage, speed: Double) -> Double {
        let hardest = min(0.6 * speed / (abs(gear.plan.third.z - gear.plan.main.z)), 0.22 * standardGravity / max(speed, 1), 0.5)
        guard abs(input.yaw) < 0.03 else { return -input.yaw * hardest }
        guard let held = gear.heldHeading else { return 0 }
        let nose = state.attitude.act(BodyAxis.forward)
        let error = remainder(atan2(nose.x, -nose.z) - held, 2 * .pi)
        return (1.2 * error).clamped(-hardest, hardest)
    }

    /// Of the nose or tail wheel, positive when it turns the aircraft to the left.
    private func steeringAngle(_ input: ControlInput, _ gear: Undercarriage, speed: Double) -> Double {
        let base = abs(gear.plan.third.z - gear.plan.main.z)
        let angle: Double
        if stallLimiter {
            angle = atan(base * wantedTurn(input, gear, speed: speed) / max(speed, 2))
        } else {
            // No further than the tyres can follow, as a key moves the pedal all the way.
            angle = -input.yaw * min(30.0.radians, atan(0.20 * standardGravity * base / max(speed * speed, 1)))
        }
        return gear.plan.isTailWheel ? -angle : angle
    }

    /// Replaces the turning that `updateRates` worked out for free flight by that of an aircraft on its wheels, to the extent
    /// that it still rests on them, and adds the push of the ground.
    ///
    /// Free flight holds 1 g by itself, which on a runway would lift the nose until the aircraft floated off again. Rolling, the
    /// pilot moves the nose between lying on all three wheels and the lift-off attitude, as far as the tail has power for it.
    mutating func steerOnGround(
        _ input: ControlInput, from before: Vec3, reaction: Undercarriage.Reaction, alpha: Double, beta: Double, ias: Double,
        pressureArea: Double, mass: Double, maxLift: Double, thrust: Double, dt: Double
    ) {
        guard var gear = undercarriage else { return }
        undercarriage = nil
        defer { undercarriage = gear }
        let aero = spec.aero, plan = gear.plan
        let inFlight = (state.rates - before) / dt
        let speed = simd_length(state.velocity)
        let normal = state.attitude.inverse.act(gear.ground?.normal ?? Bearing.up)
        let pitch = asin(simd_dot(BodyAxis.forward, normal).clamped(-1, 1)), bank = asin((-normal.x).clamped(-1, 1))
        let frequency = (aero.pitchFrequency * ias / 150).clamped(0, 7)
        let stiffness = frequency * frequency
        // The slipstream works on elevator and rudder long before the airspeed does.
        let wash = gear.hasPropeller ? thrust / mass : 0
        var onGround = Vec3.zero
        var spin = reaction.spin
        // Main wheels ahead of the centre of gravity throw the nose up when they strike, and the aircraft back into the air.
        // The helping hand takes most of that away.
        if stallLimiter, plan.isTailWheel, spin.x > 0 { spin.x *= 1 - 0.7 * smoothstep(ias / plan.liftOffSpeed, edge0: 0.3, edge1: 0.6) }

        // Pitch.
        let stallAlpha = maxLift / aero.liftSlope
        let tailPower = 0.45 * pressureArea * aero.wingArea / aero.span / mass
        let slow = 1 - smoothstep(ias / plan.liftOffSpeed, edge0: 0.5, edge1: 1)
        let authority = (tailPower + 1.2 * wash * slow) / gear.inertia.x * impairment.controls
        let stick = input.pitch.clamped(-1, 1)
        if stallLimiter {
            let wanted = restingPitch(stick, plan: plan, stallAlpha: stallAlpha, ias: ias, pressureArea: pressureArea, mass: mass)
            let rate = (2.5 * (wanted - pitch)).clamped(-0.10, 0.14)
            onGround.x = (6 * (rate - before.x) - spin.x).clamped(-authority, authority)
        } else {
            // Nobody stops the pilot from lifting the nose too far, or from putting it into the grass.
            let neutral = plan.isTailWheel ? 4.0.radians : 0
            let reach = stick > 0 ? max(1.05 * stallAlpha - landingCamber - neutral, 0) : 10.0.radians
            let rate = (2 * (neutral + stick * reach - (alpha - landingCamber))).clamped(-0.3, 0.3)
            onGround.x = (5 * (rate - before.x)).clamped(-authority, authority)
        }

        // Yaw.
        let nose = state.attitude.act(BodyAxis.forward)
        if stallLimiter {
            onGround.y = (5 * (wantedTurn(input, gear, speed: speed) - before.y) - spin.y).clamped(-2, 2)
        } else {
            // The propeller pulls the nose to the left, and the rudder in its wash has to hold it. The fin stands in the same
            // wash and slows every turn.
            let rudder = -input.yaw.clamped(-1, 1) * impairment.controls
            onGround.y = stiffness * (rudder * 12.0.radians - beta) - 1.8 * frequency * before.y
                + wash * (0.20 + 0.5 * rudder - 1.5 * before.y) / gear.inertia.y
        }
        if abs(input.yaw) >= 0.03 || gear.heldHeading == nil { gear.heldHeading = heading(toKeep: atan2(nose.x, -nose.z), over: gear.ground) }

        // Roll. With help the wings are kept level, whichever way the stick leans.
        let roll = stallLimiter ? -1.5 * bank * smoothstep(speed, edge0: 10, edge1: 30)
            : input.roll.clamped(-1, 1) * impairment.controls * aero.rollRateByIAS(ias).radians
        onGround.z = (-roll - before.z) * min(1 / dt, 1 / 0.18)

        state.rates = before + (inFlight + (onGround - inFlight) * gear.footing + spin) * dt
    }

    /// The pitch the helping hand holds on the ground, rad.
    private func restingPitch(
        _ stick: Double, plan: GearPlan, stallAlpha: Double, ias: Double, pressureArea: Double, mass: Double
    ) -> Double {
        let camber = landingCamber
        let standing = plan.standingPitch
        // Not so far back that the wing lifts the aircraft off again after a landing.
        let heavy = max(0.6 * mass * standardGravity / max(pressureArea, 1) / spec.aero.liftSlope - camber, 0)
        var neutral = min(standing, heavy)
        let highest: Double
        if plan.isTailWheel {
            let isRunning = smoothstep(ias / plan.liftOffSpeed, edge0: 0.35, edge1: 0.60) * smoothstep(state.power, edge0: 0.35, edge1: 0.60)
            neutral = lerp(neutral, 4.5.radians, isRunning)
            highest = standing
        } else {
            highest = min(plan.strikePitch - 2.0.radians, 0.92 * stallAlpha - camber, 14.0.radians)
        }
        return stick >= 0 ? lerp(neutral, max(highest, neutral), stick) : lerp(neutral, min(neutral, 0), -stick)
    }

    /// Along the runway for an aircraft that is on it and nearly lined up, otherwise where the nose points.
    private func heading(toKeep nose: Double, over ground: GroundPatch?) -> Double {
        guard let field = ground?.field, field.isRunway(x: state.position.x, z: state.position.z) else { return nose }
        for runway in [field.heading, field.heading + .pi] where abs(remainder(nose - runway, 2 * .pi)) < 10.0.radians { return runway }
        return nose
    }
}
