import Dispatch
import Foundation
import Metal
import simd
import SkyCore

/// Must match PropInstance in the scenery shaders: 16 bytes.
private struct PropInstance {
    var x: Float        // from the corner of the cell; y is height above the sea
    var y: Float
    var z: Float
    var look: UInt32    // direction, size and tint, eight bits each, then the slope of the ground east and south, four each

    init(x: Double, y: Double, z: Double, turn: Double, size: Double, tint: Double, slope: SIMD2<Double> = .zero) {
        self.x = Float(x)
        self.y = Float(y)
        self.z = Float(z)
        func byte(_ value: Double) -> UInt32 { UInt32(value.clamped(0, 1) * 255) }
        func nibble(_ value: Double) -> UInt32 { UInt32((value * 7 + 8).rounded().clamped(0, 15)) }
        look = byte(turn - turn.rounded(.down)) | byte(size) << 8 | byte(tint) << 16 | nibble(slope.x) << 24 | nibble(slope.y) << 28
    }
}

/// Must match PropBatch in the scenery shaders.
private struct PropBatch {
    var origin: SIMD4<Float>        // cell corner relative to the camera; w is unused
    var tintLow: SIMD4<Float>       // w: smallest size
    var tintHigh: SIMD4<Float>      // w: largest size
    var reach: SIMD4<Float>         // distance at which the first and the last of them disappear, index of the first, how many
}

/// Trees, hedges and houses around the camera, planted from the same patterns that the ground is painted with.
///
/// Every plant has a rank. The higher its rank, the nearer it must be to be drawn at all, and it grows out of the
/// ground as it comes within that distance, so that the wood thins out gradually and nothing pops up.
final class Scenery {
    private static let cellSize = 256.0
    private static let slots = 512
    private static let slotCapacity = 1_024
    static let farthest = 2_700.0
    private static let thinning = 750.0
    private static let shadowReach = 1_200.0
    /// The same two distances in the mirrors.
    private static let farthestBehind = 700.0
    private static let thinningBehind = 200.0
    private static let framesInFlight: UInt64 = 4

    private struct CellKey: Hashable { var x, z: Int32 }

    private struct Group {
        var kind: PropKind
        var first: Int
        var count: Int
    }

    private final class Cell {
        let key: CellKey
        let slot: Int
        var isReady = false
        var lastUsed: UInt64
        var groups: [Group] = []
        var heights = SIMD2<Float>.zero

        init(key: CellKey, slot: Int, lastUsed: UInt64) {
            self.key = key
            self.slot = slot
            self.lastUsed = lastUsed
        }
    }

    private let pipeline: MTLRenderPipelineState
    /// For those that an aircraft may throw its shadow on.
    private let shadedPipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let shadowDepth: MTLDepthStencilState
    private let solidDepth: MTLDepthStencilState
    private let vertices: MTLBuffer
    private let indices: MTLBuffer
    private var ranges: [(firstIndex: Int, indexCount: Int, baseVertex: Int)] = []
    private let instances: MTLBuffer
    private let airfieldInstances: MTLBuffer
    private let noise: MTLTexture
    private var airfieldGroups: [(field: Int, groups: [Group])] = []

    private var cells: [CellKey: Cell] = [:]
    private var freeSlots = Array(0..<Scenery.slots)
    private var pending = 0
    private let workers = DispatchQueue(label: "scenery", qos: .userInitiated, attributes: .concurrent)
    private let lock = NSLock()
    private var finished: [(Cell, [Group], SIMD2<Float>)] = []
    private var frame: UInt64 = 0
    private var wanted: [(key: CellKey, distance: Double)] = []

