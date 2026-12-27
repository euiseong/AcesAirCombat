import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Metal
import SkyCore
import UniformTypeIdentifiers
import simd

/// Development tool for the cockpits, run from the command line without a window. It draws them over a plain sky, which
/// takes a moment only, also in a debug build:
///
///     ThreeWars --cockpit-sheet out.png --ids p51d,mig21 --look "ahead;down;zoom;-60,-20;back" --columns 2
///     ThreeWars --cockpit-atlas out.png --ids p51d      everything that is printed in it
///     ThreeWars --cockpit-bench 1 --ids p51d            GPU time at 2560x1664, and what it took to build
///
/// `--look` takes ahead, zoom, down, back, or degrees to the right and up. Also --hour 13, --heading, --pitch, --bank,
/// --tile 1280x800, --field (degrees, from top to bottom), --gear, --warn 1 (all lamps lit), --parked 1 and --style simple. To try how
/// the pilot sits: --lean and --rise (m), --rest (degrees), and --hang "out,up,back" (m) to move the mirrors.
enum CockpitSheet {
    /// Returns nil when none of the switches is present, otherwise the exit code.
    static func run(_ arguments: [String]) -> Int32? {
        var values: [String: String] = [:]
        for (name, value) in zip(arguments, arguments.dropFirst()) where name.hasPrefix("--") { values[String(name.dropFirst(2))] = value }
        do {
            if let path = values["cockpit-sheet"] { try sheet(path, values); return 0 }
            if let path = values["cockpit-atlas"] { try atlas(path, values); return 0 }
            if values["cockpit-bench"] != nil { try bench(values); return 0 }
            return nil
        } catch {
            FileHandle.standardError.write(Data("cockpit sheet failed: \(error)\n".utf8))
            return 1
        }
    }

    private static func ids(_ values: [String: String]) -> [String] {
        let named = (values["ids"] ?? "").split(separator: ",").map(String.init)
        return named.isEmpty ? Roster.all.map(\.spec.id).filter(Cockpits.has) : named
    }

    // MARK: Pictures

    private static func sheet(_ path: String, _ values: [String: String]) throws {
        let stage = try Stage(values)
        let ids = ids(values), looks = (values["look"] ?? "ahead").split(separator: ";").map(String.init)
        let columns = max(1, min(Int(values["columns"] ?? "") ?? looks.count, ids.count * looks.count))
        let rows = (ids.count * looks.count + columns - 1) / columns
        guard let context = canvas(columns * stage.width, rows * stage.height) else { throw RenderError.resourceCreationFailed }
        for (i, id) in ids.enumerated() {
            guard Cockpits.has(id) else { print("no cockpit yet: \(id)"); continue }
            for (k, look) in looks.enumerated() {
                let index = i * looks.count + k
                _ = try stage.render(stage.frame(id, look: look))
                let corner = CGPoint(x: index % columns * stage.width, y: (rows - 1 - index / columns) * stage.height)
                context.draw(try stage.image(), in: CGRect(origin: corner, size: CGSize(width: stage.width, height: stage.height)))
            }
            print(String(format: "%@: built in %.2f s", id, stage.cockpit.buildTime))
        }
        try save(context, to: path)
    }

    private static func atlas(_ path: String, _ values: [String: String]) throws {
        guard let id = ids(values).first, let atlas = Cockpits.build(id)?.atlas, let context = canvas(CockpitAtlas.width, atlas.height),
              let pixels = context.data else { throw RenderError.resourceCreationFailed }
        atlas.paint(into: pixels)
        print("\(atlas.patches.count) pictures, \(CockpitAtlas.width) x \(atlas.height)")
        try save(context, to: path)
    }

    /// With and without the cockpit in turn, eight pictures at a time so that the GPU does not doze in between; the fastest
    /// counts, because other programs on the same GPU can only add time.
    private static func bench(_ values: [String: String]) throws {
        var values = values
        values["tile"] = "2560x1664"
        let stage = try Stage(values)
        for id in ids(values) where Cockpits.has(id) {
            for look in ["ahead", "down", "back"] {
                let full = stage.frame(id, look: look)
                var empty = full
                empty.cockpit = nil
                var with: [Double] = [], without: [Double] = []
                for _ in 0..<60 {
                    without.append(try stage.render(empty, times: 8) / 8)
                    with.append(try stage.render(full, times: 8) / 8)
                }
                print(String(format: "%@ %@: %.2f ms more than the bare sky at best, built in %.2f s, %d corners", id, look, ((with.min() ?? 0) - (without.min() ?? 0)) * 1_000, stage.cockpit.buildTime, stage.cockpit.corners))
            }
        }
    }

