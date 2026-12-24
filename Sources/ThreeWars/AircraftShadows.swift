import Metal
import simd
import SkyCore

/// One shadow for one camera. Must match AircraftShadow in the shader. The first three take a position relative to the
/// camera, with 1 as its fourth part.
struct AircraftShadow {
    var across: SIMD4<Float>    // to the place in the outline, 0...1 from its left
    var down: SIMD4<Float>      // the same from its top
    var beam: SIMD4<Float>      // to the metres behind the aircraft, away from the sun
    var look: SIMD4<Float>      // radius of the soft edge across and down, how dark it is, metres behind the aircraft where it ends

    /// Whether any of a box may lie in it.
    fileprivate func mayTouch(center: SIMD3<Float>, extent: SIMD3<Float>) -> Bool {
        func reaches(_ axis: SIMD4<Float>, _ low: Float, _ high: Float) -> Bool {
            let way = SIMD3(axis.x, axis.y, axis.z), middle = simd_dot(way, center) + axis.w, half = simd_dot(simd_abs(way), extent)
            return middle + half > low && middle - half < high
        }
        return reaches(across, 0, 1) && reaches(down, 0, 1) && reaches(beam, 0, look.w)
    }
}

/// All of them for one camera.
struct CastShadows {
    fileprivate let list: [AircraftShadow]
    /// For each of them, those that may reach into the frame round it, itself included. One bit for each.
    let company: [UInt32]
    fileprivate let outlines: MTLTexture

    /// Those that may fall on something in a box, one bit for each.
    func touching(center: SIMD3<Float>, extent: SIMD3<Float>) -> UInt32 {
        list.indices.reduce(0) { bits, index in list[index].mayTouch(center: center, extent: extent) ? bits | 1 << UInt32(index) : bits }
    }

    /// For fragment functions that use `hiddenSun`, and for the vertices of the ground.
    func show(to encoder: MTLRenderCommandEncoder) {
        encoder.setVertexBytes(list, length: list.count * MemoryLayout<AircraftShadow>.stride, index: 4)
        encoder.setFragmentBytes(list, length: list.count * MemoryLayout<AircraftShadow>.stride, index: 2)
        encoder.setFragmentTexture(outlines, index: 8)
    }
}

/// The shadows of aircraft near the ground.
///
/// Each outline is drawn once per picture, the way the sun sees the aircraft. The shaders of the ground then look up at every
/// point whether an outline lies between it and the sun. So a shadow fits any slope and cannot flicker against the ground.
final class AircraftShadows {
    /// The outlines lie side by side on one sheet, because every pass costs time however little it draws. If there are more
    /// aircraft than places, the most conspicuous are chosen. `places` in the shader has to match.
    private static let columns = 4, rows = 2
    /// Of an outline, in pixels.
    private static let side = 512
    /// Height above the ground at which a shadow is gone, m. It begins to fade well below that.
    private static let highest = 400.0
    private static let farthest = 5_500.0
    /// Half the width of the sun, rad.
    private static let sunRadius = 0.00465

    private struct Outline {
        let aircraft: AircraftInstance
        let index: Int                      // in the frame
        let across, down, beam: SIMD3<Float>
        let corner, size: SIMD2<Float>      // of its frame across the beam, m from the aircraft
        /// All of the frame is nearer to the aircraft than this.
        var radius: Float { simd_length(simd_max(simd_abs(corner), simd_abs(corner + size))) }
        let distance: Double                // along the beam to the ground, m
        let end: Float
        let strength: Float
        let importance: Double
    }

    private let aircraft: AircraftPass
    private let solid: MTLRenderPipelineState
    private let moving: MTLRenderPipelineState
    private let disc: MTLRenderPipelineState
    private let canvas: MTLTexture
    /// 1 is what the sun cannot shine through.
    private let outlines: MTLTexture
    private var cast: [Outline] = []
    /// How much of the sunlight is gone in them. A little finds its way in from everything around.
    private static let depth = 0.85

