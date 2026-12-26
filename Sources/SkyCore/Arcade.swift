import simd

/// What the arcade mode gives to the player's aircraft, and to nobody else. Rounds, missiles and fuel never run out, and
/// whatever the player aims at is easier to hit.
enum Arcade {
    /// Every enemy is this much bigger for the player's shells, on all sides.
    static let margin = 1.0             // m, measured: at 300 m the nose may be about three times as far off
    /// How far off the nose the seekers of the player's missiles see, deg: 1.75 times as far. A radar that sees far already
    /// gains less, or its target would be out of the beam as soon as the missile is off.
    static func seeker(_ halfAngle: Double) -> Double { max(halfAngle, min(1.75 * halfAngle, 27)) }
}

public extension Battle {
    /// Whether this aircraft has the help of the arcade mode.
    func hasArcadeHelp(_ id: CombatantID) -> Bool { isArcade && id == player }
}

extension Airframe {
    /// The part that a shell on its way from `a` to `b` comes within `margin` of, and the nearest place on its skin.
    /// Nil also for a shell that will strike by itself further on: that one needs no help.
    func nearMiss(from a: Vec3, to b: Vec3, margin: Double) -> (part: Part, fraction: Double, point: Vec3)? {
        var best: (part: Part, fraction: Double, point: Vec3)?
        for part in Part.allCases {
            let box = box(part), wider = Box(low: box.low - margin, high: box.high + margin)
            guard let fraction = wider.entry(from: a, to: b), fraction < best?.fraction ?? .infinity else { continue }
            best = (part, fraction, simd_clamp(a + (b - a) * fraction, box.low, box.high))
        }
        guard best != nil else { return nil }
        let path = b - a, length = simd_length(path)
        guard length > 0, firstHit(from: a, to: b + path * (2 * (radius + margin) / length)) == nil else { return nil }
        return best
    }
}
