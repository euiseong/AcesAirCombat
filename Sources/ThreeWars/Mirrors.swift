import simd
import SkyCore

/// One rear-view mirror as fitted to the real aircraft.
struct CockpitMirror {
    enum Shape { case round, rounded, rectangular }

    /// Middle of the glass from the pilot's eye, m: right, up, back (so ahead is negative). In the real cockpit that is
    /// the eye of the pilot who looks ahead, bent forward as his `Posture` says: see `hung`.
    var center: SIMD3<Float>
    /// Width and height of the glass, m.
    var size: SIMD2<Float>
    var shape = Shape.rounded
    /// Radius of the glass if it bulges, m. Infinite for a flat one.
    var bulge = Float.infinity
    /// How much narrower the lower edge is than the upper one, 0...1. Below zero the upper one is the narrower.
    var taper: Float = 0
    /// Leaning over in its own plane, clockwise as the pilot sees it, radians.
    var roll: Float = 0
    /// Where the middle of the glass looks, radians off straight back: to the right, and up.
    var aim = SIMD2<Float>.zero
    /// Outside the canopy, in the airstream.
    var isOutside = false
    /// Its stalk goes up to the frame although it is outside: see `Posture.isUnderBow`.
    var hangsFromFrame = false
    /// The window of a periscope in the roof of the canopy. It shows what a mirror would, seen from above the canopy.
    var isPeriscope = false
    /// One picture serves all mirrors, taken from the middle between them. It is taken this much higher than the glass, m:
    /// for a periscope, and where mirrors at the sides look past something that would hide the view from the middle.
    var lift: Float = 0

    /// Out of the glass, toward the pilot.
    var normal: SIMD3<Float> {
        let seen = SIMD3<Float>(sin(aim.x) * cos(aim.y), sin(aim.y), cos(aim.x) * cos(aim.y))
        return simd_normalize(simd_normalize(-center) + seen)
    }

    /// A place on the glass from the eye. `spot` runs from -1 to 1 across the glass, to the right and up as the pilot sees it.
    func point(_ spot: SIMD2<Float>) -> SIMD3<Float> {
        let across = offset(spot), rest = simd_length_squared(across)
        return center + across + (bulge.isFinite ? normal * ((bulge * bulge - rest).squareRoot() - bulge) : .zero)
    }

    /// The direction seen in that place, by an eye that moved to `eye`.
    func way(_ spot: SIMD2<Float>, from eye: SIMD3<Float> = .zero) -> SIMD3<Float> {
        simd_reflect(simd_normalize(point(spot) - eye), facing(spot))
    }

    /// Straight out of the glass in that place.
    func facing(_ spot: SIMD2<Float>) -> SIMD3<Float> {
        let across = offset(spot)
        return bulge.isFinite ? (across + normal * (bulge * bulge - simd_length_squared(across)).squareRoot()) / bulge : normal
    }

    /// How far the edge of the glass lies behind its middle, m.
    var sag: Float { bulge.isFinite ? bulge - (bulge * bulge - simd_length_squared(size) / 4).squareRoot() : 0 }

    private func offset(_ spot: SIMD2<Float>) -> SIMD3<Float> {
        let right = simd_normalize(simd_cross(SIMD3(0, 1, 0), normal)), up = simd_cross(normal, right)
        let place = spot * size / 2 * SIMD2(1 - abs(taper) * (1 - (taper < 0 ? -spot.y : spot.y)) / 2, 1)
        return right * (place.x * cos(roll) + place.y * sin(roll)) + up * (place.y * cos(roll) - place.x * sin(roll))
    }

    /// The edge of the glass, or a smaller outline like it, clockwise as the pilot sees it.
    func outline(scale: Float = 1) -> [SIMD2<Float>] {
        // Rounded corners take up this much of each half side.
        let corner: SIMD2<Float>
        switch shape {
        case .round: corner = SIMD2(1, 1)
        case .rounded: corner = min(size.x, size.y) * 0.32 / (size / 2)
        case .rectangular: corner = min(size.x, size.y) * 0.05 / (size / 2)
        }
        let steps = 8
        return (0..<4).flatMap { quarter -> [SIMD2<Float>] in
            let sign = [SIMD2<Float>(1, 1), SIMD2(1, -1), SIMD2(-1, -1), SIMD2(-1, 1)][quarter]
            return (0...steps).map { i in
                let angle = (Float(quarter) + Float(i) / Float(steps)) * .pi / 2
                return (sign * (1 - corner) + SIMD2(sin(angle), cos(angle)) * corner) * scale
            }
        }
    }

    /// `head` is where the pilot looks, seen from the aircraft.
    func isSeen(by head: Quat, verticalFieldOfView: Double, aspect: Double) -> Bool {
        let corner = atan(tan(verticalFieldOfView / 2) * (1 + aspect * aspect).squareRoot())
        let off = acos(simd_dot(simd_normalize(Vec3(center)), head.act(BodyAxis.forward)).clamped(-1, 1))
        return off < corner + Double(simd_length(size) / 2 / simd_length(center)) + 0.15     // for a head that is not at rest
    }

    /// None for the types that flew without.
    static func fitted(to id: String) -> [CockpitMirror] { table[id] ?? [] }

    /// Those a pilot sees in his cockpit of that style.
    static func of(_ id: String, _ style: CockpitStyle) -> [CockpitMirror] { style == .real ? hung(in: id) : open(in: id) }

    /// As they hang in the simple cockpit, measured from the eye of the pilot who sits upright. Those that stand so high that
    /// the compass is written over them hang a little lower there.
    static func open(in id: String) -> [CockpitMirror] {
        fitted(to: id).map { mirror in
            var moved = mirror
            switch id {
            case "p51d": (moved.center, moved.hangsFromFrame) = (SIMD3(0, 0.166, -0.462), true)
            case "f86f": moved.center.y = 0.105
            default: break
            }
            return moved
        }
    }

    /// The same mirrors as they hang in the real cockpit: measured from the eye of the pilot who is bent forward, and
    /// moved from there as his `Posture` says.
    static func hung(in id: String) -> [CockpitMirror] {
        let posture = Posture.of(id)
        return fitted(to: id).map { mirror in
            var moved = mirror
            let side: Float = mirror.center.x < 0 ? -1 : mirror.center.x > 0 ? 1 : 0
            moved.center += (side == 0 ? posture.hangTop : posture.hang) * SIMD3(side, 1, 1)
            moved.hangsFromFrame = side == 0 && posture.isUnderBow
            return moved
        }
    }
}
