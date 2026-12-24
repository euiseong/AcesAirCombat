import Foundation
import simd

/// The wheels of an aircraft, and whatever else of it touches the ground. Only the player's has one: computer pilots
/// never land, and without it the flight model knows nothing but air.
public struct Undercarriage: Sendable {
    public enum Skid: Int, CaseIterable, Sendable { case bellyFrontLeft, bellyFrontRight, bellyBackLeft, bellyBackRight, tail, nose, leftTip, rightTip }

    public struct Touchdown: Sendable {
        public let position: Vec3
        public let sink: Double          // m/s
        public let velocity: Vec3
        public let onWheels: Bool
        public let surface: Surface
    }

    enum News: Sendable { case touchdown(Touchdown), collapse, chute(isOpen: Bool) }

    /// Loss of health in one step.
    struct Harm: Sendable, Equatable {
        var structure = 0.0, leftWing = 0.0, rightWing = 0.0
        var stopsEngine = false
    }

    /// One place that can touch the ground, and how far the tyre or the metal is held back there from sliding.
    fileprivate struct Contact: Sendable {
        var load = 0.0                   // N
        var grip = SIMD2<Double>.zero    // m, along and across
        var since: Double                // s without contact
    }

    /// Force and turning of one step, in the body frame.
    struct Reaction {
        var force = Vec3.zero
        var spin = Vec3.zero             // rad/s^2
    }

    public let plan: GearPlan
    /// Below the aircraft at this moment, or nil when it is far away. The battle keeps it up to date.
    public var ground: GroundPatch?
    /// The legs have folded for good.
    public private(set) var isBroken = false
    /// How far the wheel brakes are on, 0...1.
    public private(set) var brakes = 0.0
    /// 0 stowed or gone ... 1 open.
    public private(set) var chute = 0.0
    public private(set) var hasChute: Bool
    /// 1 with the weight on the ground, fading to 0 after it leaves.
    public private(set) var footing: Double
    /// Metal is scraping along.
    public private(set) var isScraping = false
    /// s since anything last touched the ground.
    public private(set) var airTime: Double
    private(set) var isWrecked = false
    private(set) var harm = Harm()
    private(set) var news: [News] = []
    /// Where the helping hand on the rudder points the nose, rad clockwise from north.
    var heldHeading: Double?

    private var wheels: [Contact]        // left, right, nose or tail
    private var skids: [Contact]
    private var chuteWanted = false

    // Worked out once from the plan and the weight.
    private let legs: [Vec3]             // where the tyres touch with the legs fully out
    private let stiffness: [Double]      // N/m
    private let staticLoad: [Double]     // N
    private let corners: [Vec3]          // where the skids are
    let inertia: Vec3                    // kg m^2 for each kg of the aircraft
    let hasPropeller: Bool
    private let propellerRadius: Double
    private let normalMass: Double

    /// How far the legs give under the standing aircraft, and altogether, m.
    private static let sag = 0.10
    private static let thirdSag = 0.06
    private var stroke: Double { plan.sinkLimit > 4 ? 0.40 : 0.30 }

