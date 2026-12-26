import Dispatch
import Foundation
import Metal
import simd
import SkyCore

/// One square of ground at one level of detail. Level 0 is the finest.
struct TileKey: Hashable {
    var level: Int32
    var x: Int32    // in tiles of this level, from the world origin
    var z: Int32

    static let finestSize = 512.0
    static let coarsest: Int32 = 8

    static func size(level: Int32) -> Double { finestSize * Double(1 << level) }
    var size: Double { Self.size(level: level) }
    var originX: Double { Double(x) * size }
    var originZ: Double { Double(z) * size }

    func child(_ quadrant: Int) -> TileKey {
        TileKey(level: level - 1, x: x * 2 + Int32(quadrant & 1), z: z * 2 + Int32(quadrant >> 1))
    }

    /// Horizontal distance from a point to the nearest part of the tile, squared.
    func distanceSquared(x px: Double, z pz: Double) -> Double {
        let dx = max(originX - px, px - originX - size, 0)
        let dz = max(originZ - pz, pz - originZ - size, 0)
        return dx * dx + dz * dz
    }
}

/// Computes tiles on background threads and keeps them in a fixed pool of GPU memory.
///
/// Each tile holds the ground twice: at its own spacing and at that of the next coarser level. The shaders blend
/// from one to the other with distance, so that when a coarser tile takes over it already looks the same.
final class TerrainTiles {
    /// Quads along a tile side. The shading data is twice as fine as the mesh.
    static let quads = 64
    static let texels = quads * 2 + 1
    static let coarseTexels = quads + 1
    static let vertices = (quads + 1) * (quads + 1)
    static let slots = 512

    final class Tile {
        let key: TileKey
        let slot: Int
        var isReady = false
        var lastUsed: UInt64
        var quarters = [Quarter](repeating: Quarter(), count: 4)

        init(key: TileKey, slot: Int, lastUsed: UInt64) {
            self.key = key
            self.slot = slot
            self.lastUsed = lastUsed
        }

    }

    /// What the culling needs to know about a quarter of a tile.
    struct Quarter {
        var lowest = Float.infinity
        var highest = -Float.infinity
        /// How far, in metres, the ground strays from the mesh when only every 2nd, 4th, 8th or 16th vertex is used.
        var error = SIMD4<Float>.zero
        /// Neither water nor houses: a cheaper shader will do.
        var isPlain = true
    }

    /// Own height and coarser height for every mesh vertex of every slot.
    let heights: MTLBuffer
    let shape: MTLTexture           // normal x and z, wood minus town, farmland or fresh water
    let shore: MTLTexture           // signed water depth, distance to the road
    let coarseShape: MTLTexture
    let coarseShore: MTLTexture
    /// Height above the sea, up to `lowlandRange`. Beaches are painted by it: the mesh is too rough a measure, because
    /// its height near the water jumps by a metre or more when it changes to fewer triangles.
    let lowland: MTLTexture
    let coarseLowland: MTLTexture

    static let depthRange: Float = 64
    static let lowlandRange = 8.0

    private var tiles: [TileKey: Tile] = [:]
    private var freeSlots = Array(0..<TerrainTiles.slots)
    private var pending = 0
    private let workers = DispatchQueue(label: "terrain tiles", qos: .userInitiated, attributes: .concurrent)
    private let lock = NSLock()
    private var finished: [(Tile, [Quarter])] = []
    private(set) var frame: UInt64 = 0

    /// Frames that may still be on the GPU when a slot is written again.
    private static let framesInFlight: UInt64 = 4
    private static let parallelBuilds = 3

    var count: Int { tiles.count }
    var isIdle: Bool { pending == 0 }

