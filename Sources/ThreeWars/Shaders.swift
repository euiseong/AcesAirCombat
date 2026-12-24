/// Compiled at launch: the offline Metal compiler ships only with full Xcode.
enum Shaders {
    /// Shared by every pass, which appends its own functions to it.
    static let common = """
    #include <metal_stdlib>
    using namespace metal;

    // Must match ViewConstants in ScenePass.swift.
    struct ViewConstants {
        float4x4 viewProjection;   // takes positions relative to the camera
        float4 right;              // xyz scaled to the edge of the view
        float4 up;
        float4 forward;
        float4 camera;             // world position, metres; w is time in seconds
        float4 sun;                // direction toward the sun
    };

    static float hash(float2 cell) {
        uint2 q = uint2(int2(cell)) * uint2(1597334673u, 3812015801u);
        uint n = (q.x ^ q.y) * 1597334673u;
        return float(n >> 8) / 16777215.0;
    }

    static float valueNoise(float2 p) {
        float2 cell = floor(p);
        float2 f = p - cell;
        f = f * f * (3.0 - 2.0 * f);
        float low = mix(hash(cell), hash(cell + float2(1, 0)), f.x);
        float high = mix(hash(cell + float2(0, 1)), hash(cell + float2(1, 1)), f.x);
        return mix(low, high, f.y);
    }

    static float3 skyColor(float3 ray, float3 sun) {
        float3 horizon = float3(0.55, 0.70, 0.84);
        float3 zenith = float3(0.055, 0.17, 0.45);
        float3 color = mix(horizon, zenith, 1.0 - exp(-3.6 * max(ray.y, 0.0)));
        // Blending toward warm white, rather than adding orange, keeps the blue from turning purple.
        float glare = max(dot(ray, sun), 0.0);
        color = mix(color, float3(0.96, 0.95, 0.90), 0.45 * pow(glare, 24.0));
        return color + float3(1.0, 0.95, 0.85) * pow(glare, 2400.0) * 6.0;
    }

    // `offset` runs from the camera to the point being drawn. The haze thins out with height, so that the ground
    // stays clear from high up, and it takes the blue out of what lies behind it before the red.
    static float3 applyHaze(float3 color, float3 offset, constant ViewConstants &view) {
        const float layer = 2600.0;
        float here = exp(-max(view.camera.y, 0.0) / layer);
        float there = exp(-max(view.camera.y + offset.y, 0.0) / layer);
        // Average density along the way; the two agree when the way is level.
        float density = abs(offset.y) < 20.0 ? 0.5 * (here + there) : (here - there) * layer / offset.y;
        float3 through = exp(-length(offset) * density * float3(0.82, 1.0, 1.22) / 32000.0);
        float3 level = float3(offset.x, 0.0, offset.z);
        float3 far = skyColor(level / max(length(level), 1e-3), view.sun.xyz);
        return mix(far, color, through);
    }

    // What lies in direction `way` in the picture the rear-view camera `back` took.
    static float3 rearSample(texture2d<float> rear, constant ViewConstants &back, float3 way) {
        constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_edge);
        float ahead = max(dot(way, back.forward.xyz), 1e-3);
        float2 place = float2(dot(way, back.right.xyz) / dot(back.right.xyz, back.right.xyz),
                              dot(way, back.up.xyz) / dot(back.up.xyz, back.up.xyz)) / ahead;
        return rear.sample(smooth, place * float2(0.5, -0.5) + 0.5).rgb;
    }

    """

    static let sky = """
    struct SkyVertex {
        float4 position [[position]];
        float2 screen;
    };

    vertex SkyVertex skyVertex(uint id [[vertex_id]]) {
        float2 corner = float2(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0);
        SkyVertex out;
        out.position = float4(corner, 0.0, 1.0);
        out.screen = corner;
        return out;
    }

    fragment float4 skyFragment(SkyVertex in [[stage_in]],
                                constant ViewConstants &view [[buffer(0)]]) {
        float3 ray = normalize(view.forward.xyz + in.screen.x * view.right.xyz + in.screen.y * view.up.xyz);
        float3 color = skyColor(ray, view.sun.xyz);
        if (ray.y < -1e-5) {
            float distance = view.camera.y / -ray.y;
            // The ground itself ends more than 300 km away, where the haze has all but swallowed it.
            color = applyHaze(float3(0.07, 0.10, 0.09), ray * min(distance, 4.0e6), view);
        }
        return float4(saturate(color), 1.0);
    }
    """
}
