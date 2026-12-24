import Foundation
import simd

extension SIMD3 where Scalar == Double {
    /// Direction over the ground, or nil when pointing almost straight up or down.
    var horizontal: Vec3? {
        let flat = Vec3(x, 0, z)
        let length = simd_length(flat)
        return length > 0.05 * simd_length(self) && length > 1e-6 ? flat / length : nil
    }
}

enum Bearing {
    static let up = Vec3(0, 1, 0)

    /// Angle between two directions, rad.
    static func angle(_ a: Vec3, _ b: Vec3) -> Double {
        let lengths = simd_length(a) * simd_length(b)
        return lengths > 1e-9 ? acos((simd_dot(a, b) / lengths).clamped(-1, 1)) : 0
    }

    /// To the right of a horizontal direction.
    static func right(of heading: Vec3) -> Vec3 { Vec3(-heading.z, 0, heading.x) }
}

/// What a pilot reads from the instruments and feels in the seat.
struct OwnShip {
    let position: Vec3
    let velocity: Vec3
    let attitude: Quat
    let speed: Double
    /// Unit vector along the flight path.
    let course: Vec3
    let nose: Vec3
    let up: Vec3
    let mass: Double
    let indicatedSpeed: Double
    /// Hardest pull the wing and the airframe allow right now, g.
    let maxLoad: Double
    /// Lift felt right now, g.
    let load: Double
    /// Load factor that thrust can hold at this speed and height, g.
    let sustainedLoad: Double
    /// Climb that full power can hold at this speed, rad.
    let steadyClimb: Double
    /// 1 g stall speed here, m/s.
    let stallSpeed: Double
    let isStalled: Bool
    /// Too fast for the controls to bite fully.
    let isStiff: Bool
    let fullThrust: Double
    let drag: Double
    let emergencyLeft: Double         // s
    /// Seconds until a change of throttle shows, roughly.
    let throttleLag: Double
    let fuelFraction: Double
    private let rollRate: Double          // rad/s to the right, present
    private let maxRollRate: Double       // rad/s at full stick
    private let wingDrop: Double          // rad/s to the right for each g, from uneven damage to the wings
    // The stick commands angle of attack between these limits.
    private let trimAlpha: Double
    private let alphaPerG: Double
    private let pullReach: Double
    private let pushReach: Double

