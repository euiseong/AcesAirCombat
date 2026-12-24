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
final class Renderer {
    static let colorFormat = MTLPixelFormat.bgra8Unorm_srgb
    static let depthFormat = MTLPixelFormat.depth32Float
    static let sampleCount = 4

    let device: MTLDevice
    let queue: MTLCommandQueue
    private let passes: [any ScenePass]
    private let terrain: TerrainPass
    private let shadows: AircraftShadows
    private let rear: RearView
    private let cockpit: CockpitPass

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw RenderError.noMetalDevice
        }
        self.device = device
        self.queue = queue
        terrain = try TerrainPass(device: device)
        let sky = try SkyPass(device: device), aircraft = try AircraftPass(device: device), night = try NightPass(device: device)
        let chute = try ChutePass(device: device), flames = AfterburnerPass(aircraft), effects = try EffectsPass(device: device)
        shadows = try AircraftShadows(device: device, aircraft: aircraft)
        terrain.shadows = shadows
        rear = try RearView(device: device, passes: [sky, TerrainBehind(terrain), aircraft, chute, night, flames, effects])
        let hud = try HUDPass(device: device)
        hud.rear = rear.texture
        cockpit = try CockpitPass(device: device, queue: queue)
        cockpit.rear = rear.texture
        passes = [
            sky,
            terrain,
            aircraft,
            chute,
            night,
            flames,
            effects,
            cockpit,
            hud,
        ]
    }

    /// Seconds it took to build the latest cockpit.
    var cockpitTime: Double { cockpit.buildTime }

    /// Waits until the ground around the camera is complete, for snapshots and at the end of a loading screen.
    /// `aircraft` is the player's. He may switch to its real cockpit later, and that must not stop the picture.
    func finishLoading(_ frame: SceneFrame, aspect: Double, aircraft: String? = nil) {
        cockpit.build(aircraft ?? frame.cockpit?.aircraft)
        terrain.finishLoading(frame, view: ViewConstants(camera: frame.camera, aspect: aspect, time: frame.time, sun: frame.sun))
    }

    func draw(_ frame: SceneFrame, aspect: Double, pass: MTLRenderPassDescriptor, in buffer: MTLCommandBuffer) {
        let view = ViewConstants(camera: frame.camera, aspect: aspect, time: frame.time, sun: frame.sun)
        let behind = frame.rear.map { ViewConstants(camera: $0, aspect: RearView.aspect, time: frame.time, sun: frame.sun) }
        shadows.prepare(frame, views: [view] + (behind.map { [$0] } ?? []), in: buffer)
        rear.draw(frame, in: buffer)
        cockpit.prepare(frame, view: view, in: buffer)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "World"
        encoder.setFrontFacing(.counterClockwise)
        cockpit.drawSolid(encoder)
        for scenePass in passes { scenePass.draw(frame, view: view, encoder: encoder) }
        encoder.endEncoding()
        terrain.latestFrame = buffer
    }
}
