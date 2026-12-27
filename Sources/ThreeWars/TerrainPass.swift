import Metal
import simd
import SkyCore

/// Must match GroundPatch in the terrain shaders: a quarter of a tile, the unit that is culled and drawn.
private struct GroundPatch {
    var origin: SIMD2<Float>
    var corner: SIMD2<Float>
    var morph: SIMD2<Float>
    var spacing: Float
    var slot: UInt32
    var airfield: UInt32
    var shadows: UInt32         // of aircraft that may lie on it, one bit for each
    var shadow: UInt32 = 0      // the one whose frame is to be painted
    var unused: UInt32 = 0
}

/// Must match AirfieldShape in the terrain shaders.
private struct AirfieldShape {
    var center = SIMD2<Float>.zero
    var forward = SIMD2<Float>.zero
    var half = SIMD2<Float>.zero
    var number: Float = 0
    var unused: Float = 0
}

/// Must match LandConstants in the terrain shaders.
private struct LandConstants {
    var fineOrigin = SIMD2<Float>.zero
    var lift: Float = 0
    var unused: Float = 0
    var airfields: (AirfieldShape, AirfieldShape, AirfieldShape, AirfieldShape, AirfieldShape, AirfieldShape, AirfieldShape, AirfieldShape)
}

/// Keeps what lies inside the picture. Positions are relative to the camera.
struct ViewVolume {
    private let forward, right, up: SIMD3<Float>
    private let halfWidth, halfHeight: Float

    init(_ view: ViewConstants) {
        func xyz(_ v: SIMD4<Float>) -> SIMD3<Float> { SIMD3(v.x, v.y, v.z) }
        forward = xyz(view.forward)
        halfWidth = simd_length(xyz(view.right))
        halfHeight = simd_length(xyz(view.up))
        right = xyz(view.right) / halfWidth
        up = xyz(view.up) / halfHeight
    }

    func mayShow(center: SIMD3<Float>, extent: SIMD3<Float>) -> Bool {
        // The box against each side plane of the view, using its reach along the plane's normal.
        func outside(_ normal: SIMD3<Float>) -> Bool {
            simd_dot(center, normal) + simd_dot(extent, simd_abs(normal)) < 0
        }
        return !(outside(forward)
            || outside(forward * halfWidth + right) || outside(forward * halfWidth - right)
            || outside(forward * halfHeight + up) || outside(forward * halfHeight - up))
    }
}

/// Ground, sea and airfields of the theater in `frame.terrain`, with trees and houses near the camera.
final class TerrainPass: ScenePass {
    /// A level is used out to this many of its own tile sizes. It has to finish blending into the next one by then,
    /// and the next must not start its own blend within reach of a tile that straddles the boundary.
    private static let reach = 2.2
    private static let blendFrom = 0.83

    /// How closely one of the two cameras looks at the ground.
    private struct Sight {
        /// Angle in radians by which the drawn ground may be off. More is allowed far away, where the haze hides it.
        let tolerance: Float
        let maxPatches: Int

        /// A pixel and a half on a 1664-line display.
        static let ahead = Sight(tolerance: 0.0009, maxPatches: 2_400)
        /// Smooth in a mirror, which shows the picture small.
        static let behind = Sight(tolerance: 0.004, maxPatches: 400)
    }

    /// Room for the patches of several frames, so that none is overwritten while the GPU still reads it.
    private struct PatchRing {
        private static let framesInFlight = 4
        let buffer: MTLBuffer
        private let size: Int
        private var turn = 0

        init(device: MTLDevice, capacity: Int) throws {
            size = capacity * MemoryLayout<GroundPatch>.stride
            guard let buffer = device.makeBuffer(length: size * Self.framesInFlight, options: .storageModeShared) else {
                throw RenderError.resourceCreationFailed
            }
            self.buffer = buffer
        }