    private static func canvas(_ width: Int, _ height: Int) -> CGContext? {
        CGColorSpace(name: CGColorSpace.sRGB).flatMap {
            CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: $0, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
    }

    private static func save(_ context: CGContext, to path: String) throws {
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw RenderError.resourceCreationFailed }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        print("written: \(path)")
    }

    // MARK: Off-screen stage

    private final class Stage {
        let width: Int, height: Int
        let cockpit: CockpitPass
        private let values: [String: String]
        private let queue: MTLCommandQueue
        private let solid: [any ScenePass]
        private let clear: [any ScenePass]
        private let clouds: CloudPass
        private let picture: WorldPicture
        private let development: Development
        private let result: MTLTexture
        private let pass = MTLRenderPassDescriptor()

        init(_ values: [String: String]) throws {
            guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw RenderError.noMetalDevice }
            let size = (values["tile"] ?? "").split(separator: "x").compactMap { Int($0) }
            let (width, height) = size.count == 2 ? (size[0], size[1]) : (1_280, 800)
            (self.width, self.height) = (width, height)
            self.values = values
            self.queue = queue
            cockpit = try CockpitPass(device: device, queue: queue)
            solid = [try SkyPass(device: device)]
            clear = [try NightPass(device: device), cockpit]
            clouds = try CloudPass(device: device, queue: queue)
            picture = try WorldPicture(device: device, width: width, height: height)
            development = try Development(device: device)
            func texture(_ format: MTLPixelFormat, samples: Int, _ storage: MTLStorageMode) throws -> MTLTexture {
                let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
                descriptor.textureType = samples > 1 ? .type2DMultisample : .type2D
                descriptor.sampleCount = samples
                descriptor.storageMode = storage
                descriptor.usage = .renderTarget
                guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
                return texture
            }
            result = try texture(Renderer.colorFormat, samples: 1, .shared)
            pass.colorAttachments[0].texture = try texture(Renderer.colorFormat, samples: Renderer.sampleCount, .memoryless)
            pass.colorAttachments[0].resolveTexture = result
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .multisampleResolve
            pass.depthAttachment.texture = try texture(Renderer.depthFormat, samples: Renderer.sampleCount, .memoryless)
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.storeAction = .dontCare
        }

        private func number(_ name: String, _ fallback: Double) -> Double { values[name].flatMap(Double.init) ?? fallback }

        func frame(_ id: String, look: String) -> SceneFrame {
            let heading = number("heading", 0), pitch = number("pitch", 0), bank = number("bank", 0), hour = number("hour", 13)
            let attitude = Quat(angle: -heading.radians, axis: BodyAxis.up) * Quat(angle: pitch.radians, axis: BodyAxis.right) * Quat(angle: bank.radians, axis: BodyAxis.forward)
            let mission = Mission.trial(for: Roster.all[0].spec, altitude: 1_500, heading: heading, hour: hour)
            let place = Vec3(0, 1_500, 0)
            let turns = look.split(separator: ",").compactMap { Double($0) }
            var head = PilotHead()
            let style: CockpitStyle = values["style"] == "simple" ? .simple : .real
            let (offset, turn) = head.advance(
                glance: turns.count == 2 ? PilotHead.glance(right: turns[0].radians, up: turns[1].radians) : .zero, looksBack: look == "back", looksDown: look == "down",
                zoom: look == "zoom" ? 1 : 0, posture: Posture.of(id, style), load: 1, dt: 60
            )
            var camera = CameraPose(position: place + attitude.act(PilotSeat.eye(in: id) + offset), attitude: attitude * turn)
            camera.verticalFieldOfView = number("field", look == "zoom" ? 24 : CameraRig.field(of: style)).radians
            var frame = SceneFrame(camera: camera, time: 20)
            frame.sun = mission.sunDirection
            frame.darkness = mission.darkness
            frame.cockpit = CockpitView(aircraft: id, position: place, attitude: attitude, readings: readings(id, heading, pitch, bank, hour), style: style)
            return frame
        }

