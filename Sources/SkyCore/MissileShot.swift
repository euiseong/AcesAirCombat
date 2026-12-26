import Foundation
import simd

/// Why a missile would not guide if it were fired now. Listed in the order they are looked at.
public enum MissileRefusal: String, CaseIterable, Sendable {
    case noMissile          // none left, or no such missile on this aircraft
    case noTarget           // nothing chosen, or it is already destroyed
    case tooMuchG           // the launcher is turning too hard
    case outsideSeeker      // the nose is not close enough to the target
    case wrongAspect        // an early heat seeker must look at the hot tail
    case sunInSeeker        // the target is too near the sun
    case groundClutter      // the target is lost against the ground
    case tooClose           // the fuze would not have time to arm, or the missile no room to turn
    case tooFar
}

/// What the cockpit needs to know about a shot.
public struct MissileShot: Sendable {
    /// Nil when the shot is good.
    public var refusal: MissileRefusal?
    public var range = 0.0          // m
    public var minRange = 0.0       // m, for this geometry and height
    public var maxRange = 0.0       // m, for this geometry and height
    public var offBoresight = 0.0   // deg between the launcher's nose and the target
    public var aspect = 0.0         // deg off the target's tail: 0 dead astern, 180 head-on
    public var seekerHalfAngle = 0.0    // deg, how far off the nose the seeker sees

    public var isValid: Bool { refusal == nil }
}

/// What a missile seeker can and cannot do, before launch and in flight.
enum Seeker {
    static let sunHalfAngle = 7.0             // deg
    static let rearAspectToAcquire = 45.0     // deg off the tail
    static let rearAspectToHold = 65.0        // the seeker clings on a little beyond that
    static let illuminatorHalfAngle = 35.0    // deg off the nose that the launcher's radar covers

    static func degrees(between a: Vec3, _ b: Vec3) -> Double {
        let lengths = simd_length(a) * simd_length(b)
        return lengths > 0 ? acos((simd_dot(a, b) / lengths).clamped(-1, 1)).degrees : 0
    }

    /// Angle off the target's tail at which `viewer` sees it.
    static func aspect(of target: Combatant, from viewer: Vec3) -> Double {
        degrees(between: viewer - target.position, target.attitude.act(-BodyAxis.forward))
    }

    static func isNearSun(_ sight: Vec3, sun: Vec3) -> Bool {
        degrees(between: sight, sun) < sunHalfAngle
    }

    /// A target close to the ground disappears against it, unless the seeker looks up at it.
    /// Radar returns from the ground are a far bigger problem than its warmth.
    static func isLostInGround(_ target: Combatant, sight: Vec3, guidance: Guidance, terrain: any TerrainSource) -> Bool {
        let place = target.position
        let limit: Double
        switch guidance {
        case .infrared: limit = 80
        case .semiActiveRadar: limit = 300
        case .command: return false
        }
        guard sight.y < 0.03 * simd_length(sight), place.y < 9_000 else { return false }
        return place.y - terrain.height(x: place.x, z: place.z) < limit
    }

    /// The radar of a missile site cannot follow a target this low.
    static func isBelowRadar(_ target: Combatant, terrain: any TerrainSource) -> Bool {
        target.position.y - terrain.height(x: target.position.x, z: target.position.z) < 450
    }

    /// Heat of the exhaust compared with a jet at full dry thrust.
    static func heat(of target: Combatant) -> Double {
        guard case .jet = target.flight.spec.engine else { return 0.4 }
        let state = target.flight.state
        return lerp(0.6, 1, state.power) * lerp(1, 1.4, state.boost)
    }
}

extension MissileShot {
    init(
        from shooter: Combatant, index: Int, at target: Combatant?, terrain: any TerrainSource, sun: Vec3, hasArcadeHelp: Bool = false
    ) {
        if shooter.spec.missiles.indices.contains(index) {
            seekerHalfAngle = shooter.spec.missiles[index].missile.seekerHalfAngle
            if hasArcadeHelp { seekerHalfAngle = Arcade.seeker(seekerHalfAngle) }
        }
        guard shooter.missilesLeft.indices.contains(index), shooter.missilesLeft[index] > 0 else {
            refusal = .noMissile
            return
        }
        guard let target, target.id != shooter.id, target.status != .destroyed else {
            refusal = .noTarget
            return
        }
        let missile = shooter.flight.spec.missiles[index].missile
        let sight = target.position - shooter.position
        range = simd_length(sight)
        offBoresight = Seeker.degrees(between: sight, shooter.attitude.act(BodyAxis.forward))
        aspect = Seeker.aspect(of: target, from: shooter.position)

        // The catalogue range is for a tail chase near the ground. Thin air slows the missile less,
        // and a target that comes closer meets it part of the way.
        let approach = shooter.velocity - target.velocity
        let closing = simd_dot(approach, sight / max(range, 1))
        let crossing = simd_length(approach - closing * sight / max(range, 1))
        let thinAir = pow(Atmosphere.at(altitude: shooter.position.y).sigma, -0.8).clamped(1, 3)
        maxRange = missile.maxRange * thinAir * (1 + closing / 400).clamped(0.4, 2.5)
        if missile.guidance == .infrared { maxRange *= min(Seeker.heat(of: target), 1.4) }
        // Closer than this the fuze has no time to arm, or the missile no room to turn onto a target that
        // crosses. The second line was fitted to test firings of missiles between 11 and 25 g.
        minRange = max(missile.minRange + max(0, closing) * 1.5,
                       crossing * 93 / missile.maxG + max(0, closing) * 3)

        refusal = {
            if abs(shooter.flight.readout.loadFactor) > missile.maxLaunchG { return .tooMuchG }
            if offBoresight > seekerHalfAngle { return .outsideSeeker }
            if missile.guidance == .infrared {
                if missile.rearAspectOnly && aspect > Seeker.rearAspectToAcquire { return .wrongAspect }
                if Seeker.isNearSun(sight, sun: sun) { return .sunInSeeker }
            }
            if Seeker.isLostInGround(target, sight: sight, guidance: missile.guidance, terrain: terrain) { return .groundClutter }
            if range < minRange { return .tooClose }
            if range > maxRange { return .tooFar }
            return nil
        }()
    }
}

public extension Battle {
    /// Whether missile `index` of `shooter` would guide on `target` if fired now, and if not, why.
    func missileShot(by shooter: CombatantID, index: Int, at target: CombatantID?) -> MissileShot {
        let target = target.flatMap { combatants.indices.contains($0) ? combatants[$0] : nil }
        return MissileShot(from: combatants[shooter], index: index, at: target, terrain: terrain, sun: sunDirection,
                           hasArcadeHelp: hasArcadeHelp(shooter))
    }
}

public extension BattleView {
    /// The same for a pilot who is deciding what to do.
    func missileShot(by shooter: CombatantID, index: Int, at target: CombatantID?) -> MissileShot {
        let target = target.flatMap { combatants.indices.contains($0) ? combatants[$0] : nil }
        return MissileShot(from: combatants[shooter], index: index, at: target, terrain: terrain, sun: sunDirection)
    }
}
