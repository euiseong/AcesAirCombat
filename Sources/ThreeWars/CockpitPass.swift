import Foundation
import Metal
import simd
import SkyCore

/// Must match CockpitScene in CockpitShaders.
struct CockpitScene {
    typealias Four = (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)

    static let nearPlane: Float = 0.02
    /// The cockpit keeps to this end of the depth range, in front of everything the world has drawn.
    static let depthFloor: Float = 0.9

    var clip: simd_float4x4
    var shadow: simd_float4x4
    var world: simd_float4x4
    var eye: SIMD4<Float>
    var sun: SIMD4<Float>
    var up: SIMD4<Float>
    var flood: SIMD4<Float>
    var glow: SIMD4<Float>
    var lamps: Four = (.zero, .zero, .zero, .zero)
    var contacts: (Four, Four, Four) = ((.zero, .zero, .zero, .zero), (.zero, .zero, .zero, .zero), (.zero, .zero, .zero, .zero))

    init(_ cockpit: CockpitView, _ model: CockpitModel, frame: SceneFrame, view: ViewConstants) {
        let toCockpit = cockpit.attitude.inverse
        let camera = frame.camera
        let turn = simd_float3x3(simd_quatf(ix: Float(cockpit.attitude.imag.x), iy: Float(cockpit.attitude.imag.y), iz: Float(cockpit.attitude.imag.z), r: Float(cockpit.attitude.real)))
        let head = SIMD3<Float>(toCockpit.act(camera.position - cockpit.position) - cockpit.eye)

        // Rows of the picture in cockpit axes.
        func row(_ v: SIMD4<Float>, _ size: Float) -> SIMD4<Float> {
            let way = turn.transpose * SIMD3(v.x, v.y, v.z) / size
            return SIMD4(way, -simd_dot(way, head))
        }
        let across = row(view.right, simd_length_squared(view.right)), upward = row(view.up, simd_length_squared(view.up)), ahead = row(view.forward, 1)
        clip = simd_float4x4(rows: [across, upward, ahead * Self.depthFloor + SIMD4(0, 0, 0, (1 - Self.depthFloor) * Self.nearPlane), ahead])
        world = simd_float4x4(SIMD4(turn.columns.0, 0), SIMD4(turn.columns.1, 0), SIMD4(turn.columns.2, 0), SIMD4(0, 0, 0, 1))

        let toSun = simd_normalize(SIMD3<Float>(toCockpit.act(frame.sun)))
        let side = simd_normalize(simd_cross(abs(toSun.y) < 0.95 ? SIMD3(0, 1, 0) : SIMD3(0, 0, 1), toSun)), rise = simd_cross(toSun, side)
        let reach = model.reach, middle = model.middle
        func half(_ way: SIMD3<Float>, _ sign: Float) -> SIMD4<Float> { SIMD4(way * sign / (2 * reach), 0.5 - simd_dot(way, middle) * sign / (2 * reach)) }
        shadow = simd_float4x4(rows: [half(side, 1), half(rise, -1), half(toSun, -1), SIMD4(0, 0, 0, 1)])

        let daylight = Float(1 - 0.935 * frame.darkness)
        eye = SIMD4(head, Float(frame.time.truncatingRemainder(dividingBy: 3_600)))
        sun = SIMD4(toSun, daylight)
        // How much sun reaches the inside: most from above, none from below the sills.
        up = SIMD4(simd_float3(toCockpit.act(Vec3(0, 1, 0))), Float(smoothstep(Double(toSun.y), edge0: -0.1, edge1: 0.7)))
        let dusk = Float(smoothstep(frame.darkness, edge0: 0.25, edge1: 0.8))
        let lit = model.lamps.prefix(4)
        flood = SIMD4(model.night.flood * dusk, dusk > 0 ? Float(lit.count) : 0)
        glow = SIMD4(model.night.glow * dusk, 0)
        withUnsafeMutableBytes(of: &lamps) { bytes in
            for (i, lamp) in lit.enumerated() { bytes.bindMemory(to: SIMD4<Float>.self)[i] = SIMD4(lamp, 0) }
        }
        withUnsafeMutableBytes(of: &contacts) { bytes in
            for (i, contact) in cockpit.readings.contacts.prefix(12).enumerated() {
                let kind: Float = (contact.isFriend ? 2 : 1) + (contact.isTarget ? 2 : 0)
                bytes.bindMemory(to: SIMD4<Float>.self)[i] = SIMD4(Float(contact.bearing), Float(contact.elevation), Float(contact.range), kind)
            }
        }
    }
}