        /// Fast cruise at 3,400 m, or standing on the ground.
        private func readings(_ id: String, _ heading: Double, _ pitch: Double, _ bank: Double, _ hour: Double) -> PanelReadings {
            let spec = Roster.all.first { $0.spec.id == id }?.spec
            var r = PanelReadings(era: spec?.theater.era ?? .ww2)
            let isJet = r.era != .ww2, warns = number("warn", 0) > 0
            r.heading = heading.radians
            r.pitch = pitch.radians
            r.bank = bank.radians
            r.clock = hour * 3_600 + 512
            r.gear = number("gear", 0)
            r.gearLever = r.gear
            r.outsideAir = -7
            r.fuel = number("fuel", 0.72)
            r.fuelMass = r.fuel * (spec?.mass.fuelCapacity ?? 1_000)
            guard number("parked", 0) == 0 else { return r }
            r.airspeed = isJet ? 210 : 126
            r.trueAirspeed = r.airspeed * 1.18
            r.mach = r.trueAirspeed / 328
            r.altitude = 3_412
            r.height = 3_300
            r.climb = pitch * 2 + 4
            r.turnRate = 0.02 + bank * 0.0025
            r.slip = 0.03
            r.loadFactor = 1 / max(cos(bank.radians), 0.2)
            r.highestLoad = max(5.4, r.loadFactor)
            r.lowestLoad = -0.6
            let engine = EngineFigures.of(id), power = number("power", 0.8)
            r.rpm = engine.rated * (isJet ? 0.35 + 0.62 * power : 0.7 + 0.25 * power)
            r.rpmShare = r.rpm / engine.rated
            r.manifold = engine.manifold * (0.3 + 0.55 * power)
            r.exhaust = engine.exhaust * (0.6 + 0.35 * power)
            (r.coolant, r.oilHeat, r.oilPressure) = (102, 74, 5.1e5)
            r.alpha = 0.05
            r.throttleLever = 0.8
            r.stick = SIMD2(number("roll", 0), number("pull", 0))
            r.rounds = 480
            r.missiles = spec?.missiles.map(\.count) ?? []
            r.contacts = [RadarContact(bearing: 0.12, elevation: 0.02, range: 9_200, isTarget: true), RadarContact(bearing: -0.2, elevation: 0, range: 14_500),
                          RadarContact(bearing: 0.28, elevation: 0.05, range: 5_100, isFriend: true)]
            r.targetRange = 620
            if warns { r.threatBearing = number("threat", 40).radians }
            (r.isStalling, r.onFire, r.isDamaged, r.isHunted, r.missileIsReady) = (warns, warns, warns, warns, warns)
            return r
        }

        /// Returns the GPU time in seconds.
        func render(_ frame: SceneFrame, times: Int = 1) throws -> Double {
            guard let buffer = queue.makeCommandBuffer() else { throw RenderError.resourceCreationFailed }
            let view = ViewConstants(frame, from: frame.camera, aspect: Double(width) / Double(height))
            for _ in 0..<times {
                cockpit.prepare(frame, view: view, in: buffer)
                picture.draw(frame, view: view, clouds: clouds, quality: .full, in: buffer) { encoder in
                    cockpit.drawSolid(encoder)
                    for scenePass in solid { scenePass.draw(frame, view: view, encoder: encoder) }
                } clear: { encoder in
                    for scenePass in clear { scenePass.draw(frame, view: view, encoder: encoder) }
                }
                development.prepare(picture, in: buffer)
                guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { throw RenderError.resourceCreationFailed }
                development.draw(picture, encoder: encoder)
                encoder.endEncoding()
            }
            buffer.commit()
            buffer.waitUntilCompleted()
            if let error = buffer.error { throw error }
            return buffer.gpuEndTime - buffer.gpuStartTime
        }

        func image() throws -> CGImage {
            var pixels = [UInt8](repeating: 0, count: width * 4 * height)
            result.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            let layout = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: Data(pixels) as CFData),
                  let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGBitmapInfo(rawValue: layout), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
            else { throw RenderError.resourceCreationFailed }
            return image
        }
    }
}
