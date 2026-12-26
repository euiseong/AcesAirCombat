import Foundation
import simd

public struct ControlInput: Sendable {
    public var pitch = 0.0            // -1 push ... +1 pull
    public var roll = 0.0             // -1 left ... +1 right
    public var yaw = 0.0              // -1 left ... +1 right
    public var throttle = 0.0         // 0...1
    public var emergencyPower = false // emergency power or afterburner
    public var flaps = 0.0            // 0...1
    public var gearDown = false
    public var airbrake = false       // and the wheel brakes
    public var dragChute = false      // opens it, or drops it when it is open

    public init() {}
}

public struct FlightState: Sendable {
    public var position: Vec3
    public var velocity: Vec3
    public var attitude: Quat
    public var rates = Vec3.zero      // body frame, rad/s
    public var fuel: Double           // kg
    public var power = 0.0
    public var boost = 0.0
    public var emergencyUsed = 0.0    // s
    public var flaps = 0.0
    public var gear = 0.0
    public var airbrake = 0.0
}

public struct FlightReadout: Sendable {
    public var airspeed = 0.0
    public var indicatedAirspeed = 0.0
    public var mach = 0.0
    public var alpha = 0.0
    public var beta = 0.0
    public var loadFactor = 1.0
    public var separation = 0.0       // 0 attached flow ... 1 fully stalled
    public var wingUse = 0.0          // angle of attack as a share of that at the stall
    public var stickReach = 1.0       // how far the stick still turns the wing: less where the elevator is heavy
    public var thrust = 0.0
    public var drag = 0.0
}

/// What battle damage does to the way an aircraft flies.
/// The default is an intact aircraft and changes nothing at all.
public struct FlightImpairment: Sendable, Equatable {
    public var thrust = 1.0      // fraction of normal thrust
    public var leftLift = 1.0    // fraction of its normal lift that each wing still gives
    public var rightLift = 1.0
    public var controls = 1.0    // fraction of normal stick and rudder authority
    public var dragArea = 0.0    // m^2, torn skin and open holes

    public init() {}
}

/// Forces come from angle of attack, sideslip, Mach number and air density.
/// The stick commands angle of attack and roll rate, and the airframe follows with
/// a lag that grows as dynamic pressure falls. That keeps energy and turn
/// performance honest while staying stable and flyable from a keyboard.
public struct FlightModel: Sendable {
    public let spec: AircraftSpec
    public var state: FlightState
    public private(set) var readout = FlightReadout()

    /// Keeps the stick from pulling past the stall.
    public var stallLimiter = true
    /// For a stick moved by keys. A pilot pulls further at first and eases off as the nose comes up, and is there sooner than
    /// the airframe by itself. A key is only up or down, so this does it. Computer pilots move the stick with care of their own.
    public var leadsStick = false
    /// Off for a tank that never runs dry.
    public var burnsFuel = true
    public var storesMass = 0.0       // kg
    public var storesDragArea = 0.0   // m^2
    public var impairment = FlightImpairment()
    /// Nil for everyone who never comes near the ground on purpose.
    public var undercarriage: Undercarriage?

    public var mass: Double { spec.mass.zeroFuel + state.fuel + storesMass }

    /// Starts in level flight. `heading` is in radians clockwise from north.
    public init(spec: AircraftSpec, position: Vec3, heading: Double, speed: Double, fuelFraction: Double = 1) {
        self.spec = spec
        let attitude = Quat(angle: -heading, axis: BodyAxis.up)
        state = FlightState(
            position: position,
            velocity: attitude.act(BodyAxis.forward) * speed,
            attitude: attitude,
            fuel: spec.mass.fuelCapacity * fuelFraction
        )
        // So that the instruments read correctly before the first step.
        let air = Atmosphere.at(altitude: position.y)
        readout.airspeed = speed
        readout.indicatedAirspeed = speed * air.sigma.squareRoot()
        readout.mach = speed / air.speedOfSound
    }

