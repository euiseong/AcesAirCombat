import Foundation
import simd

/// How the player came down.
public struct Landing: Sendable {
    public enum Grade: Int, Sendable { case smooth, good, rough, dangerous }

    /// The airfield, or nil in open country.
    public let field: Airfield?
    /// The hardest touch, m/s downward.
    public internal(set) var sink: Double
    /// Over the ground when it first touched, m/s.
    public let speed: Double
    /// Metres past the threshold, and right of the middle line, at the first touch. Nil in open country.
    public let along: Double?
    public let across: Double?
    /// How often it left the ground again.
    public internal(set) var bounces = 0
    /// On its wheels to the end.
    public internal(set) var isOnWheels: Bool
    /// Touched the runway, and has not left it since.
    public internal(set) var isOnRunway: Bool

    public var grade: Grade {
        guard isOnWheels, let field, let along, let across else { return .dangerous }
        guard isOnRunway, sink < 2.6, bounces < 3 else { return .rough }
        let isShort = along < min(450, 0.3 * field.length)
        if sink < 1.3, bounces == 0, isShort, abs(across) < field.width / 4 { return .smooth }
        return along < 0.5 * field.length && bounces < 2 ? .good : .rough
    }
}

/// Follows the player's aircraft from the last flight into standing still.
struct LandingWatch: Sendable {
    private(set) var landing: Landing?
    /// s since it stopped after a landing.
    private(set) var stoppedFor: Double?
    /// A hop during the take-off run is no landing.
    private var hasFlown: Bool
    private var slowFor = 0.0

    init(isInFlight: Bool) { hasFlown = isInFlight }

    /// Call after every step.
    mutating func observe(_ craft: Combatant, events: [BattleEvent], over terrain: any TerrainSource, dt: Double) {
        guard let gear = craft.flight.undercarriage else { return }
        // Folded legs or a belly on the runway end the flight, however short it was.
        let isStranded = gear.isOnGround && (gear.isBroken || craft.flight.state.gear < 0.9)
        for case .touchedDown(craft.id, let touch) in events where hasFlown || isStranded { note(touch, over: terrain) }
        if isStranded, landing == nil {
            let place = craft.position
            note(Undercarriage.Touchdown(position: place, sink: 0, velocity: craft.velocity, onWheels: false,
                                         surface: terrain.surface(x: place.x, z: place.z)), over: terrain)
        }

        if gear.airTime > 4 {
            hasFlown = true
            landing = nil
            stoppedFor = nil
        }
        guard landing != nil else { return }
        // A tail that brushes the runway first makes no belly landing of it.
        if gear.isBroken { landing?.isOnWheels = false } else if gear.isOnMains { landing?.isOnWheels = true }
        let speed = simd_length(craft.velocity)
        // Turning off at the end of the roll is no fault.
        if gear.isOnGround, speed > 15, landing?.field?.isRunway(x: craft.position.x, z: craft.position.z) == false { landing?.isOnRunway = false }

        slowFor = gear.isOnGround && speed < 0.6 ? slowFor + dt : 0
        if let time = stoppedFor {
            stoppedFor = speed > 5 ? nil : time + dt
        } else if slowFor > 1 {
            stoppedFor = 0
        }
    }

    private mutating func note(_ touch: Undercarriage.Touchdown, over terrain: any TerrainSource) {
        if var landing {
            landing.bounces += 1
            landing.sink = max(landing.sink, touch.sink)
            self.landing = landing
            return
        }
        let place = touch.position
        let field = terrain.airfields.first { $0.distanceFromPad(x: place.x, z: place.z) == 0 }
        // The end it came in over is the one that lies behind it.
        let end = field?.ends.max { simd_dot($0.direction, touch.velocity) < simd_dot($1.direction, touch.velocity) }
        let spot = end?.place(place)
        landing = Landing(field: field, sink: touch.sink, speed: simd_length(touch.velocity), along: spot?.along, across: spot?.across,
                          isOnWheels: touch.onWheels, isOnRunway: touch.surface == .runway)
    }
}