    init(_ flight: FlightModel) {
        let state = flight.state
        let aero = flight.spec.aero
        let air = Atmosphere.at(altitude: state.position.y)
        position = state.position
        velocity = state.velocity
        attitude = state.attitude
        speed = max(simd_length(velocity), 1)
        nose = attitude.act(BodyAxis.forward)
        up = attitude.act(BodyAxis.up)
        course = simd_length(velocity) > 1 ? velocity / speed : nose
        mass = flight.mass
        indicatedSpeed = speed * air.sigma.squareRoot()

        let mach = speed / air.speedOfSound
        let pressureArea = 0.5 * air.density * speed * speed * aero.wingArea
        let maxLift = aero.usableLift(mach: mach, flaps: state.flaps)
        // Holes in the wings, a sick engine and slack cables are felt at once.
        let harm = flight.impairment
        let intactLiftForOneG = mass * standardGravity / max(pressureArea, 1)
        let liftForOneG = intactLiftForOneG / max((harm.leftLift + harm.rightLift) / 2, 0.1)
        let authority = aero.pitchAuthorityByIAS(indicatedSpeed) * harm.controls
        let stallAlpha = maxLift / aero.liftSlope
        alphaPerG = liftForOneG / aero.liftSlope
        // The trim and the stops of the stick are the same as on an aircraft without damage.
        let stopPerG = intactLiftForOneG / aero.liftSlope
        trimAlpha = min(intactLiftForOneG, 0.6 * maxLift) / aero.liftSlope
        pullReach = flight.easedReach(max(0, min(aero.maxG * stopPerG, 0.98 * stallAlpha) - trimAlpha), pulls: true, trim: trimAlpha, level: stopPerG) * authority
        pushReach = flight.easedReach(max(0, trimAlpha - max(aero.minG * stopPerG, -0.7 * stallAlpha)), pulls: false, trim: trimAlpha, level: stopPerG) * authority
        maxRollRate = max(aero.rollRateByIAS(indicatedSpeed).radians * harm.controls, 0.1)
        wingDrop = flight.rollFromUnevenLift(coefficient: liftForOneG, speed: speed)
        // With one wing torn, pull no harder than the ailerons can hold level.
        let evenLoad = max(0.7 * maxRollRate / max(abs(wingDrop), 1e-6), 1.5)
        maxLoad = min((trimAlpha + pullReach) / alphaPerG, evenLoad)
        stallSpeed = speed * (liftForOneG / (aero.maxLift * 0.97)).squareRoot()
        load = flight.readout.loadFactor
        isStalled = flight.readout.separation > 0.15
        isStiff = authority < 0.85 * harm.controls

        fullThrust = state.fuel > 0 ? flight.spec.engine.thrust(air: air, speed: speed, power: 1, boost: 0) * harm.thrust : 0
        drag = flight.readout.drag
        let spare = fullThrust / max(pressureArea, 1) - aero.drag(lift: 0, mach: mach)
        let sustainedLift = min((max(0, spare) / aero.inducedDragFactor).squareRoot(), maxLift)
        sustainedLoad = sustainedLift / liftForOneG
        let levelDrag = (aero.drag(lift: liftForOneG, mach: mach) + harm.dragArea / aero.wingArea) * pressureArea
        steadyClimb = asin(((fullThrust - levelDrag) / (mass * standardGravity)).clamped(0, 0.5))

        emergencyLeft = flight.spec.engine.emergencyLimit - state.emergencyUsed
        throttleLag = 0.4 * flight.spec.engine.spoolTime
        fuelFraction = state.fuel / max(flight.spec.mass.fuelCapacity, 1)
        rollRate = -state.rates.z
    }

    /// Flight path angle above the horizon, rad.
    var climbAngle: Double { asin(course.y.clamped(-1, 1)) }

    /// Height plus speed, both as height, m.
    var energyHeight: Double { position.y + speed * speed / (2 * standardGravity) }

    /// The heading over the ground. Going straight up or down, the one the canopy faces.
    var heading: Vec3 { course.horizontal ?? up.horizontal ?? Vec3(0, 0, -1) }

    /// Seconds to roll until the canopy points along `direction`.
    func timeToRoll(toward direction: Vec3) -> Double {
        let body = attitude.inverse.act(direction)
        return abs(atan2(body.x, body.y)) / (0.75 * maxRollRate)
    }

    // MARK: Flying a goal

    /// Stick and throttle that bend the flight path as the goal asks, inside the aircraft's limits.
    func controls(for goal: FlightGoal) -> ControlInput {
        var input = ControlInput()
        input.throttle = goal.throttle
        input.emergencyPower = goal.emergencyPower
        input.flaps = goal.flaps
        input.airbrake = goal.airbrake
        input.yaw = goal.yaw

        let lift = wantedLift(for: goal)
        let body = attitude.inverse.act(lift)
        var load = (body.x * body.x + body.y * body.y).squareRoot() / standardGravity
        var rollError = atan2(body.x, body.y)
        // A light push is quicker than rolling upside down to pull. Already upside down, roll out of it.
        if abs(rollError) > 1.9 && load < 0.7 && up.y > -0.1 {
            rollError += rollError > 0 ? -.pi : .pi
            load = -load
        }
        // With next to no lift wanted its direction means little, so do not chase it.
        let steadiness = smoothstep(abs(load), edge0: 0.05, edge1: 0.5)
        load *= max(0, cos(rollError))
        input.roll = ((3.8 * rollError * steadiness - 0.25 * rollRate - wingDrop * load) / maxRollRate).clamped(-1, 1)
        input.pitch = stick(forLoad: load)
        return input
    }