    public mutating func step(_ input: ControlInput, dt: Double) {
        let aero = spec.aero
        moveSystems(input, dt: dt)

        // Airflow in the body frame.
        let air = Atmosphere.at(altitude: state.position.y)
        let speed = simd_length(state.velocity)
        let toBody = state.attitude.inverse
        let bodyVelocity = toBody.act(state.velocity)
        let flow = speed > 1 ? bodyVelocity / speed : BodyAxis.forward
        let alpha = atan2(-flow.y, -flow.z)
        let beta = asin(flow.x.clamped(-1, 1))
        let mach = speed / air.speedOfSound
        let ias = speed * air.sigma.squareRoot()
        let pressure = 0.5 * air.density * speed * speed
        let pressureArea = pressure * aero.wingArea
        let mass = self.mass

        // Forces.
        let wingAlpha = undercarriage == nil ? alpha : alpha + landingCamber
        let maxLift = aero.usableLift(mach: mach, flaps: state.flaps)
        let (intactLift, separation) = aero.lift(alpha: wingAlpha, maxLift: maxLift)
        var lift = intactLift * ((impairment.leftLift + impairment.rightLift) / 2)
        // A holed wing keeps its drag even though it lifts less.
        var drag = aero.drag(lift: intactLift, mach: mach)
            + separation * 1.2 * sin(alpha) * sin(alpha)
            + 0.6 * beta * beta
            + state.flaps * aero.flapDrag + state.gear * aero.gearDrag + state.airbrake * aero.airbrakeDrag
        drag += (storesDragArea + impairment.dragArea) / aero.wingArea
        if undercarriage != nil { feelGroundEffect(lift: &lift, drag: &drag) }
        let hasFuel = state.fuel > 0
        let fullThrust = hasFuel ? spec.engine.thrust(air: air, speed: speed, power: state.power, boost: state.boost) : 0
        let thrust = fullThrust * impairment.thrust

        let liftAxis = simd_cross(BodyAxis.right, flow)
        let liftLength = simd_length(liftAxis)
        var force = -flow * (drag * pressureArea)
        if liftLength > 1e-6 { force += liftAxis / liftLength * (lift * pressureArea) }
        force += BodyAxis.right * (-0.8 * beta * pressureArea)
        force += BodyAxis.forward * thrust
        let reaction = undercarriage == nil ? nil : touchGround(input, mass: mass, thrust: thrust, dt: dt)
        if let reaction { force += reaction.force }
        let acceleration = force / mass + toBody.act(Vec3(0, -standardGravity, 0))

        // Attitude.
        let turn = speed > 20 ? simd_cross(bodyVelocity, acceleration) / (speed * speed) : .zero
        let before = state.rates
        updateRates(input, alpha: wingAlpha, beta: beta, ias: ias, pressureArea: pressureArea,
                    mass: mass, maxLift: maxLift, separation: separation, turn: turn,
                    wingDrop: rollFromUnevenLift(coefficient: intactLift, speed: speed), dt: dt)
        if let reaction, undercarriage?.footing ?? 0 > 0 {
            steerOnGround(input, from: before, reaction: reaction, alpha: wingAlpha, beta: beta, ias: ias, pressureArea: pressureArea,
                          mass: mass, maxLift: maxLift, thrust: thrust, dt: dt)
        }

        state.velocity += state.attitude.act(acceleration) * dt
        state.position += state.velocity * dt
        state.attitude = state.attitude.rotated(byBodyRates: state.rates, dt: dt)
        if hasFuel, burnsFuel {
            let flowRate = spec.engine.fuelFlow(air: air, thrust: thrust, power: state.power, boost: state.boost)
            state.fuel = max(0, state.fuel - flowRate * dt)
        }

        readout = FlightReadout(
            airspeed: speed, indicatedAirspeed: ias, mach: mach, alpha: wingAlpha, beta: beta,
            loadFactor: force.y / (mass * standardGravity), separation: separation,
            wingUse: wingAlpha * aero.liftSlope / max(maxLift, 0.01), stickReach: aero.pitchAuthorityByIAS(ias),
            thrust: thrust, drag: drag * pressureArea
        )
        if undercarriage?.isOnGround == true {
            // The legs take the jolts, not the wings, and a wing at rest is not stalled.
            readout.loadFactor = min(readout.loadFactor, 3)
            readout.separation = 0
        }
    }

    private mutating func moveSystems(_ input: ControlInput, dt: Double) {
        let throttle = input.throttle.clamped(0, 1)
        state.power = approach(state.power, throttle, step: dt / spec.engine.spoolTime)
        let limit = spec.engine.emergencyLimit
        let wantsBoost = input.emergencyPower && state.power > 0.95 && state.emergencyUsed < limit
        state.boost = approach(state.boost, wantsBoost ? 1 : 0, step: dt / 0.8)
        if limit.isFinite {
            state.emergencyUsed = wantsBoost ? state.emergencyUsed + dt : max(0, state.emergencyUsed - dt / 2)
        }
        state.flaps = approach(state.flaps, input.flaps.clamped(0, 1), step: dt / 3)
        moveGear(input, dt: dt)
        state.airbrake = approach(state.airbrake, input.airbrake ? 1 : 0, step: dt / 1.5)
    }

