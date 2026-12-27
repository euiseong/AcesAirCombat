import Metal
import simd
import SkyCore

/// Smoke, fire, explosions, flak and tracers. Drawn last, because it is see-through.
final class EffectsPass: ScenePass {
    /// Must match PuffInstance in the shader below.
    private struct PuffInstance {
        var center: SIMD4<Float>   // relative to the camera; w is the radius
        var color: SIMD4<Float>
        var look: SIMD4<Float>     // glow, seed, heat, kind
        var streak: SIMD4<Float>   // w is the spin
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
            // A flash outshines the cloud it is in the middle of.
            .map { (puff: $0, distance: max(0, simd_distance($0.position, eye) - ($0.kind == .flash ? 0.6 * $0.radius : 0))) }
            .sorted { $0.distance > $1.distance }
            .suffix(Self.maxPuffs)
        let instances = ordered.map { entry in
            PuffInstance(
                center: SIMD4(SIMD3<Float>(entry.puff.position - eye), Float(entry.puff.radius)),
                color: entry.puff.color,
                look: SIMD4(entry.puff.glow, entry.puff.seed, entry.puff.heat, entry.puff.kind.rawValue),
                streak: SIMD4(SIMD3<Float>(entry.puff.streak), entry.puff.spin)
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
    struct PuffInstance { float4 center; float4 color; float4 look; float4 streak; };
    // Must match Puff.Kind in SceneFrame.swift.
    enum PuffKind { cloud, flash, spark, shard, ring, pool };
    struct TracerInstance { float4 tail; float4 head; float4 color; };

    struct PuffVertex {
        float4 position [[position]];
        float2 uv;
        float3 offset;
        float4 color [[flat]];
        float4 look [[flat]];
        float3 normal [[flat]];
        float spin [[flat]];
        float open [[flat]];       // how much sun the clouds let through
    };

    vertex PuffVertex puffVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                 constant ViewConstants &view [[buffer(0)]],
                                 const device PuffInstance *puffs [[buffer(1)]],
                                 texture2d<float> cloudShade [[texture(10)]],
                                 texture2d<float> clouds [[texture(11)]], texture2d<float> cloudReach [[texture(12)]]) {
        PuffInstance puff = puffs[instance];
        float radius = puff.center.w;
        float2 corner = float2((id & 1) ? 1.0 : -1.0, (id & 2) ? 1.0 : -1.0);
        float distance = length(puff.center.xyz);
        int kind = int(puff.look.w);
        float3 across = normalize(view.right.xyz) * radius, along = normalize(view.up.xyz) * radius;
        if (kind == spark) {
            // Never thinner than about a pixel, or it would break up.
            float3 side = cross(puff.streak.xyz, puff.center.xyz);
            along = puff.streak.xyz * 0.5;
            across = side / max(length(side), 1e-4) * max(radius, distance * length(view.up.xyz) / 700.0);
        } else if (kind == shard) {
            float a = puff.streak.w, b = puff.look.y * 40.0 + 0.61 * a;
            float3 axis = float3(cos(a) * cos(b), sin(b), sin(a) * cos(b));
            float3 other = normalize(cross(axis, float3(0.31, 0.77, -0.55)));
            across = axis * radius;
            along = other * radius * (0.35 + 0.5 * puff.look.y);
        } else if (kind == ring || kind == pool) {
            across = float3(radius, 0, 0);
            along = float3(0, 0, -radius);
        }
        PuffVertex out;
        out.uv = corner;
        out.offset = puff.center.xyz + corner.x * across + corner.y * along;
        out.position = view.viewProjection * float4(out.offset, 1.0);
        // Clouds are round, though they are drawn flat. Drawn a little nearer, they do not end in a straight line where
        // they meet the ground.
        float lift = kind == flash ? 1.0 : kind == cloud ? 0.6 : kind == pool || kind == ring ? 0.12 : 0.0;
        // But never so near that it would show inside the cockpit.
        out.position.z *= distance / max(distance - lift * radius, max(0.5 * distance, min(distance, 8.0)));
        out.color = puff.color;
        // Thin out as the camera flies through, instead of filling the whole screen.
        if (kind == cloud) out.color.a *= saturate(distance / max(radius, 0.01) - 0.4);
        out.color.a *= throughClouds(puff.center.xyz, clouds, cloudReach, view);
        out.open = underClouds(cloudShade, puff.center.xyz, 0.0, view);
        out.look = puff.look;
        out.normal = kind == shard ? normalize(cross(across, along)) : float3(0, 1, 0);
        out.spin = puff.streak.w;
        return out;
    }

    // The colour of burning gas that cools: white, yellow, orange, and a dull red before it goes out.
    static float3 fireColor(float heat) {
        float3 color = mix(float3(0.42, 0.030, 0.006), float3(1.0, 0.23, 0.025), smoothstep(0.12, 0.42, heat));
        color = mix(color, float3(1.0, 0.58, 0.16), smoothstep(0.42, 0.75, heat));
        return mix(color, float3(1.0, 0.93, 0.74), smoothstep(0.75, 1.15, heat));
    }

    fragment float4 puffFragment(PuffVertex in [[stage_in]],
                                 constant ViewConstants &view [[buffer(0)]]) {
        int kind = int(in.look.w);
        if (kind == spark) {
            float strength = (1.0 - in.uv.x * in.uv.x) * smoothstep(-1.0, 0.9, in.uv.y) * in.color.a;
            return float4(mix(in.color.rgb, float3(1.0, 0.95, 0.8), 0.5 * strength * strength) * strength * 3.0, 0.5 * strength);
        }
        if (kind == shard) {
            // Four corners cut off at random, so that no two are alike.
            float2 cut = abs(in.uv) * float2(0.75 + 0.5 * fract(in.look.y * 7.3), 0.7 + 0.5 * fract(in.look.y * 17.9));
            if (cut.x + cut.y > 1.0) discard_fragment();
            float light = 0.35 + 0.9 * in.open * abs(dot(in.normal, view.sun.xyz));
            return float4(applyHaze(in.color.rgb * light, in.offset, view) * in.color.a, in.color.a);
        }

        float r = length(in.uv);
        if (r >= 1.0) discard_fragment();
        if (kind == flash) {
            float2 way = in.uv / max(r, 1e-3);
            float ray = pow(valueNoise(way * 5.0 + 30.0 + in.look.y * 61.0), 3.0) * pow(1.0 - r, 1.6);
            float core = exp(-34.0 * r * r), halo = 0.42 * pow(1.0 - r, 2.6);
            float3 light = float3(1.0, 0.94, 0.80) * core * 7.0 + in.color.rgb * (halo * 1.3 + 2.2 * ray);
            return float4(light * in.color.a, core * in.color.a * 0.7);
        }
        if (kind == pool) return float4(in.color.rgb * in.color.a * pow(1.0 - r, 2.0), 0.0);
        if (kind == ring) {
            // Foam in patches: a torn edge that runs outwards, and shreds inside it.
            float2 grain = in.uv * 6.0 + 40.0 + in.look.y * 97.0;
            float broken = valueNoise(grain) * 0.5 + valueNoise(grain * 2.7) * 0.3 + valueNoise(grain * 6.1) * 0.2;
            float rim = r + 0.45 * (broken - 0.5);
            float edge = smoothstep(0.45, 0.75, rim) * (1.0 - smoothstep(0.78, 0.92, rim));
            float inside = (1.0 - smoothstep(0.55, 0.85, rim)) * smoothstep(0.42, 0.62, broken);
            float alpha = in.color.a * saturate(edge * smoothstep(0.25, 0.6, broken) + 0.7 * inside);
            return float4(applyHaze(in.color.rgb, in.offset, view) * alpha, alpha);
        }

        // Slowly turning, or a cloud would look like a stamp.
        float c = cos(in.spin), s = sin(in.spin);
        float2 place = float2(c * in.uv.x - s * in.uv.y, s * in.uv.x + c * in.uv.y) + 60.0 + in.look.y * 97.0;
        float ragged = valueNoise(place * 2.3) * 0.5 + valueNoise(place * 5.7) * 0.32 + valueNoise(place * 13.1) * 0.18;
        float body = (1.0 - smoothstep(0.30, 0.95, r + 0.7 * (ragged - 0.5))) * (1.0 - smoothstep(0.75, 1.0, r));
        float alpha = in.color.a * body;

        float3 normal = in.uv.x * normalize(view.right.xyz) + in.uv.y * normalize(view.up.xyz)
            - sqrt(max(1.0 - r * r, 0.0)) * view.forward.xyz;
        float3 light = float3(0.50, 0.54, 0.62) + 0.75 * in.open * sunTint(view.sun.y) * float3(1.0, 0.95, 0.86) * max(dot(normal, view.sun.xyz), 0.0) + 0.18 * (ragged - 0.5);
        float glow = in.look.x;
        float3 lit = in.color.rgb * light;
        float3 hot = in.color.rgb * (0.7 + 2.6 * (1.0 - r) * ragged);
        float3 color = mix(lit, hot, glow);
        // Burning gas is hottest inside, and goes out from the ragged edge.
        float heat = in.look.z * (0.45 + 0.95 * (1.0 - r)) * (0.35 + 1.25 * ragged);
        float burning = smoothstep(0.08, 0.30, heat);
        color = applyHaze(mix(color, fireColor(heat) * (1.0 + 0.8 * ragged) * (1.0 + 2.6 * smoothstep(0.35, 1.1, heat)), burning), in.offset, view);
        alpha = mix(alpha, body, 0.55 * burning);
        // Fire adds light to what is behind it; smoke covers it.
        return float4(max(color, 0.0) * alpha, alpha * mix(1.0, 0.45, glow) * (1.0 - 0.18 * burning));
    }

    struct TracerVertex {
        float4 position [[position]];
        float2 uv;
        float3 color [[flat]];
        float through [[flat]];
    };

    vertex TracerVertex tracerVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                     constant ViewConstants &view [[buffer(0)]],
                                     const device TracerInstance *tracers [[buffer(1)]],
                                     texture2d<float> clouds [[texture(11)]], texture2d<float> cloudReach [[texture(12)]]) {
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
        out.through = throughClouds(tracer.head.xyz, clouds, cloudReach, view);
        return out;
    }

    fragment float4 tracerFragment(TracerVertex in [[stage_in]]) {
        float core = 1.0 - in.uv.x * in.uv.x;
        float strength = core * in.uv.y;
        float3 color = mix(in.color, float3(1.0), 0.35 * core * core * in.uv.y);
        // Mostly covering rather than additive, or the color washes out against a bright sky.
        return float4(color * strength * 2.6, 0.85 * strength) * in.through;
    }
    """
}
