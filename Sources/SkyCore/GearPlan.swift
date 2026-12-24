import simd

/// How one type stands on its wheels, and the speeds its pilots used near the ground.
public struct GearPlan: Sendable {
    /// Where the tyres touch when the aircraft stands, in the body frame: the right main wheel, and the nose or tail wheel.
    /// Must agree with the `gearLeg` calls of the models in AircraftShapes*.swift; `ThreeWars --aircraft-check` compares them.
    public let main: Vec3
    public let third: Vec3
    /// Indicated, m/s, at normal weight with the wheels down: the wheels leave the runway, the last kilometre before it,
    /// and the wheels meet it.
    public let liftOffSpeed: Double
    public let approachSpeed: Double
    public let touchdownSpeed: Double
    /// Share of the calculated thrust that an aircraft on its wheels really gets. Propellers and intakes work badly without
    /// air streaming in; set so that the ground run comes out as measured.
    let pull: Double
    /// Strength of the wheel brakes, 1 for good ones.
    let braking: Double
    /// Fastest descent the legs take without harm, m/s.
    public let sinkLimit: Double
    /// Canopy area times drag coefficient, m^2, or nil without a drag chute.
    public let chuteDragArea: Double?
    /// Above this speed the chute tears off, m/s.
    public let chuteLimit: Double

    /// What touches when the wheels do not: the underside ahead of and behind the wing (height, station), half as wide as
    /// `bellyHalfWidth`, the lowest place under the tail, and the right wing tip.
    let bellyFront: SIMD2<Double>
    let bellyBack: SIMD2<Double>
    let bellyHalfWidth: Double
    let tail: SIMD2<Double>
    let tip: Vec3
    /// Extra angle of the wing against the fuselage with the flaps down, rad. The Crusader tilted its whole wing.
    let wingTilt: Double

    public var isTailWheel: Bool { third.z > 0 }

    /// Pitch at which the aircraft stands, rad.
    public var standingPitch: Double { atan2(third.y - main.y, third.z - main.z).remainderOfHalfTurn }

    /// Height of the body frame's origin above the ground when it stands.
    public var standingHeight: Double {
        let pitch = standingPitch
        return -(main.y * cos(pitch) - main.z * sin(pitch))
    }

    /// Pitch at which the tail strikes the ground with the main wheels on it, rad.
    var strikePitch: Double { atan2(tail.x - main.y, tail.y - main.z) }

    private init(
        main: Vec3, third: SIMD2<Double>, kmh speeds: (liftOff: Double, approach: Double, touchdown: Double), sink: Double = 3.0,
        belly front: (Double, Double), _ back: (Double, Double), halfWidth: Double = 0.8, tail: (Double, Double), tip: Vec3,
        chute: (area: Double, kmh: Double)? = nil, wingTilt: Double = 0, pull: Double = 1,
        braking: Double = 1
    ) {
        self.main = main
        self.third = Vec3(0, third.x, third.y)
        liftOffSpeed = speeds.liftOff / 3.6
        approachSpeed = speeds.approach / 3.6
        touchdownSpeed = speeds.touchdown / 3.6
        sinkLimit = sink
        bellyFront = SIMD2(front.0, front.1)
        bellyBack = SIMD2(back.0, back.1)
        bellyHalfWidth = halfWidth
        self.tail = SIMD2(tail.0, tail.1)
        self.tip = tip
        chuteDragArea = chute?.area
        chuteLimit = (chute?.kmh ?? 0) / 3.6
        self.wingTilt = wingTilt
        self.pull = pull
        self.braking = braking
    }

    /// Nil for the bombers, which nobody lands.
    public static func plan(for id: String) -> GearPlan? { plans[id] }

