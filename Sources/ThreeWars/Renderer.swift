import Foundation
import Metal
import simd
import SkyCore

enum RenderError: Error {
    case noMetalDevice
    case missingShader(String)
    case resourceCreationFailed
}

/// Draws one frame into whatever target it is given, so the window and the snapshot share every pixel.
///
/// The world is drawn as light, which may be far brighter than white, into a `WorldPicture`. `Development` turns that into
/// the colours of the screen, and the HUD goes on top of it.
final class Renderer {
    /// Of the window.
    static let colorFormat = MTLPixelFormat.bgra8Unorm_srgb
    /// Of the world before it is developed.
    static let lightFormat = MTLPixelFormat.rgba16Float
    static let depthFormat = MTLPixelFormat.depth32Float
    static let sampleCount = 4

    let device: MTLDevice
    let queue: MTLCommandQueue
    private let solid: [any ScenePass]
    private let clear: [any ScenePass]
    private let terrain: TerrainPass
    private let aircraft: AircraftPass
    private let shadows: AircraftShadows
    private let clouds: CloudPass
    private let rear: RearView
    private let cockpit: CockpitPass
    private let development: Development
    private let hud: HUDPass
    private var picture: WorldPicture?
    private let governor = QualityGovernor()

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw RenderError.noMetalDevice
        }
        self.device = device
        self.queue = queue
        terrain = try TerrainPass(device: device)
        clouds = try CloudPass(device: device, queue: queue)
        aircraft = try AircraftPass(device: device)
        let sky = try SkyPass(device: device), night = try NightPass(device: device)
        let chute = try ChutePass(device: device), glass = AircraftGlassPass(aircraft), flames = AfterburnerPass(aircraft), effects = try EffectsPass(device: device)
        shadows = try AircraftShadows(device: device, aircraft: aircraft)
        terrain.shadows = shadows
        development = try Development(device: device)
        cockpit = try CockpitPass(device: device, queue: queue)
        hud = try HUDPass(device: device)
        solid = [sky, terrain, aircraft, chute]
        clear = [glass, night, flames, effects, cockpit]
        rear = try RearView(device: device, clouds: clouds, solid: [sky, TerrainBehind(terrain), aircraft, chute], clear: [glass, night, flames, effects])
        cockpit.rear = rear.texture
    }

    /// Seconds it took to build the latest cockpit.
    var cockpitTime: Double { cockpit.buildTime }

    /// Waits until the ground around the camera is complete, for snapshots and at the end of a loading screen.
    /// `aircraft` is the player's. He may switch to its cockpits later, and that must not stop the picture.
    func finishLoading(_ frame: SceneFrame, aspect: Double, aircraft: String? = nil) {
        if let id = aircraft ?? frame.cockpit?.aircraft {
            for style in CockpitStyle.allCases { cockpit.build(id, style) }
        }
        terrain.finishLoading(frame, view: ViewConstants(frame, from: frame.camera, aspect: aspect))
        picture?.clouds.startOver(thorough: true)
        isFresh = true
    }
    private var isFresh = true

    func draw(_ frame: SceneFrame, aspect: Double, pass: MTLRenderPassDescriptor, in buffer: MTLCommandBuffer) {
        guard let picture = picture(for: pass) else { return }
        clouds.prepare(frame, in: buffer)
        let view = ViewConstants(frame, from: frame.camera, aspect: aspect)
        let behind = frame.rear.map { ViewConstants(frame, from: $0, aspect: RearView.aspect) }
        shadows.prepare(frame, views: [view] + (behind.map { [$0] } ?? []), in: buffer)
        aircraft.prepare(frame, view: view, in: buffer)
        rear.draw(frame, quality: governor.quality, in: buffer)
        cockpit.prepare(frame, view: view, in: buffer)
        picture.draw(frame, view: view, clouds: clouds, quality: governor.quality, in: buffer) { encoder in
            // First, so that nothing the cockpit hides is ever worked out.
            cockpit.drawSolid(encoder)
            for scenePass in solid { scenePass.draw(frame, view: view, encoder: encoder) }
        } clear: { encoder in
            for scenePass in clear { scenePass.draw(frame, view: view, encoder: encoder) }
        }
        development.prepare(picture, in: buffer)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "Screen"
        encoder.setFrontFacing(.counterClockwise)
        development.draw(picture, encoder: encoder)
        hud.draw(frame, view: view, encoder: encoder)
        encoder.endEncoding()
        terrain.latestFrame = buffer
        governor.watch(buffer)
    }

    /// As large as the target of `pass`.
    private func picture(for pass: MTLRenderPassDescriptor) -> WorldPicture? {
        guard let target = pass.colorAttachments[0].texture else { return nil }
        if picture?.width != target.width || picture?.height != target.height {
            picture = try? WorldPicture(device: device, width: target.width, height: target.height, cloudShare: 0.7)
            if isFresh { picture?.clouds.startOver(thorough: true) }
        }
        isFresh = false
        return picture
    }
}
