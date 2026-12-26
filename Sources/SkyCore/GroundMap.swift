import Compression
import Foundation
import simd

/// The measured ground of a region, as `MapMaker` has written it: heights, shores and ground cover on grids, rivers and
/// roads as lines. It covers 240 km by 240 km around the middle; beyond that the country is mirrored at the edge.
public struct GroundMap: Sendable {
    /// Metres from the middle to the edges of the grids.
    public static let reach = 120_000.0
    public static let heightSpacing = 100.0
    public static let heightSide = 2_401
    public static let shoreSpacing = 50.0
    public static let shoreSide = 4_801
    public static let freshSpacing = 400.0
    public static let freshSide = 601

    /// Coded, see `height(code:)`. Rows run east, from north to south.
    public var heights: [UInt16]
    /// Signed distance to the nearest shore, positive on the water. Coded, see `distance(code:)`.
    public var shores: [Int8]
    /// 255 where the nearest water is a river or a lake, 0 where it is the sea.
    public var fresh: [UInt8]
    /// Share of each cell of the height grid that is wood, houses and farmland, 0 to 255.
    public var covers: [SIMD4<UInt8>]
    public var streams: [Stream]
    public var roads: [[SIMD2<Float>]]

    /// A river too narrow for the grid of the shores.
    public struct Stream: Sendable {
        public var points: [SIMD2<Float>]
        /// Of the water, at each point. It never rises on the way down.
        public var levels: [Float]
        /// Half the width, at each point.
        public var halfWidths: [Float]

        public init(points: [SIMD2<Float>], levels: [Float], halfWidths: [Float]) {
            self.points = points
            self.levels = levels
            self.halfWidths = halfWidths
        }
    }

    public init(heights: [UInt16], shores: [Int8], fresh: [UInt8], covers: [SIMD4<UInt8>], streams: [Stream], roads: [[SIMD2<Float>]]) {
        self.heights = heights
        self.shores = shores
        self.fresh = fresh
        self.covers = covers
        self.streams = streams
        self.roads = roads
    }

    // MARK: Codes

    /// Steps of 25 cm up to 100 m, then of a metre: plains show a step that mountains hide.
    @inline(__always)
    public static func height(code: UInt16) -> Float { code <= 400 ? Float(code) * 0.25 : Float(code) - 300 }

    public static func code(height: Double) -> UInt16 {
        UInt16((height <= 100 ? height * 4 : height + 300).rounded().clamped(0, 65_535))
    }

    private static let farthest = 8_000.0
    /// Metres by code: fine near the shore, coarse far from it.
    public static let distances: [Float] = (0...255).map { index in
        let code = Double(Int8(bitPattern: UInt8(index))) / 127
        return Float(code * abs(code) * farthest)
    }

    public static func code(distance: Double) -> Int8 {
        let share = (abs(distance) / farthest).squareRoot().clamped(0, 1) * 127
        return Int8((distance < 0 ? -share : share).rounded())
    }
}

// MARK: - The file

/// Eight letters, then parts, each a length and that many bytes of LZMA. Grids are written as differences from what the
/// neighbours to the west and north lead one to expect.
extension GroundMap {
    private static let mark = Array("ACEMAP01".utf8)

    public struct Fault: Error, CustomStringConvertible {
        public let description: String
    }

    public init(contentsOf file: URL) throws {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        var reader = Reader(bytes: [UInt8](data), name: file.lastPathComponent)
        guard reader.take(8) == Self.mark[...] else { throw Fault(description: "\(file.lastPathComponent) is not a map") }
        let side = Self.heightSide, cells = side * side, shoreCells = Self.shoreSide * Self.shoreSide
        // The parts are independent, and unpacking is most of the work.
        let parts = try (0..<9).map { _ in try reader.part() }
        let sizes = [cells, cells, shoreCells, Self.freshSide * Self.freshSide, cells, cells, cells]
        nonisolated(unsafe) var unpacked = [[UInt8]](repeating: [], count: 9)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: 9) { index in
            var bytes = Self.unpack(parts[index])
            if index >= 2 && index < 7 && bytes.count == sizes[index] {
                Self.undoDifferences(&bytes, side: index == 2 ? Self.shoreSide : index == 3 ? Self.freshSide : side)
            }
            lock.lock()
            unpacked[index] = bytes
            lock.unlock()
        }
        for (index, size) in sizes.enumerated() where unpacked[index].count != size {
            throw Fault(description: "\(file.lastPathComponent) is damaged in part \(index)")
        }

