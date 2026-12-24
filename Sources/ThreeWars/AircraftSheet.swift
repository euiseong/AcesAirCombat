import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Metal
import SkyCore
import UniformTypeIdentifiers
import simd

/// Development tools for the aircraft, run from the command line without a window:
///
///     ThreeWars --aircraft-sheet out.png --ids p51d,p47d --view front --columns 4
///     ThreeWars --aircraft-check          sizes against the table, holes, faces turned inside out
///     ThreeWars --aircraft-odd            pictures of unusual input, such as unknown ids and a camera underground
///     ThreeWars --aircraft-bench [path]   GPU time of sixteen aircraft at 2560x1664, with pictures if a path is given
///
/// Views: front, rear, side, left, top, bottom, nose, tail, chase. Also --power, --boost, --gear, --flaps (0...1),
/// --cockpit 1 (as drawn when the camera sits in it), --tile 480x320, and --distance in metres to override the framing.
enum AircraftSheet {
    /// Returns nil when none of the switches is present, otherwise the exit code.
    static func run(_ arguments: [String]) -> Int32? {
        var values: [String: String] = [:]
        for (i, argument) in arguments.enumerated() where argument.hasPrefix("--") {
            let next = i + 1 < arguments.count && !arguments[i + 1].hasPrefix("--") ? arguments[i + 1] : ""
            values[String(argument.dropFirst(2))] = next
        }
        do {
            if values["aircraft-check"] != nil { return check() ? 0 : 1 }
            if values["map-check"] != nil { return MapCheck.run() ? 0 : 1 }
            if values["session-check"] != nil { return SessionCheck.run() ? 0 : 1 }
            if values["aircraft-odd"] != nil { return try odd() ? 0 : 1 }
            if values["aircraft-bench"] != nil { try bench(values); return 0 }
            if let path = values["aircraft-sheet"] { try sheet(path, values); return 0 }
            return nil
        } catch {
            FileHandle.standardError.write(Data("aircraft sheet failed: \(error)\n".utf8))
            return 1
        }
    }

    // MARK: Pictures

    private static func sheet(_ path: String, _ values: [String: String]) throws {
        let renderer = try Renderer()
        let models = Dictionary(uniqueKeysWithValues: AircraftModel.buildAll().map { ($0.id, $0) })
        let ids = ids(values)
        var size = (values["tile"] ?? "").split(separator: "x").compactMap { Int($0) }
        if size.count != 2 || !size.allSatisfy({ (16...4_096).contains($0) }) { size = [480, 320] }
        let width = size[0], height = size[1], caption = 26
        let columns = max(1, min(Int(values["columns"] ?? "") ?? 4, ids.count))
        let rows = (ids.count + columns - 1) / columns
        func number(_ name: String, _ fallback: Double) -> Double { values[name].flatMap(Double.init) ?? fallback }

        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: columns * width, height: rows * (height + caption), bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw RenderError.resourceCreationFailed }
        context.setFillColor(CGColor(gray: 0.12, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))