    private mutating func updateRates(
        _ input: ControlInput, alpha: Double, beta: Double, ias: Double, pressureArea: Double,
        mass: Double, maxLift: Double, separation: Double, turn: Vec3, wingDrop: Double, dt: Double
    ) {
        let aero = spec.aero
        let stallAlpha = maxLift / aero.liftSlope
        let liftForOneG = mass * standardGravity / max(pressureArea, 1)
        let authority = aero.pitchAuthorityByIAS(ias)

        // Hands off, the aircraft is trimmed for 1 g.
        let trim = min(liftForOneG, 0.6 * maxLift) / aero.liftSlope
        let pullLimit = min(aero.maxG * liftForOneG / aero.liftSlope, stallAlpha * (stallLimiter ? 0.98 : 1.15))
        let pushLimit = max(aero.minG * liftForOneG / aero.liftSlope, -0.7 * stallAlpha)
        let pitch = input.pitch.clamped(-1, 1) * impairment.controls
        let reach = easedReach(pitch >= 0 ? max(0, pullLimit - trim) : max(0, trim - pushLimit), pulls: pitch >= 0, trim: trim,
                               level: liftForOneG / aero.liftSlope)
        let targetAlpha = trim + pitch * reach * authority

        let rollInput = input.roll.clamped(-1, 1) * impairment.controls
        let stallFraction = (alpha / stallAlpha).clamped(0, 1)
        let targetBeta = -input.yaw.clamped(-1, 1) * impairment.controls * 8.0.radians + aero.adverseYaw * rollInput * stallFraction * stallFraction

        // Proportional to airspeed.
        let frequency = ((leadsStick ? 1.6 : 1) * aero.pitchFrequency * ias / 150).clamped(0.05, 7)
        let damping = (leadsStick ? 1.7 : 1.8) * frequency
        let stiffness = frequency * frequency
        state.rates.x += (stiffness * (targetAlpha - alpha) - damping * (state.rates.x - turn.x)) * dt
        state.rates.y += (stiffness * (targetBeta - beta) - damping * (state.rates.y - turn.y)) * dt

        // A stalled wing answers the stick poorly and drops toward the slip.
        var targetRoll = easedRoll(rollInput * aero.rollRateByIAS(ias).radians * (1 - 0.7 * separation))
        targetRoll += separation * 1.2 * (beta >= 0 ? -1 : 1)
        targetRoll += wingDrop
        // Damaged controls answer late as well as weakly.
        let rollLag = 0.18 / max(impairment.controls, 0.3)
        state.rates.z += (-targetRoll - state.rates.z) * min(1, dt / rollLag)
    }

    /// Steady roll rate, rad/s and positive to the right, when one wing lifts less than the other.
    ///
    /// Each wing's lift acts about 0.42 of the way out, so the rolling moment coefficient is
    /// CL * difference / 2 * 0.21. The wing's own damping, about 0.45 per unit of pb/2V, balances it.
    func rollFromUnevenLift(coefficient: Double, speed: Double) -> Double {
        let difference = impairment.leftLift - impairment.rightLift
        guard difference != 0 else { return 0 }
        let helixAngle = coefficient * difference / 2 * 0.21 / 0.45
        return helixAngle * 2 * speed / spec.aero.span
    }
}

extension AeroSpec {
    func usableLift(mach: Double, flaps: Double) -> Double {
        maxLift * maxLiftByMach(mach) + flaps * flapLift
    }

    func lift(alpha: Double, maxLift: Double) -> (coefficient: Double, separation: Double) {
        let magnitude = abs(alpha)
        let stall = maxLift / liftSlope
        let separation = smoothstep(magnitude, edge0: stall, edge1: stall + 20.0.radians)
        let attached = min(liftSlope * magnitude, maxLift)
        let coefficient = lerp(attached, 1.1 * sin(2 * magnitude), separation)
        return (alpha < 0 ? -coefficient : coefficient, separation)
    }

    func drag(lift: Double, mach: Double) -> Double {
        zeroLiftDrag + waveDragByMach(mach) + inducedDragFactor * lift * lift
    }
}