        var heights = [UInt16](repeating: 0, count: cells)
        unpacked[0].withUnsafeBufferPointer { low in
            unpacked[1].withUnsafeBufferPointer { high in
                heights.withUnsafeMutableBufferPointer { out in
                    for index in 0..<cells {
                        let difference = UInt16(low[index]) | UInt16(high[index]) << 8
                        out[index] = Self.expected(out, index, side) &+ (difference >> 1 ^ (0 &- (difference & 1)))
                    }
                }
            }
        }
        self.heights = heights
        shores = unpacked[2].map { Int8(bitPattern: $0) }
        fresh = unpacked[3]
        let (wood, town, farm) = (unpacked[4], unpacked[5], unpacked[6])
        // Written in fifths, the farmland as the difference from all that is neither wood nor town.
        covers = (0..<cells).map {
            let share = (farm[$0] &+ Self.open(wood[$0], town[$0])) % 6
            return SIMD4(min(wood[$0], 5) * 51, min(town[$0], 5) * 51, share * 51, 0)
        }

        var lines = Reader(bytes: unpacked[7], name: file.lastPathComponent)
        streams = try (0..<lines.count()).map { _ in
            var stream = Stream(points: [], levels: [], halfWidths: [])
            for _ in 0..<(try lines.count()) {
                stream.points.append(try lines.point())
                stream.levels.append(Float(try lines.short()) * 0.1)
                stream.halfWidths.append(Float(try lines.short()) * 0.1)
            }
            return stream
        }
        lines = Reader(bytes: unpacked[8], name: file.lastPathComponent)
        roads = try (0..<lines.count()).map { _ in try (0..<lines.count()).map { _ in try lines.point() } }
    }

    public func write(to file: URL) throws {
        let cells = heights.count, side = Self.heightSide
        var low = [UInt8](repeating: 0, count: cells), high = low
        heights.withUnsafeBufferPointer { heights in
            for index in 0..<cells {
                let difference = Int16(bitPattern: heights[index] &- Self.expected(heights, index, side))
                let folded = UInt16(bitPattern: difference << 1 ^ difference >> 15)
                low[index] = UInt8(folded & 0xFF)
                high[index] = UInt8(folded >> 8)
            }
        }
        func differences(_ bytes: [UInt8], side: Int) -> [UInt8] {
            bytes.withUnsafeBufferPointer { bytes in bytes.indices.map { bytes[$0] &- Self.expected(bytes, $0, side) } }
        }
        func fifths(_ lane: Int) -> [UInt8] { covers.map { UInt8((Int($0[lane]) + 25) / 51) } }
        let wood = fifths(0), town = fifths(1), farm = fifths(2)
        let farmDifference = farm.indices.map { (farm[$0] + 6 - Self.open(wood[$0], town[$0])) % 6 }
        var streamBytes = Writer(), roadBytes = Writer()
        streamBytes.count(streams.count)
        for stream in streams {
            streamBytes.count(stream.points.count)
            for index in stream.points.indices {
                streamBytes.point(stream.points[index])
                streamBytes.short(Int((stream.levels[index] * 10).rounded()))
                streamBytes.short(Int((stream.halfWidths[index] * 10).rounded()))
            }
        }
        roadBytes.count(roads.count)
        for road in roads {
            roadBytes.count(road.count)
            road.forEach { roadBytes.point($0) }
        }
        var out = Writer()
        out.bytes = Self.mark
        for part in [low, high, differences(shores.map { UInt8(bitPattern: $0) }, side: Self.shoreSide), differences(fresh, side: Self.freshSide),
                     differences(wood, side: side), differences(town, side: side), differences(farmDifference, side: side), streamBytes.bytes, roadBytes.bytes] {
            let packed = Self.pack(part)
            out.count(part.count)
            out.count(packed.count)
            out.bytes += packed
        }
        try Data(out.bytes).write(to: file, options: .atomic)
    }

    @inline(__always)
    private static func expected<Cell: FixedWidthInteger>(_ cells: UnsafeBufferPointer<Cell>, _ index: Int, _ side: Int) -> Cell {
        if index >= side && index % side > 0 { return cells[index - 1] &+ cells[index - side] &- cells[index - side - 1] }
        return index >= side ? cells[index - side] : index > 0 ? cells[index - 1] : 0
    }

    @inline(__always)
    private static func expected<Cell: FixedWidthInteger>(_ cells: UnsafeMutableBufferPointer<Cell>, _ index: Int, _ side: Int) -> Cell {
        expected(UnsafeBufferPointer(cells), index, side)
    }

    private static func open(_ wood: UInt8, _ town: UInt8) -> UInt8 { 5 - min(wood &+ town, 5) }

    private static func undoDifferences(_ bytes: inout [UInt8], side: Int) {
        bytes.withUnsafeMutableBufferPointer { bytes in
            for index in bytes.indices { bytes[index] = bytes[index] &+ expected(bytes, index, side) }
        }
    }

    private static func pack(_ bytes: [UInt8]) -> [UInt8] {
        [UInt8](unsafeUninitializedCapacity: bytes.count + 4_096) { out, count in
            count = compression_encode_buffer(out.baseAddress!, out.count, bytes, bytes.count, nil, COMPRESSION_LZMA)
            precondition(count > 0 || bytes.isEmpty, "the part would not pack")
        }
    }

    private static func unpack(_ part: (size: Int, packed: ArraySlice<UInt8>)) -> [UInt8] {
        // One byte more, so that a part that is too long does not pass for a whole one.
        [UInt8](unsafeUninitializedCapacity: part.size + 1) { out, count in
            count = part.packed.withUnsafeBufferPointer {
                compression_decode_buffer(out.baseAddress!, out.count, $0.baseAddress!, $0.count, nil, COMPRESSION_LZMA)
            }
        }
    }

    private struct Reader {
        let bytes: [UInt8]
        let name: String
        var next = 0

        init(bytes: [UInt8], name: String) {
            self.bytes = bytes
            self.name = name
        }

        mutating func take(_ count: Int) -> ArraySlice<UInt8> {
            let from = next
            next = min(next + max(count, 0), bytes.count)
            return bytes[from..<next]
        }

        private mutating func number(_ size: Int) throws -> UInt32 {
            let taken = take(size)
            guard taken.count == size else { throw Fault(description: "\(name) ends too early") }
            return taken.reversed().reduce(0) { $0 << 8 | UInt32($1) }
        }

        mutating func count() throws -> Int { Int(try number(4)) }
        mutating func short() throws -> Int16 { Int16(bitPattern: UInt16(try number(2))) }
        /// To four metres.
        mutating func point() throws -> SIMD2<Float> { SIMD2(Float(try short()), Float(try short())) * 4 }

        mutating func part() throws -> (size: Int, packed: ArraySlice<UInt8>) {
            let size = try count(), length = try count(), packed = take(length)
            guard packed.count == length, length > 0, size < 1 << 28 else { throw Fault(description: "\(name) ends too early") }
            return (size, packed)
        }
    }

    private struct Writer {
        var bytes: [UInt8] = []
        mutating func count(_ value: Int) { for shift in [0, 8, 16, 24] { bytes.append(UInt8(truncatingIfNeeded: value >> shift)) } }
        mutating func short(_ value: Int) { for shift in [0, 8] { bytes.append(UInt8(truncatingIfNeeded: min(max(value, -32_768), 32_767) >> shift)) } }
        mutating func point(_ point: SIMD2<Float>) {
            short(Int((point.x / 4).rounded()))
            short(Int((point.y / 4).rounded()))
        }
    }
}
