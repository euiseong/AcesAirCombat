import Foundation
import Metal
import simd
import SkyCore

/// Must match CloudField in CloudShaders.
private struct CloudField {
    var look: SIMD4<Float> = .zero          // cover, base and depth in m, size of the pattern in m
    var sun: SIMD4<Float> = .zero           // direction toward it; w: seed
    var place: SIMD4<Float> = .zero         // of the camera in the pattern, its height in m, radians per pixel of the march
    var before: SIMD4<Float> = .zero        // the way from the camera of the last picture to this one, m; w: whether there was one
    var rule: SIMD4<Float> = .zero          // where in its first step a ray starts, which of four pixels is new, farthest distance in m
    var steps: SIMD4<Float> = .zero         // how many at most, shortest in m, share of the distance, number of the picture
    var opening: SIMD4<Float> = .zero       // a place in the pattern that stays free, and how far round it, m
    var past = matrix_identity_float4x4     // of the last picture
}

/// The clouds as one camera sees them, smaller than its picture.
///
/// Every time only a quarter of it is worked out afresh; the rest is what the last picture showed there, moved to where it
/// is now. So the clouds cost a quarter, and the noise of the few steps along each ray averages out.
final class CloudView {
    let width: Int
    let height: Int
    /// Light and cover, and the distances at which the cover begins and ends, km, both times the cover.
    fileprivate let fresh: (light: MTLTexture, reach: MTLTexture)
    fileprivate let kept: [(light: MTLTexture, reach: MTLTexture)]
    fileprivate var latest = 0
    fileprivate var count = 0
    fileprivate var past: (view: ViewConstants, place: Vec3)?
    fileprivate var isThorough = true
    fileprivate var generation = 0
    /// Whether there is anything in it.
    fileprivate(set) var isEmpty = true

    init(device: MTLDevice, width: Int, height: Int) throws {
        self.width = width
        self.height = height
        func texture(_ format: MTLPixelFormat, _ width: Int, _ height: Int) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
            descriptor.usage = [.shaderRead, .shaderWrite]
            descriptor.storageMode = .private
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
            texture.label = "Clouds"
            return texture
        }
        let quarter = ((width + 1) / 2, (height + 1) / 2)
        fresh = (try texture(.rgba16Float, quarter.0, quarter.1), try texture(.rg16Float, quarter.0, quarter.1))
        kept = try (0..<2).map { _ in (try texture(.rgba16Float, width, height), try texture(.rg16Float, width, height)) }
    }

    /// Forgets the last picture. `thorough` makes the next one as good as if the camera had stood still for a while.
    func startOver(thorough: Bool) {
        past = nil
        isThorough = isThorough || thorough
    }
}

/// Heaps of cumulus that throw their shadows on the ground.
///
/// They fill a box 48 km wide that repeats in both directions, worked out once for each mission with the light in it. Each
/// picture then only has to follow a ray through the box.
final class CloudPass {
    static let period = 48_000.0
    private static let bodySize = (640, 640, 40), lightSize = (320, 320, 40), shadeSide = 1_024, detailSide = 64
    /// How much of the direct sun a thick cloud keeps from the ground.
    private static let shadeDepth: Float = 0.80
    private static let firstTexture = 10

    private let grow, detailed, enlighten, shadow, marching, gathering: MTLComputePipelineState
    private let layer: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private let body: MTLTexture
    private let light: MTLTexture
    private let shade: MTLTexture
    private let detail: MTLTexture
    private let blank: MTLTexture
    private var made: (weather: Weather, sun: Vec3)?
    private var generation = 0

