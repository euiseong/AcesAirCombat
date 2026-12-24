import simd

/// The casing of a mirror as it appears in the picture: a shape without dents, and the frame round it. What is written
/// near a mirror asks the shape, since the frame of a long mirror that hangs aslant holds a good deal of open sky.
struct Outline {
    let points: [SIMD2<Float>]
    let box: Area
    /// 1 if the points run clockwise in the picture, -1 if not.
    private let turn: Float

    init(_ points: [SIMD2<Float>]) {
        self.points = points
        let first = points.first ?? .zero
        let low = points.reduce(first, simd_min), high = points.reduce(first, simd_max)
        box = Area(low.x, low.y, high.x - low.x, high.y - low.y)
        var twice: Float = 0
        for (a, b) in zip(points, points.dropFirst() + [first]) { twice += a.x * b.y - b.x * a.y }
        turn = twice >= 0 ? 1 : -1
    }

    /// How far outside one side of the shape a point lies, below zero on its inner side. Y runs down in the picture, so
    /// the inside of a clockwise shape lies to the right of each side.
    private func out(_ point: SIMD2<Float>, of a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float? {
        let side = b - a, length = simd_length(side)
        return length > 1e-5 ? -turn * (side.x * (point.y - a.y) - side.y * (point.x - a.x)) / length : nil
    }

    private var sides: Zip2Sequence<[SIMD2<Float>], [SIMD2<Float>]> { zip(points, Array(points.dropFirst()) + [points[0]]) }

    /// Whether the point lies in the shape, or nearer to it than `margin`.
    func contains(_ point: SIMD2<Float>, margin: Float = 0) -> Bool {
        guard points.count > 2 else { return false }
        return !sides.contains { (out(point, of: $0, $1) ?? -1) > margin }
    }

    /// Whether the area and the shape have a place in common: they have none if a side of the shape has the whole area
    /// beyond itself.
    func meets(_ area: Area) -> Bool {
        guard points.count > 2, box.meets(area) else { return false }
        let low = area.origin, high = area.origin + area.extent
        let corners = [low, SIMD2(high.x, low.y), high, SIMD2(low.x, high.y)]
        return !sides.contains { a, b in corners.allSatisfy { (out($0, of: a, b) ?? -1) >= 0 } }
    }
}
