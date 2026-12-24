import Foundation
import simd

/// Twins of `hash2`, `parcelAt` and `lotAt` in the terrain shaders, so that hedgerow trees stand on the painted
/// hedges and houses on the painted roofs. Change them together.
enum GroundPattern {
    static let lotAxis = SIMD2<Double>(0.921060994, 0.389418342)

    /// Bends the streets of the towns; see `townBend` in the shaders.
    static func townBend(_ p: SIMD2<Double>) -> SIMD2<Double> {
        SIMD2(
            p.x + 40 * sin(p.y / 168) + 330 * sin(p.y / 2_300),
            p.y + 40 * sin(p.x / 191) + 330 * sin(p.x / 1_900 + 1.9)
        )
    }

    /// The place that `townBend` moves to `q`.
    static func townUnbent(_ q: SIMD2<Double>) -> SIMD2<Double> {
        var p = q
        // Every round brings it at least twice as near.
        for _ in 0..<16 { p += q - townBend(p) }
        return p
    }

    static func hash2(_ x: Double, _ y: Double) -> SIMD2<Double> { unpacked(seed(x, y)) }

    private static func seed(_ x: Double, _ y: Double) -> UInt32 {
        let a = UInt32(truncatingIfNeeded: Int(x)) &* 1_597_334_673, b = UInt32(truncatingIfNeeded: Int(y)) &* 3_812_015_801
        let n = (a ^ b) &* 1_597_334_673
        return n ^ (n >> 15)
    }

    private static func unpacked(_ n: UInt32) -> SIMD2<Double> { SIMD2(Double(n & 0xFFFF), Double(n >> 16)) / 65_535 }

    static func turned(_ p: SIMD2<Double>, _ axis: SIMD2<Double>) -> SIMD2<Double> {
        SIMD2(p.x * axis.x + p.y * axis.y, p.y * axis.x - p.x * axis.y)
    }

    static func turnedBack(_ q: SIMD2<Double>, _ axis: SIMD2<Double>) -> SIMD2<Double> {
        SIMD2(q.x * axis.x - q.y * axis.y, q.x * axis.y + q.y * axis.x)
    }

    struct Parcel {
        var id: SIMD2<Double>
        var district: SIMD2<Double>
        var edge: Double        // metres to the nearest side
        var along: Double
        var across: Double
        var axis: SIMD2<Double>
    }

    static func parcel(at p: SIMD2<Double>, districtSize: Double, block: SIMD2<Double>, strips: Double) -> Parcel {
        let g = p / districtSize
        let base = floor(g - 0.5)
        var nearest = 9.0
        var home = base, middle = SIMD2<Double>.zero
        for i in 0..<4 {
            let cell = base + SIMD2(Double(i & 1), Double(i >> 1))
            let place = cell + 0.15 + 0.7 * hash2(cell.x, cell.y)
            let d = simd_length_squared(place - g)
            if d < nearest { nearest = d; home = cell; middle = place }
        }
        let more = seed(home.x, home.y) &* 2_654_435_769
        let district = unpacked(more ^ (more >> 16))
        let axis = simd_normalize(district - 0.5 + 1e-3)
        var q = turned(p - middle * districtSize, axis)
        let size = block * (0.75 + 0.5 * SIMD2(district.y, district.x))
        let row = floor(q.y / size.y)
        q.x += size.x * hash2(row, home.x * 7 + home.y).x
        let cell = SIMD2(floor(q.x / size.x), row)
        let inside = q - cell * size
        let pick = hash2(cell.x + home.x * 57 + 19, cell.y + home.y * 57 + 19)
        let width = size.y / (1 + floor(pick.x * strips))
        let strip = floor(inside.y / width)
        let local = SIMD2(inside.x, inside.y - strip * width)
        let toEdge = simd_min(local, SIMD2(size.x, width) - local)
        return Parcel(
            id: hash2(cell.x * 3 + strip, cell.y * 3 + home.x + home.y * 13), district: district,
            edge: min(toEdge.x, toEdge.y), along: q.x, across: local.y, axis: axis
        )
    }

    struct Lot {
        var center: SIMD2<Double>
        /// Direction of the longer side of the house, in radians from x toward z.
        var direction: Double
        var id: SIMD2<Double>
        var isBuilt: Bool
    }

    static func lot(_ column: Double, _ row: Double, size: SIMD2<Double>) -> Lot {
        let id = hash2(column + 71, row + 71)
        let everyColumn = column - 5 * floor(column / 5), everyRow = row - 5 * floor(row / 5)
        let isStreet = everyColumn < 0.5 || everyRow < 0.5
        let isPark = hash2(floor(column / 5) + 313, floor(row / 5) + 313).x < 0.13
        let bent = turnedBack(SIMD2(column + 0.5, row + 0.5) * size, lotAxis)
        let center = townUnbent(bent)
        let side = id.x > 0.5 ? SIMD2(-lotAxis.y, lotAxis.x) : lotAxis
        let along = townUnbent(bent + side) - center
        return Lot(
            center: center, direction: atan2(along.y, along.x), id: id,
            isBuilt: id.x * id.y < 0.55 && !isStreet && !isPark
        )
    }
}