/// Draws the cockpit round the camera: what is solid before the world, so that nothing hidden by it is ever worked out,
/// what one sees through over the finished world and under the HUD. Only the cockpit of the aircraft being flown is
/// built, and it is kept until another is needed.
final class CockpitPass: ScenePass {
    /// What `prepare` worked out for one picture.
    private struct Moment {
        var scene: CockpitScene
        var parts: MTLBuffer
        var back: ViewConstants
        var marks: [SightMark]
    }

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let solid: MTLRenderPipelineState
    private let words: MTLRenderPipelineState
    private let glass: MTLRenderPipelineState
    private let reticle: MTLRenderPipelineState
    private let shadow: MTLRenderPipelineState
    private let solidDepth: MTLDepthStencilState
    private let clearDepth: MTLDepthStencilState
    private let shadowDepth: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private let baker: CockpitBaker
    /// Both of the aircraft being flown, so that going from one to the other never stops the picture.
    private var models: [CockpitStyle: CockpitModel] = [:]
    private var model: CockpitModel?
    private var now: Moment?
    /// Set by the renderer.
    var rear: MTLTexture?

    /// Seconds the latest cockpit took to build.
    private(set) var buildTime = 0.0

    convenience init(device: MTLDevice) throws {
        guard let queue = device.makeCommandQueue() else { throw RenderError.resourceCreationFailed }
        try self.init(device: device, queue: queue)
    }

    init(device: MTLDevice, queue: MTLCommandQueue) throws {
        self.device = device
        self.queue = queue
        let library = try device.makeLibrary(source: Shaders.common + Shaders.cockpit, options: nil)
        func pipeline(_ label: String, _ vertex: String, _ fragment: String, blended: Bool = false) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = label
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            descriptor.depthAttachmentPixelFormat = Renderer.depthFormat
            descriptor.rasterSampleCount = Renderer.sampleCount
            descriptor.colorAttachments[0].pixelFormat = Renderer.lightFormat
            if blended {   // premultiplied alpha
                descriptor.colorAttachments[0].isBlendingEnabled = true
                descriptor.colorAttachments[0].sourceRGBBlendFactor = .one
                descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
                descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        solid = try pipeline("Cockpit", "cockpitVertex", "cockpitFragment")
        words = try pipeline("Cockpit words", "cockpitVertex", "cockpitWordFragment", blended: true)
        glass = try pipeline("Cockpit glass", "cockpitVertex", "cockpitGlassFragment", blended: true)
        reticle = try pipeline("Gunsight", "sightVertex", "sightFragment", blended: true)

        let dark = MTLRenderPipelineDescriptor()
        dark.label = "Cockpit shadow"
        dark.vertexFunction = library.makeFunction(name: "cockpitShadowVertex")
        dark.depthAttachmentPixelFormat = .depth32Float
        shadow = try device.makeRenderPipelineState(descriptor: dark)
        solidDepth = try device.makeDepthState(compare: .greaterEqual, writes: true)
        clearDepth = try device.makeDepthState(compare: .greaterEqual, writes: false)
        shadowDepth = try device.makeDepthState(compare: .less, writes: true)

        let map = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 1_024, height: 1_024, mipmapped: false)
        map.usage = [.renderTarget, .shaderRead]
        map.storageMode = .private
        guard let shadowMap = device.makeTexture(descriptor: map) else { throw RenderError.resourceCreationFailed }
        shadowMap.label = "Cockpit shadow"
        self.shadowMap = shadowMap
        baker = try CockpitBaker(device: device, queue: queue, library: library)
    }

    /// How many corners the model has.
    var corners: Int { model?.vertexCount ?? 0 }

    /// Builds a cockpit if it is not there yet. Takes about a tenth of a second.
    func build(_ id: String?, _ style: CockpitStyle) {
        guard let id, models[style]?.id != id, let cockpit = Cockpits.build(id, style) else { return }
        let start = Date()
        models[style] = try? CockpitModel(id, cockpit, baker: baker)
        buildTime = -start.timeIntervalSinceNow
    }

