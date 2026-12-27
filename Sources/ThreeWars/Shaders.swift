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
        float4 sun;                // direction toward the sun; w is how thick the haze is
        float4 clouds;             // the camera in their pattern, 0...1; the height they begin at; how much sun they take
        float4 air;                // 1 / size of the pattern, how deep they are, ice cloud, seconds
        float4 ground;             // light that the ground throws back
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

    // What the air leaves of a sun that stands low: 1 at noon.
    static float3 sunTint(float height) {
        return mix(float3(0.98, 0.70, 0.42), float3(1.0), smoothstep(0.02, 0.48, height));
    }

    static float3 skyColor(float3 ray, float3 sun) {
        float3 horizon = float3(0.51, 0.67, 0.87);
        float3 zenith = float3(0.038, 0.145, 0.45);
        // Early and late the sky is warm low down, on the side where the sun stands.
        float low = 1.0 - smoothstep(0.10, 0.50, sun.y), toward = 0.5 + 0.5 * dot(normalize(ray.xz + 1e-5), normalize(sun.xz + 1e-5));
        horizon = mix(horizon, float3(0.92, 0.68, 0.45), 0.55 * low * toward * toward * exp(-5.0 * max(ray.y, 0.0)));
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
        // The haze near the ground, and the blue of the clean air, which reaches much higher.
        float3 through = exp(-length(offset) * (density * view.sun.w * float3(0.80, 1.0, 1.26) / 38000.0 + float3(0.45, 1.0, 2.1) / 260000.0));
        float3 level = float3(offset.x, 0.0, offset.z);
        float3 far = skyColor(level / max(length(level), 1e-3), view.sun.xyz);
        return mix(far, color, through);
    }

    // The part of the sun that the clouds let through to a place. `blur` is the level of their picture.
    static float underClouds(texture2d<float> shade, float3 offset, float blur, constant ViewConstants &view) {
        if (view.clouds.w <= 0.0) { return 1.0; }
        constexpr sampler wide(filter::linear, mip_filter::linear, address::repeat);
        float y = view.camera.y + offset.y;
        float2 at = view.clouds.xy + (offset.xz + view.sun.xz * (view.clouds.z - y) / max(view.sun.y, 0.05)) * view.air.x;
        float left = shade.sample(wide, at, level(blur)).r;
        // Among them it grows brighter with height, and above them nothing is left of the shade.
        return 1.0 - (1.0 - left) * view.clouds.w * (1.0 - smoothstep(0.0, 0.75, (y - view.clouds.z) / view.air.y));
    }

    // How much of something that far away shows through the clouds before it. For vertex functions.
    static float throughClouds(float3 offset, texture2d<float> clouds, texture2d<float> reach, constant ViewConstants &view) {
        if (view.clouds.w <= 0.0) { return 1.0; }
        constexpr sampler framed(filter::linear, address::clamp_to_edge);
        float4 at = view.viewProjection * float4(offset, 1.0);
        if (at.w <= 0.0) { return 1.0; }
        float2 place = at.xy / at.w * float2(0.5, -0.5) + 0.5;
        float cover = clouds.sample(framed, place, level(0)).a;
        if (cover < 0.004) { return 1.0; }
        float2 span = reach.sample(framed, place, level(0)).rg / cover * 1000.0;
        return pow(max(1.0 - cover, 1e-4), saturate((length(offset) - span.x) / max(span.y - span.x, 1.0)));
    }

    // What a polished surface shows in direction `ray`: sky, ground and clouds, the more blurred the duller it is.
    static float3 surroundings(float3 ray, float blur, constant ViewConstants &view) {
        float3 sun = view.sun.xyz;
        float3 sky = skyColor(float3(ray.x, max(ray.y, 0.02), ray.z), sun);
        float3 level = skyColor(normalize(float3(ray.x, 0.0, ray.z) + float3(1e-4, 0.0, 0.0)), sun);
        float3 ground = mix(view.ground.rgb * 0.95, level, 0.80 * exp(min(ray.y, 0.0) * 7.0));
        float3 color = mix(ground, sky, smoothstep(-blur, blur, ray.y));
        if (view.clouds.w > 0.0 && blur < 0.6) {
            // Not the real clouds, only something like them.
            float away = view.clouds.z + 0.35 * view.air.y - view.camera.y;
            float steep = abs(ray.y) + 0.02;
            float2 at = (view.camera.xz + ray.xz * abs(away) / steep) / 2100.0;
            float heap = 0.62 * valueNoise(at) + 0.38 * valueNoise(at * 2.7 + 17.0);
            float seen = smoothstep(0.52 - 0.5 * blur, 0.62 + 0.5 * blur, heap) * smoothstep(0.03, 0.12, away * ray.y > 0.0 ? steep : 0.0);
            color = mix(color, float3(0.95, 0.96, 1.0) * (away > 0.0 ? 0.72 : 1.05), 0.75 * seen);
        }
        return color;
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

    // Threads of ice, drawn out by the wind far above everyone.
    static float iceClouds(float3 ray, constant ViewConstants &view) {
        if (ray.y < 0.03 || view.air.z <= 0.0) { return 0.0; }
        float2 at = (ray.xz / ray.y * max(11000.0 - view.camera.y, 1500.0) + view.camera.xz + view.air.w * 9.0) / 5200.0;
        at = float2(0.83 * at.x + 0.56 * at.y, 0.83 * at.y - 0.56 * at.x);
        float2 bent = at + 1.1 * float2(valueNoise(at * 0.55 + 7.0), valueNoise(at * 0.55 + 31.0));
        float field = smoothstep(0.42, 0.80, 0.65 * valueNoise(at * 0.21 + 3.0) + 0.35 * valueNoise(at * 0.53 + 11.0));
        if (field <= 0.0) { return 0.0; }
        float threads = 0.42 * valueNoise(bent * float2(0.9, 3.4)) + 0.28 * valueNoise(bent * float2(2.1, 8.3)) + 0.18 * valueNoise(bent * float2(4.7, 17.0))
                     + 0.12 * valueNoise(bent * float2(11.0, 33.0));
        return view.air.z * field * smoothstep(0.34, 0.86, threads) * smoothstep(0.03, 0.20, ray.y);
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
        if (ray.y > 0.0) {
            float toward = dot(ray, view.sun.xyz);
            float ice = iceClouds(ray, view);
            color = mix(color, float3(0.98, 0.99, 1.0) * (0.92 + 0.5 * pow(saturate(toward), 12.0)), ice);
            // The sun itself, far brighter than a screen can be.
            color += float3(1.0, 0.93, 0.80) * sunTint(view.sun.y) * 60.0 * smoothstep(0.999955, 0.999975, toward) * (1.0 - 0.8 * ice);
        }
        return float4(color, 1.0);
    }
    """
}