    /// Lift acceleration in the world frame: enough to carry the weight, plus the turn, within the load limit.
    private func wantedLift(for goal: FlightGoal) -> Vec3 {
        let carrying = (Bearing.up - course * course.y) * standardGravity
        var lift = carrying + goal.turn
        let limit = min(goal.maxLoad, maxLoad) * standardGravity
        if simd_length_squared(lift) > limit * limit {
            // Keep what carries the weight and cut the turn.
            let a = simd_length_squared(goal.turn)
            let b = simd_dot(goal.turn, carrying)
            let c = simd_length_squared(carrying) - limit * limit
            if c < 0 {
                lift = carrying + goal.turn * ((-b + (b * b - a * c).squareRoot()) / a)
            } else {
                lift *= limit / simd_length(lift)
            }
        }
        if goal.staysUpright {
            let upward = carrying / max(simd_length(carrying), 1e-6)
            let missing = 0.4 * standardGravity - simd_dot(lift, upward)
            if missing > 0 { lift += upward * missing }
        }
        return lift
    }

    private func stick(forLoad load: Double) -> Double {
        let change = load * alphaPerG - trimAlpha
        return (change / max(change > 0 ? pullReach : pushReach, 1e-4)).clamped(-1, 1)
    }

    // MARK: Building goals

    /// Sideways acceleration that swings the flight path toward a direction.
    func turn(toward direction: Vec3, gain: Double = 1.6) -> Vec3 {
        let off = Bearing.angle(course, direction)
        guard off > 1e-4 else { return .zero }
        var side = direction - course * simd_dot(course, direction)
        // Straight behind: any way round will do, so carry on the way the wings are banked.
        if simd_length(side) < 0.05 && off > 1 {
            let right = Bearing.right(of: heading)
            side = simd_dot(up, right) >= 0 ? right : -right
            side -= course * simd_dot(course, side)
        }
        return simd_normalize(side) * (speed * gain * off)
    }

    /// Sideways acceleration that puts the nose, not the flight path, on a direction that is itself
    /// turning at `rate` (rad/s, world frame).
    func turn(noseToward direction: Vec3, rate: Vec3, gain: Double) -> Vec3 {
        let error = direction - nose * simd_dot(nose, direction)
        let wanted = simd_cross(rate, course) + error * gain
        return (wanted - course * simd_dot(course, wanted)) * speed
    }

    /// Throttle to reach and hold a speed on the present flight path. Above 1 when full power is not enough.
    func throttle(forSpeed wanted: Double, gain: Double = 0.25) -> Double {
        let needed = drag + mass * (standardGravity * course.y + gain * (wanted - speed))
        return max(0, needed / max(fullThrust, 1))
    }
}

/// What a pilot wants from the aircraft at this moment.
struct FlightGoal {
    /// Sideways acceleration of the flight path in the world frame, m/s^2. Level flight is zero.
    var turn = Vec3.zero
    var maxLoad = 4.0            // g
    var throttle = 1.0
    var emergencyPower = false
    var flaps = 0.0
    var airbrake = false
    var yaw = 0.0
    var staysUpright = false
}

/// The pilot's hands: they follow the wish with a small lag.
struct Hands: Sendable {
    private var pitch = 0.0
    private var roll = 0.0

    mutating func move(toward wanted: ControlInput, lag: Double, dt: Double) -> ControlInput {
        let share = min(1, dt / max(lag, dt))
        pitch += (wanted.pitch - pitch) * share
        roll += (wanted.roll - roll) * share
        var input = wanted
        input.pitch = pitch
        input.roll = roll
        return input
    }
}

extension Damage {
    /// Time to leave, whatever the height.
    var isBreakingUp: Bool { min(structure, controls, leftWing, rightWing) < 0.08 }
}

/// What pilots know about an aircraft type from handbooks and recognition training.
struct FightingQualities: Sendable {
    let topSpeed: Double
    let climbRate: Double
    let sustainedTurn: Double         // deg/s
    let sustainedTurnSpeed: Double
    /// Fastest speed at which the engine still holds nine tenths of the best turn.
    /// Fighting there costs little in the turn and leaves speed to spare.
    let fightingSpeed: Double

