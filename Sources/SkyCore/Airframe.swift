import Foundation
import simd

/// A stand-in for the shape of an aircraft, good enough to say which part a shell struck.
/// Four boxes in the body frame, worked out from span, length and wing area. Sweep is ignored.
struct Airframe {
    enum Part: CaseIterable {
        case fuselage, wing, tailplane, fin
    }

    struct Box {
        let low: Vec3
        let high: Vec3

        /// Where along the segment from `a` to `b` (0...1) it enters the box, or nil when it misses.
        func entry(from a: Vec3, to b: Vec3) -> Double? {
            var path = b - a
            // Keeps the divisions finite for a path parallel to a face.
            path.replace(with: 1e-12, where: path .== .zero)
            let one = (low - a) / path
            let other = (high - a) / path
            let enters = simd_min(one, other).max()
            let leaves = simd_max(one, other).min()
            return enters <= leaves && leaves >= 0 && enters <= 1 ? max(enters, 0) : nil
        }

        func distance(to point: Vec3) -> Double {
            simd_distance(point, simd_clamp(point, low, high))
        }

        func point(_ fraction: Vec3) -> Vec3 { low + (high - low) * fraction }
    }

    enum EnginePlace {
        case nose, tail, wings
    }

    let fuselage: Box
    let wing: Box
    let tailplane: Box
    let fin: Box
    let radius: Double          // of a sphere around everything
    let halfSpan: Double
    let nose: Double            // z of the nose, negative
    let length: Double
    let enginePlace: EnginePlace
    /// Joules of shell energy that wreck the structure. Grows like surface area, so a bomber
    /// thirteen times heavier than a fighter takes about five and a half times as much.
    let toughness: Double
    /// Crew members, roughly: hitting one of several matters less.
    let crew: Double

    init(_ spec: AircraftSpec) {
        length = spec.length
        halfSpan = spec.aero.span / 2
        nose = -spec.noseStation
        let tail = length - spec.noseStation
        let side = 0.05 * length
        let chord = spec.aero.wingArea / spec.aero.span
        let thickness = 0.06 * chord + 0.06
        fuselage = Box(low: Vec3(-side, -side, nose), high: Vec3(side, side, tail))
        // The origin lies near the quarter chord, so most of the wing is behind it.
        wing = Box(low: Vec3(-halfSpan, -thickness, -chord / 4), high: Vec3(halfSpan, thickness, chord * 3 / 4))
        tailplane = Box(low: Vec3(-0.38 * halfSpan, -0.08, tail - 0.5 * chord), high: Vec3(0.38 * halfSpan, 0.08, tail))
        fin = Box(low: Vec3(-0.08, 0, tail - 0.6 * chord), high: Vec3(0.08, 0.17 * length, tail))
        radius = (halfSpan * halfSpan + tail * tail).squareRoot()

        let mass = spec.mass.combat
        toughness = 350_000 * pow(mass / 3_500, 2.0 / 3.0)
        crew = max(1, mass / 8_000)
        switch spec.engine {
        case .jet: enginePlace = .tail
        // The spec does not count engines. No single-engined propeller fighter is this heavy.
        case .piston: enginePlace = spec.mass.zeroFuel > 8_000 ? .wings : .nose
        }
    }

    func box(_ part: Part) -> Box {
        switch part {
        case .fuselage: return fuselage
        case .wing: return wing
        case .tailplane: return tailplane
        case .fin: return fin
        }
    }

    /// First part met on the way from `a` to `b`, both in the body frame.
    func firstHit(from a: Vec3, to b: Vec3) -> (part: Part, fraction: Double)? {
        var best: (part: Part, fraction: Double)?
        for part in Part.allCases {
            if let fraction = box(part).entry(from: a, to: b), fraction < best?.fraction ?? .infinity {
                best = (part, fraction)
            }
        }
        return best
    }

    /// Distance from a point in the body frame to the nearest skin, 0 inside.
    func distance(to point: Vec3) -> Double {
        min(fuselage.distance(to: point), wing.distance(to: point), tailplane.distance(to: point), fin.distance(to: point))
    }
}

/// One aircraft as the weapons see it during a step. Positions are for the end of the step.
struct HitBody {
    let id: CombatantID
    let side: Side
    let position: Vec3
    let velocity: Vec3
    let speed: Double
    let toBody: Quat
    let airframe: Airframe

    init(_ combatant: Combatant) {
        id = combatant.id
        side = combatant.side
        position = combatant.flight.state.position
        velocity = combatant.flight.state.velocity
        speed = simd_length(velocity)
        toBody = combatant.flight.state.attitude.inverse
        airframe = Airframe(combatant.flight.spec)
    }
}