    /// `mass` is the usual one, for which the legs are set. `stands` for an aircraft that begins on the ground.
    public init?(_ spec: AircraftSpec, mass: Double, stands: Bool = false) {
        guard let plan = GearPlan.plan(for: spec.id) else { return nil }
        self.plan = plan
        airTime = stands ? 0 : 1_000
        footing = stands ? 1 : 0
        wheels = [Contact](repeating: Contact(since: airTime), count: 3)
        skids = [Contact](repeating: Contact(since: airTime), count: Skid.allCases.count)
        hasChute = plan.chuteDragArea != nil
        normalMass = mass
        let pitch = plan.standingPitch
        let up = Vec3(0, cos(pitch), -sin(pitch)), ahead = Vec3(0, -sin(pitch), -cos(pitch))
        legs = [plan.main * Vec3(-1, 1, 1) - up * Self.sag, plan.main - up * Self.sag, plan.third - up * Self.thirdSag]
        let mainAhead = simd_dot(plan.main, ahead), thirdAhead = simd_dot(plan.third, ahead)
        let share = mainAhead / (mainAhead - thirdAhead)
        let weight = mass * standardGravity
        staticLoad = [weight * (1 - share) / 2, weight * (1 - share) / 2, weight * share]
        stiffness = [staticLoad[0] / Self.sag, staticLoad[1] / Self.sag, staticLoad[2] / Self.thirdSag]

        // Radii of gyration, as shares of span and length, are much the same for all fighters.
        let halfSpan = spec.aero.span / 2, halfLength = spec.length / 2
        let roll = max(0.25 * halfSpan, 1.15), turn = 0.38 * halfLength, swing = 0.42 * (halfSpan + halfLength) / 2
        inertia = Vec3(turn * turn, swing * swing, roll * roll)
        if case .piston(let engine) = spec.engine {
            hasPropeller = true
            propellerRadius = engine.propDiameter / 2
        } else {
            hasPropeller = false
            propellerRadius = 0
        }
        let side = plan.bellyHalfWidth, nose = -spec.noseStation
        corners = Skid.allCases.map { skid in
            switch skid {
            case .bellyFrontLeft: return Vec3(-side, plan.bellyFront.x, plan.bellyFront.y)
            case .bellyFrontRight: return Vec3(side, plan.bellyFront.x, plan.bellyFront.y)
            case .bellyBackLeft: return Vec3(-side, plan.bellyBack.x, plan.bellyBack.y)
            case .bellyBackRight: return Vec3(side, plan.bellyBack.x, plan.bellyBack.y)
            case .tail: return Vec3(0, plan.tail.x, plan.tail.y)
            case .nose: return Vec3(0, -0.3, nose)
            case .leftTip: return plan.tip * Vec3(-1, 1, 1)
            case .rightTip: return plan.tip
            }
        }
    }

    // MARK: Readings

    public var isOnWheels: Bool { wheels[0].load + wheels[1].load + wheels[2].load > 0 }
    public var isOnGround: Bool { isOnWheels || isScraping }
    /// Both main wheels carry weight.
    public var isOnMains: Bool { wheels[0].load > 0 && wheels[1].load > 0 }
    public var isThirdWheelDown: Bool { wheels[2].load > 0 }
    /// Share of the weight that rests on the wheels, 0...1.
    public var loadShare: Double { min((wheels[0].load + wheels[1].load + wheels[2].load) / (normalMass * standardGravity), 1) }

    /// Above the ground, m, or nil when that is far below.
    func height(of place: Vec3) -> Double? { ground.map { place.y - $0.height(x: place.x, z: place.z) } }

    // MARK: Time

    /// Moves brakes and chute.
    mutating func operate(_ input: ControlInput, speed: Double, dt: Double) {
        news.removeAll(keepingCapacity: true)
        harm = Harm()
        // Whoever stands with the engine idling keeps the feet on the brakes.
        let isParked = speed < 0.7 && input.throttle < 0.12
        brakes = isParked ? 1 : approach(brakes, input.airbrake ? 1 : 0, step: dt / 0.4)

        guard hasChute || chute > 0 else { return }
        if input.dragChute {
            if chuteWanted { dropChute() } else if isOnMains, speed > 10 {
                chuteWanted = true
                news.append(.chute(isOpen: true))
            }
        }
        if chuteWanted {
            chute = approach(chute, 1, step: dt / 0.9)
            // Too fast, or flying again: the cable has a weak link for that.
            if chute > 0.5, speed > plan.chuteLimit || airTime > 2 { dropChute() }
            if speed < 4 { dropChute() }
        }
    }

    private mutating func dropChute() {
        chuteWanted = false
        hasChute = false
        chute = 0
        news.append(.chute(isOpen: false))
    }