        /// Returns where they start.
        mutating func store(_ patches: [[GroundPatch]]) -> Int {
            turn = (turn + 1) % Self.framesInFlight
            let out = (buffer.contents() + turn * size).assumingMemoryBound(to: GroundPatch.self)
            var next = 0
            for list in patches {
                for patch in list {
                    out[next] = patch
                    next += 1
                }
            }
            return turn * size
        }
    }

    private let device: MTLDevice
    private let tiles: TerrainTiles
    private let scenery: Scenery
    private let textures: TerrainTextures
    private let library: MTLLibrary
    /// Everything, what suffices where there is neither water nor a town nor an airfield, and everything with aircraft's shadows on it.
    private var pipelines: [GroundLook: (full: MTLRenderPipelineState, plain: MTLRenderPipelineState, shadowed: MTLRenderPipelineState)] = [:]
    private let depth: MTLDepthStencilState
    private let indices: MTLBuffer
    /// Index ranges for a patch drawn with 32, 16, 8, 4 or 2 quads along its side.
    private var densities: [(first: Int, count: Int)] = []
    private var ahead: PatchRing
    private var behind: PatchRing
    /// What the tiles were built from: the theater and the kind of ground, since a bare sea can stand in for any theater.
    private var source: (region: Region, kind: any TerrainSource.Type)?
    private var land = LandConstants(airfields: (.init(), .init(), .init(), .init(), .init(), .init(), .init(), .init()))
    /// By density. First, once for each aircraft that throws its shadow on them, those of which only the frame round that shadow
    /// is painted. Then all of them, those for the full shader and the plain ones.
    private var patches: [[GroundPatch]] = Array(repeating: [], count: 15)
    private var patchCount = 0
    private var wanted: [(key: TileKey, urgency: Double)] = []

    /// Of the aircraft near the ground, if anyone wants them drawn.
    var shadows: AircraftShadows?
    /// Those for the present camera, if there are any.
    private var cast: CastShadows?

    /// How much was drawn last time, for tuning.
    private(set) var statistics = (patches: 0, tiles: 0, props: 0)
    /// The renderer leaves the buffer of the latest frame here. Dropping tiles has to wait until the GPU has read them.
    var latestFrame: MTLCommandBuffer?
    /// False when a coarser tile had to stand in for one that was not ready.
    private(set) var isComplete = true

