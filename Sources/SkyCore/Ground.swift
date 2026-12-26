import Foundation
import simd

/// The measured ground of a region, unpacked for reading a great many times a second. Everything is mirrored at the edge
/// of the measurements, 120 km from the middle.
final class Ground: @unchecked Sendable {
    // Never written again once `init` is done.
    private let heights: UnsafeMutablePointer<Float>
    private let shores: UnsafeMutablePointer<Int8>
    private let covers: UnsafeMutablePointer<SIMD4<UInt8>>
    private let distances: UnsafeMutablePointer<Float>
    private let fresh: [UInt8]
    /// The lowest ground within a couple of kilometres, smoothed.
    private let floors: [Float]
    private let streams: LineIndex, roads: LineIndex

    /// The heights have a frame of mirrored cells around them, for the curve through four cells in a row.
    private static let frame = 2
    private static let framed = GroundMap.heightSide + 2 * frame
    private static let floorSpacing = 800.0, floorSide = 301

    init(_ map: GroundMap) {
        let side = GroundMap.heightSide, framed = Self.framed, cells = side * side
        let heights = UnsafeMutablePointer<Float>.allocate(capacity: framed * framed)
        for row in 0..<framed {
            func inside(_ index: Int) -> Int {
                let cell = index - Self.frame
                return cell < 0 ? -cell : cell >= side ? 2 * (side - 1) - cell : cell
            }
            let from = inside(row) * side
            for column in 0..<framed { heights[row * framed + column] = GroundMap.height(code: map.heights[from + inside(column)]) }
        }
        self.heights = heights
        shores = .allocate(capacity: map.shores.count)
        shores.initialize(from: map.shores, count: map.shores.count)
        covers = .allocate(capacity: cells)
        covers.initialize(from: map.covers, count: cells)
        distances = .allocate(capacity: 256)
        distances.initialize(from: GroundMap.distances, count: 256)
        fresh = map.fresh

        let wide = Self.floorSide, step = 8
        var lowest = [Float](repeating: 0, count: wide * wide)
        for row in 0..<wide {
            for column in 0..<wide {
                var low = Float.infinity
                for z in stride(from: max(row * step - step, 0), through: min(row * step + step, side - 1), by: 2) {
                    for x in stride(from: max(column * step - step, 0), through: min(column * step + step, side - 1), by: 2) {
                        low = min(low, heights[(z + Self.frame) * framed + x + Self.frame])
                    }
                }
                lowest[row * wide + column] = low
            }
        }
        for _ in 0..<3 {
            let old = lowest
            for row in 0..<wide {
                for column in 0..<wide {
                    var sum: Float = 0
                    for z in -1...1 { for x in -1...1 { sum += old[min(max(row + z, 0), wide - 1) * wide + min(max(column + x, 0), wide - 1)] } }
                    lowest[row * wide + column] = sum / 9
                }
            }
        }
        floors = lowest

        streams = LineIndex(map.streams.flatMap { stream in
            zip(stream.points.indices, stream.points.indices.dropFirst()).map { a, b in
                LineIndex.Piece(from: stream.points[a], to: stream.points[b], levels: SIMD2(stream.levels[a], stream.levels[b]),
                                halfWidths: SIMD2(stream.halfWidths[a], stream.halfWidths[b]))
            }
        }, reach: Float(Self.streamReach))
        roads = LineIndex(map.roads.flatMap { road in
            zip(road, road.dropFirst()).map { LineIndex.Piece(from: $0, to: $1, levels: .zero, halfWidths: .zero) }
        }, reach: Float(GroundCover.farFromRoad))
    }

    deinit {
        heights.deallocate()
        shores.deallocate()
        covers.deallocate()
        distances.deallocate()
    }

    /// Back and forth between the edges.
    @inline(__always)
    static func folded(_ value: Double) -> Double {
        let reach = GroundMap.reach
        guard abs(value) > reach else { return value }
        let turns = (value + reach) / (4 * reach), within = (turns - turns.rounded(.down)) * 4 * reach
        return within <= 2 * reach ? within - reach : 3 * reach - within
    }

    // All of these want folded places.