    init(device: MTLDevice, queue: MTLCommandQueue) throws {
        let library = try device.makeLibrary(source: Shaders.common + Shaders.clouds, options: nil)
        func kernel(_ name: String) throws -> MTLComputePipelineState {
            guard let function = library.makeFunction(name: name) else { throw RenderError.missingShader(name) }
            return try device.makeComputePipelineState(function: function)
        }
        (grow, detailed, enlighten) = (try kernel("growClouds"), try kernel("growDetail"), try kernel("lightClouds"))
        (shadow, marching, gathering) = (try kernel("shadeClouds"), try kernel("marchClouds"), try kernel("gatherClouds"))
        layer = try device.makeScenePipeline(label: "Clouds", source: Shaders.clouds, vertex: "cloudVertex", fragment: "cloudFragment", blended: true)
        depth = try device.makeDepthState(compare: .greaterEqual, writes: false)

        func texture(_ format: MTLPixelFormat, _ size: (Int, Int, Int), levels: Int = 1) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor()
            descriptor.textureType = size.2 > 1 ? .type3D : .type2D
            descriptor.pixelFormat = format
            (descriptor.width, descriptor.height, descriptor.depth) = size
            descriptor.mipmapLevelCount = levels
            descriptor.usage = [.shaderRead, .shaderWrite]
            descriptor.storageMode = .private
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
            texture.label = "Cloud field"
            return texture
        }
        body = try texture(.r8Unorm, Self.bodySize, levels: 5)
        light = try texture(.r16Unorm, Self.lightSize)
        shade = try texture(.r8Unorm, (Self.shadeSide, Self.shadeSide, 1), levels: 6)
        detail = try texture(.r8Unorm, (Self.detailSide, Self.detailSide, Self.detailSide), levels: 5)
        blank = try texture(.rgba8Unorm, (1, 1, 1))

