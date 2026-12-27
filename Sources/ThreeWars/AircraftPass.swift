import Foundation
import Metal
import simd
import SkyCore

/// Draws every aircraft in the frame, one call per type and kind of part, except for the afterburner flames:
/// those belong to AfterburnerPass, which goes after the pass that darkens the scene at night.
final class AircraftPass: ScenePass {
    /// Matches `Placement` in the shader.
    private struct Placement {
        var right: SIMD4<Float>
        var up: SIMD4<Float>
        var back: SIMD4<Float>
        var state: SIMD4<Float>
        var extra: SIMD4<Float>
        /// From body axes to its place in the picture that the sun takes of it. `sunDepth.w` tells which one, or is below 0.
        var sunAcross = SIMD4<Float>.zero
        var sunDown = SIMD4<Float>.zero
        var sunDepth = SIMD4<Float>(0, 0, 0, -1)
    }

    private struct GPUModel {
        let vertices: MTLBuffer
        let indices: MTLBuffer
        /// Where each layer, and after them the coarse mesh, starts in the two buffers.
        let ranges: [(vertexOffset: Int, indexOffset: Int, indexCount: Int)]
        let hinges: [SIMD4<Float>]
        let livery: [SIMD4<Float>]
        let opening: [Float]  // matches `Opening` in the shader
        let radius: Float     // of the airframe, m
        let reach: Float      // of everything that can stick out, flames and wheels included
        let box: (low: SIMD3<Float>, high: SIMD3<Float>)   // round everything but the flames, body axes

        var coarse: Int { AirframeBuilder.Layer.allCases.count }
    }

    /// Below this share of half the picture height the coarse mesh is drawn: about 80 pixels across on this
    /// Mac's screen. AircraftSheet changes it to look at the coarse meshes up close.
    static var coarseBelow: Float = 0.05
    /// Wheels, flaps and propeller blades are left out below this share, about 20 pixels across.
    private static let detailBelow: Float = 0.012
    /// Nobody is drawn smaller than this, so that a distant fighter stays a speck about three pixels wide.
    private static let smallest: Float = 0.003
    private static let maxMarks = 12
    /// The pilot sees more of the propeller disc edge on and against the light than anyone outside, and looks through it.
    private static let ownDisc: Float = 0.35
    /// Metal takes at most 4 KB inline.
    private static let batch = 4096 / MemoryLayout<Placement>.stride

    private let skin: MTLRenderPipelineState
    private let inside: MTLRenderPipelineState
    private let moving: MTLRenderPipelineState
    private let glass: MTLRenderPipelineState
    private let disc: MTLRenderPipelineState
    private let flame: MTLRenderPipelineState
    private let sunSolid: MTLRenderPipelineState
    private let sunMoving: MTLRenderPipelineState
    /// How far the light of the sun gets, for the aircraft that are close enough to show the shade of their own wings.
    private let sunPictures: MTLTexture
    private static let sunPictureCount = 4, sunPictureSide = 1_024
    /// Share of half the picture height above which an aircraft gets one.
    private static let shadedAbove: Float = 0.12
    private var lit: [Int: Int] = [:]      // index in the frame, and which picture
    private let solidDepth: MTLDepthStencilState
    private let clearDepth: MTLDepthStencilState
    private var models: [String: GPUModel] = [:]

    /// Seconds spent building and uploading the meshes, for the check in AircraftSheet.
    private(set) var buildTime = 0.0