    init(device: MTLDevice) throws {
        self.device = device
        tiles = try TerrainTiles(device: device)
        textures = try TerrainTextures(device: device)
        let options = MTLCompileOptions()
        options.preserveInvariance = true
        library = try device.makeLibrary(source: Shaders.common + Shaders.shadow + Shaders.terrain + Shaders.scenery, options: options)
        scenery = try Scenery(device: device, library: library, noise: textures.noise)
        depth = try device.makeDepthState(compare: .greaterEqual, writes: true)

        var list: [UInt16] = []
        for density in 0..<5 {
            let more = Self.patchIndices(stride: 1 << density)
            densities.append((list.count, more.count))
            list += more
        }
        guard let indexBuffer = device.makeBuffer(bytes: list, length: list.count * 2, options: .storageModeShared) else {
            throw RenderError.resourceCreationFailed
        }
        indices = indexBuffer
        ahead = try PatchRing(device: device, capacity: Sight.ahead.maxPatches)
        behind = try PatchRing(device: device, capacity: Sight.behind.maxPatches)
    }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        guard Self.canShow(frame), prepareTheater(frame.terrain) else { return }
        tiles.beginFrame()
        let missing = gather(frame, view)
        if !missing.isEmpty { tiles.build(missing, of: frame.terrain) }
        statistics.patches = patchCount
        statistics.tiles = tiles.count
        guard patchCount > 0 else { return }
        encoder.pushDebugGroup("Terrain")
        drawPatches(frame, view, from: ahead.buffer, at: ahead.store(patches), encoder)
        statistics.props = scenery.draw(frame, view: view, lift: Double(land.lift), shadows: cast, encoder: encoder)
        encoder.setCullMode(.none)
        encoder.popDebugGroup()
    }

    /// The ground behind the aircraft, for the mirrors. Drawn before the main picture from the tiles that one keeps ready
    /// all around, so it neither asks for any nor waits.
    fileprivate func drawBehind(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        guard Self.canShow(frame), source?.region == frame.terrain.region, source?.kind == type(of: frame.terrain) else { return }
        collectPatches(frame, view, .behind, asksForTiles: false)
        guard patchCount > 0 else { return }
        encoder.pushDebugGroup("Terrain behind")
        drawPatches(frame, view, from: behind.buffer, at: behind.store(patches), encoder)
        scenery.drawBehind(frame, view: view, lift: Double(land.lift), shadows: cast, encoder: encoder)
        encoder.setCullMode(.none)
        encoder.popDebugGroup()
    }

    private func drawPatches(_ frame: SceneFrame, _ view: ViewConstants, from buffer: MTLBuffer, at offset: Int, _ encoder: MTLRenderCommandEncoder) {
        guard let pipeline = pipelines[frame.terrain.look] else { return }
        var view = view
        fillConstants(frame)
        encoder.setDepthStencilState(depth)
        encoder.setCullMode(.back)
        encoder.setVertexBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.setVertexBytes(&land, length: MemoryLayout<LandConstants>.stride, index: 1)
        encoder.setVertexBuffer(buffer, offset: offset, index: 2)
        encoder.setVertexBuffer(tiles.heights, offset: 0, index: 3)
        encoder.setFragmentBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.setFragmentBytes(&land, length: MemoryLayout<LandConstants>.stride, index: 1)
        encoder.setFragmentTextures(
            [
                tiles.shape, tiles.shore, tiles.coarseShape, tiles.coarseShore, textures.noise, textures.waves,
                tiles.lowland, tiles.coarseLowland,
            ],
            range: 0..<8
        )
        cast?.show(to: encoder)
        var first = 0
        for (index, list) in patches.enumerated() where !list.isEmpty {
            let range = densities[index % 5]
            let isShadowed = index < 5
            encoder.setRenderPipelineState(isShadowed ? pipeline.shadowed : index < 10 ? pipeline.full : pipeline.plain)
            // A hair nearer, so that the same ground without the shadow, which comes later, stays behind it.
            encoder.setDepthBias(isShadowed ? 4 : 0, slopeScale: isShadowed ? 1 : 0, clamp: 0)
            encoder.drawIndexedPrimitives(
                type: .triangle, indexCount: range.count, indexType: .uint16, indexBuffer: indices, indexBufferOffset: range.first * 2,
                instanceCount: list.count, baseVertex: 0, baseInstance: first
            )
            first += list.count
        }
    }

    /// Builds everything this picture needs before returning, for snapshots and for the end of a loading screen.
    func finishLoading(_ frame: SceneFrame, view: ViewConstants) {
        guard Self.canShow(frame), prepareTheater(frame.terrain) else { return }
        waitForGPU()
        // A tile is only looked for once the one that contains it exists, so go on until nothing is missing.
        for _ in 0..<64 {
            tiles.beginFrame()
            let missing = gather(frame, view)
            if missing.isEmpty && tiles.isIdle { break }
            tiles.buildNow(missing, of: frame.terrain)
        }
        scenery.finishLoading(frame, lift: Double(land.lift))
    }

    // MARK: Choosing the ground to draw

    /// A camera lost to a NaN or flung out of the world sees no ground; its tile numbers would overflow.
    private static func canShow(_ frame: SceneFrame) -> Bool {
        let eye = frame.camera.position
        return max(abs(eye.x), abs(eye.y), abs(eye.z)) < 10_000_000 && !(eye.x + eye.y + eye.z).isNaN
    }

    private func waitForGPU() {
        // A buffer that nobody committed would never complete.
        if let latestFrame, latestFrame.status != .notEnqueued, latestFrame.status != .enqueued { latestFrame.waitUntilCompleted() }
        latestFrame = nil
    }

    private func prepareTheater(_ terrain: any TerrainSource) -> Bool {
        let kind = type(of: terrain)
        if source?.region != terrain.region || source?.kind != kind {
            if source != nil {
                waitForGPU()
                tiles.removeAll()
                scenery.removeAll()
            }
            source = (terrain.region, kind)
        }
        if pipelines[terrain.look] == nil {
            if let full = try? Self.makePipeline(device, library, terrain.look),
               let plain = try? Self.makePipeline(device, library, terrain.look, isPlain: true),
               let shadowed = try? Self.makePipeline(device, library, terrain.look, isShadowed: true) {
                pipelines[terrain.look] = (full, plain, shadowed)
            }
        }
        return pipelines[terrain.look] != nil
    }

    private static func range(_ level: Int32) -> Double { reach * TileKey.size(level: level) }

    /// Fills `patches` and returns the missing tiles, most urgent first.
    private func gather(_ frame: SceneFrame, _ view: ViewConstants) -> [TileKey] {
        wanted.removeAll(keepingCapacity: true)
        isComplete = true
        collectPatches(frame, view, .ahead, asksForTiles: true)
        wanted.sort { $0.urgency < $1.urgency }
        return wanted.map(\.key)
    }

    /// Fills `patches` from the tiles that are ready. The camera ahead asks for the missing ones on the way.
    private func collectPatches(_ frame: SceneFrame, _ view: ViewConstants, _ sight: Sight, asksForTiles: Bool) {
        for density in patches.indices { patches[density].removeAll(keepingCapacity: true) }
        patchCount = 0
        let eye = frame.camera.position
        // Height above the ground, not the sea, decides how much detail is worth having.
        let lift = max(eye.y - frame.terrain.height(x: eye.x, z: eye.z), 0)
        land.lift = Float(lift)
        cast = shadows?.cast(from: eye)

        let volume = ViewVolume(view)
        let top = TileKey.coarsest, size = TileKey.size(level: top), reach = Self.range(top)
        let columns = Int32(((eye.x - reach) / size).rounded(.down))...Int32(((eye.x + reach) / size).rounded(.down))
        let rows = Int32(((eye.z - reach) / size).rounded(.down))...Int32(((eye.z + reach) / size).rounded(.down))
        for z in rows {
            for x in columns {
                let key = TileKey(level: top, x: x, z: z)
                guard key.distanceSquared(x: eye.x, z: eye.z) < reach * reach else { continue }
                if asksForTiles { request(key, eye: eye, lift: lift) }
                if let tile = tiles.ready(key) { visit(tile, eye: eye, lift: lift, volume: volume, sight, terrain: frame.terrain) }
            }
        }
    }

    /// Asks for a tile and, ahead of need, for the finer ones the camera is about to come within reach of.
    private func request(_ key: TileKey, eye: Vec3, lift: Double) {
        if !tiles.isKnown(key) {
            // Coarse tiles first: they can stand in for the fine ones.
            wanted.append((key, key.distanceSquared(x: eye.x, z: eye.z).squareRoot() / key.size - Double(key.level) * 8))
        }
        guard key.level > 0 else { return }
        let early = Self.range(key.level - 1) * 1.12 + 250, sink = lift * 0.75
        for quadrant in 0..<4 {
            let child = key.child(quadrant)
            if child.distanceSquared(x: eye.x, z: eye.z) + sink * sink < early * early { request(child, eye: eye, lift: lift) }
        }
    }

    private func visit(_ tile: TerrainTiles.Tile, eye: Vec3, lift: Double, volume: ViewVolume, _ sight: Sight, terrain: any TerrainSource) {
        let key = tile.key
        let half = key.size / 2
        let finer = key.level > 0 ? Self.range(key.level - 1) : 0
        for quadrant in 0..<4 {
            let x = key.originX + (quadrant & 1 == 0 ? 0 : half), z = key.originZ + (quadrant >> 1 == 0 ? 0 : half)
            let quarter = tile.quarters[quadrant]
            let center = SIMD3<Float>(
                Float(x + half / 2 - eye.x), (quarter.lowest + quarter.highest) / 2 - Float(eye.y), Float(z + half / 2 - eye.z)
            )
            let extent = SIMD3<Float>(Float(half / 2), (quarter.highest - quarter.lowest) / 2 + 1, Float(half / 2))
            guard volume.mayShow(center: center, extent: extent) else { continue }
            if key.level > 0 {
                let child = key.child(quadrant)
                if child.distanceSquared(x: eye.x, z: eye.z) + lift * lift < finer * finer {
                    if let ready = tiles.ready(child) {
                        visit(ready, eye: eye, lift: lift, volume: volume, sight, terrain: terrain)
                        continue
                    }
                    isComplete = false
                }
            }
            guard patchCount < sight.maxPatches else { return }
            // Smooth ground needs few triangles, and slivers near the horizon cost far more than they show.
            let nearest = simd_length(simd_max(simd_abs(center) - extent, SIMD3(repeating: 0)))
            let allowed = nearest * sight.tolerance * (1 + nearest / 15_000)
            // The last levels lie beyond 80 km, where a mountain is little more than a tint in the haze.
            var density = max(0, Int(key.level) - 6)
            while density < 4 && quarter.error[density] <= allowed { density += 1 }
            let reach = Self.range(key.level)
            let field = airfield(near: x + half / 2, z + half / 2, half: half / 2, terrain)
            var patch = GroundPatch(
                origin: SIMD2(Float(key.originX - eye.x), Float(key.originZ - eye.z)),
                corner: SIMD2(quadrant & 1 == 0 ? 0 : 32, quadrant >> 1 == 0 ? 0 : 32),
                morph: SIMD2(Float(reach * Self.blendFrom), Float(reach * 0.995)),
                spacing: Float(key.size) / Float(TerrainTiles.quads), slot: UInt32(tile.slot),
                airfield: field, shadows: cast?.touching(center: center, extent: extent) ?? 0
            )
            patchCount += 1
            patches[density + (quarter.isPlain && field == 255 ? 10 : 5)].append(patch)
            guard let cast, patch.shadows != 0 else { continue }
            let touching = patch.shadows
            for (index, company) in cast.company.enumerated() where touching & 1 << UInt32(index) != 0 && patchCount < sight.maxPatches {
                patch.shadow = UInt32(index)
                patch.shadows = touching & company
                patchCount += 1
                patches[density].append(patch)
            }
        }
    }

    /// The airfield on this patch, if any. They lie far enough apart that only huge patches could hold two.
    private func airfield(near x: Double, _ z: Double, half: Double, _ terrain: any TerrainSource) -> UInt32 {
        var best = (index: UInt32(255), distance: Double.infinity)
        for (index, field) in terrain.airfields.prefix(8).enumerated() {
            let dx = abs(field.center.x - x), dz = abs(field.center.z - z)
            let reach = half + field.length / 2 + 500
            if dx < reach && dz < reach && max(dx, dz) < best.distance { best = (UInt32(index), max(dx, dz)) }
        }
        return best.index
    }

    private func fillConstants(_ frame: SceneFrame) {
        let eye = frame.camera.position
        func wrapped(_ value: Double) -> Float { Float(value - (value / 512).rounded(.down) * 512) }
        land.fineOrigin = SIMD2(wrapped(eye.x), wrapped(eye.z))
        withUnsafeMutableBytes(of: &land.airfields) { bytes in
            let shapes = bytes.bindMemory(to: AirfieldShape.self)
            for (index, field) in frame.terrain.airfields.prefix(8).enumerated() {
                let tens = (field.heading * 18 / .pi).rounded()
                shapes[index] = AirfieldShape(
                    center: SIMD2(Float(field.center.x - eye.x), Float(field.center.z - eye.z)),
                    forward: SIMD2(Float(sin(field.heading)), Float(-cos(field.heading))),
                    half: SIMD2(Float(field.length / 2), Float(field.width / 2)),
                    number: Float(tens < 1 ? tens + 36 : tens)
                )
            }
        }
    }

    // MARK: Setup

    private static func makePipeline(_ device: MTLDevice, _ library: MTLLibrary, _ look: GroundLook, isPlain: Bool = false, isShadowed: Bool = false) throws -> MTLRenderPipelineState {
        let constants = MTLFunctionConstantValues()
        var land = look.land.shaderNumber, sea = look.sea.shaderNumber, isSnowy = look.isSnowy, isPlain = isPlain, isShadowed = isShadowed
        constants.setConstantValue(&land, type: .int, index: 0)
        constants.setConstantValue(&isPlain, type: .bool, index: 1)
        constants.setConstantValue(&isShadowed, type: .bool, index: 2)
        constants.setConstantValue(&sea, type: .int, index: 3)
        constants.setConstantValue(&isSnowy, type: .bool, index: 4)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Terrain \(look.land.rawValue)\(isPlain ? " plain" : isShadowed ? " with shadows" : "")"
        descriptor.vertexFunction = try library.makeFunction(name: isShadowed ? "shadedGroundVertex" : "groundVertex", constantValues: constants)
        descriptor.fragmentFunction = try library.makeFunction(name: "groundFragment", constantValues: constants)
        descriptor.colorAttachments[0].pixelFormat = Renderer.lightFormat
        descriptor.depthAttachmentPixelFormat = Renderer.depthFormat
        descriptor.rasterSampleCount = Renderer.sampleCount
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// The 32 by 32 grid, or every nth line of it, with a curtain below each side.
    private static func patchIndices(stride: Int) -> [UInt16] {
        var list: [UInt16] = []
        let across = UInt16(stride), down = UInt16(stride * 33)
        for row in Swift.stride(from: 0, to: 32, by: stride) {
            for column in Swift.stride(from: 0, to: 32, by: stride) {
                let a = UInt16(row * 33 + column), b = a + down, c = a + across, d = b + across
                list += [a, b, c, c, b, d]
            }
        }
        for side in 0..<4 {
            for step in Swift.stride(from: 0, to: 32, by: stride) {
                let edge: (Int) -> UInt16 = { k in
                    switch side {
                    case 0: return UInt16(k)
                    case 1: return UInt16(32 * 33 + k)
                    case 2: return UInt16(k * 33)
                    default: return UInt16(k * 33 + 32)
                    }
                }
                let a = edge(step), b = edge(step + stride)
                let low = UInt16(1_089 + side * 33 + step)
                // Facing outward, whichever way the edge runs.
                list += side == 0 || side == 3 ? [a, b, low, b, low + across, low] : [a, low, b, b, low, low + across]
            }
        }
        return list
    }
}

/// The same ground for the camera that looks back. A pass of its own, so that it takes its place among the others.
final class TerrainBehind: ScenePass {
    private let terrain: TerrainPass

    init(_ terrain: TerrainPass) { self.terrain = terrain }

    convenience init(device: MTLDevice) throws { self.init(try TerrainPass(device: device)) }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        terrain.drawBehind(frame, view: view, encoder: encoder)
    }
}

extension Theater {
    /// The value of `theater` in the terrain shaders.
    var shaderNumber: Int32 {
        switch self {
        case .europe: return 0
        case .pacific: return 1
        case .korea: return 2
        case .vietnam: return 3
        }
    }
}