        guard let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeComputeCommandEncoder() else { throw RenderError.resourceCreationFailed }
        encoder.setComputePipelineState(detailed)
        encoder.setTexture(detail, index: 0)
        encoder.setTexture(blank, index: 1)
        encoder.dispatchThreads(MTLSize(width: Self.detailSide, height: Self.detailSide, depth: Self.detailSide), threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 4))
        encoder.endEncoding()
        if let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: detail)
            blit.endEncoding()
        }
        buffer.commit()
        buffer.waitUntilCompleted()
        if let error = buffer.error { throw error }
    }

    // MARK: The field

    /// Works out the clouds of a new mission. Takes the GPU about a tenth of a second.
    func prepare(_ frame: SceneFrame, in buffer: MTLCommandBuffer) {
        guard frame.weather.cover > 0, made?.weather != frame.weather || made?.sun != frame.sun else { return }
        made = (frame.weather, frame.sun)
        generation += 1
        var field = field(frame)
        func run(_ state: MTLComputePipelineState, _ textures: [MTLTexture?], size: (Int, Int, Int)) {
            guard let encoder = buffer.makeComputeCommandEncoder() else { return }
            encoder.label = "Cloud field"
            encoder.setComputePipelineState(state)
            encoder.setTextures(textures, range: 0..<textures.count)
            encoder.setBytes(&field, length: MemoryLayout<CloudField>.stride, index: 1)
            encoder.dispatchThreads(MTLSize(width: size.0, height: size.1, depth: size.2), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: size.2 > 1 ? 4 : 1))
            encoder.endEncoding()
        }
        func shrink(_ texture: MTLTexture) {
            guard let blit = buffer.makeBlitCommandEncoder() else { return }
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
        }
        run(grow, [body], size: Self.bodySize)
        shrink(body)
        run(enlighten, [light, body], size: Self.lightSize)
        run(shadow, [shade, body], size: (Self.shadeSide, Self.shadeSide, 1))
        shrink(shade)
    }

    private func field(_ frame: SceneFrame) -> CloudField {
        let weather = frame.weather
        var field = CloudField(look: SIMD4(weather.cover, weather.base, weather.depth, Float(Self.period)), sun: SIMD4(SIMD3<Float>(frame.sun), weather.seed))
        if let place = weather.opening { field.opening = SIMD4(Self.share(place.x), Self.share(place.y), 2_300, 0) }
        return field
    }

    /// Of a camera in the endless pattern that drifts with the wind, m.
    private static func place(_ camera: Vec3, _ frame: SceneFrame) -> Vec3 {
        camera - Vec3(Double(frame.weather.wind.x), 0, Double(frame.weather.wind.y)) * frame.time
    }

    private static func share(_ value: Double) -> Float {
        let share = value / period
        return share.isFinite ? Float(share - share.rounded(.down)) : 0
    }

    /// The same view, knowing about the weather. Every shader that uses the haze or the shade of the clouds needs it.
    static func aware(_ view: ViewConstants, of frame: SceneFrame, from camera: Vec3) -> ViewConstants {
        var view = view
        let weather = frame.weather, place = place(camera, frame)
        view.sun.w = weather.haze
        view.air = SIMD4(1 / Float(period), max(weather.depth, 1), weather.cirrus, Float(frame.time.truncatingRemainder(dividingBy: 86_400)))
        if weather.cover > 0 { view.clouds = SIMD4(share(place.x), share(place.z), weather.base, shadeDepth) }
        return view
    }

    // MARK: Pictures

    /// Follows the rays of one camera. Comes before its picture is drawn.
    func march(_ clouds: CloudView, _ frame: SceneFrame, view: ViewConstants, camera: Vec3, quality: Quality, in buffer: MTLCommandBuffer) {
        clouds.isEmpty = frame.weather.cover <= 0
        guard !clouds.isEmpty else { return }
        if clouds.generation != generation {
            clouds.generation = generation
            clouds.startOver(thorough: true)
        }
        let place = Self.place(camera, frame)
        // After a jump nothing of the last picture is of use.
        if let past = clouds.past, simd_distance(past.place, place) > 1_500 { clouds.startOver(thorough: false) }
        let steps: SIMD4<Float> = switch quality {
        case .full: SIMD4(230, 16, 0.009, 0)
        case .less: SIMD4(110, 36, 0.020, 0)
        case .least: SIMD4(70, 55, 0.030, 0)
        }
        guard let encoder = buffer.makeComputeCommandEncoder() else { return }
        encoder.label = "Clouds"
        for _ in 0..<(clouds.isThorough ? 24 : 1) {
            var view = view, field = field(frame)
            clouds.count += 1
            let turn = [0, 3, 1, 2][clouds.count % 4]
            let halfHeight = simd_length(SIMD3(view.up.x, view.up.y, view.up.z))
            field.place = SIMD4(Self.share(place.x), Self.share(place.z), Float(camera.y), 2 * halfHeight / Float(clouds.fresh.light.height))
            let start = Float((Double(clouds.count / 4 % 4_096) * 0.618_034).truncatingRemainder(dividingBy: 1))
            field.rule = SIMD4(start, Float(turn & 1), Float(turn >> 1), 90_000)
            field.steps = SIMD4(steps.x, steps.y, steps.z, Float(clouds.count % 4_096))
            if let past = clouds.past {
                field.before = SIMD4(SIMD3<Float>(place - past.place), 1)
                field.past = past.view.viewProjection
            }
            let old = clouds.kept[clouds.latest], new = clouds.kept[1 - clouds.latest]
            func run(_ state: MTLComputePipelineState, _ textures: [MTLTexture], _ target: MTLTexture) {
                encoder.setComputePipelineState(state)
                encoder.setBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
                encoder.setBytes(&field, length: MemoryLayout<CloudField>.stride, index: 1)
                encoder.setTextures(textures, range: 0..<textures.count)
                encoder.dispatchThreads(MTLSize(width: target.width, height: target.height, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            }
            run(marching, [clouds.fresh.light, clouds.fresh.reach, body, light, detail], clouds.fresh.light)
            run(gathering, [new.light, new.reach, clouds.fresh.light, clouds.fresh.reach, old.light, old.reach], new.light)
            clouds.latest = 1 - clouds.latest
            clouds.past = (view, place)
        }
        encoder.endEncoding()
        clouds.isThorough = false
    }

    /// Lets every shader of this picture read the shade of the clouds and what they cover.
    func show(_ clouds: CloudView, to encoder: MTLRenderCommandEncoder) {
        let now = clouds.kept[clouds.latest]
        let textures: [MTLTexture?] = clouds.isEmpty ? [blank, blank, blank] : [shade, now.light, now.reach]
        encoder.setVertexTextures(textures, range: Self.firstTexture..<(Self.firstTexture + 3))
        encoder.setFragmentTextures(textures, range: Self.firstTexture..<(Self.firstTexture + 3))
    }

    /// Lays the clouds over what is solid. They are cut into three sheets, one behind the other, so that something in the
    /// middle of one is half hidden.
    func lay(_ clouds: CloudView, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        guard !clouds.isEmpty else { return }
        var view = view
        encoder.pushDebugGroup("Clouds")
        encoder.setRenderPipelineState(layer)
        encoder.setDepthStencilState(depth)
        encoder.setFragmentBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3, instanceCount: 3)
        encoder.popDebugGroup()
    }
}
