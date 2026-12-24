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
    var sun: SIMD4<Float>        // direction toward the sun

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
        self.sun = SIMD4(SIMD3<Float>(sun), 0)
    }
}

/// One layer of the picture. Passes draw in order into the same encoder.
protocol ScenePass: AnyObject {
    init(device: MTLDevice) throws
    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder)
}

extension MTLDevice {
    /// `source` is appended to the shared shader code.
    func makeScenePipeline(
        label: String, source: String, vertex: String, fragment: String, blended: Bool = false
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
            color.pixelFormat = Renderer.colorFormat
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
