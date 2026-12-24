import Metal
import simd
import SkyCore

/// The view behind the aircraft, drawn small before the main picture. Every mirror takes its image from this one.
final class RearView {
    static let width = 960
    static let height = 400
    static let aspect = Double(width) / Double(height)

    let texture: MTLTexture
    private let pass = MTLRenderPassDescriptor()
    private let passes: [any ScenePass]

    /// `passes` are the layers of the world, the same ones that draw the main picture.
    init(device: MTLDevice, passes: [any ScenePass]) throws {
        self.passes = passes
        func target(_ format: MTLPixelFormat, samples: Int) throws -> MTLTexture {
            // With mipmaps, because a bulging mirror shows a wide view on few pixels.
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: Self.width, height: Self.height, mipmapped: samples == 1)
            descriptor.textureType = samples > 1 ? .type2DMultisample : .type2D
            descriptor.sampleCount = samples
            descriptor.usage = samples > 1 ? .renderTarget : [.renderTarget, .shaderRead]
            descriptor.storageMode = samples > 1 && device.supportsFamily(.apple1) ? .memoryless : .private
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
            return texture
        }
        texture = try target(Renderer.colorFormat, samples: 1)
        texture.label = "Rear view"
        pass.colorAttachments[0].texture = try target(Renderer.colorFormat, samples: Renderer.sampleCount)
        pass.colorAttachments[0].resolveTexture = texture
        pass.colorAttachments[0].loadAction = .dontCare     // the sky covers it all
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = try target(Renderer.depthFormat, samples: Renderer.sampleCount)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.depthAttachment.storeAction = .dontCare
    }

    /// Does nothing when no mirror can be seen.
    func draw(_ frame: SceneFrame, in buffer: MTLCommandBuffer) {
        guard let camera = frame.rear, let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "Rear view"
        encoder.setFrontFacing(.counterClockwise)
        let view = ViewConstants(camera: camera, aspect: Self.aspect, time: frame.time, sun: frame.sun)
        var scene = frame
        scene.camera = camera
        scene.puffs = Self.visible(frame.puffs, from: camera, view)
        for scenePass in passes { scenePass.draw(scene, view: view, encoder: encoder) }
        encoder.endEncoding()

        guard let blit = buffer.makeBlitCommandEncoder() else { return }
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
    }

    /// Smoke has to be sorted by distance. Most of it is not behind the aircraft, or too small to matter in a mirror.
    private static func visible(_ puffs: [Puff], from camera: CameraPose, _ view: ViewConstants) -> [Puff] {
        let volume = ViewVolume(view), smallest = simd_length(view.up) / Float(height)
        return puffs.filter { puff in
            let offset = SIMD3<Float>(puff.position - camera.position), radius = Float(puff.radius)
            return radius > simd_length(offset) * smallest && volume.mayShow(center: offset, extent: SIMD3(repeating: radius))
        }
    }
}