    /// Height and how it changes per metre to the east and to the south, on a smooth surface through the measurements.
    @inline(__always)
    func height(_ x: Double, _ z: Double) -> (height: Float, east: Float, south: Float) {
        let u = (x + GroundMap.reach) / GroundMap.heightSpacing, v = (z + GroundMap.reach) / GroundMap.heightSpacing
        let column = min(max(Int(u), 0), GroundMap.heightSide - 2), row = min(max(Int(v), 0), GroundMap.heightSide - 2)
        let (across, acrossSlope) = Self.curve(Float(u - Double(column))), (down, downSlope) = Self.curve(Float(v - Double(row)))
        let first = heights + (row + Self.frame - 1) * Self.framed + column + Self.frame - 1
        @inline(__always) func line(_ index: Int) -> SIMD4<Float> { UnsafeRawPointer(first + index * Self.framed).loadUnaligned(as: SIMD4<Float>.self) }
        let a = line(0), b = line(1), c = line(2), d = line(3)
        let along = SIMD4(simd_dot(a, across), simd_dot(b, across), simd_dot(c, across), simd_dot(d, across))
        let slopes = SIMD4(simd_dot(a, acrossSlope), simd_dot(b, acrossSlope), simd_dot(c, acrossSlope), simd_dot(d, acrossSlope))
        let perMetre = Float(1 / GroundMap.heightSpacing)
        return (simd_dot(along, down), simd_dot(slopes, down) * perMetre, simd_dot(along, downSlope) * perMetre)
    }

    /// Shares of four neighbours in a value between the middle two (Catmull and Rom's curve), and in its slope.
    @inline(__always)
    private static func curve(_ t: Float) -> (SIMD4<Float>, SIMD4<Float>) {
        let square = t * t, cube = square * t
        return (
            SIMD4(-cube + 2 * square - t, 3 * cube - 5 * square + 2, -3 * cube + 4 * square + t, cube - square) * 0.5,
            SIMD4(-3 * square + 4 * t - 1, 9 * square - 10 * t, -9 * square + 8 * t + 1, 3 * square - 2 * t) * 0.5
        )
    }

    /// Metres from the shore, positive on the water.
    @inline(__always)
    func shore(_ x: Double, _ z: Double) -> Float {
        let side = GroundMap.shoreSide
        let u = (x + GroundMap.reach) / GroundMap.shoreSpacing, v = (z + GroundMap.reach) / GroundMap.shoreSpacing
        let column = min(max(Int(u), 0), side - 2), row = min(max(Int(v), 0), side - 2), a = Float(u - Double(column)), b = Float(v - Double(row))
        let at = shores + row * side + column
        @inline(__always) func distance(_ index: Int) -> Float { distances[Int(UInt8(bitPattern: at[index]))] }
        let north = distance(0) + (distance(1) - distance(0)) * a, south = distance(side) + (distance(side + 1) - distance(side)) * a
        return north + (south - north) * b
    }

    /// 1 where the nearest water is a river or a lake, 0 where it is the sea.
    @inline(__always)
    func freshness(_ x: Double, _ z: Double) -> Float {
        fresh.withUnsafeBufferPointer { cells in
            Self.between(x, z, spacing: GroundMap.freshSpacing, side: GroundMap.freshSide) { Float(cells[$0]) } / 255
        }
    }

    @inline(__always)
    func floor(_ x: Double, _ z: Double) -> Float {
        floors.withUnsafeBufferPointer { cells in Self.between(x, z, spacing: Self.floorSpacing, side: Self.floorSide) { cells[$0] } }
    }

    /// Shares of wood, houses and farmland, 0 to 1.
    @inline(__always)
    func cover(_ x: Double, _ z: Double) -> SIMD4<Float> {
        let side = GroundMap.heightSide
        let u = (x + GroundMap.reach) / GroundMap.heightSpacing, v = (z + GroundMap.reach) / GroundMap.heightSpacing
        let column = min(max(Int(u), 0), side - 2), row = min(max(Int(v), 0), side - 2), a = Float(u - Double(column)), b = Float(v - Double(row))
        let at = covers + row * side + column
        let north = simd_mix(SIMD4<Float>(at[0]), SIMD4<Float>(at[1]), SIMD4(repeating: a))
        let south = simd_mix(SIMD4<Float>(at[side]), SIMD4<Float>(at[side + 1]), SIMD4(repeating: a))
        return simd_mix(north, south, SIMD4(repeating: b)) / 255
    }

    @inline(__always)
    private static func between(_ x: Double, _ z: Double, spacing: Double, side: Int, _ cell: (Int) -> Float) -> Float {
        let u = (x + GroundMap.reach) / spacing, v = (z + GroundMap.reach) / spacing
        let column = min(max(Int(u), 0), side - 2), row = min(max(Int(v), 0), side - 2), a = Float(u - Double(column)), b = Float(v - Double(row))
        let index = row * side + column
        let north = cell(index) * (1 - a) + cell(index + 1) * a, south = cell(index + side) * (1 - a) + cell(index + side + 1) * a
        return north * (1 - b) + south * b
    }