    init(device: MTLDevice) throws {
        func array(_ format: MTLPixelFormat, side: Int) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor()
            descriptor.textureType = .type2DArray
            descriptor.pixelFormat = format
            descriptor.width = side
            descriptor.height = side
            descriptor.arrayLength = Self.slots
            descriptor.storageMode = .shared
            descriptor.usage = .shaderRead
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
            return texture
        }
        shape = try array(.rgba8Unorm, side: Self.texels)
        shore = try array(.rg16Snorm, side: Self.texels)
        coarseShape = try array(.rgba8Unorm, side: Self.coarseTexels)
        coarseShore = try array(.rg16Snorm, side: Self.coarseTexels)
        lowland = try array(.r8Unorm, side: Self.texels)
        coarseLowland = try array(.r8Unorm, side: Self.coarseTexels)
        let bytes = Self.slots * Self.vertices * MemoryLayout<SIMD2<Float>>.stride
        guard let buffer = device.makeBuffer(length: bytes, options: .storageModeShared) else { throw RenderError.resourceCreationFailed }
        heights = buffer
    }

    /// Takes in what the background threads have finished. Call once per frame.
    func beginFrame() {
        frame += 1
        lock.lock()
        let done = finished
        finished.removeAll(keepingCapacity: true)
        lock.unlock()
        for (tile, quarters) in done {
            tile.quarters = quarters
            tile.isReady = true
            pending -= 1
        }
    }

    /// The tile if it can be drawn now. Asking keeps it in memory.
    func ready(_ key: TileKey) -> Tile? {
        guard let tile = tiles[key] else { return nil }
        tile.lastUsed = frame
        return tile.isReady ? tile : nil
    }

    func isKnown(_ key: TileKey) -> Bool {
        guard let tile = tiles[key] else { return false }
        tile.lastUsed = frame
        return true
    }

    /// Starts on the most important of the missing tiles, a few at a time so that the order can still change.
    func build(_ wanted: [TileKey], of terrain: any TerrainSource) {
        for key in wanted {
            guard pending < Self.parallelBuilds * 2, let tile = reserve(key) else { return }
            pending += 1
            workers.async { [self] in finish(tile, terrain) }
        }
    }

    /// Builds everything asked for before returning, on all cores.
    func buildNow(_ wanted: [TileKey], of terrain: any TerrainSource) {
        let reserved = wanted.compactMap { reserve($0) }
        pending += reserved.count
        DispatchQueue.concurrentPerform(iterations: reserved.count) { finish(reserved[$0], terrain) }
        waitForBuilds()
    }

    private func waitForBuilds() { workers.sync(flags: .barrier) {} }

    /// Forgets every tile, for a change of theater.
    func removeAll() {
        waitForBuilds()
        beginFrame()
        frame += Self.framesInFlight
        tiles.removeAll()
        freeSlots = Array(0..<Self.slots)
    }

    private func reserve(_ key: TileKey) -> Tile? {
        guard tiles[key] == nil else { return nil }
        let slot: Int
        if let free = freeSlots.popLast() {
            slot = free
        } else {
            let oldest = tiles.values.filter { $0.isReady && $0.lastUsed + Self.framesInFlight < frame }.min { $0.lastUsed < $1.lastUsed }
            guard let oldest else { return nil }
            tiles[oldest.key] = nil
            slot = oldest.slot
        }
        let tile = Tile(key: key, slot: slot, lastUsed: frame)
        tiles[key] = tile
        return tile
    }

    private func finish(_ tile: Tile, _ terrain: any TerrainSource) {
        let quarters = compute(tile.key, slot: tile.slot, terrain)
        lock.lock()
        finished.append((tile, quarters))
        lock.unlock()
    }

    // MARK: Background work

    private func compute(_ key: TileKey, slot: Int, _ terrain: any TerrainSource) -> [Quarter] {
        // Two samples beyond each side, so that slopes agree with the neighbours' at both spacings.
        let border = 2, texels = Self.texels, side = texels + 2 * border
        let step = key.size / Double(texels - 1)
        let originX = key.originX, originZ = key.originZ
        let ground = [Relief](unsafeUninitializedCapacity: side * side) { out, count in
            for row in 0..<side {
                for column in 0..<side {
                    let x = originX + Double(column - border) * step, z = originZ + Double(row - border) * step
                    (out.baseAddress! + row * side + column).initialize(to: terrain.relief(x: x, z: z))
                }
            }
            count = side * side
        }

        var isPlain = [true, true, true, true]
        ground.withUnsafeBufferPointer { ground in
            for spacing in [1, 2] {
                let count = (texels - 1) / spacing + 1
                var shapes = [SIMD4<UInt8>](repeating: .zero, count: count * count)
                var shores = [SIMD2<Int16>](repeating: .zero, count: count * count)
                var lows = [UInt8](repeating: 0, count: count * count)
                for row in 0..<count {
                    for column in 0..<count {
                        let index = (row * spacing + border) * side + column * spacing + border
                        let here = ground[index]
                        let run = 2 * Double(spacing) * step
                        let slopeX = (ground[index + spacing].height - ground[index - spacing].height) / run
                        let slopeZ = (ground[index + spacing * side].height - ground[index - spacing * side].height) / run
                        let steep = slopeX * slopeX + slopeZ * slopeZ
                        let cover = terrain.cover(
                            x: originX + Double(column * spacing) * step, z: originZ + Double(row * spacing) * step,
                            relief: here, slope: steep.squareRoot()
                        )
                        if here.depth >= 0 || cover.town > 0.15 {
                            // The row or column in the middle belongs to the quarters on both sides.
                            let middle = (count - 1) / 2
                            for quadrant in 0..<4 {
                                let isColumn = quadrant & 1 == 0 ? column <= middle : column >= middle
                                let isRow = quadrant >> 1 == 0 ? row <= middle : row >= middle
                                if isColumn && isRow { isPlain[quadrant] = false }
                            }
                        }
                        let up = 1 / (1 + steep).squareRoot()
                        // River banks count as half fresh, or the blend at the water's edge would pass for sea and get surf.
                        let isBank = here.fresh > 0.5 && here.depth > -1
                        let use = here.depth > 0 ? here.fresh : isBank ? max(cover.farm, 0.55) : cover.farm
                        let packed = SIMD4<Double>(
                            0.5 - 0.5 * slopeX * up, 0.5 - 0.5 * slopeZ * up, 0.5 + 0.5 * (cover.forest - cover.town), use
                        )
                        shapes[row * count + column] = SIMD4<UInt8>(clamping: simd_int(packed * 255 + 0.5))
                        // Beaches are for the sea: a river counts as high up.
                        lows[row * count + column] = here.fresh > 0.5 ? 255 : UInt8((here.height / Self.lowlandRange).clamped(0, 1) * 255 + 0.5)
                        let edge = SIMD2<Double>(here.depth / Double(Self.depthRange), cover.road / GroundCover.farFromRoad)
                        shores[row * count + column] = SIMD2<Int16>(clamping: simd_int(simd_clamp(edge, SIMD2(repeating: -1), SIMD2(repeating: 1)) * 32_767))
                    }
                }
                let region = MTLRegionMake2D(0, 0, count, count)
                (spacing == 1 ? shape : coarseShape).replace(region: region, mipmapLevel: 0, slice: slot, withBytes: shapes, bytesPerRow: count * 4, bytesPerImage: 0)
                (spacing == 1 ? shore : coarseShore).replace(region: region, mipmapLevel: 0, slice: slot, withBytes: shores, bytesPerRow: count * 4, bytesPerImage: 0)
                (spacing == 1 ? lowland : coarseLowland).replace(region: region, mipmapLevel: 0, slice: slot, withBytes: lows, bytesPerRow: count, bytesPerImage: 0)
            }

            /// Height at a mesh vertex.
            @inline(__always) func height(_ column: Int, _ row: Int) -> Float {
                Float(ground[(row * 2 + border) * side + column * 2 + border].height)
            }
            let out = heights.contents().assumingMemoryBound(to: SIMD2<Float>.self) + slot * Self.vertices
            for row in 0...Self.quads {
                for column in 0...Self.quads {
                    let own = height(column, row)
                    // The same place on the coarser mesh, whose triangles split along the falling diagonal.
                    let coarse: Float
                    switch (column & 1, row & 1) {
                    case (0, 0): coarse = own
                    case (1, 0): coarse = (height(column - 1, row) + height(column + 1, row)) / 2
                    case (0, _): coarse = (height(column, row - 1) + height(column, row + 1)) / 2
                    default: coarse = (height(column - 1, row + 1) + height(column + 1, row - 1)) / 2
                    }
                    out[row * (Self.quads + 1) + column] = SIMD2(own, coarse)
                }
            }
        }
        return (0..<4).map {
            var result = quarter(of: slot, column: ($0 & 1) * Self.quads / 2, row: ($0 >> 1) * Self.quads / 2)
            result.isPlain = isPlain[$0]
            return result
        }
    }

    private func quarter(of slot: Int, column firstColumn: Int, row firstRow: Int) -> Quarter {
        let points = heights.contents().assumingMemoryBound(to: SIMD2<Float>.self) + slot * Self.vertices + firstRow * (Self.quads + 1) + firstColumn
        let side = Self.quads / 2
        var result = Quarter()
        for row in 0...side {
            for column in 0...side {
                let point = points[row * (Self.quads + 1) + column]
                result.lowest = min(result.lowest, point.x, point.y)
                result.highest = max(result.highest, point.x, point.y)
            }
        }
        for level in 0..<4 {
            let stride = 2 << level
            var worst: Float = 0
            for row in 0..<side {
                for column in 0..<side {
                    let left = column / stride * stride, top = row / stride * stride
                    let u = Float(column - left) / Float(stride), v = Float(row - top) / Float(stride)
                    func at(_ c: Int, _ r: Int) -> Float { points[r * (Self.quads + 1) + c].x }
                    // The two triangles of a quad meet on the falling diagonal.
                    let mesh: Float
                    if u + v <= 1 {
                        let corner = at(left, top)
                        mesh = corner + u * (at(left + stride, top) - corner) + v * (at(left, top + stride) - corner)
                    } else {
                        let corner = at(left + stride, top + stride)
                        mesh = corner + (1 - u) * (at(left, top + stride) - corner) + (1 - v) * (at(left + stride, top) - corner)
                    }
                    worst = max(worst, abs(mesh - at(column, row)))
                }
            }
            result.error[level] = worst
        }
        return result
    }
}