    init(device: MTLDevice, aircraft: AircraftPass) throws {
        self.aircraft = aircraft
        let library = try device.makeLibrary(source: Shaders.common + Shaders.aircraft + Shaders.outline, options: nil)
        func pipeline(_ vertex: String, _ fragment: String) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = "Outline for the shadow"
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            descriptor.rasterSampleCount = Renderer.sampleCount
            if let color = descriptor.colorAttachments[0] {
                color.pixelFormat = .r8Unorm
                color.isBlendingEnabled = true
                color.rgbBlendOperation = .max      // what lies one behind the other is no darker for it
                color.alphaBlendOperation = .max
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        solid = try pipeline("airframeVertex", "outlineFragment")
        moving = try pipeline("hingedVertex", "outlineFragment")
        disc = try pipeline("glowVertex", "discOutlineFragment")

        func texture(samples: Int) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: Self.columns * Self.side, height: Self.rows * Self.side, mipmapped: samples == 1)
            descriptor.textureType = samples > 1 ? .type2DMultisample : .type2D
            descriptor.sampleCount = samples
            if samples == 1 { descriptor.mipmapLevelCount = 6 }     // beyond that they would run into each other
            descriptor.usage = samples > 1 ? .renderTarget : [.renderTarget, .shaderRead]
            descriptor.storageMode = samples > 1 && device.supportsFamily(.apple1) ? .memoryless : .private
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
            return texture
        }
        canvas = try texture(samples: Renderer.sampleCount)
        outlines = try texture(samples: 1)
        outlines.label = "Outlines for the shadows"
    }

    /// Finds the shadows in this picture and draws their outlines. Has to come before the ground is drawn.
    func prepare(_ frame: SceneFrame, views: [ViewConstants], in buffer: MTLCommandBuffer) {
        cast.removeAll(keepingCapacity: true)
        let light = 1 - frame.darkness
        guard light > 0.05, frame.sun.y > 0.05 else { return }
        for (index, craft) in frame.aircraft.enumerated() {
            if let outline = outline(of: craft, index: index, frame, light: light, views: views) { cast.append(outline) }
        }
        guard !cast.isEmpty else { return }
        cast.sort { $0.importance > $1.importance }
        cast = Array(cast.prefix(Self.columns * Self.rows))

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = canvas
        pass.colorAttachments[0].resolveTexture = outlines
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.renderTargetWidth = min(cast.count, Self.columns) * Self.side
        pass.renderTargetHeight = ((cast.count - 1) / Self.columns + 1) * Self.side
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "Outlines for the shadows"
        encoder.setCullMode(.none)
        for (place, outline) in cast.enumerated() { draw(outline, frame, column: place % Self.columns, row: place / Self.columns, encoder) }
        encoder.endEncoding()
        guard let blit = buffer.makeBlitCommandEncoder() else { return }
        blit.generateMipmaps(for: outlines)
        blit.endEncoding()
    }

    /// As one camera sees them, or nil when nobody is low enough.
    func cast(from eye: Vec3) -> CastShadows? {
        guard !cast.isEmpty else { return nil }
        let list = cast.map { outline in
            let away = SIMD3<Float>(outline.aircraft.position - eye)
            let across = outline.across / outline.size.x, down = outline.down / outline.size.y
            let soft = Float(outline.distance * Self.sunRadius)
            return AircraftShadow(
                across: SIMD4(across, -simd_dot(across, away) - outline.corner.x / outline.size.x),
                down: SIMD4(down, -simd_dot(down, away) - outline.corner.y / outline.size.y),
                beam: SIMD4(outline.beam, -simd_dot(outline.beam, away)),
                look: SIMD4(soft / outline.size.x, soft / outline.size.y, outline.strength, outline.end))
        }
        let company = cast.map { one in
            cast.indices.reduce(UInt32(0)) { bits, index in
                let away = SIMD3<Float>(cast[index].aircraft.position - one.aircraft.position)
                let aside = away - one.beam * simd_dot(away, one.beam), reach = one.radius + cast[index].radius
                return simd_length(aside) < reach ? bits | 1 << UInt32(index) : bits
            }
        }
        return CastShadows(list: list, company: company, outlines: outlines)
    }

    private func outline(of craft: AircraftInstance, index: Int, _ frame: SceneFrame, light: Double, views: [ViewConstants]) -> Outline? {
        guard let distance = Self.distance(from: craft.position, against: frame.sun, to: frame.terrain) else { return nil }
        let spot = craft.position - frame.sun * distance, seen = simd_distance(spot, frame.camera.position)
        guard seen < Self.farthest else { return nil }

        // Along the wings, so that the frame round the outline is a narrow one.
        let beam = SIMD3<Float>(-frame.sun), wing = SIMD3<Float>(craft.attitude.act(BodyAxis.right)), nose = SIMD3<Float>(craft.attitude.act(BodyAxis.forward))
        let flat = wing - beam * simd_dot(wing, beam), other = nose - beam * simd_dot(nose, beam)
        let across = simd_normalize(simd_length(flat) > 0.3 ? flat : other), down = simd_cross(beam, across)
        let box = aircraft.box(of: craft.specID), toWorld = simd_float3x3(columns: (wing, SIMD3<Float>(craft.attitude.act(BodyAxis.up)), -nose))
        var low = SIMD2<Float>(repeating: .infinity), high = -low
        for corner in 0..<8 {
            let place = toWorld * SIMD3(corner & 1 == 0 ? box.low.x : box.high.x, corner & 2 == 0 ? box.low.y : box.high.y, corner & 4 == 0 ? box.low.z : box.high.z)
            let shown = SIMD2(simd_dot(place, across), simd_dot(place, down))
            (low, high) = (simd_min(low, shown), simd_max(high, shown))
        }
        let room = Float(distance * Self.sunRadius) + 0.02 * (high - low).max()
        (low, high) = (low - room, high + room)

        // On level ground it stretches away from the sun, on a slope even more.
        let radius = Double(simd_length(high - low)) / 2, stretch = radius / frame.sun.y
        let offset = SIMD3<Float>(spot - frame.camera.position), extent = SIMD3<Float>(Float(stretch), Float(radius) + 5, Float(stretch))
        guard views.contains(where: { view in
            // The rear view stands so close to the eye that one place does for both.
            ViewVolume(view).mayShow(center: offset, extent: extent)
        }) else { return nil }
        let drop = distance * frame.sun.y
        let strength = Self.depth * light * (1 - smoothstep(drop, edge0: 0.5 * Self.highest, edge1: Self.highest))
            * (1 - smoothstep(seen, edge0: 0.7 * Self.farthest, edge1: Self.farthest))
        guard strength > 0.02 else { return nil }
        return Outline(aircraft: craft, index: index, across: across, down: down, beam: beam, corner: low, size: high - low, distance: distance,
                       end: Float(distance + 2 * stretch + 30), strength: Float(strength), importance: strength * radius / max(seen, 10))
    }

    /// Metres from the aircraft to the ground, straight away from the sun. Nil if the ground is too far below to show a shadow.
    private static func distance(from place: Vec3, against sun: Vec3, to terrain: any TerrainSource) -> Double? {
        func height(_ distance: Double) -> Double {
            let spot = place - sun * distance
            return spot.y - terrain.height(x: spot.x, z: spot.z)
        }
        // Even beside a mountain there is one below most aircraft that throw their shadow on it.
        guard height(0) < 3 * highest else { return nil }
        let step = highest / 24 / sun.y
        guard var far = (0...24).map({ Double($0) * step }).first(where: { height($0) <= 0 }) else { return nil }
        var near = max(far - step, 0)
        for _ in 0..<12 {
            let middle = (near + far) / 2
            if height(middle) > 0 { near = middle } else { far = middle }
        }
        return far
    }

    private func draw(_ outline: Outline, _ frame: SceneFrame, column: Int, row: Int, _ encoder: MTLRenderCommandEncoder) {
        let side = Double(Self.side)
        encoder.setViewport(MTLViewport(originX: Double(column) * side, originY: Double(row) * side, width: side, height: side, znear: 0, zfar: 1))

        // The aircraft stands in the origin, and the sun shines along the picture's depth.
        var light = ViewConstants(camera: CameraPose(position: .zero, attitude: frame.camera.attitude), aspect: 1, time: frame.time, sun: frame.sun)
        let x = outline.across * 2 / outline.size.x, y = outline.down * -2 / outline.size.y
        light.viewProjection = simd_float4x4(columns: (
            SIMD4(x.x, y.x, 0, 0), SIMD4(x.y, y.y, 0, 0), SIMD4(x.z, y.z, 0, 0),
            SIMD4(-2 * outline.corner.x / outline.size.x - 1, 2 * outline.corner.y / outline.size.y + 1, 0.5, 1)
        ))
        encoder.setVertexBytes(&light, length: MemoryLayout<ViewConstants>.stride, index: 1)
        aircraft.drawOutline(of: outline.aircraft, index: outline.index, time: frame.time, isSmall: outline.importance < 0.06, encoder) { part in
            var cover: Float = 1
            switch part {
            case .discs: encoder.setRenderPipelineState(disc)
            case .gear, .flaps, .blades: encoder.setRenderPipelineState(moving)
            case .glass:
                encoder.setRenderPipelineState(solid)
                cover = 0.3
            default: encoder.setRenderPipelineState(solid)
            }
            encoder.setFragmentBytes(&cover, length: 4, index: 0)
        }
    }
}