    init(device: MTLDevice, library: MTLLibrary, noise: MTLTexture) throws {
        self.noise = noise
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Scenery"
        descriptor.colorAttachments[0].pixelFormat = Renderer.lightFormat
        descriptor.depthAttachmentPixelFormat = Renderer.depthFormat
        descriptor.rasterSampleCount = Renderer.sampleCount
        func makePipeline(isShadowed: Bool) throws -> MTLRenderPipelineState {
            let constants = MTLFunctionConstantValues()
            var isShadowed = isShadowed
            constants.setConstantValue(&isShadowed, type: .bool, index: 2)
            descriptor.vertexFunction = try library.makeFunction(name: "propVertex", constantValues: constants)
            descriptor.fragmentFunction = try library.makeFunction(name: "propFragment", constantValues: constants)
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        pipeline = try makePipeline(isShadowed: false)
        shadedPipeline = try makePipeline(isShadowed: true)

        guard let shadowVertex = library.makeFunction(name: "propShadowVertex"), let shadowFragment = library.makeFunction(name: "propShadowFragment") else {
            throw RenderError.missingShader("propShadowVertex")
        }
        descriptor.label = "Scenery shadows"
        descriptor.vertexFunction = shadowVertex
        descriptor.fragmentFunction = shadowFragment
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .zero
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .zero
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .one
        shadowPipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        shadowDepth = try device.makeDepthState(compare: .greaterEqual, writes: false)
        solidDepth = try device.makeDepthState(compare: .greaterEqual, writes: true)

        var all = Mesh()
        for kind in PropKind.allCases {
            let mesh = PropMeshes.mesh(kind)
            ranges.append((all.indices.count, mesh.indices.count, all.vertices.count))
            all.vertices += mesh.vertices
            all.indices += mesh.indices
        }
        guard let vertices = device.makeBuffer(bytes: all.vertices, length: all.vertices.count * MemoryLayout<MeshVertex>.stride, options: .storageModeShared),
              let indices = device.makeBuffer(bytes: all.indices, length: all.indices.count * 4, options: .storageModeShared),
              let instances = device.makeBuffer(length: Self.slots * Self.slotCapacity * 16, options: .storageModeShared),
              let airfieldInstances = device.makeBuffer(length: 8 * 64 * 16, options: .storageModeShared)
        else { throw RenderError.resourceCreationFailed }
        self.vertices = vertices
        self.indices = indices
        self.instances = instances
        self.airfieldInstances = airfieldInstances
    }

    /// Forgets everything, for a change of theater.
    func removeAll() {
        workers.sync(flags: .barrier) {}
        collectFinished()
        frame += Self.framesInFlight
        cells.removeAll()
        freeSlots = Array(0..<Self.slots)
        airfieldGroups = []
    }

    func finishLoading(_ scene: SceneFrame, lift: Double) {
        for _ in 0..<64 {
            collectFinished()
            findMissing(scene, lift)
            if wanted.isEmpty && pending == 0 { return }
            build(scene.terrain, limit: .max)
            workers.sync(flags: .barrier) {}
        }
    }

    /// - Returns: how many plants and buildings were sent to the GPU
    func draw(_ scene: SceneFrame, view: ViewConstants, lift: Double, shadows: CastShadows?, encoder: MTLRenderCommandEncoder) -> Int {
        collectFinished()
        frame += 1
        findMissing(scene, lift)
        build(scene.terrain, limit: 6)
        return plants(scene, view: view, lift: lift, shadows: shadows, isBehind: false, encoder: encoder)
    }

    /// For the mirrors, before `draw`: what the latest picture had ready, only nearby and without shadows of their own.
    func drawBehind(_ scene: SceneFrame, view: ViewConstants, lift: Double, shadows: CastShadows?, encoder: MTLRenderCommandEncoder) {
        _ = plants(scene, view: view, lift: lift, shadows: shadows, isBehind: true, encoder: encoder)
    }

    private func plants(
        _ scene: SceneFrame, view: ViewConstants, lift: Double, shadows cast: CastShadows?, isBehind: Bool, encoder: MTLRenderCommandEncoder
    ) -> Int {
        let farthest = isBehind ? Self.farthestBehind : Self.farthest, thinning = isBehind ? Self.thinningBehind : Self.thinning
        var view = view
        let volume = ViewVolume(view)
        let look = scene.terrain.look
        let eye = scene.camera.position
        var drawn = 0

        encoder.setVertexBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.setVertexBuffer(vertices, offset: 0, index: 1)
        encoder.setFragmentTexture(noise, index: 0)
        encoder.setCullMode(.none)     // palm leaves are seen from both sides
        cast?.show(to: encoder)
        var isShadow = false

        /// `touched` are the shadows of aircraft that may fall on what is drawn next.
        func choosePipeline(_ touched: UInt32) {
            guard !isShadow else { return }
            var touched = touched
            encoder.setRenderPipelineState(touched == 0 ? pipeline : shadedPipeline)
            if touched != 0 { encoder.setFragmentBytes(&touched, length: 4, index: 1) }
        }

        /// `last` is the distance at which the first of the group disappears, `first` that of the highest rank.
        func send(_ group: Group, origin: SIMD3<Float>, nearest: Double, base: Int, last: Double, first: Double) {
            let share = ((last - nearest) / (last - first)).clamped(0, 1)
            let count = min(group.count, Int((Double(group.count) * share).rounded(.up)))
            guard count > 0 else { return }
            let palette = Self.palette(group.kind, look)
            var batch = PropBatch(
                origin: SIMD4(origin, 0), tintLow: palette.low, tintHigh: palette.high, reach: SIMD4(Float(last), Float(first), Float(base + group.first), Float(group.count))
            )
            encoder.setVertexBytes(&batch, length: MemoryLayout<PropBatch>.stride, index: 3)
            if isShadow {
                guard nearest < Self.shadowReach else { return }
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count, baseInstance: base + group.first)
                return
            }
            let range = ranges[group.kind.rawValue]
            encoder.drawIndexedPrimitives(
                type: .triangle, indexCount: range.indexCount, indexType: .uint32, indexBuffer: indices, indexBufferOffset: range.firstIndex * 4,
                instanceCount: count, baseVertex: range.baseVertex, baseInstance: base + group.first
            )
            drawn += count
        }

        var visible: [(cell: Cell, origin: SIMD3<Float>, nearest: Double, touched: UInt32)] = []
        if lift < farthest {
            for cell in cells.values where cell.isReady && !cell.groups.isEmpty && cell.lastUsed == frame {
                let x = Double(cell.key.x) * Self.cellSize - eye.x, z = Double(cell.key.z) * Self.cellSize - eye.z
                let half = Self.cellSize / 2
                let middle = SIMD3<Float>(Float(x + half), (cell.heights.x + cell.heights.y) / 2 - Float(eye.y), Float(z + half))
                let extent = SIMD3<Float>(Float(half) + 8, (cell.heights.y - cell.heights.x) / 2 + 16, Float(half) + 8)
                guard volume.mayShow(center: middle, extent: extent) else { continue }
                let dx = max(x, -x - Self.cellSize, 0), dz = max(z, -z - Self.cellSize, 0)
                let dy = Double(max(Float(eye.y) - cell.heights.y - 30, 0))
                let nearest = (dx * dx + dz * dz + dy * dy).squareRoot()
                let origin = SIMD3<Float>(Float(x), Float(-eye.y), Float(z))
                visible.append((cell, origin, nearest, cast?.touching(center: middle, extent: extent) ?? 0))
            }
        }
        if airfieldGroups.isEmpty && !scene.terrain.airfields.isEmpty { plantAirfields(scene.terrain) }

        // Shadows last: blending them under the trees would make the GPU shade ground that nobody sees.
        // They lie on the ground, so the depth test keeps them off whatever stands up.
        for shadows in isBehind ? [false] : [false, true] {
            isShadow = shadows
            if isShadow { encoder.setRenderPipelineState(shadowPipeline) }
            encoder.setDepthStencilState(shadows ? shadowDepth : solidDepth)
            encoder.setVertexBuffer(instances, offset: 0, index: 2)
            for (cell, origin, nearest, touched) in visible {
                choosePipeline(touched)
                for group in cell.groups { send(group, origin: origin, nearest: nearest, base: cell.slot * Self.slotCapacity, last: farthest, first: thinning) }
            }
            encoder.setVertexBuffer(airfieldInstances, offset: 0, index: 2)
            for (index, groups) in airfieldGroups {
                let center = scene.terrain.airfields[index].center - eye
                let distance = simd_length(center)
                let extent = SIMD3<Float>(1_200, 40, 1_200)
                guard distance < 12_000, volume.mayShow(center: SIMD3<Float>(center), extent: extent) else { continue }
                choosePipeline(cast?.touching(center: SIMD3<Float>(center), extent: extent) ?? 0)
                for group in groups {
                    send(group, origin: SIMD3(Float(center.x), Float(-eye.y), Float(center.z)), nearest: max(distance - 700, 0), base: index * 64, last: 12_000, first: 11_000)
                }
            }
        }
        return drawn
    }