    /// What the ground does to the aircraft. `turn` is the angle of the steered wheel, positive to the left.
    mutating func react(_ state: FlightState, mass: Double, turn: Double, helps: Bool, slowSpeed: Double, dt: Double) -> Reaction {
        var reaction = Reaction()
        guard let ground, ground.isOpen else {
            leave(dt)
            return reaction
        }
        let speed = simd_length(state.velocity)
        let toBody = state.attitude.inverse
        let normal = toBody.act(ground.normal)
        let sink = -simd_dot(state.velocity, ground.normal)
        let isLocked = state.gear > 0.97 && !isBroken
        var firstWheel: Vec3?, firstMetal: (place: Vec3, closing: Double)?

        func touch(_ corner: Vec3) -> (depth: Double, velocity: Vec3, world: Vec3) {
            let world = state.position + state.attitude.act(corner)
            let depth = (ground.height(x: world.x, z: world.z) - world.y) * ground.normal.y
            return (depth, toBody.act(state.velocity) + simd_cross(state.rates, corner), world)
        }
        func add(_ force: Vec3, at place: Vec3) {
            reaction.force += force
            reaction.spin += simd_cross(place, force) / (inertia * mass)
        }

        // Wheels.
        let brakeLimit = helps && plan.isTailWheel ? noseOverLimit(normal) : .infinity
        for index in wheels.indices {
            let (depth, velocity, world) = touch(legs[index])
            guard isLocked, depth > 0 else { wheels[index].release(dt); continue }
            let closing = -simd_dot(velocity, normal)
            if wheels[index].load == 0, wheels[index].since > 0.3 {
                if firstWheel == nil { firstWheel = world }
                strain(closing, isMain: index < 2, helps: helps)
            }
            // Outside the airfields a wheel digs in.
            if ground.field == nil, speed > 22 { collapse() }
            // Oil holds the leg back on its way out, or every landing would end in a jump.
            let damping = (closing > 0 ? 1 : 3) * (stiffness[index] * staticLoad[index] / standardGravity).squareRoot()
            var load = stiffness[index] * depth + damping * closing
            if depth > stroke { load += 10 * stiffness[index] * (depth - stroke) }
            load = max(load, 0)

            let heading = index == 2 ? Vec3(-sin(turn), 0, -cos(turn)) : BodyAxis.forward
            let across = simd_normalize(simd_cross(heading, normal)), along = simd_cross(normal, across)
            let slip = SIMD2(simd_dot(velocity, along), simd_dot(velocity, across))
            let surface = ground.surface(at: world)
            let grip = GroundPatch.tyreGrip(surface)
            let braking = index < 2 ? min(brakes * plan.braking * 0.45 * grip, brakeLimit) : 0
            let push = wheels[index].roll(slip: slip, hold: ground.rollingFriction(surface) + braking, grip: grip, skids: !helps, dt: dt)
            wheels[index].load = load
            wheels[index].since = 0
            let friction: Vec3 = along * push.x + across * push.y
            add((normal + friction) * load, at: legs[index] + normal * depth)
        }

        // Everything else.
        let metalStiffness = mass * standardGravity / 0.05 / 2
        for skid in Skid.allCases {
            let index = skid.rawValue
            let (depth, velocity, world) = touch(corners[index])
            guard depth > 0 else { skids[index].release(dt); continue }
            let closing = -simd_dot(velocity, normal)
            if skids[index].load == 0, skids[index].since > 0.3 {
                strike(skid, closing: closing, speed: speed, slowSpeed: slowSpeed)
                if firstMetal == nil || closing > firstMetal!.closing { firstMetal = (world, closing) }
            }
            let load = max(metalStiffness * depth + 1.3 * (metalStiffness * mass / 2).squareRoot() * closing, 0)
            let across = simd_normalize(simd_cross(BodyAxis.forward, normal)), along = simd_cross(normal, across)
            let friction = GroundPatch.scrapingFriction(ground.surface(at: world))
            let push = skids[index].scrape(slip: SIMD2(simd_dot(velocity, along), simd_dot(velocity, across)), hold: friction, dt: dt)
            skids[index].load = load
            skids[index].since = 0
            let drag: Vec3 = along * push.x + across * push.y
            add((normal + drag) * load, at: corners[index] + normal * depth)
        }
        isScraping = skids.contains { $0.load > 0 }
        if hasPropeller, touch(Vec3(0, -propellerRadius, corners[Skid.nose.rawValue].z + 0.4)).depth > 0 { harm.stopsEngine = true }

        if airTime > 0.3 {
            if let place = firstWheel {
                news.append(.touchdown(Touchdown(position: place, sink: max(sink, 0), velocity: state.velocity, onWheels: true, surface: ground.surface(at: place))))
            } else if let place = firstMetal?.place {
                news.append(.touchdown(Touchdown(position: place, sink: max(sink, 0), velocity: state.velocity, onWheels: false, surface: ground.surface(at: place))))
            }
        }
        if isOnGround {
            airTime = 0
            footing = approach(footing, 1, step: dt / 0.25)
        } else {
            fly(dt)
        }
        return reaction
    }

    private mutating func leave(_ dt: Double) {
        guard airTime < 1_000 || footing > 0 else { return }
        for index in wheels.indices { wheels[index].release(dt) }
        for index in skids.indices { skids[index].release(dt) }
        isScraping = false
        fly(dt)
    }

