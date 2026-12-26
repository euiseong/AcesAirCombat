import Foundation

/// How good a computer pilot is. Skill never changes the aircraft, only what the pilot
/// notices, how soon it acts on it and how well it uses the controls.
public struct PilotSkill: Sendable {
    /// Seconds before something new changes what the hands are doing.
    public var reaction: Double
    /// Time constant of the hands on the stick, s.
    public var handLag: Double
    /// Share of the lift available that the pilot dares to use, 0...1.
    public var gUse: Double
    /// One standard deviation of the slow wander in aim, rad.
    public var aimError: Double
    /// Largest share of the deflection that is misjudged, 0...1.
    public var leadError: Double
    /// Range at which the pilot opens fire with guns of ordinary velocity, m.
    public var openFireRange: Double
    /// How loosely the pilot fires: 1 waits for a proper sight picture, 2 accepts twice the error.
    public var triggerSlack: Double
    /// How well the pilot looks around, 0...1.
    public var awareness: Double
    /// Greatest distance at which an aircraft is spotted, in lengths of that aircraft.
    public var eyesight: Double
    /// Seconds before an aircraft that went out of sight is forgotten.
    public var memory: Double
    /// How well the pilot judges speed and height, and knows the manoeuvres that trade them, 0...1.
    public var energySense: Double

    /// 0 is a pilot fresh from training, 1 an ace. Below 0 is one who should not be here yet, for the easy setting.
    public init(level: Double) {
        let t = level.clamped(-0.25, 1)
        reaction = lerp(0.9, 0.2, t)
        handLag = lerp(0.20, 0.05, t)
        gUse = lerp(0.5, 0.98, t)
        aimError = lerp(1.5, 0.15, t).radians
        leadError = lerp(0.40, 0.03, t)
        openFireRange = lerp(650, 350, t)
        triggerSlack = lerp(2.2, 1, t)
        awareness = lerp(0.2, 1, t)
        eyesight = lerp(500, 900, t)
        memory = lerp(4, 14, t)
        energySense = max(lerp(0.1, 1, t), 0)
    }

    public static let novice = PilotSkill(level: 0)
    public static let regular = PilotSkill(level: 0.4)
    public static let veteran = PilotSkill(level: 0.7)
    public static let ace = PilotSkill(level: 1)
}