    // MARK: Bookkeeping, like that of the tiles

    private func collectFinished() {
        lock.lock()
        let done = finished
        finished.removeAll(keepingCapacity: true)
        lock.unlock()
        for (cell, groups, heights) in done {
            cell.groups = groups
            cell.heights = heights
            cell.isReady = true
            pending -= 1
        }
    }

    private func findMissing(_ scene: SceneFrame, _ lift: Double) {
        wanted.removeAll(keepingCapacity: true)
        guard lift < Self.farthest * 1.15 else { return }
        let eye = scene.camera.position, reach = Self.farthest + 200
        let low = SIMD2(((eye.x - reach) / Self.cellSize).rounded(.down), ((eye.z - reach) / Self.cellSize).rounded(.down))
        let high = SIMD2(((eye.x + reach) / Self.cellSize).rounded(.down), ((eye.z + reach) / Self.cellSize).rounded(.down))
        for z in Int32(low.y)...Int32(high.y) {
            for x in Int32(low.x)...Int32(high.x) {
                let left = Double(x) * Self.cellSize, top = Double(z) * Self.cellSize
                let dx = max(left - eye.x, eye.x - left - Self.cellSize, 0), dz = max(top - eye.z, eye.z - top - Self.cellSize, 0)
                let distance = dx * dx + dz * dz
                guard distance < reach * reach else { continue }
                let key = CellKey(x: x, z: z)
                if let cell = cells[key] { cell.lastUsed = frame } else { wanted.append((key, distance)) }
            }
        }
        wanted.sort { $0.distance < $1.distance }
    }