    private mutating func fly(_ dt: Double) {
        airTime += dt
        footing = approach(footing, 0, step: dt / 0.4)
        if footing == 0 { heldHeading = nil }
    }

    /// The hardest braking, as a share of the weight on the wheels, that leaves the tail of a tail-wheel aircraft where it is.
    private func noseOverLimit(_ normal: Vec3) -> Double {
        let height = -simd_dot(plan.main, normal)
        let ahead = simd_dot(plan.main, simd_normalize(BodyAxis.forward - normal * simd_dot(BodyAxis.forward, normal)))
        return max(0.7 * ahead / height, 0.05)
    }

    // MARK: Breaking

    /// With help the legs forgive a little more.
    static let kindness = 1.35

    /// A wheel meets the ground.
    private mutating func strain(_ closing: Double, isMain: Bool, helps: Bool) {
        let excess = closing / (plan.sinkLimit * (isMain ? 1 : 1.2) * (helps ? Self.kindness : 1))
        if excess > 1.6 {
            collapse()
        } else if excess > 1 {
            harm.structure += 0.35 * (excess - 1)
        }
        if closing > max(2.6 * plan.sinkLimit, 9) { isWrecked = true }
    }

    private mutating func collapse() {
        guard !isBroken else { return }
        isBroken = true
        harm.structure += 0.2
        news.append(.collapse)
    }

    /// Bare metal meets the ground.
    private mutating func strike(_ skid: Skid, closing: Double, speed: Double, slowSpeed: Double) {
        // Legs that fold under the aircraft break its fall.
        let blow = isBroken ? 0.4 * closing : closing
        switch skid {
        case .leftTip, .rightTip:
            if speed > 28, closing > 1.2 || speed > 45 { isWrecked = true }
            let loss = speed > 8 ? 0.2 : 0.05
            if skid == .leftTip { harm.leftWing += loss } else { harm.rightWing += loss }
        case .nose:
            if speed > 28 && closing > 2.5 || closing > 6 { isWrecked = true }
            harm.structure += 0.1
        case .tail:
            harm.structure += blow > 4 ? 0.3 : 0.04
            if blow > 8 { isWrecked = true }
        case .bellyFrontLeft, .bellyFrontRight, .bellyBackLeft, .bellyBackRight:
            harm.structure += 0.02 + 0.06 * max(blow - 2, 0)
            if blow > 5 || speed > slowSpeed { isWrecked = true }
        }
    }
}

private extension Undercarriage.Contact {
    mutating func release(_ dt: Double) {
        load = 0
        grip = .zero
        since += dt
    }

    /// How hard a tyre pushes back along and across its heading, as a share of the load on it. It holds like a spring until
    /// it slips, so that a standing aircraft stays where it is, and it forgets the sideways part as it rolls on.
    mutating func roll(slip: SIMD2<Double>, hold: Double, grip limit: Double, skids: Bool, dt: Double) -> SIMD2<Double> {
        let spring = 33.0, damping = 2.6             // per metre and per m/s, for 18 rad/s at 0.7 of critical damping
        let rolling = abs(slip.x)
        grip.x = (grip.x + slip.x * dt).clamped(-hold / spring, hold / spring)
        let along = -(spring * grip.x + damping * slip.x).clamped(-hold, hold)
        grip.y = (grip.y + slip.y * dt) / (1 + rolling * dt / 0.25)
        let wanted = spring * grip.y + damping / (1 + rolling) * slip.y
        // What braking uses up is lost for steering. Overloaded, a tyre lets go.
        let peak = max(limit * limit - along * along, 0).squareRoot()
        let sliding = peak * (skids ? 0.6 : 0.9)
        let across = abs(wanted) <= peak ? abs(wanted) : max(peak - 0.5 * (abs(wanted) - peak), sliding)
        grip.y = grip.y.clamped(-1.5 * limit / spring, 1.5 * limit / spring)
        return SIMD2(along, wanted > 0 ? -across : across)
    }

    /// The same for metal, which resists equally in every direction.
    mutating func scrape(slip: SIMD2<Double>, hold: Double, dt: Double) -> SIMD2<Double> {
        let spring = 33.0, damping = 2.6
        grip += slip * dt
        let stretch = simd_length(grip)
        if stretch > hold / spring { grip *= hold / spring / stretch }
        let wanted = grip * spring + slip * damping
        let size = simd_length(wanted)
        return size > hold ? -wanted * (hold / size) : -wanted
    }
}
