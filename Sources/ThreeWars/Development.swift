import Metal
import simd

/// Turns light into the colours of the screen: what is very bright glows and fades to white instead of being cut off, the
/// colours become a little stronger, and the darks a little deeper.
final class Development {
    private static let levels = 6

    private let device: MTLDevice
    private let screen: MTLRenderPipelineState
    private let shrink: MTLComputePipelineState
    private let spread: MTLComputePipelineState
    private let depth: MTLDepthStencilState
    /// The picture smaller and smaller, and then the glow, which is put together from the smallest up.
    private var small: [MTLTexture] = []
    private var glow: [MTLTexture] = []

    init(device: MTLDevice) throws {
        self.device = device
        let library = try device.makeLibrary(source: Shaders.common + Self.shaders, options: nil)
        func kernel(_ name: String) throws -> MTLComputePipelineState {
            guard let function = library.makeFunction(name: name) else { throw RenderError.missingShader(name) }
            return try device.makeComputePipelineState(function: function)
        }
        shrink = try kernel("shrinkLight")
        spread = try kernel("spreadLight")
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Development"
        descriptor.vertexFunction = library.makeFunction(name: "developVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "developFragment")
        descriptor.colorAttachments[0].pixelFormat = Renderer.colorFormat
        descriptor.depthAttachmentPixelFormat = Renderer.depthFormat
        descriptor.rasterSampleCount = Renderer.sampleCount
        screen = try device.makeRenderPipelineState(descriptor: descriptor)
        depth = try device.makeDepthState(compare: .always, writes: false)
    }

    /// Works out the glow round bright things.
    func prepare(_ picture: WorldPicture, in buffer: MTLCommandBuffer) {
        guard makeTextures(picture.width, picture.height), let encoder = buffer.makeComputeCommandEncoder() else { return }
        encoder.label = "Glow"
        func run(_ state: MTLComputePipelineState, _ sources: [MTLTexture], _ target: MTLTexture) {
            encoder.setComputePipelineState(state)
            for (index, source) in sources.enumerated() { encoder.setTexture(source, index: index) }
            encoder.setTexture(target, index: 2)
            encoder.dispatchThreads(MTLSize(width: target.width, height: target.height, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        }
        for level in small.indices { run(shrink, [level == 0 ? picture.color : small[level - 1]], small[level]) }
        for level in glow.indices.reversed() { run(spread, [small[level], level == glow.count - 1 ? small[level + 1] : glow[level + 1]], glow[level]) }
        encoder.endEncoding()
    }

    func draw(_ picture: WorldPicture, encoder: MTLRenderCommandEncoder) {
        encoder.setRenderPipelineState(screen)
        encoder.setDepthStencilState(depth)
        encoder.setFragmentTexture(picture.color, index: 0)
        encoder.setFragmentTexture(glow.first, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    private func makeTextures(_ width: Int, _ height: Int) -> Bool {
        if let first = small.first, first.width == max(width / 2, 1), first.height == max(height / 2, 1) { return true }
        func texture(_ level: Int) -> MTLTexture? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg11b10Float, width: max(width >> (level + 1), 1), height: max(height >> (level + 1), 1), mipmapped: false)
            descriptor.usage = [.shaderRead, .shaderWrite]
            descriptor.storageMode = .private
            return device.makeTexture(descriptor: descriptor)
        }
        small = (0..<Self.levels).compactMap(texture)
        glow = (0..<(Self.levels - 1)).compactMap(texture)
        return small.count == Self.levels && glow.count == Self.levels - 1
    }

    private static let shaders = """
    constexpr sampler plate(filter::linear, address::clamp_to_edge);

    kernel void shrinkLight(uint2 id [[thread_position_in_grid]], texture2d<half> from [[texture(0)]], texture2d<half, access::write> to [[texture(2)]]) {
        float2 pixel = 1.0 / float2(to.get_width(), to.get_height()), at = (float2(id) + 0.5) * pixel;
        // Four soft samples round the middle, each weighed less the brighter it is, so that a single hot pixel does not flicker.
        half3 sum = 0.0h;
        half weight = 0.0h;
        for (int i = 0; i < 4; i++) {
            half3 c = min(from.sample(plate, at + (float2(i & 1, i >> 1) - 0.5) * pixel).rgb, 60.0h);
            half w = 1.0h / (1.0h + max(c.r, max(c.g, c.b)));
            sum += c * w;
            weight += w;
        }
        to.write(half4(sum / weight, 1.0h), id);
    }

    kernel void spreadLight(uint2 id [[thread_position_in_grid]], texture2d<half> own [[texture(0)]], texture2d<half> wider [[texture(1)]],
                            texture2d<half, access::write> to [[texture(2)]]) {
        float2 at = (float2(id) + 0.5) / float2(to.get_width(), to.get_height()), step = 1.0 / float2(wider.get_width(), wider.get_height());
        half3 sum = 0.0h;
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) { sum += wider.sample(plate, at + float2(x, y) * step).rgb * half((2 - abs(x)) * (2 - abs(y))); }
        }
        to.write(half4(mix(own.sample(plate, at).rgb, sum / 16.0h, 0.62h), 1.0h), id);
    }

    struct Developed {
        float4 position [[position]];
        float2 at;
    };

    vertex Developed developVertex(uint id [[vertex_id]]) {
        float2 corner = float2(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0);
        return { float4(corner, 0.5, 1.0), corner * float2(0.5, -0.5) + 0.5 };
    }

    // As it is up to 0.62, then slower and slower toward white.
    static float3 shoulder(float3 light) {
        constexpr float knee = 0.62;
        return select(1.0 - (1.0 - knee) * exp((knee - light) / (1.0 - knee)), light, light < knee);
    }

    fragment float4 developFragment(Developed in [[stage_in]], texture2d<float> world [[texture(0)]], texture2d<float> glow [[texture(1)]]) {
        float3 light = world.read(uint2(in.position.xy)).rgb;
        float3 halo = glow.sample(plate, in.at).rgb;
        light = max(mix(light, halo, 0.055), 0.0);

        // Stronger colours, most of all where there is little of them, so that a red marking does not turn garish while
        // the fields come to life.
        float grey = dot(light, float3(0.2627, 0.6780, 0.0593));
        float most = max(light.r, max(light.g, light.b)), least = min(light.r, min(light.g, light.b));
        float strength = (most - least) / max(most, 1e-4);
        light = max(mix(float3(grey), light, 1.0 + 0.32 * (1.0 - 0.75 * strength)), 0.0);

        float3 color = shoulder(light * 1.02);
        // A gentle S in the eye's own scale: deeper shadows, clearer lights.
        float3 seen = sqrt(color);
        seen = mix(seen, seen * seen * (3.0 - 2.0 * seen), 0.20);
        float2 edge = in.at * 2.0 - 1.0;
        color = seen * seen * (1.0 - 0.055 * dot(edge, edge));

        // Noise finer than a step of the screen keeps wide skies free of bands.
        float grain = fract(52.9829189 * fract(dot(in.position.xy, float2(0.06711056, 0.00583715)))) - 0.5;
        color += grain / 255.0 * 2.0 * sqrt(max(color, 1e-4));
        return float4(saturate(color), 1.0);
    }
    """
}