    /// Moves the parts and draws the sun's map, before the main picture.
    func prepare(_ frame: SceneFrame, view: ViewConstants, in buffer: MTLCommandBuffer) {
        now = nil
        guard let cockpit = frame.cockpit else { return }
        build(cockpit.aircraft, cockpit.style)
        model = models[cockpit.style]
        guard let model, model.id == cockpit.aircraft else { return }
        let parts = model.movers.map { $0(cockpit.readings, model.atlas) }
        guard let placed = device.makeBuffer(bytes: parts, length: parts.count * MemoryLayout<CockpitPart>.stride, options: .storageModeShared) else { return }
        let back = frame.rear.map { ViewConstants(frame, from: $0, aspect: rear.map { Double($0.width) / Double($0.height) } ?? 1) }
        let marks = model.sight.map { $0.reticle(cockpit.readings) } ?? []
        var scene = CockpitScene(cockpit, model, frame: frame, view: view)
        now = Moment(scene: scene, parts: placed, back: back ?? view, marks: marks)

        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = shadowMap
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "Cockpit shadow"
        encoder.setRenderPipelineState(shadow)
        encoder.setDepthStencilState(shadowDepth)
        encoder.setVertexBuffer(model.vertices, offset: 0, index: 0)
        encoder.setVertexBytes(&scene, length: MemoryLayout<CockpitScene>.stride, index: 1)
        encoder.setVertexBuffer(placed, offset: 0, index: 2)
        model.draw(.solid, encoder)
        model.draw(.shade, encoder)
        encoder.endEncoding()
    }

    /// Comes before the world. `prepare` must have been called.
    func drawSolid(_ encoder: MTLRenderCommandEncoder) {
        guard let model, let now else { return }
        encoder.pushDebugGroup("Cockpit")
        bind(model, now, encoder)
        encoder.setDepthStencilState(solidDepth)
        encoder.setRenderPipelineState(solid)
        model.draw(.solid, encoder, seenBy: now.scene.clip)
        encoder.popDebugGroup()
    }

    /// The rest: words, glass and the gunsight.
    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        guard let model, let now else { return }
        encoder.pushDebugGroup("Cockpit glass")
        bind(model, now, encoder)
        encoder.setDepthStencilState(clearDepth)
        encoder.setRenderPipelineState(words)
        model.draw(.decals, encoder, seenBy: now.scene.clip)
        encoder.setRenderPipelineState(glass)
        model.draw(.glass, encoder, seenBy: now.scene.clip)
        if let sight = model.sight, !now.marks.isEmpty {
            var reflector = sight.reflector
            let marks = Array(now.marks.prefix(Gunsight.mostMarks))
            encoder.setRenderPipelineState(reticle)
            encoder.setVertexBytes(marks, length: marks.count * MemoryLayout<SightMark>.stride, index: 2)
            encoder.setFragmentBytes(marks, length: marks.count * MemoryLayout<SightMark>.stride, index: 1)
            for layer: Float in [1, 0] {
                reflector.layer.x = layer
                encoder.setVertexBytes(&reflector, length: MemoryLayout<Reflector>.stride, index: 3)
                encoder.setFragmentBytes(&reflector, length: MemoryLayout<Reflector>.stride, index: 2)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: marks.count)
            }
        }
        encoder.popDebugGroup()
    }

    private func bind(_ model: CockpitModel, _ now: Moment, _ encoder: MTLRenderCommandEncoder) {
        var scene = now.scene, back = now.back
        encoder.setVertexBuffer(model.vertices, offset: 0, index: 0)
        encoder.setVertexBytes(&scene, length: MemoryLayout<CockpitScene>.stride, index: 1)
        encoder.setVertexBuffer(now.parts, offset: 0, index: 2)
        encoder.setVertexBuffer(model.baked, offset: 0, index: 3)
        encoder.setFragmentBytes(&scene, length: MemoryLayout<CockpitScene>.stride, index: 0)
        encoder.setFragmentBuffer(now.parts, offset: 0, index: 1)
        encoder.setFragmentBytes(&back, length: MemoryLayout<ViewConstants>.stride, index: 2)
        encoder.setFragmentTextures([model.atlasTexture, shadowMap, model.surround, baker.grain, baker.relief, rear], range: 0..<6)
        encoder.setCullMode(.none)
    }
}