    init(spec: AircraftSpec, altitude: Double) {
        let performance = Performance(spec: spec, altitude: altitude)
        let sustained = performance.bestSustainedTurn
        topSpeed = performance.maxLevelSpeed.isFinite ? performance.maxLevelSpeed : 150
        climbRate = performance.bestClimbRate.isFinite ? performance.bestClimbRate : 5
        sustainedTurn = sustained.rate > 0 ? sustained.rate : 5
        sustainedTurnSpeed = sustained.speed > 0 ? sustained.speed : topSpeed * 0.6

        let air = Atmosphere.at(altitude: altitude)
        let aero = spec.aero
        let weight = spec.mass.combat * standardGravity
        var fastest = sustainedTurnSpeed
        for speed in stride(from: sustainedTurnSpeed, to: topSpeed, by: 2) {
            let mach = speed / air.speedOfSound
            let pressureArea = 0.5 * air.density * speed * speed * aero.wingArea
            let thrust = spec.engine.thrust(air: air, speed: speed, power: 1, boost: 0)
            let spare = max(0, thrust / pressureArea - aero.drag(lift: 0, mach: mach))
            let lift = min((spare / aero.inducedDragFactor).squareRoot(), aero.usableLift(mach: mach, flaps: 0))
            let load = min(lift * pressureArea / weight, aero.maxG)
            let rate = load > 1 ? (standardGravity * (load * load - 1).squareRoot() / speed).degrees : 0
            if rate >= 0.9 * sustainedTurn { fastest = speed }
        }
        fightingSpeed = fastest
    }
}

/// Watches the ground ahead. It asks one question again and again: if I started to pull out now,
/// would I clear the ground? When the answer gets close to no, it takes over until it is safe.
struct GroundWatch: Sendable {
    private(set) var isRecovering = false
    /// Highest ground under the aircraft and along the next few seconds of its path, m.
    private(set) var groundAhead = 0.0
    /// The flattest path that stays well above everything further ahead, rad above the horizon.
    private(set) var safeSlope = -Double.pi / 2
    /// Where to turn when the ground ahead rises faster than the aircraft can climb.
    private(set) var wayRound: Vec3?
    private var recoverUntil = 0.0
    private var side = 0.0            // -1 climbs away to the left, 0 straight ahead, +1 right

    private static let turnBank = 50.0.radians

    /// - Parameter margin: height to spare at the lowest point of the pull-out, m
    mutating func look(_ me: OwnShip, spec: AircraftSpec, terrain: any TerrainSource, time: Double, margin: Double) {
        groundAhead = -.infinity
        for seconds in [0.0, 1.5, 3, 6] {
            let place = me.position + me.velocity * seconds
            groundAhead = max(groundAhead, terrain.height(x: place.x, z: place.z))
        }

        // A little to both sides as well, because the next turn is never far away.
        safeSlope = [0, 0.35, -0.35].reduce(-Double.pi / 2) { steepest, angle in
            max(steepest, slopeToClear(me, along: me.heading * cos(angle) + Bearing.right(of: me.heading) * sin(angle), terrain: terrain))
        }
        wayRound = nil
        // Being above the crest already is no reason to turn away from it.
        if safeSlope > max(me.steadyClimb, 0.02) { wayRound = findWayRound(me, terrain: terrain) }

        // Far above everything: skip the full look. The bound is a pull-out at 3 g from the present dive.
        let sink = max(0, -me.velocity.y)
        let radius = me.speed * me.speed / (2 * standardGravity)
        let worstLoss = radius * (1 - cos(min(0, me.climbAngle))) 
            + (3 + me.timeToRoll(toward: Bearing.up)) * sink + 2 * me.speed + 200
        if me.position.y - groundAhead > worstLoss {
            isRecovering = false
            return
        }

        let straight = lowestClearance(me, spec: spec, terrain: terrain, side: 0)
        if isRecovering {
            let climbing = me.velocity.y > -1
            if time >= recoverUntil && climbing && straight > margin + 30 { isRecovering = false; return }
        }
        guard straight < margin || isRecovering else { return }
        if !isRecovering || straight < margin {
            // When to pull out is judged with caution, which way as it will really go. Otherwise stiff ailerons
            // make levelling the wings look hopeless, and the pilot stays in the turn he is in.
            let ahead = lowestClearance(me, spec: spec, terrain: terrain, side: 0, pullsWhileRolling: true)
            let left = lowestClearance(me, spec: spec, terrain: terrain, side: -1, pullsWhileRolling: true)
            let right = lowestClearance(me, spec: spec, terrain: terrain, side: 1, pullsWhileRolling: true)
            let best = max(left, right)
            // Stick with a choice once made unless another is clearly better.
            let current = !isRecovering || side == 0 ? ahead : (side < 0 ? left : right)
            if !isRecovering { side = 0 }
            if best > current + 25 { side = left > right ? -1 : 1 } else if ahead > current + 25 { side = 0 }
        }
        if !isRecovering { recoverUntil = time + 0.6 }
        isRecovering = true
    }

