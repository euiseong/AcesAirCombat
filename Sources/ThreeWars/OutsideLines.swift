import simd

/// The places of the lines in the middle of the picture where no cockpit is drawn: under the compass, above the sight.
enum OutsideLines {
    /// Feet of the lines that can stand above those in the middle: none but the compass, the autopilot's, the mouse's
    /// and the one that ends the mission.
    enum Over: Float, CaseIterable {
        case compass = 70, autopilot = 92, mouse = 112, verdict = 138
    }

    /// What stands at the upper edge: the compass, the radar scope and the goals.
    static func fixtures(in size: SIMD2<Float>, goals: Int) -> [Area] {
        [Area(size.x / 2 - 190, 0, 380, 80), Area(size.x - 176, 0, 176, 178), Area(0, 0, 400, 44 + 20 * Float(max(goals, 1)))]
    }

    /// The middle of the foot of a line in the middle, `half` wide to each side and `size` high. Its foot belongs at `base`,
    /// but below the lines that stand above it: `over` is the lowest of those. Where one of `texts` stands, the line goes
    /// above that, a little to the side of it, below it, or below the middle of the picture. With no room at all it stays
    /// where it belongs.
    static func middle(base: Float, half: Float, size: Float, over: Over, in canvas: SIMD2<Float>, texts: [Area] = []) -> SIMD2<Float> {
        let middle = canvas.x / 2, floor = over.rawValue + 6 + size, home = SIMD2(middle, max(base, floor))
        func area(_ place: SIMD2<Float>) -> Area { Area(place.x - half, place.y - size, 2 * half, size + 6) }
        let hit = texts.filter(area(home).meets)
        guard let top = hit.map(\.origin.y).min(), let left = hit.map(\.origin.x).min(), let right = hit.map({ $0.origin.x + $0.extent.x }).max(),
              let bottom = hit.map({ $0.origin.y + $0.extent.y }).max() else { return home }
        let beside = [left - 10 - half, right + 10 + half].filter { abs($0 - middle) < 130 }.map { SIMD2($0, home.y) }
        // From the middle down to the dials.
        let below = stride(from: canvas.y / 2 + 62 + size, through: canvas.y - 2 * min(64, canvas.x / 20) - 28, by: 8).map { SIMD2(middle, $0) }
        return ([SIMD2(middle, top - 10)] + beside + [SIMD2(middle, bottom + 6 + size)] + below).first { place in
            place.y >= floor && !texts.contains(where: area(place).meets)
        } ?? home
    }

    /// Foot of the upper one of two strips, the keys to begin with and 36 points below them the advice for take-off and
    /// landing: under the compass, or below the middle of a picture that is too low for that.
    static func strips(in canvas: SIMD2<Float>) -> (foot: Float, isLow: Bool) {
        176 < canvas.y / 2 - 116 ? (176, false) : (canvas.y / 2 + 130, true)
    }
}