    init(device: MTLDevice) throws {
        func pipeline(_ label: String, _ vertex: String, _ fragment: String, blended: Bool = false) throws -> MTLRenderPipelineState {
            try device.makeScenePipeline(label: label, source: Shaders.aircraft, vertex: vertex, fragment: fragment, blended: blended)
        }
        skin = try pipeline("Aircraft skin", "airframeVertex", "airframeFragment")
        inside = try pipeline("Own aircraft from inside", "airframeVertex", "insideFragment")
        moving = try pipeline("Aircraft moving parts", "hingedVertex", "plainFragment")
        glass = try pipeline("Aircraft glass", "glassVertex", "glassFragment", blended: true)
        disc = try pipeline("Propeller disc", "glowVertex", "discFragment", blended: true)
        flame = try pipeline("Afterburner", "glowVertex", "flameFragment", blended: true)
        let library = try device.makeLibrary(source: Shaders.common + Shaders.aircraft, options: nil)
        func fromTheSun(_ vertex: String) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = "Aircraft as the sun sees them"
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.depthAttachmentPixelFormat = .depth32Float
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        sunSolid = try fromTheSun("airframeVertex")
        sunMoving = try fromTheSun("hingedVertex")
        let pictures = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: Self.sunPictureSide, height: Self.sunPictureSide, mipmapped: false)
        pictures.textureType = .type2DArray
        pictures.arrayLength = Self.sunPictureCount
        pictures.usage = [.renderTarget, .shaderRead]
        pictures.storageMode = .private
        guard let sunPictures = device.makeTexture(descriptor: pictures) else { throw RenderError.resourceCreationFailed }
        sunPictures.label = "Aircraft as the sun sees them"
        self.sunPictures = sunPictures
        solidDepth = try device.makeDepthState(compare: .greaterEqual, writes: true)
        clearDepth = try device.makeDepthState(compare: .greaterEqual, writes: false)

