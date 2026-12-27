import CoreGraphics
import Foundation
import ImageIO
import Metal
import SkyCore
import simd
import UniformTypeIdentifiers

/// Renders a single frame off screen and saves it as a PNG.
enum Snapshot {
    /// Moments of a take-off or landing to wait for.
    private enum Milestone: String {
        case liftoff, final, touchdown, stop

        func isReached(in sortie: Sortie) -> Bool {
            guard let gear = sortie.player.flight.undercarriage, sortie.battle.time > 1 else { return false }
            switch self {
            case .liftoff: return !gear.isOnGround
            case .final:
                return sortie.battle.terrain.runwayAhead(of: sortie.player.position, velocity: sortie.player.velocity, side: sortie.player.side, within: 700) != nil
            case .touchdown: return gear.isOnGround
            case .stop: return gear.isOnGround && simd_length(sortie.player.velocity) < 0.5
            }
        }
    }

    static func write(to url: URL, options: LaunchOptions) throws {
        let renderer = try Renderer()
        // Never the player's own logbook: a test picture must not depend on it or change it.
        var book = Logbook()
        book.settings.isArcade = options.isArcade
        var game = Game(options: options, logbook: book)
        var session = FlightSession(options: options)
        if let view = options.view.flatMap(CameraRig.Mode.init(rawValue:)) { session.look(view) }
        let isGame = options.page != nil || options.mission != nil
        let frame = 1.0 / 60
        game.finishedLoading()
        if options.look.count == 2 {
            game.look(true)
            game.steer(PilotHead.glance(right: options.look[0].radians, up: options.look[1].radians))
        }
        var watched: CombatantID?
        var clock = 0.0
        var milestone = options.watch.flatMap(Milestone.init(rawValue:))
        var framesLeft = Int((options.seconds / frame).rounded())
        let canvas = SIMD2(Float(options.width), Float(options.height))
        while framesLeft > 0 {
            framesLeft -= 1
            for key in options.keys {
                if clock >= key.from, clock < key.from + frame { isGame ? game.press(key.code) : session.pilot.press(key.code) }
                if clock >= key.to, clock < key.to + frame { isGame ? game.release(key.code) : session.pilot.release(key.code) }
            }
            clock += frame
            game.finishedLoading()
            if let awaited = milestone, let sortie = game.session?.sortie, awaited.isReached(in: sortie) {
                milestone = nil
                framesLeft = Int(options.after / frame)
            }
            if watched == nil, let kind = options.watch, Milestone(rawValue: kind) == nil, let battle = game.session?.sortie.battle {
                watched = battle.combatants.first { kind == "fire" ? $0.damage.onFire : $0.status == .destroyed }?.id
                if watched != nil { framesLeft = Int(options.after / frame) }
            }
            if isGame { game.advance(realTime: frame) } else { session.advance(realTime: frame) }
            // The pilot's head and the camera move from picture to picture and need a moment to settle.
            if framesLeft < 60 { _ = isGame ? game.frame(canvas: canvas) : session.frame(canvas: canvas, era: options.era) }
        }

        let width = options.width
        let height = options.height
        func texture(_ format: MTLPixelFormat, samples: Int, storage: MTLStorageMode) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor()
            descriptor.textureType = samples > 1 ? .type2DMultisample : .type2D
            descriptor.pixelFormat = format
            descriptor.width = width
            descriptor.height = height
            descriptor.sampleCount = samples
            descriptor.storageMode = storage
            descriptor.usage = .renderTarget
            guard let texture = renderer.device.makeTexture(descriptor: descriptor) else {
                throw RenderError.resourceCreationFailed
            }
            return texture
        }

        let result = try texture(Renderer.colorFormat, samples: 1, storage: .shared)
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = try texture(Renderer.colorFormat, samples: Renderer.sampleCount, storage: .private)
        pass.colorAttachments[0].resolveTexture = result
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = try texture(Renderer.depthFormat, samples: Renderer.sampleCount, storage: .private)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.depthAttachment.storeAction = .dontCare