extension Shaders {
    /// Appended to `aircraft`.
    static let outline = """
    fragment float4 outlineFragment(constant float &cover [[buffer(0)]]) { return float4(cover); }

    // The blades take away a little of the light all over the disc.
    fragment float4 discOutlineFragment(GlowVertex in [[stage_in]]) {
        return float4(length(in.at) < 1.0 ? 0.16 * in.level : 0.0);
    }
    """

    /// Comes before the shaders of whatever shadows fall on.
    static let shadow = """
    struct AircraftShadow {
        float4 across;      // these three take a position relative to the camera, with 1 as its fourth part
        float4 down;
        float4 beam;
        float4 look;        // radius of the soft edge across and down, how dark, metres behind the aircraft where it ends
    };

    // How much of the sun aircraft hide from a place, 0...1. Each bit of `which` stands for one of them; `dx` and `dy` are
    // the changes of the place from pixel to pixel.
    static float hiddenSun(float3 place, float3 dx, float3 dy, uint which, constant AircraftShadow *shadows, texture2d<float> outlines) {
        constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
        constexpr uint2 places = uint2(4, 2);      // side by side, and one below the other
        const float2 sheet = float2(places);
        float light = 1.0;
        for (; which != 0; which &= which - 1) {
            uint index = ctz(which);
            constant AircraftShadow &shadow = shadows[index];
            float2 corner = float2(index % places.x, index / places.x);
            float2 at = float2(dot(shadow.across, float4(place, 1.0)), dot(shadow.down, float4(place, 1.0)));
            float behind = dot(shadow.beam, float4(place, 1.0));
            if (any(at < 0.0) || any(at > 1.0) || behind > shadow.look.w) { continue; }
            float2 stepX = float2(dot(shadow.across.xyz, dx), dot(shadow.down.xyz, dx));
            float2 stepY = float2(dot(shadow.across.xyz, dy), dot(shadow.down.xyz, dy));
            float2 soft = shadow.look.xy;
            float blur = max(soft.x, soft.y), pixel = max(length(stepX), length(stepY));
            // Most of the frame is empty. The coarsest picture, 16 by 16, tells where nothing is near.
            if (max(blur, pixel) < 1.0 / 32.0 && outlines.sample(smooth, (corner + at) / sheet, level(5)).r == 0.0) { continue; }
            float cover = 0.0;
            if (blur < 2.0 * pixel) {
                cover = outlines.sample(smooth, (corner + at) / sheet, gradient2d(stepX / sheet, stepY / sheet)).r;
            } else {
                // The sun is a disc, so the edge is as wide as the disc looks from the aircraft.
                constexpr int count = 12;
                float2 blurX = float2(0.5 * soft.x, 0.0) / sheet, blurY = float2(0.0, 0.5 * soft.y) / sheet;
                for (int i = 0; i < count; i++) {
                    float angle = 2.39996 * float(i);
                    float2 shift = soft * sqrt((float(i) + 0.5) / float(count)) * float2(cos(angle), sin(angle));
                    cover += outlines.sample(smooth, (corner + saturate(at + shift)) / sheet, gradient2d(blurX, blurY)).r;
                }
                cover /= float(count);
            }
            light *= 1.0 - cover * shadow.look.z * saturate((shadow.look.w - behind) / 20.0);
        }
        return 1.0 - light;
    }

    """
}
