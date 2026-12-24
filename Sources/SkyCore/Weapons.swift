import Foundation

public enum Guidance: Sendable {
    case infrared
    /// The launching aircraft must keep its nose on the target until impact.
    case semiActiveRadar
    /// Steered by radio from a radar on the ground.
    case command
}

public struct MissileSpec: Sendable {
    public let id: String
    public let name: String
    public let guidance: Guidance
    public let rearAspectOnly: Bool
    public let launchMass: Double         // kg
    public let burnoutMass: Double        // kg
    public let motorThrust: Double        // N
    public let motorBurnTime: Double      // s
    public let dragArea: Double           // m^2
    public let maxG: Double
    public let maxLaunchG: Double         // the launcher must be pulling less than this
    public let trackingRate: Double       // deg/s the seeker can follow
    public let seekerHalfAngle: Double    // deg, to acquire before launch
    public let gimbalLimit: Double        // deg, to keep hold in flight
    public let minRange: Double           // m
    public let maxRange: Double           // m, low altitude, from behind
    public let fuzeRadius: Double         // m
    public let warheadMass: Double        // kg
    public let reliability: Double        // 0...1, chance that motor, seeker and fuze all work
}

public struct MissileLoad: Sendable {
    public let missile: MissileSpec
    public let count: Int
}

public struct Shell: Sendable {
    public var position: Vec3
    public var velocity: Vec3
    public var age = 0.0
    public let caliber: Double            // mm
    public let mass: Double               // kg
    public let shooter: CombatantID
    public let isTracer: Bool
    public var explosiveMass = 0.0        // kg
    /// The shell cannot reach the ground before this age, so the terrain is not asked until then.
    var groundCheckAge = 0.0
}

/// What went wrong with a missile that does not work.
public enum MissileFault: Sendable {
    case motor, seeker, fuze
}

public struct Missile: Sendable {
    public var position: Vec3
    public var velocity: Vec3
    public var age = 0.0
    public let spec: MissileSpec
    public let shooter: CombatantID
    /// Nil once the seeker has lost its target.
    public var target: CombatantID?
    var fault: MissileFault?
    var steering = Vec3.zero              // m/s^2, lags behind what the guidance asks for
    /// Direction of something hotter than the target, the sun or the ground, that the seeker now follows.
    var lure: Vec3?
    var launchSpeed = 0.0                 // m/s
    /// How far off the mark a radar on the ground sees the target, m.
    var trackingError = Vec3.zero
    var lead = 0.0                        // m flown beyond what its launch speed alone would have covered
}