    private func build(_ terrain: any TerrainSource, limit: Int) {
        for (key, _) in wanted {
            guard pending < limit else { return }
            let slot: Int
            if let free = freeSlots.popLast() {
                slot = free
            } else {
                let oldest = cells.values.filter { $0.isReady && $0.lastUsed + Self.framesInFlight < frame }.min { $0.lastUsed < $1.lastUsed }
                guard let oldest else { return }
                cells[oldest.key] = nil
                slot = oldest.slot
            }
            let cell = Cell(key: key, slot: slot, lastUsed: frame)
            cells[key] = cell
            pending += 1
            workers.async { [self] in
                let (groups, heights) = plant(cell, terrain)
                lock.lock()
                finished.append((cell, groups, heights))
                lock.unlock()
            }
        }
    }

    // MARK: Planting, on background threads

    private static func random(_ x: Int, _ z: Int) -> SIMD4<Double> {
        let a = GroundPattern.hash2(Double(x), Double(z)), b = GroundPattern.hash2(Double(x + 5_003), Double(z - 7_019))
        return SIMD4(a.x, a.y, b.x, b.y)
    }

    private func plant(_ cell: Cell, _ terrain: any TerrainSource) -> ([Group], SIMD2<Float>) {
        var planted: [PropKind: [(rank: Double, instance: PropInstance)]] = [:]
        var low = Double.infinity, high = -Double.infinity
        let left = Double(cell.key.x) * Self.cellSize, top = Double(cell.key.z) * Self.cellSize
        let theater = terrain.look.land, isSnowy = terrain.look.isSnowy

        var lean = SIMD2<Double>.zero   // of the ground last surveyed

        func add(_ kind: PropKind, _ x: Double, _ y: Double, _ z: Double, turn: Double, size: Double, tint: Double, rank: Double) {
            low = min(low, y)
            high = max(high, y)
            planted[kind, default: []].append((rank, PropInstance(x: x - left, y: y, z: z - top, turn: turn, size: size, tint: tint, slope: lean)))
        }

        func survey(_ x: Double, _ z: Double) -> (ground: Relief, cover: GroundCover)? {
            let ground = terrain.relief(x: x, z: z)
            guard ground.depth < -0.4 && ground.levelled < 0.97 else { return nil }
            let slopeX = (terrain.height(x: x + 6, z: z) - ground.height) / 6, slopeZ = (terrain.height(x: x, z: z + 6) - ground.height) / 6
            let slope = (slopeX * slopeX + slopeZ * slopeZ).squareRoot()
            guard slope < 1.25 else { return nil }
            lean = SIMD2(slopeX, slopeZ)
            return (ground, terrain.cover(x: x, z: z, relief: ground, slope: slope))
        }

        let columns = theater == .europe ? 28 : theater == .korea ? 26 : 23
        let step = Self.cellSize / Double(columns)
        var rowsTaken: Set<SIMD2<Int32>> = []
        for row in 0..<columns {
            for column in 0..<columns {
                let r = Self.random(Int(cell.key.x) * columns + column, Int(cell.key.z) * columns + row)
                let x = left + (Double(column) + r[0]) * step, z = top + (Double(row) + r[1]) * step
                guard let (ground, cover) = survey(x, z), cover.road > 7 else { continue }
                let y = ground.height - 0.4
                let inTown = cover.town > 0.45
                let isWood = cover.forest > 0.5 + (r[2] - 0.5) * 0.16 && !inTown

                switch theater {
                case .europe:
                    if isWood {
                        add(r[2] < (isSnowy ? 0.55 : 0.12) ? .conifer : .broadleaf, x, y, z, turn: r[3], size: 0.35 + 0.6 * r[2], tint: r[3], rank: r[3])
                    } else if cover.farm > 0.5 && !inTown {
                        let field = GroundPattern.parcel(at: SIMD2(x, z), districtSize: 1_700, block: SIMD2(430, 340), strips: 3.6)
                        if field.edge < 3.6 && field.district.y < 0.72 {
                            if r[2] < 0.40 { add(.broadleaf, x, y, z, turn: r[3], size: 0.15 + r[2], tint: r[3], rank: r[3] * 0.7) }
                            else { add(.bush, x, y, z, turn: r[3], size: r[2], tint: r[3], rank: r[3]) }
                        } else if r[2] < 0.0035 {
                            add(.broadleaf, x, y, z, turn: r[3], size: 0.7, tint: r[3], rank: r[3] * 0.6)
                        }
                    } else if r[2] < (inTown ? 0.12 : 0.03) {
                        add(.broadleaf, x, y, z, turn: r[3], size: r[2] * 3, tint: r[3], rank: r[3])
                    }
                case .pacific:
                    let nearShore = ground.height < 5
                    if cover.farm > 0.5 && !inTown {
                        // Planted palms stand on a square grid in the field's own directions.
                        let field = GroundPattern.parcel(at: SIMD2(x, z), districtSize: 1_500, block: SIMD2(420, 380), strips: 1.5)
                        let slot = SIMD2((field.along / 9).rounded(), (field.across / 9).rounded())
                        guard field.edge > 6, rowsTaken.insert(SIMD2(Int32(slot.x), Int32(slot.y))).inserted else { continue }
                        let move = GroundPattern.turnedBack(slot * 9 - SIMD2(field.along, field.across), field.axis)
                        add(.palm, x + move.x, y, z + move.y, turn: r[3], size: 0.35 + 0.3 * r[2], tint: r[2], rank: r[3])
                    } else if isWood {
                        let kind: PropKind = nearShore || r[2] < 0.14 ? .palm : r[2] < 0.55 ? .jungle : .broadleaf
                        add(kind, x, y, z, turn: r[3], size: 0.25 + 0.7 * r[0], tint: r[1], rank: r[3])
                    } else if r[2] < (nearShore ? 0.10 : 0.025) {
                        add(ground.height < 12 ? .palm : .bush, x, y, z, turn: r[3], size: r[0], tint: r[1], rank: r[3])
                    }
                case .korea:
                    if isWood {
                        guard r[2] < 0.80 else { continue }
                        add(.conifer, x, y, z, turn: r[3], size: 0.15 + 0.6 * r[0], tint: r[1], rank: r[3])
                    } else if cover.farm < 0.4 && ground.height > 2 && ground.height < 900 && r[2] < 0.10 {
                        add(r[2] < 0.025 ? .conifer : .bush, x, y, z, turn: r[3], size: r[0] * 0.7, tint: r[1], rank: r[3])
                    } else if inTown && r[2] < 0.05 {
                        add(.broadleaf, x, y, z, turn: r[3], size: r[0] * 0.5, tint: r[1], rank: r[3])
                    }
                case .vietnam:
                    if isWood {
                        let lowland = ground.rise < 25
                        let kind: PropKind = lowland ? (r[2] < 0.30 ? .palm : .broadleaf) : (r[2] < 0.60 ? .jungle : .broadleaf)
                        add(kind, x, y, z, turn: r[3], size: lowland ? 0.5 * r[0] : 0.25 + 0.7 * r[0], tint: r[1], rank: r[3])
                    } else if inTown && r[2] < 0.10 {
                        add(r[2] < 0.05 ? .palm : .broadleaf, x, y, z, turn: r[3], size: r[0] * 0.5, tint: r[1], rank: r[3])
                    }
                }
            }
        }

        // Houses on the painted plots whose middle lies in this cell.
        let plot = theater == .europe ? SIMD2<Double>(21, 26) : SIMD2(18, 21)
        let middle = GroundPattern.turned(GroundPattern.townBend(SIMD2(left + Self.cellSize / 2, top + Self.cellSize / 2)), GroundPattern.lotAxis)
        let around = Self.cellSize * 0.72 * 1.5     // the bends can stretch the cell by nearly half
        // Most cells hold no village: look before counting plots.
        let hasTown = stride(from: 0.0, through: 1, by: 0.25).contains { u in
            stride(from: 0.0, through: 1, by: 0.25).contains { v in
                (survey(left + u * Self.cellSize, top + v * Self.cellSize)?.cover.town ?? 0) > 0.3
            }
        }
        if hasTown {
            for row in Int(((middle.y - around) / plot.y).rounded(.down))...Int(((middle.y + around) / plot.y).rounded(.up)) {
                for column in Int(((middle.x - around) / plot.x).rounded(.down))...Int(((middle.x + around) / plot.x).rounded(.up)) {
                    let lot = GroundPattern.lot(Double(column), Double(row), size: plot)
                    guard lot.isBuilt, lot.center.x >= left, lot.center.x < left + Self.cellSize, lot.center.y >= top, lot.center.y < top + Self.cellSize,
                          let (ground, cover) = survey(lot.center.x, lot.center.y), cover.town > 0.46, cover.road > 9
                    else { continue }
                    let tint = (lot.id.y >= 0.60 ? 0.75 : 0) + lot.id.x * 0.25
                    add(theater == .europe ? .house : .hut, lot.center.x, ground.height, lot.center.y,
                        turn: lot.direction / (2 * .pi), size: lot.id.y, tint: tint, rank: lot.id.x * 0.3)
                }
            }
        }

        var groups: [Group] = []
        let out = instances.contents().assumingMemoryBound(to: PropInstance.self) + cell.slot * Self.slotCapacity
        var next = 0
        for (kind, list) in planted.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let sorted = list.sorted { $0.rank < $1.rank }.prefix(Self.slotCapacity - next)
            guard !sorted.isEmpty else { continue }
            groups.append(Group(kind: kind, first: next, count: sorted.count))
            for item in sorted {
                out[next] = item.instance
                next += 1
            }
        }
        return (groups, low.isFinite ? SIMD2(Float(low), Float(high)) : .zero)
    }

    /// Hangars, a tower and huts beside the apron that the ground shader paints.
    private func plantAirfields(_ terrain: any TerrainSource) {
        let out = airfieldInstances.contents().assumingMemoryBound(to: PropInstance.self)
        for (index, field) in terrain.airfields.prefix(8).enumerated() {
            let s = sin(field.heading), c = cos(field.heading)
            var next = 0
            func place(_ along: Double, _ across: Double, turn: Double, size: Double, tint: Double) {
                // The hangar door faces +z in its own axes; turn it toward the runway.
                out[index * 64 + next] = PropInstance(
                    x: along * s + across * c, y: field.center.y, z: -along * c + across * s,
                    turn: (field.heading + turn) / (2 * .pi), size: size, tint: tint
                )
                next += 1
            }
            var groups: [Group] = []
            for i in 0..<5 { place(-300 + Double(i) * 62, 292, turn: .pi / 2, size: 0.5, tint: Double(i % 3) / 2) }
            groups.append(Group(kind: .hangar, first: 0, count: next))
            place(60, 275, turn: 0, size: 0.5, tint: 0.5)
            groups.append(Group(kind: .tower, first: 5, count: 1))
            for row in 0..<2 {
                for i in 0..<10 { place(130 + Double(i) * 22, 330 + Double(row) * 28, turn: 0, size: 0.4, tint: 0.3) }
            }
            groups.append(Group(kind: .hut, first: 6, count: next - 6))
            airfieldGroups.append((index, groups))
        }
    }

    /// Two colours to blend between, and the smallest and largest size.
    private static func palette(_ kind: PropKind, _ look: GroundLook) -> (low: SIMD4<Float>, high: SIMD4<Float>) {
        let theater = look.land
        switch kind {
        case .broadleaf:
            switch theater {
            // Bare in winter.
            case .europe where look.isSnowy: return (SIMD4(0.080, 0.068, 0.054, 8), SIMD4(0.135, 0.116, 0.094, 17))
            case .europe: return (SIMD4(0.058, 0.094, 0.026, 8), SIMD4(0.108, 0.148, 0.046, 17))
            case .korea: return (SIMD4(0.110, 0.088, 0.055, 5), SIMD4(0.150, 0.115, 0.070, 10))
            case .pacific, .vietnam: return (SIMD4(0.044, 0.088, 0.020, 8), SIMD4(0.098, 0.150, 0.038, 17))
            }
        case .conifer:
            return theater == .korea ? (SIMD4(0.034, 0.054, 0.026, 5), SIMD4(0.066, 0.090, 0.042, 12)) : (SIMD4(0.020, 0.040, 0.018, 10), SIMD4(0.040, 0.066, 0.028, 19))
        case .palm: return (SIMD4(0.050, 0.092, 0.020, 9), SIMD4(0.120, 0.160, 0.042, 18))
        case .jungle: return (SIMD4(0.036, 0.078, 0.018, 14), SIMD4(0.086, 0.138, 0.034, 29))
        case .bush: return theater == .korea || look.isSnowy ? (SIMD4(0.090, 0.075, 0.045, 1.5), SIMD4(0.140, 0.110, 0.060, 3.5)) : (SIMD4(0.040, 0.068, 0.020, 2), SIMD4(0.078, 0.108, 0.034, 4.5))
        case .house: return (SIMD4(0.270, 0.098, 0.055, 0.8), SIMD4(0.115, 0.110, 0.115, 1.2))
        case .hut:
            switch theater {
            case .korea: return (SIMD4(0.240, 0.190, 0.115, 0.8), SIMD4(0.090, 0.090, 0.095, 1.2))
            case .vietnam: return (SIMD4(0.275, 0.118, 0.070, 0.8), SIMD4(0.210, 0.178, 0.118, 1.2))
            default: return (SIMD4(0.215, 0.182, 0.112, 0.8), SIMD4(0.160, 0.133, 0.085, 1.2))
            }
        case .hangar: return (SIMD4(0.120, 0.130, 0.095, 0.9), SIMD4(0.230, 0.235, 0.220, 1.1))
        case .tower: return (SIMD4(0, 0, 0, 1), SIMD4(0, 0, 0, 1))
        }
    }
}