        guard let buffer = renderer.queue.makeCommandBuffer() else { throw RenderError.resourceCreationFailed }
        var picture = isGame ? game.frame(canvas: canvas) : session.frame(canvas: canvas, era: options.era)
        if picture.map != nil, let mission = game.flow.mission {
            Charts.finish(mission.region)
            picture = game.frame(canvas: canvas)
        }
        DemoScene.apply(options.demo, to: &picture, in: (isGame ? game.session : nil)?.sortie.battle ?? session.sortie.battle)
        if !options.showsHUD { picture.hud = HUDCanvas() }
        if let watched, let craft = game.session?.sortie.battle.combatants[watched] {
            let away = simd_normalize(Vec3(0.8, 0.25, 0.6))
            picture.camera.position = craft.position + away * (options.portrait.first ?? 70)
            picture.camera.attitude = CameraRig.look(along: -away, up: Vec3(0, 1, 0))
            for index in picture.aircraft.indices { picture.aircraft[index].isCockpitView = false }
        } else if options.portrait.count == 3, let own = picture.aircraft.first {
            // Bearings count from the nose, clockwise.
            let nose = own.attitude.act(BodyAxis.forward)
            let bearing = atan2(nose.x, -nose.z) + options.portrait[0].radians, height = options.portrait[1].radians
            let away = Vec3(sin(bearing) * cos(height), sin(height), -cos(bearing) * cos(height))
            picture.camera.position = own.position + away * options.portrait[2]
            picture.camera.attitude = CameraRig.look(along: -away, up: Vec3(0, 1, 0))
            picture.camera.verticalFieldOfView = 36.0.radians
            for index in picture.aircraft.indices { picture.aircraft[index].isCockpitView = false }
        }
        let loadStart = Date()
        renderer.finishLoading(picture, aspect: Double(width) / Double(height))
        print(String(format: "ground built in %.2f s, cockpit in %.2f s", -loadStart.timeIntervalSinceNow, renderer.cockpitTime))
        renderer.draw(picture, aspect: Double(width) / Double(height), pass: pass, in: buffer)
        buffer.commit()
        buffer.waitUntilCompleted()
        if let error = buffer.error { throw error }
        print(String(format: "gpu %.2f ms at %dx%d", (buffer.gpuEndTime - buffer.gpuStartTime) * 1000, width, height))

        if options.measures { try measureMirrors(picture, with: renderer, aspect: Double(width) / Double(height), pass: pass) }

        let rowBytes = width * 4
        var pixels = [UInt8](repeating: 0, count: rowBytes * height)
        result.getBytes(&pixels, bytesPerRow: rowBytes, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)

        let layout = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
                space: space, bitmapInfo: CGBitmapInfo(rawValue: layout), provider: provider,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw RenderError.resourceCreationFailed }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }

    /// Draws the picture over and over, by turns with and without the view behind.
    private static func measureMirrors(_ picture: SceneFrame, with renderer: Renderer, aspect: Double, pass: MTLRenderPassDescriptor) throws {
        var gpu = [[Double]](repeating: [], count: 2), cpu = gpu
        for turn in 0..<240 {
            var frame = picture
            if turn % 2 == 0 { frame.rear = nil }
            guard let buffer = renderer.queue.makeCommandBuffer() else { throw RenderError.resourceCreationFailed }
            let start = DispatchTime.now().uptimeNanoseconds
            renderer.draw(frame, aspect: aspect, pass: pass, in: buffer)
            let end = DispatchTime.now().uptimeNanoseconds
            buffer.commit()
            buffer.waitUntilCompleted()
            guard turn >= 40 else { continue }      // until the clocks of the machine are up
            cpu[turn % 2].append(Double(end - start) / 1e6)
            gpu[turn % 2].append((buffer.gpuEndTime - buffer.gpuStartTime) * 1000)
        }
        func middle(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
        print(String(format: "gpu %.2f ms without mirrors, %.2f ms with", middle(gpu[0]), middle(gpu[1])))
        print(String(format: "cpu %.2f ms without mirrors, %.2f ms with", middle(cpu[0]), middle(cpu[1])))
    }
}