    /// Height above the ground that peaceful flying keeps, m.
    static let cruiseClearance = 250.0

    private func slopeToClear(_ me: OwnShip, along heading: Vec3, terrain: any TerrainSource) -> Double {
        var steepest = -Double.pi / 2
        for seconds in stride(from: 3.0, through: 45, by: 3) {
            let away = me.speed * seconds
            let ground = terrain.height(x: me.position.x + heading.x * away, z: me.position.z + heading.z * away)
            steepest = max(steepest, atan2(ground + Self.cruiseClearance - me.position.y, away))
        }
        return steepest
    }

    /// The nearest heading, right or left, that the aircraft can outclimb. Failing that, the least bad one.
    private func findWayRound(_ me: OwnShip, terrain: any TerrainSource) -> Vec3 {
        let right = Bearing.right(of: me.heading)
        var best = (slope: Double.infinity, heading: me.heading)
        for angle in [0.4, -0.4, 0.8, -0.8, 1.3, -1.3, 1.9, -1.9, 2.6, -2.6] {
            let heading = me.heading * cos(angle) + right * sin(angle)
            let slope = slopeToClear(me, along: heading, terrain: terrain)
            if slope < best.slope { best = (slope, heading) }
            if slope <= me.steadyClimb { break }
        }
        return best.heading
    }

    /// Climb angle at which to get away from the ground, rad. Speed in hand can be spent on a steeper one.
    private func climbAway(_ me: OwnShip, speed: Double, side: Double) -> Double {
        guard speed > 1.4 * me.stallSpeed else { return min(6.0.radians, me.steadyClimb) }
        let steep = lerp(30, 55, smoothstep(speed / me.stallSpeed, edge0: 2.5, edge1: 4)).radians
        return side == 0 ? steep : 0.6 * steep
    }

