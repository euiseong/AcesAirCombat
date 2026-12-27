import Metal
import simd
import SkyCore

/// Must match ViewConstants in Shaders.common.
///
/// Geometry reaches the GPU relative to the camera, because a Float cannot hold
/// centimetres a hundred kilometres from the origin. Depth is reversed: 1 at the
/// near plane, 0 at infinity, which keeps distant aircraft from flickering.
struct ViewConstants {
    var viewProjection: simd_float4x4
    var right: SIMD4<Float>      // scaled to the edge of the view
    var up: SIMD4<Float>
    var forward: SIMD4<Float>
    var camera: SIMD4<Float>     // world position; w is time in seconds
    var sun: SIMD4<Float>        // direction toward the sun; w is how thick the haze is
    /// Where the camera is in the pattern of the clouds, 0...1 to the east and to the south; the height at which they begin;
    /// and how much of the sun they take, 0 if there are none.
    var clouds = SIMD4<Float>.zero
    /// 1 / size of that pattern, how deep the clouds are, how much ice cloud there is, and seconds for the wind.
    var air = SIMD4<Float>(0, 1, 0, 0)
    /// Light that the ground or the sea below throws back, linear RGB.
    var ground = SIMD4<Float>(0.115, 0.135, 0.105, 0)

    static let nearPlane: Float = 0.1

    init(camera pose: CameraPose, aspect: Double, time: Double, sun: Vec3) {
        let halfHeight = tan(pose.verticalFieldOfView / 2)
        let halfWidth = halfHeight * aspect
        let r = SIMD3<Float>(pose.attitude.act(BodyAxis.right))
        let u = SIMD3<Float>(pose.attitude.act(BodyAxis.up))
        let f = SIMD3<Float>(pose.attitude.act(BodyAxis.forward))
        let sx = r / Float(halfWidth)
        let sy = u / Float(halfHeight)
        viewProjection = simd_float4x4(columns: (
            SIMD4(sx.x, sy.x, 0, f.x),
            SIMD4(sx.y, sy.y, 0, f.y),
            SIMD4(sx.z, sy.z, 0, f.z),
            SIMD4(0, 0, Self.nearPlane, 0)
        ))
        right = SIMD4(r * Float(halfWidth), 0)
        up = SIMD4(u * Float(halfHeight), 0)
        forward = SIMD4(f, 0)
        camera = SIMD4(SIMD3<Float>(pose.position), Float(time))
        self.sun = SIMD4(SIMD3<Float>(sun), 1)
    }
}

extension ViewConstants {
    /// Of one of the two cameras of a frame, with its weather.
    init(_ frame: SceneFrame, from camera: CameraPose, aspect: Double) {
        self = CloudPass.aware(ViewConstants(camera: camera, aspect: aspect, time: frame.time, sun: frame.sun), of: frame, from: camera.position)
        ground = SIMD4(Self.glow(under: camera.position, of: frame.terrain), 0)
    }
}

private extension ViewConstants {
    /// The average over the land and the water that an aircraft there has below it.
    static func glow(under place: Vec3, of terrain: any TerrainSource) -> SIMD3<Float> {
        let look = terrain.look, step = min(max(place.y, 300), 6_000) * 0.6
        var wet: Float = 0
        for i in -1...1 {
            for k in -1...1 where terrain.surface(x: place.x + Double(i) * step, z: place.z + Double(k) * step) == .water { wet += 1 / 9 }
        }
        let land: SIMD3<Float> = switch look.land {
        case _ where look.isSnowy: SIMD3(0.42, 0.45, 0.50)
        case .europe: SIMD3(0.120, 0.140, 0.062)
        case .korea: SIMD3(0.200, 0.160, 0.105)
        case .pacific, .vietnam: SIMD3(0.066, 0.115, 0.046)
        }
        let sea: SIMD3<Float> = switch look.sea {
        case .pacific: SIMD3(0.035, 0.120, 0.180)
        default: SIMD3(0.045, 0.090, 0.130)
        }
        return land + (sea - land) * wet
    }
}

/// One layer of the picture. Passes draw in order into the same encoder.
protocol ScenePass: AnyObject {
    init(device: MTLDevice) throws
    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder)
}

extension MTLDevice {
    /// `source` is appended to the shared shader code. All but the HUD draw light into the picture of the world.
    func makeScenePipeline(
        label: String, source: String, vertex: String, fragment: String, blended: Bool = false, format: MTLPixelFormat = Renderer.lightFormat
    ) throws -> MTLRenderPipelineState {
        let library = try makeLibrary(source: Shaders.common + source, options: nil)
        func function(_ name: String) throws -> MTLFunction {
            guard let function = library.makeFunction(name: name) else { throw RenderError.missingShader(name) }
            return function
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = label
        descriptor.vertexFunction = try function(vertex)
        descriptor.fragmentFunction = try function(fragment)
        descriptor.depthAttachmentPixelFormat = Renderer.depthFormat
        descriptor.rasterSampleCount = Renderer.sampleCount
        if let color = descriptor.colorAttachments[0] {
            color.pixelFormat = format
            if blended {   // premultiplied alpha
                color.isBlendingEnabled = true
                color.sourceRGBBlendFactor = .one
                color.sourceAlphaBlendFactor = .one
                color.destinationRGBBlendFactor = .oneMinusSourceAlpha
                color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
        }
        return try makeRenderPipelineState(descriptor: descriptor)
    }

    func makeDepthState(compare: MTLCompareFunction, writes: Bool) throws -> MTLDepthStencilState {
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.depthCompareFunction = compare
        descriptor.isDepthWriteEnabled = writes
        guard let state = makeDepthStencilState(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
        return state
    }
}