extension Shaders {
    /// Uses the light and haze of the terrain shaders.
    static let scenery = """

    struct PropPoint {
        packed_float3 position;
        float pad0;
        packed_float3 normal;
        float pad1;
        float4 color;
    };

    struct PropInstance {
        packed_float3 position;
        uint look;
    };

    struct PropBatch {
        float4 origin;
        float4 tintLow;
        float4 tintHigh;
        float4 reach;
    };

    struct PropVertex {
        float4 position [[position]];
        float3 color;
        float3 haze;
        float3 leaves;      // place in the crown, for the foliage noise
        float leafy;        // 1 on foliage, 0 on trunks and buildings
        float3 sunlit [[function_constant(shadowed)]];      // the part of the colour that the sun gives
        float3 offset [[function_constant(shadowed)]];
    };

    // The instances are sorted by rank, so the place in the list is the rank.
    static float propGrowth(float distance, uint instance, constant PropBatch &batch) {
        float rank = (float(instance) - batch.reach.z) / batch.reach.w;
        float limit = mix(batch.reach.x, batch.reach.y, rank);
        return saturate((limit - distance) / (0.22 * limit));
    }

    struct PropShadow {
        float4 position [[position]];
        float2 place;       // -1...1 across the oval
        float strength;
    };

    // A dark oval laid on the slope, stretched away from the sun.
    vertex PropShadow propShadowVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                       constant ViewConstants &view [[buffer(0)]],
                                       const device PropInstance *instances [[buffer(2)]],
                                       constant PropBatch &batch [[buffer(3)]]) {
        PropInstance prop = instances[instance];
        float3 base = batch.origin.xyz + float3(prop.position);
        float distance = length(base);
        float grown = propGrowth(distance, instance, batch) * saturate((1200.0 - distance) / 450.0);
        float size = mix(batch.tintLow.w, batch.tintHigh.w, float((prop.look >> 8) & 255u) / 255.0);
        // Buildings come in metres rather than as one unit.
        if (size < 1.5) { size *= 11.0; }
        float2 slope = (float2((prop.look >> 24) & 15u, prop.look >> 28) - 8.0) / 7.0;
        float2 away = -normalize(view.sun.xz);
        float2 corner = float2(id & 1u, id >> 1) * 2.0 - 1.0;
        float2 flat = away * (corner.x * 0.62 + 0.46) * size + float2(-away.y, away.x) * corner.y * 0.42 * size;
        float3 offset = base + float3(flat.x, dot(flat, slope) + 0.75, flat.y);

        PropShadow out;
        out.position = view.viewProjection * float4(offset * 0.994, 1.0);
        out.place = corner;
        out.strength = grown * 0.62;
        return out;
    }

    fragment float4 propShadowFragment(PropShadow in [[stage_in]]) {
        return float4(0.0, 0.0, 0.0, in.strength * smoothstep(1.0, 0.45, length(in.place)));
    }

    // Lit per vertex: nothing here is large enough on screen to show the difference.
    vertex PropVertex propVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                 constant ViewConstants &view [[buffer(0)]],
                                 const device PropPoint *points [[buffer(1)]],
                                 const device PropInstance *instances [[buffer(2)]],
                                 constant PropBatch &batch [[buffer(3)]],
                                 texture2d<float> cloudShade [[texture(10)]]) {
        PropPoint point = points[id];
        PropInstance prop = instances[instance];
        float4 look = unpack_unorm4x8_to_float(prop.look);   // the fourth part is the slope, for the shadow
        float3 base = batch.origin.xyz + float3(prop.position);
        float grown = propGrowth(length(base), instance, batch);

        float angle = look.x * 6.28319;
        float3 forward = float3(cos(angle), 0.0, sin(angle)), side = float3(-sin(angle), 0.0, cos(angle));
        float size = mix(batch.tintLow.w, batch.tintHigh.w, look.y) * grown;
        float3 p = float3(point.position) * size;
        float3 offset = base + forward * p.x + float3(0.0, p.y, 0.0) + side * p.z;
        float3 n = float3(point.normal);
        float3 normal = normalize(forward * n.x + float3(0.0, n.y, 0.0) + side * n.z);

        float3 tint = mix(batch.tintLow.rgb, batch.tintHigh.rgb, look.z);
        float3 albedo = mix(point.color.rgb, point.color.rgb * tint, point.color.a);
        float3 sunny = saturate(dot(normal, view.sun.xyz) * 0.85 + 0.15) * underClouds(cloudShade, base, 0.0, view) * sunTint(view.sun.y);
        PropVertex out;
        out.position = view.viewProjection * float4(offset, 1.0);
        out.haze = applyHaze(float3(0.0), offset, view);
        out.color = applyHaze(albedo * (sunlight * sunny + skylight(normal)), offset, view) - out.haze;
        if (shadowed) {
            out.sunlit = applyHaze(albedo * sunlight * sunny, offset, view) - out.haze;
            out.offset = offset;
        }
        out.leaves = p - float3(0.0, 0.6 * size, 0.0);
        out.leafy = point.color.a * (batch.tintHigh.w > 1.5 ? 1.0 : 0.25);
        return out;
    }

    fragment float4 propFragment(PropVertex in [[stage_in]], texture2d<float> noise [[texture(0)]],
                                 constant uint &which [[buffer(1), function_constant(shadowed)]],
                                 constant AircraftShadow *shadows [[buffer(2), function_constant(shadowed)]],
                                 texture2d<float> outlines [[texture(8), function_constant(shadowed)]]) {
        // Seen along whichever axis the surface faces most, so that the leaves are never stretched into streaks.
        float3 facing = abs(in.leaves);
        float2 at = facing.y > max(facing.x, facing.z) ? in.leaves.xz : facing.x > facing.z ? in.leaves.zy : in.leaves.xy;
        float4 n = noise.sample(noiseSampler, at / 26.0);
        float foliage = 1.0 + in.leafy * (1.25 * (n.g - 0.52) + 0.7 * (n.b - 0.5) + 0.6 * (n.a - 0.5));
        float3 color = in.color;
        if (shadowed) { color -= in.sunlit * hiddenSun(in.offset, dfdx(in.offset), dfdy(in.offset), which, shadows, outlines); }
        return float4(max(color * max(foliage, 0.2) + in.haze, 0.0), 1.0);
    }
    """
}