        var target = try Target(device: renderer.device, width: width, height: height)
        for (i, id) in ids.enumerated() {
            guard let model = models[id] else { print("unknown aircraft: \(id)"); continue }
            let place = Vec3(0, 1_500, 0)
            var aircraft = AircraftInstance(
                specID: id, position: place, attitude: Quat(angle: 0, axis: BodyAxis.up),
                power: number("power", 0.9), boost: number("boost", 0), gear: number("gear", 0), flaps: number("flaps", 0)
            )
            aircraft.isCockpitView = number("cockpit", 0) > 0
            let camera = camera(values["view"] ?? "front", model: model, aspect: Double(width) / Double(height), distance: values["distance"].flatMap(Double.init))
            let frame = SceneFrame(camera: camera, time: number("time", 1.3), aircraft: [aircraft])
            _ = try target.render(frame, renderer)
            let x = CGFloat(i % columns * width), y = CGFloat((rows - 1 - i / columns) * (height + caption))
            context.draw(try target.image(), in: CGRect(x: x, y: y + CGFloat(caption), width: CGFloat(width), height: CGFloat(height)))
            let text = NSAttributedString(string: id, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Menlo" as CFString, 15, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.95, alpha: 1),
            ])
            context.textPosition = CGPoint(x: x + 10, y: y + 8)
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
        }
        guard let image = context.makeImage() else { throw RenderError.resourceCreationFailed }
        try save(image, to: path)
        print("sheet written: \(path)")
    }

    /// The types named with --ids, or all of them.
    private static func ids(_ values: [String: String]) -> [String] {
        let named = (values["ids"] ?? "").split(separator: ",").map(String.init)
        return named.isEmpty ? AircraftShapes.all.map(\.id) : named
    }

    private static func save(_ image: CGImage, to path: String) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil
        ) else { throw RenderError.resourceCreationFailed }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func camera(_ name: String, model: AircraftModel, aspect: Double, distance: Double?) -> CameraPose {
        let span = Double(model.span), length = Double(model.length)
        // Direction from the aircraft to the camera, what is up in the picture, and the size to fit.
        var from = Vec3(0.62, 0.34, -0.72), up = Vec3(0, 1, 0)
        var wide = max(span, length) * 1.24, tall = max(span, length) * 0.66, field = 24.0
        switch name {
        case "side": (from, wide, tall, field) = (Vec3(1, 0.001, 0), length * 1.06, length * 0.55, 6)
        case "left": (from, wide, tall, field) = (Vec3(-1, 0.001, 0), length * 1.06, length * 0.55, 6)
        case "top": (from, up, wide, tall, field) = (Vec3(0, 1, 0), Vec3(0, 0, -1), span * 1.06, length * 1.08, 6)
        case "bottom": (from, up, wide, tall, field) = (Vec3(0, -1, 0), Vec3(0, 0, -1), span * 1.06, length * 1.08, 6)
        case "nose": (from, wide, tall, field) = (Vec3(0, 0.001, -1), span * 1.06, span * 0.4, 8)
        case "tail": (from, wide, tall, field) = (Vec3(0, 0.001, 1), span * 1.06, span * 0.4, 8)
        case "rear": from = Vec3(0.62, 0.42, 0.75)
        case "under": from = Vec3(0.62, -0.45, -0.65)
        case "chase": (from, field) = (Vec3(0.05, 0.22, 1), 40)
        default: break
        }
        from = simd_normalize(from)
        let vertical = field.radians
        let middle = Vec3(0, 0, name == "nose" || name == "tail" ? 0 : Double(model.middle))
        let lift = name == "side" || name == "left" ? 0.05 * length : 0
        let away = distance ?? max(tall, wide / aspect) / 2 / tan(vertical / 2)
        let right = simd_normalize(simd_cross(-from, up)), top = simd_cross(right, -from)
        let attitude = Quat(simd_double3x3(columns: (right, top, from)))
        return CameraPose(position: Vec3(0, 1_500 + lift, 0) + middle + from * away, attitude: attitude, verticalFieldOfView: vertical)
    }

    // MARK: Checks

    static func check() -> Bool {
        let start = Date()
        let models = AircraftModel.buildAll()
        let elapsed = Date().timeIntervalSince(start)
        var isGood = true
        func pad(_ text: String, _ width: Int) -> String { text.padding(toLength: width, withPad: " ", startingAt: 0) }
        print("id        span m (table)      length m (table)    height m (table)   triangles near/far   surface")
        for entry in AircraftDimensions.table {
            guard let model = models.first(where: { $0.id == entry.id }) else {
                print("\(pad(entry.id, 10))MISSING")
                isGood = false
                continue
            }
            let spanError = model.span / entry.span - 1, lengthError = model.length / entry.length - 1
            let isSized = max(abs(spanError), abs(lengthError)) <= AircraftDimensions.tolerance
            let closed: [AirframeBuilder.Layer] = [.solid, .glass, .gear, .flaps, .blades, .cockpit]
            let reports = closed.map { ($0, model.layers[$0.rawValue].inspect()) }
            let faults = (reports.map { ("\($0.0)", $0.1) } + [("far", model.coarse.inspect())]).filter { !$0.1.isSound }
            // With the glass, because it holds the canopy frames.
            let glass = model.layers[AirframeBuilder.Layer.glass.rawValue], cockpit = model.layers[AirframeBuilder.Layer.cockpit.rawValue]
            let loose = (model.layers[AirframeBuilder.Layer.solid.rawValue] + cockpit + glass).looseParts() + (model.coarse + glass).looseParts()
            let near = model.layers.reduce(0) { $0 + $1.indices.count / 3 }
            print(pad(entry.id, 10) + String(
                format: "%6.2f (%5.2f) %+5.1f%%  %6.2f (%5.2f) %+5.1f%%  %5.2f (%5.2f)     %6d / %4d       ",
                model.span, entry.span, spanError * 100, model.length, entry.length, lengthError * 100,
                model.height, entry.height, near, model.coarse.indices.count / 3
            ) + (faults.isEmpty ? "closed" : faults.map { "\($0.0): \($0.1.openEdges) open, \($0.1.insideOutParts) inverted, \($0.1.backwardFaces) badly shaded" }.joined(separator: "; "))
              + (isSized ? "" : "  SIZE") + (model.marks.count > 12 ? "  MARKS" : "") + (loose.isEmpty ? "" : "  LOOSE PARTS"))
            for part in loose { print("          loose at " + String(format: "(%.2f %.2f %.2f)", part.x, part.y, part.z)) }
            for fault in faults {
                print("          \(fault.0) near " + fault.1.places.map { String(format: "(%.2f %.2f %.2f)", $0.x, $0.y, $0.z) }.joined(separator: " "))
            }
            if !isSized || !faults.isEmpty || !loose.isEmpty { isGood = false }
        }
        if !checkWheels(models) { isGood = false }
        // The check itself must be able to fail.
        if var broken = models.first?.layers[AirframeBuilder.Layer.solid.rawValue] {
            broken.indices.removeLast(3)
            let finds = !broken.inspect().isSound
            for t in stride(from: 0, to: broken.indices.count, by: 3) { broken.indices.swapAt(t + 1, t + 2) }
            let inverted = broken.inspect()
            if !finds || inverted.insideOutParts == 0 || inverted.backwardFaces == 0 {
                print("the surface check misses deliberate damage")
                isGood = false
            }
        }
        if !CockpitCheck.run(models) { isGood = false }
        print(String(format: "built in %.0f ms; %@", elapsed * 1000, isGood ? "all good" : "PROBLEMS FOUND"))
        return isGood
    }

    /// Input that a mission should never produce, but might. Each picture is compared with what it should equal;
    /// where nothing can be compared, drawing it without a GPU error is the test.
    private static func odd() throws -> Bool {
        let renderer = try Renderer()
        var target = try Target(device: renderer.device, width: 640, height: 400)
        let level = Quat(angle: 0, axis: BodyAxis.up)
        func pixels(_ aircraft: [AircraftInstance], height: Double = 1_500) throws -> [UInt8] {
            _ = try target.render(SceneFrame(camera: CameraPose(position: Vec3(0, height, 0), attitude: level), time: 1, aircraft: aircraft), renderer)
            return target.pixels()
        }
        func plane(_ id: String = "f86f", _ position: Vec3 = Vec3(2, 1_497, -25), boost: Double = 0, cockpit: Bool = false) -> AircraftInstance {
            var plane = AircraftInstance(specID: id, position: position, attitude: Quat(angle: 0.5, axis: BodyAxis.up), power: 0.9, boost: boost)
            plane.isCockpitView = cockpit
            return plane
        }
        // The ground loads over several frames. Until it stops changing, two pictures cannot be compared.
        var empty = try pixels([]), unchanged = 0, tries = 0
        while unchanged < 10, tries < 400 {
            Thread.sleep(forTimeInterval: 0.02)
            let again = try pixels([])
            unchanged = again == empty ? unchanged + 1 : 0
            empty = again
            tries += 1
        }
        guard unchanged == 10 else { print("the ground never came to rest"); return false }
        let sabre = try pixels([plane()]), nan = Double.nan
        var isGood = true
        func expect(_ label: String, _ isRight: Bool) {
            print("\(isRight ? "ok     " : "WRONG  ")\(label)")
            if !isRight { isGood = false }
        }
        expect("an aircraft shows", sabre != empty)
        expect("an unknown id is drawn as the \(AircraftShapes.fallback)", try pixels([plane("no such type")]) == sabre)
        expect("an empty id is drawn as the \(AircraftShapes.fallback)", try pixels([plane("")]) == sabre)
        let own = try pixels([plane(cockpit: true)])
        expect("one's own aircraft shows in the cockpit view, but without its canopy", own != empty && own != sabre)
        expect("an aircraft behind the camera is not drawn", try pixels([plane("f86f", Vec3(0, 1_500, 60))]) == empty)
        expect("a position that is not a number is not drawn", try pixels([plane("f86f", Vec3(nan, nan, nan))]) == empty)
        expect("such a position leaves the others alone", try pixels([plane("f4e", Vec3(nan, 0, 0), boost: 1), plane()]) == sabre)
        expect("an aircraft 1000 km away is not drawn", try pixels([plane("f86f", Vec3(0, 1_500, -1_000_000))]) == empty)
        // From here on only the GPU can complain.
        _ = try pixels([plane("f4e", Vec3(0, 1_500, 0), boost: 1)])
        _ = try pixels([plane("p51d", Vec3(0, 1_500, -0.01))])
        for height in [-500.0, 0, 30_000, 1_000_000] { _ = try pixels([plane("b52d", Vec3(0, height - 5, -80), boost: 1)], height: height) }
        _ = try pixels((0..<500).map { plane(AircraftShapes.all[$0 % AircraftShapes.all.count].id, Vec3(Double($0 % 25) * 20 - 240, 1_380 + Double($0 / 25) * 12, -300), boost: 1) })
        print("ok     camera inside an aircraft, underground, at 30 and 1000 km, and 500 aircraft at once: no GPU error")
        return isGood
    }

    /// GPU time with and without the aircraft, so that the sky and the resolve cancel out. The two are
    /// rendered in turn, because the GPU changes its clock with the load.
    private static func bench(_ values: [String: String]) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw RenderError.noMetalDevice }
        let start = Date()
        let pass = try AircraftPass(device: device)
        print(String(format: "launch: meshes %.0f ms, with shaders %.0f ms", pass.buildTime * 1000, Date().timeIntervalSince(start) * 1000))
        let renderer = try Renderer()
        var target = try Target(device: renderer.device, width: 2560, height: 1664)
        let ids = ids(values)
        let camera = CameraPose(position: Vec3(0, 1_500, 0), attitude: Quat(angle: 0, axis: BodyAxis.up))

        func scene(_ spacing: Double, _ nearest: Double) -> [AircraftInstance] {
            (0..<16).map { i in
                let row = Double(i / 4), column = Double(i % 4) - 1.5
                return AircraftInstance(
                    specID: ids[i % ids.count],
                    position: Vec3(column * spacing, 1_500 + (row - 1.5) * spacing * 0.6, -nearest - row * 6),
                    attitude: Quat(angle: 0.6 + Double(i), axis: simd_normalize(Vec3(0.2, 1, 0.1))), power: 0.9, boost: 1
                )
            }
        }
        // The median, and the fastest tenth: other programs on the same GPU can only add time.
        func measure(_ aircraft: [AircraftInstance]) throws -> (full: Double, own: Double, ownAtBest: Double) {
            var empty: [Double] = [], full: [Double] = []
            for _ in 0..<80 {
                empty.append(try target.render(SceneFrame(camera: camera, time: 1), renderer) * 1000)
                full.append(try target.render(SceneFrame(camera: camera, time: 1, aircraft: aircraft), renderer) * 1000)
            }
            empty.sort()
            full.sort()
            return (full[40], full[40] - empty[40], full[8] - empty[8])
        }
        _ = try measure([])
        for (label, spacing, nearest) in [
            ("16 in a dogfight, 40-60 m away", 18.0, 42.0), ("16 at 150 m", 45, 150), ("16 at 1 km", 200, 1_000), ("16 at 8 km", 1_500, 8_000),
        ] {
            var aircraft = scene(spacing, nearest)
            // The usual outside view on top of the first two: one's own aircraft large in front.
            if nearest < 200 {
                aircraft[0].position = Vec3(0, 1_497, -14)
                aircraft[0].attitude = Quat(angle: 0, axis: BodyAxis.up)
            }
            let time = try measure(aircraft)
            let encoding = target.encodingTime * 1000
            if let path = values["aircraft-bench"], !path.isEmpty { try save(target.image(), to: "\(path)-\(Int(nearest)).png") }
            print("\(label): " + String(
                format: "GPU %.2f ms, of which aircraft %.2f ms (%.2f ms at best); CPU %.2f ms", time.full, time.own, time.ownAtBest, encoding
            ))
        }
    }

    // MARK: Off-screen target

    private struct Target {
        let width: Int, height: Int
        let result: MTLTexture
        let pass: MTLRenderPassDescriptor
        /// CPU seconds the latest frame took to encode.
        private(set) var encodingTime = 0.0

        init(device: MTLDevice, width: Int, height: Int) throws {
            self.width = width
            self.height = height
            func texture(_ format: MTLPixelFormat, samples: Int, storage: MTLStorageMode) throws -> MTLTexture {
                let descriptor = MTLTextureDescriptor()
                descriptor.textureType = samples > 1 ? .type2DMultisample : .type2D
                descriptor.pixelFormat = format
                descriptor.width = width
                descriptor.height = height
                descriptor.sampleCount = samples
                descriptor.storageMode = storage
                descriptor.usage = .renderTarget
                guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
                return texture
            }
            result = try texture(Renderer.colorFormat, samples: 1, storage: .shared)
            pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = try texture(Renderer.colorFormat, samples: Renderer.sampleCount, storage: .memoryless)
            pass.colorAttachments[0].resolveTexture = result
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].storeAction = .multisampleResolve
            pass.depthAttachment.texture = try texture(Renderer.depthFormat, samples: Renderer.sampleCount, storage: .memoryless)
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.clearDepth = 0
            pass.depthAttachment.storeAction = .dontCare
        }

        /// Returns the GPU time in seconds.
        mutating func render(_ frame: SceneFrame, _ renderer: Renderer) throws -> Double {
            guard let buffer = renderer.queue.makeCommandBuffer() else { throw RenderError.resourceCreationFailed }
            let start = Date()
            renderer.draw(frame, aspect: Double(width) / Double(height), pass: pass, in: buffer)
            encodingTime = Date().timeIntervalSince(start)
            buffer.commit()
            buffer.waitUntilCompleted()
            if let error = buffer.error { throw error }
            return buffer.gpuEndTime - buffer.gpuStartTime
        }

        func pixels() -> [UInt8] {
            var pixels = [UInt8](repeating: 0, count: width * 4 * height)
            result.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            return pixels
        }

        func image() throws -> CGImage {
            let rowBytes = width * 4, pixels = pixels()
            let layout = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: Data(pixels) as CFData),
                  let image = CGImage(
                    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
                    space: space, bitmapInfo: CGBitmapInfo(rawValue: layout), provider: provider,
                    decode: nil, shouldInterpolate: false, intent: .defaultIntent
                  ) else { throw RenderError.resourceCreationFailed }
            return image
        }
    }
}
