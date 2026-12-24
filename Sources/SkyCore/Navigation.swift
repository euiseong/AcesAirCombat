import Foundation
import simd

/// Peaceful flying: getting to a place, and holding a place beside another aircraft.
extension OwnShip {
    /// Bends the flight path gently onto a heading and a slope: no more bank and no more bumps than the crew would like.
    /// The two are steered apart. The shortest way round to a place far behind and below leads through the ground.
    /// - Parameter urgency: 0...1, for getting out of a steep dive before being gentle again
    func easyTurn(onto wantedHeading: Vec3, slope: Double, maxBank: Double, gain: Double = 0.5, urgency: Double = 0) -> Vec3 {
        let right = Bearing.right(of: heading)
        let upward = Bearing.up - course * course.y
        let lift = (speed * gain * (slope - climbAngle)).clamped(-0.3 * standardGravity, lerp(0.35, 2.5, urgency) * standardGravity)
        var off = atan2(simd_dot(wantedHeading, right), simd_dot(wantedHeading, heading))
        // Straight behind: any way round will do, so carry on the way the wings are banked.
        if abs(off) > 2.8 { off = simd_dot(up, right) >= 0 ? abs(off) : -abs(off) }
        // The bank follows from both parts of the lift, so with less of it upward less may go sideways.
        let sideLimit = tan(maxBank) * max(0, standardGravity * cos(climbAngle) + lift)
        let side = (speed * gain * off).clamped(-sideLimit, sideLimit)
        return right * side + upward / max(simd_length(upward), 1e-6) * lift
    }

    /// Flies toward a place, climbing or descending to its height on the way, and above or round the hills between.
    func navigate(
        to place: Vec3, over ground: GroundWatch, speed wanted: Double, maxBank: Double, climbLimit: Double = 8.0.radians
    ) -> FlightGoal {
        let offset = place - position
        let level = Vec3(offset.x, 0, offset.z)
        // Settle on the height over some seconds instead of diving at it.
        let run = max(simd_length(level), speed * 12)
        // Close to the stall, height has to wait.
        let climb = wanted > 0 ? smoothstep(speed, edge0: 1.25 * stallSpeed, edge1: 1.6 * stallSpeed) * climbLimit : 0
        let slope = max(atan2(offset.y, run), ground.safeSlope).clamped(-climbLimit, climb)

        let urgency = smoothstep(slope - climbAngle, edge0: 0.2, edge1: 0.6)
        var goal = FlightGoal()
        goal.turn = easyTurn(onto: ground.wayRound ?? level.horizontal ?? heading, slope: slope,
                             maxBank: maxBank, gain: lerp(0.5, 1.5, urgency), urgency: urgency)
        goal.maxLoad = lerp(max(1.4, 1.15 / cos(maxBank)), 3.5, urgency)
        goal.throttle = throttle(forSpeed: wanted, gain: 0.12)
        goal.staysUpright = true
        return goal
    }
}

extension BattleView {
    /// A gentle push away from friends who fly alongside too closely, or will in a few seconds, m/s^2.
    /// Two wingmen on their way to the same leader drift together without ever being on a collision course.
    func elbowRoom(for id: CombatantID, _ me: OwnShip) -> Vec3 {
        var push = Vec3.zero
        for other in combatants.indices where other != id && combatants[other].side == combatants[id].side
            && combatants[other].status == .flying {
            let offset = me.position - combatants[other].position, drift = me.velocity - combatants[other].velocity
            let nearest = (-simd_dot(offset, drift) / max(simd_length_squared(drift), 1)).clamped(0, 4)
            let away = offset + drift * nearest, distance = simd_length(away)
            let room = max(60, 1.4 * (combatants[id].spec.aero.span + combatants[other].spec.aero.span))
            if distance < room && distance > 1 { push += away / distance * (8 * (1 - distance / room)) }
        }
        return push - me.course * simd_dot(push, me.course)
    }
}

/// Holds a place on another aircraft's wing.
struct StationKeeper: Sendable {
    private var lastVelocity: Vec3?
    private var lead = Vec3.zero      // the leader's acceleration, smoothed, m/s^2

    /// - Parameter slot: metres from the leader, x right, y up, z behind, in the leader's heading frame
    mutating func goal(
        _ me: OwnShip, leaderPosition: Vec3, leaderVelocity: Vec3, slot: Vec3, topSpeed: Double, dt: Double
    ) -> FlightGoal {
        if let lastVelocity {
            lead += ((leaderVelocity - lastVelocity) / dt - lead) * min(1, dt / 0.5)
        }
        lastVelocity = leaderVelocity

        let forward = leaderVelocity / max(simd_length(leaderVelocity), 1)
        let right = Bearing.right(of: forward.horizontal ?? me.heading)
        let arm = right * slot.x + simd_cross(right, forward) * slot.y - forward * slot.z
        // In a turn the outside man flies faster and the inside man slower.
        let spin = simd_cross(leaderVelocity, lead) / max(simd_length_squared(leaderVelocity), 1)
        let slotVelocity = leaderVelocity + simd_cross(spin, arm)

        let error = leaderPosition + arm - me.position
        let distance = simd_length(error)
        // Close in fast from far away, but no faster than can be braked off again. From behind only the
        // drag brakes, and a propeller aircraft with the throttle closed has little of it.
        let braking = simd_dot(error, forward) > 0.5 * distance ? 0.5 : 1.5
        let closing = min(0.25 * distance, (2 * braking * distance).squareRoot(), 80)
        let wanted = slotVelocity + error / max(distance, 1) * closing

        var goal = FlightGoal()
        if Bearing.angle(me.course, wanted) > 0.5 || distance > 1_500 {
            goal.turn = me.turn(toward: wanted, gain: 1)
            goal.maxLoad = min(4, me.maxLoad * 0.7)
        } else {
            let change = (wanted - me.velocity) * 0.8 + lead
            goal.turn = change - me.course * simd_dot(me.course, change)
            goal.maxLoad = min(4, me.maxLoad * 0.8)
        }
        goal.staysUpright = true
        let speed = max(min(simd_dot(wanted, me.course), topSpeed), 1.3 * me.stallSpeed)
        goal.throttle = me.throttle(forSpeed: speed, gain: 0.4)
        goal.airbrake = me.speed > speed + 15
        return goal
    }
}