        let start = Date()
        for model in AircraftModel.buildAll() { models[model.id] = try Self.upload(model, to: device) }
        buildTime = Date().timeIntervalSince(start)
    }

    private static func upload(_ model: AircraftModel, to device: MTLDevice) throws -> GPUModel {
        let meshes = model.layers + [model.coarse]
        let stride = MemoryLayout<AirframeVertex>.stride
        let vertexCount = meshes.reduce(0) { $0 + $1.vertices.count }
        let indexCount = meshes.reduce(0) { $0 + $1.indices.count }
        guard let vertices = device.makeBuffer(length: max(vertexCount * stride, 16), options: .storageModeShared),
              let indices = device.makeBuffer(length: max(indexCount * 4, 16), options: .storageModeShared)
        else { throw RenderError.resourceCreationFailed }
        vertices.label = model.id
        indices.label = model.id

        var ranges: [(vertexOffset: Int, indexOffset: Int, indexCount: Int)] = []
        var vertexOffset = 0, indexOffset = 0
        for mesh in meshes {
            ranges.append((vertexOffset, indexOffset, mesh.indices.count))
            mesh.vertices.withUnsafeBytes { bytes in
                if let base = bytes.baseAddress { memcpy(vertices.contents() + vertexOffset, base, bytes.count) }
            }
            mesh.indices.withUnsafeBytes { bytes in
                if let base = bytes.baseAddress { memcpy(indices.contents() + indexOffset, base, bytes.count) }
            }
            vertexOffset += mesh.vertices.count * stride
            indexOffset += mesh.indices.count * 4
        }

        let marks = model.marks.prefix(maxMarks)
        let look = model.livery
        var livery = [look.upper.linear, look.second.linear, look.third.linear, look.under.linear]
        livery.append(SIMD4(Float(look.pattern.rawValue), look.edge, look.scale, Float(marks.count)))
        for mark in marks {
            livery.append(SIMD4(mark.center, Float(mark.kind.rawValue)))
            livery.append(SIMD4(mark.u / simd_length_squared(mark.u), 0))
            livery.append(SIMD4(mark.v / simd_length_squared(mark.v), 0))
            livery.append(SIMD4(simd_normalize(simd_cross(mark.u, mark.v)), mark.depth))
            livery.append(mark.color.linear)
        }
        livery += [SIMD4<Float>](repeating: .zero, count: (maxMarks - marks.count) * 5)

        var box = (low: SIMD3<Float>(repeating: .infinity), high: SIMD3<Float>(repeating: -.infinity))
        for layer in AirframeBuilder.Layer.allCases where layer != .flames {
            for vertex in model.layers[layer.rawValue].vertices { box = (simd_min(box.low, vertex.position), simd_max(box.high, vertex.position)) }
        }

        return GPUModel(
            vertices: vertices, indices: indices, ranges: ranges,
            hinges: model.hinges.flatMap { [SIMD4($0.pivot, $0.angle), SIMD4($0.axis, $0.driver.rawValue)] },
            livery: livery,
            opening: model.seat.map { seat in
                [seat.front, seat.back, seat.sill - 0.4, seat.hullFront] + seat.halfWidths + seat.hull.flatMap { [$0.x, $0.y, $0.z] }
            } ?? [],
            radius: model.radius, reach: model.reach, box: box
        )
    }

    /// Lets the sun look at the aircraft that fill a good part of the picture. Comes before they are drawn.
    func prepare(_ frame: SceneFrame, view: ViewConstants, in buffer: MTLCommandBuffer) {
        lit.removeAll(keepingCapacity: true)
        guard frame.sun.y > 0.02, frame.darkness < 0.95 else { return }
        var near: [(index: Int, share: Float)] = []
        for (index, aircraft) in frame.aircraft.enumerated() {
            guard let model = model(of: aircraft.specID), let share = place(aircraft, index: index, model: model, frame: frame, view: view)?.share,
                  share > Self.shadedAbove else { continue }
            near.append((index, share))
        }
        near.sort { $0.share > $1.share }
        for (slot, one) in near.prefix(Self.sunPictureCount).enumerated() {
            let aircraft = frame.aircraft[one.index]
            guard let model = model(of: aircraft.specID) else { continue }
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = sunPictures
            pass.depthAttachment.slice = slot
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.clearDepth = 0
            pass.depthAttachment.storeAction = .store
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { continue }
            encoder.label = "Aircraft as the sun sees them"
            // The aircraft stands in the origin. As in the pictures of the world, near is 1.
            let axes = Self.sunAxes(aircraft, model, frame.sun)
            var light = ViewConstants(camera: CameraPose(position: .zero, attitude: frame.camera.attitude), aspect: 1, time: frame.time, sun: frame.sun)
            let toWorld = simd_float3x3(columns: (SIMD3<Float>(aircraft.attitude.act(BodyAxis.right)), SIMD3<Float>(aircraft.attitude.act(BodyAxis.up)),
                                                  SIMD3<Float>(aircraft.attitude.act(-BodyAxis.forward))))
            let x = toWorld * axes.across.xyz * 2, y = toWorld * axes.down.xyz * -2, z = toWorld * axes.depth.xyz
            light.viewProjection = simd_float4x4(columns: (
                SIMD4(x.x, y.x, z.x, 0), SIMD4(x.y, y.y, z.y, 0), SIMD4(x.z, y.z, z.z, 0),
                SIMD4(axes.across.w * 2 - 1, 1 - axes.down.w * 2, axes.depth.w, 1)))
            encoder.setVertexBytes(&light, length: MemoryLayout<ViewConstants>.stride, index: 1)
            encoder.setDepthStencilState(solidDepth)
            encoder.setCullMode(.none)
            encoder.setDepthBias(-2, slopeScale: -1.5, clamp: 0)
            let at = Self.placement(aircraft, index: one.index, time: frame.time, offset: .zero)
            encoder.setRenderPipelineState(sunSolid)
            draw(model, .solid, [at], encoder)
            if !aircraft.isCockpitView { draw(model, .cockpit, [at], encoder) }
            if !model.hinges.isEmpty {
                encoder.setRenderPipelineState(sunMoving)
                encoder.setVertexBytes(model.hinges, length: model.hinges.count * MemoryLayout<SIMD4<Float>>.stride, index: 3)
                if at.state.z > 0.01 { draw(model, .gear, [at], encoder) }
                if at.state.w > 0.01 { draw(model, .flaps, [at], encoder) }
                if at.extra.w < 0.5 { draw(model, .blades, [at], encoder) }
            }
            encoder.endEncoding()
            lit[one.index] = slot
        }
    }

    /// From body axes, with 1 as the fourth part, to the place in the picture of the sun, 0...1, and to its depth there.
    private static func sunAxes(_ aircraft: AircraftInstance, _ model: GPUModel, _ sun: Vec3) -> (across: SIMD4<Float>, down: SIMD4<Float>, depth: SIMD4<Float>) {
        let toward = simd_normalize(SIMD3<Float>(aircraft.attitude.inverse.act(sun)))
        let side = simd_normalize(simd_cross(toward, abs(toward.x) < 0.8 ? SIMD3(1, 0, 0) : SIMD3(0, 0, 1))), other = simd_cross(toward, side)
        var low = SIMD3<Float>(repeating: .infinity), high = -low
        for corner in 0..<8 {
            let place = SIMD3(corner & 1 == 0 ? model.box.low.x : model.box.high.x, corner & 2 == 0 ? model.box.low.y : model.box.high.y,
                              corner & 4 == 0 ? model.box.low.z : model.box.high.z)
            let shown = SIMD3(simd_dot(place, side), simd_dot(place, other), simd_dot(place, toward))
            (low, high) = (simd_min(low, shown), simd_max(high, shown))
        }
        low -= 0.15
        high += 0.15
        let size = high - low
        return (SIMD4(side / size.x, -low.x / size.x), SIMD4(other / size.y, -low.y / size.y), SIMD4(toward / size.z, -low.z / size.z))
    }

    /// The aircraft of one type, sorted by what has to be drawn of them.
    private struct Group {
        var near: [Placement] = []
        var far: [Placement] = []
        var own: [Placement] = []
        var gear: [Placement] = []
        var flaps: [Placement] = []
        var blades: [Placement] = []
        var discs: [Placement] = []
        var flames: [Placement] = []
    }

    /// In a fixed order, which keeps overlapping glass and propeller discs from flickering.
    private func sort(_ frame: SceneFrame, _ view: ViewConstants) -> [(GPUModel, Group)] {
        var groups: [String: Group] = [:]
        for (index, aircraft) in frame.aircraft.enumerated() {
            let id = models[aircraft.specID] == nil ? AircraftShapes.fallback : aircraft.specID
            guard let model = models[id], case (var at, let share)? = place(aircraft, index: index, model: model, frame: frame, view: view) else { continue }
            var group = groups[id] ?? Group()
            if let slot = lit[index] {
                let axes = Self.sunAxes(aircraft, model, frame.sun)
                (at.sunAcross, at.sunDown, at.sunDepth) = (axes.across, axes.down, axes.depth)
                at.sunDepth.w += Float(slot) * 4     // the depth itself stays below 2
            }
            if aircraft.isCockpitView, !model.opening.isEmpty {
                at.state.x *= Self.ownDisc
                group.own.append(at)
            } else if share < Self.coarseBelow {
                group.far.append(at)
            } else {
                group.near.append(at)
            }
            if share > Self.detailBelow {
                if at.state.z > 0.01 { group.gear.append(at) }
                if at.state.w > 0.01 { group.flaps.append(at) }
                if at.extra.w < 0.5 { group.blades.append(at) }
            }
            if at.extra.w * at.state.x > 0.01 { group.discs.append(at) }
            if at.state.y > 0.01 { group.flames.append(at) }
            groups[id] = group
        }
        return groups.keys.sorted().compactMap { id in models[id].flatMap { model in groups[id].map { (model, $0) } } }
    }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        let groups = sort(frame, view)
        guard !groups.isEmpty else { return }
        var view = view
        encoder.pushDebugGroup("Aircraft")
        encoder.setVertexBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 1)
        encoder.setFragmentBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.setDepthStencilState(solidDepth)
        encoder.setCullMode(.back)
        encoder.setFragmentTexture(sunPictures, index: 0)

        encoder.setRenderPipelineState(skin)
        for (model, group) in groups {
            encoder.setFragmentBytes(model.livery, length: model.livery.count * MemoryLayout<SIMD4<Float>>.stride, index: 1)
            draw(model, .solid, group.near, encoder)
            draw(model, .cockpit, group.near, encoder)
            draw(model, model.ranges[model.coarse], group.far, encoder)
        }
        // Through the opening one looks at the inside of the fuselage, so its far side has to be drawn too.
        encoder.setCullMode(.none)
        encoder.setRenderPipelineState(inside)
        for (model, group) in groups where !group.own.isEmpty {
            encoder.setFragmentBytes(model.livery, length: model.livery.count * MemoryLayout<SIMD4<Float>>.stride, index: 1)
            for at in group.own {
                let offset = SIMD3(at.right.w, at.up.w, at.back.w)
                let camera = [at.right, at.up, at.back].map { -simd_dot($0.xyz, offset) }
                encoder.setFragmentBytes(model.opening + camera, length: (model.opening.count + 3) * 4, index: 2)
                draw(model, .solid, [at], encoder)
            }
        }
        encoder.setCullMode(.back)
        encoder.setRenderPipelineState(moving)
        for (model, group) in groups where !model.hinges.isEmpty {
            encoder.setVertexBytes(model.hinges, length: model.hinges.count * MemoryLayout<SIMD4<Float>>.stride, index: 3)
            draw(model, .gear, group.gear, encoder)
            draw(model, .flaps, group.flaps, encoder)
            draw(model, .blades, group.blades, encoder)
        }

        encoder.popDebugGroup()
    }

    /// Canopies and propellers, which have to come after the clouds one sees through them.
    fileprivate func drawGlass(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        let groups = sort(frame, view)
        guard !groups.isEmpty else { return }
        var view = view
        encoder.pushDebugGroup("Aircraft glass")
        encoder.setVertexBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 1)
        encoder.setFragmentBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.setCullMode(.back)
        encoder.setDepthStencilState(clearDepth)
        encoder.setRenderPipelineState(glass)
        for (model, group) in groups { draw(model, .glass, group.near + group.far, encoder) }
        encoder.setCullMode(.none)
        encoder.setRenderPipelineState(disc)
        var isFlame: Float = 0
        encoder.setVertexBytes(&isFlame, length: 4, index: 3)
        for (model, group) in groups { draw(model, .discs, group.discs, encoder) }
        encoder.popDebugGroup()
    }

    fileprivate func drawFlames(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        guard frame.aircraft.contains(where: { $0.boost > 0.01 }) else { return }
        var view = view, isFlame: Float = 1
        encoder.pushDebugGroup("Afterburners")
        encoder.setVertexBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 1)
        encoder.setFragmentBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.setVertexBytes(&isFlame, length: 4, index: 3)
        encoder.setDepthStencilState(clearDepth)
        encoder.setCullMode(.none)
        encoder.setRenderPipelineState(flame)
        for (model, group) in sort(frame, view) { draw(model, .flames, group.flames, encoder) }
        encoder.popDebugGroup()
    }

    /// Works out where an aircraft appears and how large, as a share of half the picture height, or nil if it is
    /// out of the picture.
    private func place(
        _ aircraft: AircraftInstance, index: Int, model: GPUModel, frame: SceneFrame, view: ViewConstants
    ) -> (Placement, share: Float)? {
        let offset = SIMD3<Float>(aircraft.position - frame.camera.position)
        let forward = view.forward.xyz, up = view.up.xyz, right = view.right.xyz
        let halfHeight = simd_length(up), halfWidth = simd_length(right)
        let distance = max(simd_length(offset), 0.1)

        let share = model.radius / (distance * halfHeight)
        // The speck shrinks away beyond visual range instead of staying forever.
        let visualRange = Float(1 - smoothstep(Double(distance), edge0: 20_000, edge1: 45_000))
        let scale = max(1, Self.smallest * visualRange / share)
        let reach = model.reach * scale

        let ahead = simd_dot(offset, forward)
        guard ahead > -reach else { return nil }
        // Distance outside the side planes of the view, each tilted by its half angle.
        let sideways = abs(simd_dot(offset, right)) / halfWidth - ahead * halfWidth
        let vertical = abs(simd_dot(offset, up)) / halfHeight - ahead * halfHeight
        guard sideways < reach * (1 + halfWidth * halfWidth).squareRoot(),
              vertical < reach * (1 + halfHeight * halfHeight).squareRoot() else { return nil }

        // Wings only a fraction of a pixel thick would crawl; this gives them a little body.
        let pixel = distance * halfHeight / 540
        let swell = share < 0.05 ? pixel * 0.3 / scale * Float(1 - smoothstep(Double(share), edge0: 0.02, edge1: 0.05)) : 0

        let disc = Float(smoothstep(Double(share), edge0: 0.006, edge1: 0.02))
        return (Self.placement(aircraft, index: index, time: frame.time, offset: offset, scale: scale, disc: disc, swell: swell), share)
    }

    private static func placement(
        _ aircraft: AircraftInstance, index: Int, time: Double, offset: SIMD3<Float>, scale: Float = 1, disc: Float = 1, swell: Float = 0
    ) -> Placement {
        let isFlying = aircraft.gear < 0.5 && !aircraft.isOnGround   // then the airstream turns the propeller even at idle
        let blur = isFlying ? 1 : Float(smoothstep(aircraft.power, edge0: 0.005, edge1: 0.06))
        let seed = Float(index % 97) * 1.7
        let blade = blur > 0 ? Float((time * 9).truncatingRemainder(dividingBy: 2 * .pi)) : seed
        let x = SIMD3<Float>(aircraft.attitude.act(BodyAxis.right)) * scale
        let y = SIMD3<Float>(aircraft.attitude.act(BodyAxis.up)) * scale
        let z = SIMD3<Float>(aircraft.attitude.act(-BodyAxis.forward)) * scale
        return Placement(
            right: SIMD4(x, offset.x), up: SIMD4(y, offset.y), back: SIMD4(z, offset.z),
            state: SIMD4(disc, Float(aircraft.boost), Float(aircraft.gear), Float(aircraft.flaps)),
            extra: SIMD4(swell, blade, seed, blur)
        )
    }

    // MARK: For the shadows

    private func model(of id: String) -> GPUModel? { models[id] ?? models[AircraftShapes.fallback] }

    /// Round all of the aircraft but its flames, body axes.
    func box(of id: String) -> (low: SIMD3<Float>, high: SIMD3<Float>) { model(of: id)?.box ?? (.zero, .zero) }

    /// Every part that keeps the sun off the ground, for an aircraft in the origin. `prepare` sets the pipeline for the next part.
    func drawOutline(
        of aircraft: AircraftInstance, index: Int, time: Double, isSmall: Bool, _ encoder: MTLRenderCommandEncoder,
        prepare: (AirframeBuilder.Layer) -> Void
    ) {
        guard let model = model(of: aircraft.specID) else { return }
        let at = Self.placement(aircraft, index: index, time: time, offset: .zero)
        prepare(.solid)
        if isSmall {
            draw(model, model.ranges[model.coarse], [at], encoder)
        } else {
            draw(model, .solid, [at], encoder)
            draw(model, .cockpit, [at], encoder)
            prepare(.glass)
            draw(model, .glass, [at], encoder)
        }
        if !model.hinges.isEmpty {
            prepare(.gear)
            encoder.setVertexBytes(model.hinges, length: model.hinges.count * MemoryLayout<SIMD4<Float>>.stride, index: 3)
            if at.state.z > 0.01 { draw(model, .gear, [at], encoder) }
            if at.state.w > 0.01 { draw(model, .flaps, [at], encoder) }
            if at.extra.w < 0.5 { draw(model, .blades, [at], encoder) }
        }
        if at.extra.w > 0.01 {
            prepare(.discs)
            var isFlame: Float = 0
            encoder.setVertexBytes(&isFlame, length: 4, index: 3)
            draw(model, .discs, [at], encoder)
        }
    }

    private func draw(_ model: GPUModel, _ layer: AirframeBuilder.Layer, _ placements: [Placement], _ encoder: MTLRenderCommandEncoder) {
        draw(model, model.ranges[layer.rawValue], placements, encoder)
    }

    private func draw(
        _ model: GPUModel, _ range: (vertexOffset: Int, indexOffset: Int, indexCount: Int), _ placements: [Placement],
        _ encoder: MTLRenderCommandEncoder
    ) {
        guard range.indexCount > 0, !placements.isEmpty else { return }
        encoder.setVertexBuffer(model.vertices, offset: range.vertexOffset, index: 0)
        placements.withUnsafeBufferPointer { all in
            for first in stride(from: 0, to: all.count, by: Self.batch) {
                let count = min(Self.batch, all.count - first)
                encoder.setVertexBytes(all.baseAddress! + first, length: count * MemoryLayout<Placement>.stride, index: 2)
                encoder.drawIndexedPrimitives(
                    type: .triangle, indexCount: range.indexCount, indexType: .uint32,
                    indexBuffer: model.indices, indexBufferOffset: range.indexOffset, instanceCount: count
                )
            }
        }
    }
}

/// The glass of the aircraft that `AircraftPass` draws, and the discs of their propellers.
final class AircraftGlassPass: ScenePass {
    private let aircraft: AircraftPass

    init(_ aircraft: AircraftPass) { self.aircraft = aircraft }

    convenience init(device: MTLDevice) throws { self.init(try AircraftPass(device: device)) }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        aircraft.drawGlass(frame, view: view, encoder: encoder)
    }
}

/// The afterburner flames of the aircraft that `AircraftPass` draws. A pass of its own, so that the renderer can
/// put it after the one that darkens the scene at night: fire gives off its own light.
final class AfterburnerPass: ScenePass {
    private let aircraft: AircraftPass

    init(_ aircraft: AircraftPass) { self.aircraft = aircraft }

    convenience init(device: MTLDevice) throws { self.init(try AircraftPass(device: device)) }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        aircraft.drawFlames(frame, view: view, encoder: encoder)
    }
}

private extension SIMD4 where Scalar == Float {
    var xyz: SIMD3<Float> { SIMD3(x, y, z) }
}