    /// Flies the pull-out in thought and returns the least height above the ground along the way.
    private func lowestClearance(
        _ me: OwnShip, spec: AircraftSpec, terrain: any TerrainSource, side: Double, pullsWhileRolling: Bool = false
    ) -> Double {
        let bank = side * Self.turnBank
        var direction = me.heading
        var place = me.position
        var speed = me.speed
        var climb = me.climbAngle
        let lifted = Bearing.up * cos(bank) + Bearing.right(of: direction) * sin(bank)
        // Time to notice, to roll, and for the wing to bite.
        let notice = 0.35
        let delay = notice + me.timeToRoll(toward: lifted)
        // How far the wings still have to roll, positive when they are too far to the right.
        let upward = Bearing.up - me.course * me.course.y
        let bankNow = atan2(simd_dot(me.up, Bearing.right(of: direction)), simd_dot(me.up, upward / max(simd_length(upward), 1e-6)))
        let excess = remainder(bankNow - bank, 2 * .pi)
        // The pull of the moment carries on until the hands and the nose follow: round the turn,
        // and downward when banked past the vertical.
        let sideways = me.load * simd_dot(me.up, Bearing.right(of: direction)), downward = min(0, me.load * me.up.y)
        let lossOfIAS = me.indicatedSpeed / me.speed
        let liftPerSpeedSquared = me.maxLoad / (me.speed * me.speed)
        let step = 0.25
        var lowest = Double.infinity
        var time = 0.0
        // Rolling upright can take most of that when the controls are stiff.
        while time < 7 + min(delay, 12) {
            var load = 0.0
            let isStillTurning = time < min(0.45, delay)
            // The pull grows as the wings come round, just as in OwnShip.controls.
            let rollLeft = time >= delay ? 0 : excess * min(1, (delay - time) / (delay - notice))
            let wings = bank + rollLeft
            if time >= delay || (pullsWhileRolling && !isStillTurning) {
                let authority = spec.aero.pitchAuthorityByIAS(speed * lossOfIAS)
                let limit = min(spec.aero.maxG, max(liftPerSpeedSquared * speed * speed, 0.5))
                load = 0.8 * (1 + max(0, limit - 1) * authority) * max(0, cos(rollLeft))
            }
            let target = climbAway(me, speed: speed, side: side)
            if climb >= target && time >= delay {
                climb = max(target, climb - 0.1 * step)
            } else {
                climb += standardGravity * (load * cos(wings) + (isStillTurning ? downward : 0) - cos(climb)) / speed * step
            }
            climb = climb.clamped(-1.55, 1.2)
            let pull = isStillTurning ? sideways : load * sin(wings)
            if pull != 0 {
                let swing = standardGravity * pull / (speed * max(cos(climb), 0.3)) * step
                direction = simd_normalize(direction + Bearing.right(of: direction) * swing)
            }
            // Pulling costs speed. In the steady climb the engine makes up for the drag.
            let braking = load > 0 && climb < target ? 0.3 : 0
            speed = max(speed - standardGravity * (sin(climb) + braking) * step, 1.15 * me.stallSpeed)
            place += (direction * cos(climb) + Bearing.up * sin(climb)) * (speed * step)
            lowest = min(lowest, place.y - terrain.height(x: place.x, z: place.z))
            time += step
        }
        return lowest
    }

    /// The pull-out that `lowestClearance` assumed.
    func recovery(_ me: OwnShip) -> FlightGoal {
        var goal = FlightGoal()
        var climb = climbAway(me, speed: me.speed, side: side)
        // Climbing more steeply already: ease off slowly. A push would cost height, and roll the wings past the vertical.
        if me.speed > 1.4 * me.stallSpeed { climb = max(climb, me.climbAngle - 0.008) }
        if side == 0 {
            goal.turn = me.turn(toward: me.heading * cos(climb) + Bearing.up * sin(climb), gain: 4)
        } else {
            // At a fixed bank, so that the nose comes up as fast as it goes round.
            let upward = Bearing.up - me.course * me.course.y
            let lift = min(me.speed * 4 * (climb - me.climbAngle), (me.maxLoad * cos(Self.turnBank) - cos(me.climbAngle)) * standardGravity)
            goal.turn = upward / max(simd_length(upward), 1e-6) * lift
                + Bearing.right(of: me.heading) * (side * me.maxLoad * sin(Self.turnBank) * standardGravity)
        }
        goal.maxLoad = me.maxLoad
        // Fast and steep: a slower aircraft pulls out in less height, and its controls bite again.
        let slowsDown = me.climbAngle < -0.35 && me.maxLoad > 0.98 * 6 || me.climbAngle < -0.05 && me.isStiff
        goal.throttle = slowsDown ? 0 : 1
        goal.airbrake = slowsDown
        goal.emergencyPower = !slowsDown
        return goal
    }

    /// Flattens a wanted direction so that it leads no deeper than the room below allows.
    func keepingClear(_ direction: Vec3, _ me: OwnShip, margin: Double) -> Vec3 {
        let room = me.position.y - groundAhead - margin
        let steepest = room > 0 ? -asin(min(1, room / (me.speed * 4))) : 0.08
        guard asin(direction.y.clamped(-1, 1)) < steepest else { return direction }
        let level = direction.horizontal ?? me.heading
        return level * cos(steepest) + Bearing.up * sin(steepest)
    }
}
