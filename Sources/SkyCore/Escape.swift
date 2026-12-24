import Foundation
import simd

/// A way out for an aircraft in trouble near the ground: where to turn and how hard to pull, climbing as well as it can.
/// It is flown in thought first, on a copy of the aircraft itself, so what it promises is what the aircraft will do.
struct Escape: Sendable {
    /// Over the ground.
    let heading: Vec3
    /// 0 no harder than the engine can hold ... 1 all that the wing, the airframe and the stall limiter allow.
    let haste: Double

    func goal(_ me: OwnShip) -> FlightGoal {
        var goal = FlightGoal()
        // Speed beyond what a good climb needs is spent on height, and some is gained first when there is too little.
        let climb = (me.steadyClimb + 0.9 * (me.speed / (1.35 * me.stallSpeed) - 1)).clamped(0, 50.0.radians)
        // Climbing more steeply already: ease off slowly. A push would roll the wings past the vertical.
        let slope = me.speed > 1.4 * me.stallSpeed ? max(climb, me.climbAngle - 0.01) : climb
        goal.turn = me.turn(toward: heading * cos(slope) + Bearing.up * sin(slope), gain: 4)
        goal.maxLoad = lerp(min(me.sustainedLoad, me.maxLoad), me.maxLoad, haste)
        // Fast and steep: a slower aircraft pulls out in less height, and its controls bite again.
        let slowsDown = me.climbAngle < -0.35 && me.maxLoad > 5.9 || me.climbAngle < -0.05 && me.isStiff
        goal.throttle = slowsDown ? 0 : 1
        goal.airbrake = slowsDown
        goal.emergencyPower = !slowsDown
        return goal
    }

    /// Least height above the ground on the way, m. Stops counting once it is below `enough`.
    func clearance(from flight: FlightModel, hands: Hands, over terrain: any TerrainSource, stoppingBelow enough: Double) -> Double {
        var flight = flight, hands = hands, lowest = Double.infinity, input = ControlInput()
        // It touches nothing on the way, and flies the same without its wheels.
        flight.undercarriage = nil
        let flaps = flight.state.flaps
        let speed = max(simd_length(flight.state.velocity), 50)
        let horizon = (6_000 / speed).clamped(16, 45)
        var time = 0.0
        while time < horizon {
            // The first seconds decide, and the wings may still be rolling.
            let step = time < 5 ? 1.0 / 60 : 1.0 / 30, me = OwnShip(flight)
            input = hands.move(toward: me.controls(for: goal(me)), lag: 0.15, dt: 2 * step)
            input.flaps = flaps
            for _ in 0..<2 { flight.step(input, dt: step) }
            time += 2 * step
            let place = flight.state.position
            lowest = min(lowest, place.y - terrain.height(x: place.x, z: place.z))
            if lowest < enough { return lowest }
        }
        return lowest
    }

    /// Straight ahead first, then further and further to both sides.
    static func all(from heading: Vec3, haste: Double) -> [Escape] {
        let right = Bearing.right(of: heading)
        return [0, 0.35, -0.35, 0.7, -0.7, 1.2, -1.2, 1.8, -1.8, 2.6, -2.6].map { angle in
            Escape(heading: heading * cos(angle) + right * sin(angle), haste: haste)
        }
    }
}

/// Sees to it that the autopilot always has an escape left, and flies the best one before the last is gone.
struct EscapeWatch: Sendable {
    /// The one that has to be flown now.
    private(set) var escape: Escape?

    /// The latest one that would do.
    private var reserve: Escape?
    private var begun = 0.0
    private var turn = 0            // which of the others to think of next
    private var quietUntil = 0.0    // no need to look again before this time

    /// Height to spare, m.
    private static let margin = 100.0
    /// The haste kept for those that are held in reserve. More is left in hand for when it goes wrong.
    private static let calm = 0.5

    mutating func look(_ me: OwnShip, _ flight: FlightModel, hands: Hands, terrain: any TerrainSource, time: Double) {
        func clearance(_ escape: Escape, below enough: Double) -> Double {
            escape.clearance(from: flight, hands: hands, over: terrain, stoppingBelow: enough)
        }
        if let flown = escape {
            let calmer = Escape(heading: flown.heading, haste: Self.calm)
            if time > begun + 0.6, me.velocity.y > -1, clearance(calmer, below: Self.margin + 40) >= Self.margin + 40 {
                (escape, reserve) = (nil, calmer)
                return
            }
            // Another one now and then: hills come into view that were too far away before.
            let promise = clearance(flown, below: 0), others = Escape.all(from: me.heading, haste: 1)
            guard promise < Self.margin else { return }
            for _ in 0..<2 {
                turn = (turn + 1) % others.count
                if clearance(others[turn], below: promise + 25) >= promise + 25 { escape = others[turn] }
            }
            return
        }
        if time < quietUntil || Self.isHigh(me, over: terrain) { return }
        let all = Escape.all(from: me.heading, haste: Self.calm)
        for candidate in [all[0], reserve].compactMap({ $0 }) + all.dropFirst() {
            let room = clearance(candidate, below: Self.margin) - Self.margin
            guard room >= 0 else { continue }
            reserve = candidate
            // With the way ahead clear that lasts a while. A way out to the side may be gone in a second.
            if simd_dot(candidate.heading, me.heading) > 0.9 { quietUntil = time + min(0.5 * room / me.speed, 1) }
            return
        }
        reserve = nil
        escape = Self.best(me, flight, hands: hands, terrain: terrain).escape
        begun = time
    }

    /// High enough not to think about it: three times the height that a pull-out at 4 g takes.
    static func isHigh(_ me: OwnShip, over terrain: any TerrainSource) -> Bool {
        me.position.y - terrain.height(x: me.position.x, z: me.position.z) > 2_500 + me.speed * max(0, -me.velocity.y) / 20
    }

    /// The one that keeps furthest away from the ground, or the first that keeps far enough.
    static func best(_ me: OwnShip, _ flight: FlightModel, hands: Hands, terrain: any TerrainSource) -> (escape: Escape, clearance: Double) {
        let all = Escape.all(from: me.heading, haste: 1)
        var best = (escape: all[0], clearance: -Double.infinity)
        for escape in all where best.clearance < margin {
            let clearance = escape.clearance(from: flight, hands: hands, over: terrain, stoppingBelow: best.clearance)
            if clearance > best.clearance { best = (escape, clearance) }
        }
        return best
    }
}
