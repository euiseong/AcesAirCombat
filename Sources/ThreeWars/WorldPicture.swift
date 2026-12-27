import Metal
import simd
import SkyCore

/// The world as one camera sees it, in light: 1 is about as bright as the screen can get, but the sun and fire are brighter.
final class WorldPicture {
    let width: Int
    let height: Int
    let color: MTLTexture
    let clouds: CloudView
    private let pass = MTLRenderPassDescriptor()

    /// `cloudShare` is how large the picture of the clouds is, of this one.
    init(device: MTLDevice, width: Int, height: Int, mipmapped: Bool = false, cloudShare: Double = 0.5) throws {
        self.width = width
        self.height = height
        func texture(_ format: MTLPixelFormat, samples: Int = 1, _ label: String) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: mipmapped && samples == 1)
            descriptor.textureType = samples > 1 ? .type2DMultisample : .type2D
            descriptor.sampleCount = samples
            descriptor.usage = samples > 1 ? .renderTarget : [.renderTarget, .shaderRead]
            descriptor.storageMode = samples > 1 && device.supportsFamily(.apple1) ? .memoryless : .private
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
            texture.label = label
            return texture
        }
        color = try texture(Renderer.lightFormat, "The world")
        clouds = try CloudView(device: device, width: Int((Double(width) * cloudShare).rounded(.up)), height: Int((Double(height) * cloudShare).rounded(.up)))
        pass.colorAttachments[0].texture = try texture(Renderer.lightFormat, samples: Renderer.sampleCount, "Light")
        pass.colorAttachments[0].resolveTexture = color
        pass.colorAttachments[0].loadAction = .dontCare     // the sky covers what the cockpit leaves
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = try texture(Renderer.depthFormat, samples: Renderer.sampleCount, "Depth")
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.depthAttachment.storeAction = .dontCare
    }

    /// `solid` comes first, then the clouds, and `clear` is what one looks through.
    func draw(
        _ frame: SceneFrame, view: ViewConstants, clouds pass: CloudPass, quality: Quality, in buffer: MTLCommandBuffer,
        solid: (MTLRenderCommandEncoder) -> Void, clear: (MTLRenderCommandEncoder) -> Void
    ) {
        pass.march(clouds, frame, view: view, camera: frame.camera.position, quality: quality, in: buffer)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: self.pass) else { return }
        encoder.label = "World"
        encoder.setFrontFacing(.counterClockwise)
        pass.show(clouds, to: encoder)
        solid(encoder)
        pass.lay(clouds, view: view, encoder: encoder)
        clear(encoder)
        encoder.endEncoding()
    }
}