    /// How far a small river makes itself felt.
    static let streamReach = 260.0

    /// Cuts the beds of small rivers into ground of the given height. Of several that are near each does its part, and the
    /// lowest counts: that way nothing jumps where one comes nearer than another.
    /// - Returns: metres to the nearest bank, negative on the water, or nil when there is no small river near
    @inline(__always)
    func cutStreams(_ x: Double, _ z: Double, into height: inout Double) -> Double? {
        let place = SIMD2(Float(x), Float(z)), land = Float(height)
        var nearest = Float.infinity, lowest = land
        streams.visit(place) { piece in
            let (away, share) = piece.distance(to: place)
            let bank = away - (piece.halfWidths.x + (piece.halfWidths.y - piece.halfWidths.x) * share)
            nearest = min(nearest, bank)
            let level = piece.levels.x + (piece.levels.y - piece.levels.x) * share
            guard bank < Self.valley && level < land else { return }
            let rise = max(bank / Self.valley, 0)
            lowest = min(lowest, level + (land - level) * rise * rise * (3 - 2 * rise))
        }
        height = Double(lowest)
        return nearest < Float(Self.streamReach) - 40 ? Double(nearest) : nil
    }

    /// Metres from a small river to where its valley ends.
    private static let valley: Float = 150

    @inline(__always)
    func road(_ x: Double, _ z: Double) -> Double {
        let place = SIMD2(Float(x), Float(z))
        var nearest = Float(GroundCover.farFromRoad)
        roads.visit(place) { nearest = min(nearest, $0.distance(to: place).away) }
        return Double(nearest)
    }
}

/// Pieces of lines, found by place.
private struct LineIndex: Sendable {
    struct Piece: Sendable {
        var from, to: SIMD2<Float>
        /// At the two ends.
        var levels, halfWidths: SIMD2<Float>

        @inline(__always)
        func distance(to place: SIMD2<Float>) -> (away: Float, share: Float) {
            let along = to - from, offset = place - from
            let share = min(max(simd_dot(offset, along) / max(simd_length_squared(along), 1), 0), 1)
            return (simd_length(offset - along * share), share)
        }
    }

    private static let cell: Float = 400, side = 601
    private let pieces: [Piece]
    /// Where the list of each cell begins in `members`.
    private var starts = [Int32](repeating: 0, count: side * side + 1)
    private var members: [Int32] = []

    init(_ pieces: [Piece], reach: Float) {
        self.pieces = pieces
        func cells(_ piece: Piece, _ body: (Int) -> Void) {
            let low = (simd_min(piece.from, piece.to) - reach + Float(GroundMap.reach)) / Self.cell
            let high = (simd_max(piece.from, piece.to) + reach + Float(GroundMap.reach)) / Self.cell
            let columns = max(Int(low.x), 0)...max(min(Int(high.x), Self.side - 1), 0), rows = max(Int(low.y), 0)...max(min(Int(high.y), Self.side - 1), 0)
            for row in rows {
                for column in columns {
                    // The circle round the cell has to come within reach of the piece.
                    let middle = SIMD2(Float(column) + 0.5, Float(row) + 0.5) * Self.cell - Float(GroundMap.reach)
                    if piece.distance(to: middle).away < reach + 0.71 * Self.cell { body(row * Self.side + column) }
                }
            }
        }
        for piece in pieces { cells(piece) { starts[$0 + 1] += 1 } }
        for index in 1..<starts.count { starts[index] += starts[index - 1] }
        var next = starts
        members = [Int32](repeating: 0, count: Int(starts[starts.count - 1]))
        for (index, piece) in pieces.enumerated() {
            cells(piece) { cell in
                members[Int(next[cell])] = Int32(index)
                next[cell] += 1
            }
        }
    }

    @inline(__always)
    func visit(_ place: SIMD2<Float>, _ body: (Piece) -> Void) {
        let column = min(max(Int((place.x + Float(GroundMap.reach)) / Self.cell), 0), Self.side - 1)
        let row = min(max(Int((place.y + Float(GroundMap.reach)) / Self.cell), 0), Self.side - 1)
        let cell = row * Self.side + column
        for index in Int(starts[cell])..<Int(starts[cell + 1]) { body(pieces[Int(members[index])]) }
    }
}