    // Naval aircraft were built to be dropped onto a deck, hence their higher sink rates.
    private static let plans: [String: GearPlan] = [
        "p51d": GearPlan(main: Vec3(1.80, -2.09, -0.43), third: SIMD2(-0.94, 4.90), kmh: (166, 193, 150),
                         belly: (-0.70, -1.6), (-0.80, 1.8), tail: (0.00, 6.67), tip: Vec3(5.64, -0.14, 0.42)),
        "p47d": GearPlan(main: Vec3(2.00, -2.56, -0.90), third: SIMD2(-1.16, 5.25), kmh: (177, 193, 165),
                         belly: (-1.15, -2.0), (-1.15, 1.2), tail: (-0.05, 6.87), tip: Vec3(6.21, -0.30, 0.08), pull: 0.72),
        "bf109g": GearPlan(main: Vec3(1.02, -1.99, -0.53), third: SIMD2(-0.70, 4.70), kmh: (180, 200, 155),
                           belly: (-0.78, -1.2), (-0.68, 1.5), tail: (0.00, 6.05), tip: Vec3(4.96, -0.03, 0.26), pull: 0.87),
        "fw190d9": GearPlan(main: Vec3(1.72, -2.08, -0.85), third: SIMD2(-0.90, 5.35), kmh: (175, 220, 170),
                            belly: (-0.66, -1.8), (-0.70, 1.5), tail: (-0.02, 6.43), tip: Vec3(5.25, -0.08, 0.21)),
        "f6f5": GearPlan(main: Vec3(1.68, -2.39, -0.60), third: SIMD2(-1.07, 5.20), kmh: (147, 155, 136), sink: 4.5,
                         belly: (-1.06, -1.8), (-1.08, 1.4), tail: (0.00, 6.35), tip: Vec3(6.53, -0.02, 0.27)),
        "f4u1d": GearPlan(main: Vec3(2.15, -2.48, -0.60), third: SIMD2(-1.14, 5.15), kmh: (150, 167, 150), sink: 4.5,
                          belly: (-0.95, -0.8), (-0.95, 0.9), halfWidth: 2.1, tail: (0.07, 6.74), tip: Vec3(6.25, -0.28, 0.14)),
        "a6m5": GearPlan(main: Vec3(1.75, -2.02, -0.58), third: SIMD2(-0.74, 4.80), kmh: (125, 155, 115), sink: 4.0,
                         belly: (-0.62, -1.3), (-0.64, 1.4), tail: (0.08, 6.42), tip: Vec3(5.50, 0.05, 0.17), pull: 0.74),
        "ki84": GearPlan(main: Vec3(1.72, -2.05, -0.50), third: SIMD2(-0.82, 5.35), kmh: (153, 193, 148),
                         belly: (-0.80, -1.4), (-0.72, 1.4), tail: (0.00, 6.67), tip: Vec3(5.62, 0.02, 0.05), pull: 0.70),
        "f86f": GearPlan(main: Vec3(1.25, -1.79, 0.35), third: SIMD2(-1.78, -3.60), kmh: (222, 260, 220),
                         belly: (-0.80, -2.8), (-0.84, 1.5), tail: (-0.14, 5.40), tip: Vec3(5.66, -0.41, 3.05), pull: 0.75),
        "f80c": GearPlan(main: Vec3(1.55, -1.61, 0.55), third: SIMD2(-1.61, -2.75), kmh: (205, 230, 185),
                         belly: (-0.78, -2.2), (-0.80, 1.5), tail: (-0.24, 5.74), tip: Vec3(5.91, -0.18, 0.39), pull: 0.75, braking: 0.6),
        "f9f2": GearPlan(main: Vec3(1.60, -1.54, 0.70), third: SIMD2(-1.60, -3.40), kmh: (215, 220, 194), sink: 5.0,
                         belly: (-0.85, -2.4), (-0.90, 1.4), tail: (-0.66, 3.75), tip: Vec3(5.79, -0.36, -0.49)),
        "mig15bis": GearPlan(main: Vec3(1.90, -1.51, 0.60), third: SIMD2(-1.56, -3.45), kmh: (227, 250, 185),
                             belly: (-0.72, -2.4), (-0.72, 1.5), tail: (-0.38, 3.38), tip: Vec3(5.04, -0.28, 2.49), pull: 0.95),
        "la11": GearPlan(main: Vec3(1.55, -1.99, -0.53), third: SIMD2(-0.82, 4.15), kmh: (175, 200, 155),
                         belly: (-0.85, -1.3), (-0.72, 1.4), tail: (0.00, 5.52), tip: Vec3(4.90, -0.18, 0.27), pull: 0.72),
        "yak9p": GearPlan(main: Vec3(1.35, -1.89, -0.47), third: SIMD2(-0.76, 4.25), kmh: (170, 200, 150),
                          belly: (-0.64, -1.4), (-0.80, 1.5), tail: (0.00, 5.56), tip: Vec3(4.87, -0.04, 0.37), pull: 0.92),
        "f4e": GearPlan(main: Vec3(2.65, -2.24, 1.30), third: SIMD2(-2.22, -5.85), kmh: (296, 261, 255), sink: 5.5,
                        belly: (-1.20, -5.0), (-1.00, 3.0), tail: (-0.70, 5.60), tip: Vec3(5.86, -0.50, 4.29), chute: (10.5, 370), braking: 0.8),
        "f8e": GearPlan(main: Vec3(1.42, -1.95, 0.70), third: SIMD2(-2.02, -5.00), kmh: (287, 257, 250), sink: 5.5,
                        belly: (-1.08, -3.0), (-1.23, 3.5), tail: (-1.22, 5.10), tip: Vec3(5.43, 0.54, 2.65), wingTilt: 0.10, pull: 0.94, braking: 0.65),
        "f105d": GearPlan(main: Vec3(2.15, -2.45, 1.50), third: SIMD2(-2.46, -5.90), kmh: (319, 348, 298), sink: 3.3,
                          belly: (-1.00, -5.0), (-1.30, 4.5), tail: (-1.32, 6.00), tip: Vec3(5.32, -0.24, 3.98), chute: (15.0, 415), pull: 0.93),
        "mig17f": GearPlan(main: Vec3(1.95, -1.51, 0.85), third: SIMD2(-1.56, -3.80), kmh: (225, 250, 185),
                           belly: (-0.74, -2.6), (-0.78, 2.4), tail: (-0.80, 3.60), tip: Vec3(4.82, -0.34, 3.44), pull: 0.82, braking: 0.65),
        "mig19": GearPlan(main: Vec3(1.95, -1.52, 0.85), third: SIMD2(-1.61, -4.70), kmh: (280, 305, 235),
                          belly: (-0.72, -3.5), (-0.84, 3.0), tail: (-0.86, 4.45), tip: Vec3(4.50, -0.37, 4.27), chute: (8.0, 300), pull: 0.92),
        "mig21": GearPlan(main: Vec3(1.45, -1.68, 1.05), third: SIMD2(-1.67, -4.64), kmh: (330, 330, 270),
                          belly: (-0.63, -3.5), (-0.80, 3.0), tail: (-1.05, 5.00), tip: Vec3(3.58, -0.14, 2.70), chute: (9.0, 330)),
    ]
}

private extension Double {
    /// The same slope seen from the other side, as a nose wheel lies ahead of the main wheels.
    var remainderOfHalfTurn: Double { self > .pi / 2 ? self - .pi : self < -.pi / 2 ? self + .pi : self }
}
