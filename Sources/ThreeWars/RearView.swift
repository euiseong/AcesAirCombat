import Metal
import simd
import SkyCore

/// The view behind the aircraft, drawn small before the main picture. Every mirror takes its image from this one.
final class RearView {
    static let width = 1_200
    static let height = 500
    static let aspect = Double(width) / Double(height)

    private let picture: WorldPicture
    private let clouds: CloudPass
    private let solid: [any ScenePass]
    private let clear: [any ScenePass]
    private var wasSeen = false

    var texture: MTLTexture { picture.color }

    /// `solid` and `clear` are the layers of the world, the same ones that draw the main picture.
    init(device: MTLDevice, clouds: CloudPass, solid: [any ScenePass], clear: [any ScenePass]) throws {
        self.clouds = clouds
        self.solid = solid
        self.clear = clear
        // With mipmaps, because a bulging mirror shows a wide view on few pixels.
        picture = try WorldPicture(device: device, width: Self.width, height: Self.height, mipmapped: true)
    }

    /// Does nothing when no mirror can be seen.
    func draw(_ frame: SceneFrame, quality: Quality, in buffer: MTLCommandBuffer) {
        guard let camera = frame.rear else { wasSeen = false; return }
        if !wasSeen { picture.clouds.startOver(thorough: false) }
        wasSeen = true
        let view = ViewConstants(frame, from: camera, aspect: Self.aspect)
        var scene = frame
        scene.camera = camera
        scene.puffs = Self.visible(frame.puffs, from: camera, view)
        picture.draw(scene, view: view, clouds: clouds, quality: quality, in: buffer) { encoder in
            for scenePass in solid { scenePass.draw(scene, view: view, encoder: encoder) }
        } clear: { encoder in
            for scenePass in clear { scenePass.draw(scene, view: view, encoder: encoder) }
        }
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
