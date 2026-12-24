import Metal
import simd
import SkyCore

/// Smoke, fire, explosions, flak and tracers. Drawn last, because it is see-through.
final class EffectsPass: ScenePass {
    /// Must match PuffInstance in the shader below.
    private struct PuffInstance {
        var center: SIMD4<Float>   // relative to the camera; w is the radius
        var color: SIMD4<Float>
        var look: SIMD4<Float>     // glow, seed
    }

    /// Must match TracerInstance in the shader below.
    private struct TracerInstance {
        var tail: SIMD4<Float>     // relative to the camera
        var head: SIMD4<Float>
        var color: SIMD4<Float>
    }

    private static let maxPuffs = 6_000
    private static let maxTracers = 3_000

    private let device: MTLDevice
    private let puffPipeline: MTLRenderPipelineState
    private let tracerPipeline: MTLRenderPipelineState
    private let depth: MTLDepthStencilState

    init(device: MTLDevice) throws {
        self.device = device
        puffPipeline = try device.makeScenePipeline(
            label: "Puffs", source: Self.shaders, vertex: "puffVertex", fragment: "puffFragment", blended: true
        )
        tracerPipeline = try device.makeScenePipeline(
            label: "Tracers", source: Self.shaders, vertex: "tracerVertex", fragment: "tracerFragment", blended: true
        )
        depth = try device.makeDepthState(compare: .greaterEqual, writes: false)
    }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        var view = view
        encoder.setDepthStencilState(depth)
        encoder.setVertexBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.setFragmentBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        drawPuffs(frame, encoder: encoder)
        drawTracers(frame, encoder: encoder)
    }

    private func drawPuffs(_ frame: SceneFrame, encoder: MTLRenderCommandEncoder) {
        let eye = frame.camera.position
        // Far to near, so that nearer smoke covers what is behind it. When there are too many, the farthest go.
        let ordered = frame.puffs
            .map { (puff: $0, distance: simd_length_squared($0.position - eye)) }
            .sorted { $0.distance > $1.distance }
            .suffix(Self.maxPuffs)
        let instances = ordered.map { entry in
            PuffInstance(
                center: SIMD4(SIMD3<Float>(entry.puff.position - eye), Float(entry.puff.radius)),
                color: entry.puff.color,
                look: SIMD4(entry.puff.glow, entry.puff.seed, 0, 0)
            )
        }
        drawQuads(instances, pipeline: puffPipeline, encoder: encoder)
    }

    private func drawTracers(_ frame: SceneFrame, encoder: MTLRenderCommandEncoder) {
        let eye = frame.camera.position
        let instances = frame.tracers.prefix(Self.maxTracers).map { tracer in
            TracerInstance(
                tail: SIMD4(SIMD3<Float>(tracer.tail - eye), 0),
                head: SIMD4(SIMD3<Float>(tracer.head - eye), 0),
                color: SIMD4(tracer.color, 0)
            )
        }
        drawQuads(instances, pipeline: tracerPipeline, encoder: encoder)
    }

    private func drawQuads<Instance: BitwiseCopyable>(
        _ instances: [Instance], pipeline: MTLRenderPipelineState, encoder: MTLRenderCommandEncoder
    ) {
        guard !instances.isEmpty, let buffer = device.makeBuffer(
            bytes: instances, length: MemoryLayout<Instance>.stride * instances.count, options: .storageModeShared
        ) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(buffer, offset: 0, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: instances.count)
    }

    private static let shaders = """
    struct PuffInstance { float4 center; float4 color; float4 look; };
    struct TracerInstance { float4 tail; float4 head; float4 color; };

    struct PuffVertex {
        float4 position [[position]];
        float2 uv;
        float3 offset;
        float4 color [[flat]];
        float2 look [[flat]];
    };

    vertex PuffVertex puffVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                 constant ViewConstants &view [[buffer(0)]],
                                 const device PuffInstance *puffs [[buffer(1)]]) {
        PuffInstance puff = puffs[instance];
        float radius = puff.center.w;
        float2 corner = float2((id & 1) ? 1.0 : -1.0, (id & 2) ? 1.0 : -1.0);
        PuffVertex out;
        out.uv = corner;
        out.offset = puff.center.xyz
            + radius * (corner.x * normalize(view.right.xyz) + corner.y * normalize(view.up.xyz));
        out.position = view.viewProjection * float4(out.offset, 1.0);
        out.color = puff.color;
        // Thin out as the camera flies through, instead of filling the whole screen.
        out.color.a *= saturate(length(puff.center.xyz) / max(radius, 0.01) - 0.4);
        out.look = puff.look.xy;
        return out;
    }

    fragment float4 puffFragment(PuffVertex in [[stage_in]],
                                 constant ViewConstants &view [[buffer(0)]]) {
        float r = length(in.uv);
        if (r >= 1.0) discard_fragment();
        float2 place = in.uv + 60.0 + in.look.y * 97.0;
        float ragged = valueNoise(place * 2.3) * 0.6 + valueNoise(place * 5.7) * 0.4;
        float body = (1.0 - smoothstep(0.30, 0.95, r + 0.7 * (ragged - 0.5))) * (1.0 - smoothstep(0.75, 1.0, r));
        float alpha = in.color.a * body;

        float3 normal = in.uv.x * normalize(view.right.xyz) + in.uv.y * normalize(view.up.xyz)
            - sqrt(max(1.0 - r * r, 0.0)) * view.forward.xyz;
        float light = 0.55 + 0.55 * max(dot(normal, view.sun.xyz), 0.0) + 0.15 * (ragged - 0.5);
        float glow = in.look.x;
        float3 lit = in.color.rgb * light;
        float3 hot = in.color.rgb * (0.7 + 2.6 * (1.0 - r) * ragged);
        float3 color = applyHaze(mix(lit, hot, glow), in.offset, view);
        // Fire adds light to what is behind it; smoke covers it.
        return float4(saturate(color) * alpha, alpha * mix(1.0, 0.45, glow));
    }

    struct TracerVertex {
        float4 position [[position]];
        float2 uv;
        float3 color [[flat]];
    };

    vertex TracerVertex tracerVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                     constant ViewConstants &view [[buffer(0)]],
                                     const device TracerInstance *tracers [[buffer(1)]]) {
        TracerInstance tracer = tracers[instance];
        bool atHead = (id & 2) != 0;
        float side = (id & 1) ? 1.0 : -1.0;
        float3 place = atHead ? tracer.head.xyz : tracer.tail.xyz;
        float3 across = cross(tracer.head.xyz - tracer.tail.xyz, place);
        float size = length(across);
        across = size > 1e-4 ? across / size : normalize(view.right.xyz);
        // Never thinner than about three pixels, or distant tracers would break up.
        float halfWidth = max(0.06, length(place) * length(view.up.xyz) / 300.0);
        TracerVertex out;
        out.position = view.viewProjection * float4(place + across * side * halfWidth, 1.0);
        out.uv = float2(side, atHead ? 1.0 : 0.0);
        out.color = tracer.color.rgb;
        return out;
    }

    fragment float4 tracerFragment(TracerVertex in [[stage_in]]) {
        float core = 1.0 - in.uv.x * in.uv.x;
        float strength = core * in.uv.y;
        float3 color = mix(in.color, float3(1.0), 0.35 * core * core * in.uv.y);
        // Mostly covering rather than additive, or the color washes out against a bright sky.
        return float4(color * strength * 1.5, 0.85 * strength);
    }
    """
}
