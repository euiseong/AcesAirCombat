import Metal
import simd

/// Draws SceneFrame.hud over the finished picture.
final class HUDPass: ScenePass {
    private let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private let atlas: GlyphAtlas
    private var map: (picture: MapPicture, texture: MTLTexture)?
    /// Set by the renderer.
    var rear: MTLTexture?

    init(device: MTLDevice) throws {
        self.device = device
        pipeline = try device.makeScenePipeline(
            label: "HUD", source: Self.shaders, vertex: "hudVertex", fragment: "hudFragment", blended: true
        )
        depth = try device.makeDepthState(compare: .always, writes: false)
        atlas = try GlyphAtlas(device: device)
    }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        var vertices = frame.hud.shapes
        for text in frame.hud.texts { append(text, to: &vertices) }
        if atlas.isFull {
            atlas.startOver()
            vertices = frame.hud.shapes
            for text in frame.hud.texts { append(text, to: &vertices) }
        }
        guard !vertices.isEmpty, let buffer = device.makeBuffer(
            bytes: vertices, length: MemoryLayout<HUDVertex>.stride * vertices.count, options: .storageModeShared
        ) else { return }
        var size = frame.hud.size
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depth)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        encoder.setVertexBytes(&size, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
        func draw(_ range: Range<Int>, from texture: MTLTexture, isPicture: Bool) {
            guard !range.isEmpty else { return }
            var isPicture: Float = isPicture ? 1 : 0
            encoder.setFragmentTexture(texture, index: 0)
            encoder.setFragmentBytes(&isPicture, length: 4, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: range.lowerBound, vertexCount: range.count)
        }
        var next = 0
        for part in frame.hud.pictures {
            draw(next..<part.vertices.lowerBound, from: atlas.texture, isPicture: false)
            if let texture = texture(of: part.picture, in: frame) { draw(part.vertices, from: texture, isPicture: true) }
            next = part.vertices.upperBound
        }
        draw(next..<vertices.count, from: atlas.texture, isPicture: false)
    }

    private func texture(of picture: HUDPicture, in frame: SceneFrame) -> MTLTexture? {
        guard picture == .map else { return frame.rear == nil ? nil : rear }
        guard let wanted = frame.map else { return nil }
        if let map, map.picture === wanted { return map.texture }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm_srgb, width: wanted.width, height: wanted.height, mipmapped: false)
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, wanted.width, wanted.height), mipmapLevel: 0,
                        withBytes: wanted.pixels, bytesPerRow: wanted.width * 4)
        map = (wanted, texture)
        return texture
    }

    private func append(_ text: HUDText, to vertices: inout [HUDVertex]) {
        let layout = atlas.layout(text.string, size: text.size)
        var start = text.position
        switch text.alignment {
        case .left: break
        case .center: start.x -= layout.width / 2
        case .right: start.x -= layout.width
        }
        let rim = text.rim * SIMD4(1, 1, 1, text.color.w)
        let layers: [(SIMD2<Float>, SIMD4<Float>)] = [
            (SIMD2(1.1, 1.1), rim), (SIMD2(-1.1, 1.1), rim), (SIMD2(1.1, -1.1), rim), (SIMD2(-1.1, -1.1), rim), (.zero, text.color),
        ]
        for (offset, color) in layers {
            for glyph in layout.glyphs {
                let low = start + glyph.origin + offset
                let high = low + glyph.size
                let corners = [
                    HUDVertex(position: low, uv: glyph.uvMin, color: color),
                    HUDVertex(position: SIMD2(high.x, low.y), uv: SIMD2(glyph.uvMax.x, glyph.uvMin.y), color: color),
                    HUDVertex(position: high, uv: glyph.uvMax, color: color),
                    HUDVertex(position: SIMD2(low.x, high.y), uv: SIMD2(glyph.uvMin.x, glyph.uvMax.y), color: color),
                ]
                for i in [0, 1, 2, 0, 2, 3] { vertices.append(corners[i]) }
            }
        }
    }

    private static let shaders = """
    struct HUDVertex { float2 position; float2 uv; float4 color; };

    struct HUDFragment {
        float4 position [[position]];
        float2 uv;
        float4 color;
    };

    vertex HUDFragment hudVertex(uint id [[vertex_id]],
                                 const device HUDVertex *vertices [[buffer(0)]],
                                 constant float2 &size [[buffer(1)]]) {
        HUDVertex in = vertices[id];
        HUDFragment out;
        out.position = float4(in.position.x / size.x * 2.0 - 1.0, 1.0 - in.position.y / size.y * 2.0, 0.0, 1.0);
        out.uv = in.uv;
        out.color = in.color;
        return out;
    }

    fragment float4 hudFragment(HUDFragment in [[stage_in]], texture2d<float> glyphs [[texture(0)]],
                                constant float &isPicture [[buffer(0)]]) {
        constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_edge);
        if (isPicture > 0.5) {
            float4 color = glyphs.sample(smooth, in.uv) * in.color;
            return float4(color.rgb * color.a, color.a);
        }
        float coverage = in.uv.x < 0.0 ? 1.0 : glyphs.sample(smooth, in.uv).r;
        float alpha = in.color.a * coverage;
        return float4(in.color.rgb * alpha, alpha);
    }
    """
}
