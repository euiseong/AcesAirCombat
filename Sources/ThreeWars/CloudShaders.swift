extension Shaders {
    /// Appended to `common`.
    static let clouds = """
    struct CloudField {
        float4 look;       // cover, base and depth in metres, size of the pattern in metres
        float4 sun;        // direction toward it; w: seed
        float4 place;      // of the camera in the pattern, its height, radians per pixel of the march
        float4 before;     // the way from the camera of the last picture to this one; w: whether there was one
        float4 rule;       // where in its first step a ray starts, which of four pixels is new, farthest distance
        float4 steps;      // how many at most, shortest in metres, share of the distance, number of the picture
        float4 opening;    // a place in the pattern that stays free, and how far round it, metres
        float4x4 past;
    };

    constant float thickness = 0.040;      // of the densest cloud: share of the light lost on a metre

    constexpr sampler endless(filter::linear, mip_filter::linear, s_address::repeat, t_address::repeat, r_address::clamp_to_edge);
    constexpr sampler tiled3(filter::linear, mip_filter::linear, address::repeat);
    constexpr sampler framed(filter::linear, address::clamp_to_edge);

    // MARK: Growing them

    static float3 random3(int3 cell, int3 period, uint seed) {
        uint3 v = uint3(((cell % period) + period) % period) + uint3(seed, seed * 7u + 3u, seed * 13u + 5u);
        v = v * 1664525u + 1013904223u;
        v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
        v ^= v >> 16;
        v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
        return float3(v >> 8) / 16777215.0;
    }

    // Round heads side by side: 1 in the middle of each, less toward the gaps.
    static float heads(float3 p, int3 period, uint seed) {
        int3 cell = int3(floor(p));
        float3 inside = p - float3(cell);
        float nearest = 1.0;
        for (int z = -1; z <= 1; z++) {
            for (int y = -1; y <= 1; y++) {
                for (int x = -1; x <= 1; x++) {
                    float3 to = float3(x, y, z) + random3(cell + int3(x, y, z), period, seed) - inside;
                    nearest = min(nearest, dot(to, to));
                }
            }
        }
        return 1.0 - sqrt(nearest);
    }

    static float soft2(float2 p, int period, uint seed) {
        int2 cell = int2(floor(p));
        float2 f = p - float2(cell);
        f = f * f * (3.0 - 2.0 * f);
        int3 wide = int3(period, period, 64);
        float a = random3(int3(cell, 1), wide, seed).x, b = random3(int3(cell + int2(1, 0), 1), wide, seed).x;
        float c = random3(int3(cell + int2(0, 1), 1), wide, seed).x, d = random3(int3(cell + 1, 1), wide, seed).x;
        return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
    }

    kernel void growClouds(uint3 id [[thread_position_in_grid]], constant CloudField &field [[buffer(1)]],
                           texture3d<float, access::write> body [[texture(0)]]) {
        float3 at = (float3(id) + 0.5) / float3(body.get_width(), body.get_height(), body.get_depth());
        uint seed = uint(field.sun.w);
        // Where the ground is warmer they stand close together.
        float group = 0.55 * soft2(at.xy * 4.0, 4, seed) + 0.30 * soft2(at.xy * 9.0, 9, seed + 1u) + 0.15 * soft2(at.xy * 21.0, 21, seed + 2u);
        float warm = saturate((group - 0.5) * 2.2 + 0.5);
        float wanted = field.look.x * (0.35 + 1.75 * warm);

        float metre = 1.0 / field.look.w, height = at.z * field.look.z;
        // Not quite round.
        float2 p = at.xy + metre * (420.0 * (float2(soft2(at.xy * 40.0, 40, seed + 3u), soft2(at.xy * 40.0 + 0.5, 40, seed + 4u)) - 0.5)
                                  + 200.0 * (float2(soft2(at.xy * 100.0, 100, seed + 5u), soft2(at.xy * 100.0 + 0.5, 100, seed + 6u)) - 0.5));
        // Two crops of heaps: large ones, and small ones that have only begun to grow. The wider, the taller.
        float heap = -1.0;
        for (int crop = 0; crop < 2; crop++) {
            int across = crop == 0 ? 15 : 41;
            float side = field.look.w / float(across), chance = crop == 0 ? wanted * 1.50 : wanted * warm * 0.95;
            int2 cell = int2(floor(p * float(across)));
            for (int y = -1; y <= 1; y++) {
                for (int x = -1; x <= 1; x++) {
                    int3 which = int3(cell + int2(x, y), 9), wide = int3(across, across, 64);
                    float3 r = random3(which, wide, seed + 7u + uint(crop)), q = random3(which + int3(0, 0, 1), wide, seed + 7u + uint(crop));
                    if (q.x > chance) { continue; }
                    float radius = crop == 0 ? 520.0 + 1450.0 * r.z * r.z : 160.0 + 460.0 * r.z * r.z;
                    if (field.opening.z > 0.0) {
                        // None reaches into the opening. Each keeps its shape and is only as large as there is room for.
                        float2 aside = (float2(cell + int2(x, y)) + r.xy) / float(across) - field.opening.xy;
                        radius = min(radius, 0.9 * (length(aside - round(aside)) * field.look.w - field.opening.z));
                        if (radius < 120.0) { continue; }
                    }
                    // `chance` changes under a heap: it has to dwindle, or a wall would cut it off.
                    radius *= smoothstep(-0.05, 0.22, chance - q.x);
                    float tall = min(radius * (crop == 0 ? 0.72 + 0.75 * q.y : 0.45 + 0.65 * q.y), 0.88 * field.look.z), rise = height - 170.0 * r.x;
                    float2 to = (float2(cell + int2(x, y)) + r.xy) * side - p * field.look.w;
                    // A dome that stands on its widest part, longer one way than the other.
                    float2 way = float2(cos(q.z * 3.14159), sin(q.z * 3.14159));
                    to = float2(dot(to, way), dot(to, float2(-way.y, way.x)) * 1.35);
                    float dome = 1.0 - dot(to, to) / (radius * radius) - (rise > 0.0 ? pow(rise / tall, 1.7) : -rise / 80.0);
                    heap = max(heap, dome) + 0.10 * max(min(heap, dome) + 0.4, 0.0);
                }
            }
        }
        // On a dull day a low sheet spreads between them, thin, with holes in it.
        float dull = smoothstep(0.60, 1.0, field.look.x);
        if (dull > 0.0) {
            float spread = 0.50 * soft2(at.xy * 8.0, 8, seed + 21u) + 0.32 * soft2(at.xy * 19.0, 19, seed + 22u) + 0.18 * soft2(at.xy * 47.0, 47, seed + 23u);
            float thick = 260.0 + 420.0 * spread, laid = min((spread - mix(0.86, 0.36, dull)) * 4.5, 0.75);
            heap = max(heap, laid - (height > 60.0 ? pow((height - 60.0) / thick, 2.0) : 0.0));
        }
        float density = 0.0;
        if (heap > -0.75) {
            float3 metres = at * field.look.wwz;
            float puffed = 0.50 * heads(metres / 960.0, int3(50, 50, 64), seed + 11u) + 0.31 * heads(metres / 480.0, int3(100, 100, 64), seed + 12u)
                         + 0.19 * heads(metres / 240.0, int3(200, 200, 64), seed + 13u);
            // Flat below, where the rising air reaches the height at which it condenses, and heaped above.
            float inside = heap + (puffed - 0.52) * mix(0.6, 2.0, smoothstep(60.0, 420.0, height));
            density = smoothstep(0.0, 0.32, inside) * smoothstep(0.0, 40.0, height) * smoothstep(1.0, 0.95, at.z);
        }
        body.write(float4(density), id);
    }

    kernel void growDetail(uint3 id [[thread_position_in_grid]], texture3d<float, access::write> detail [[texture(0)]],
                           texture2d<float, access::write> blank [[texture(1)]]) {
        float3 at = (float3(id) + 0.5) / 64.0;
        float shape = 0.55 * heads(at * 5.0, int3(5), 21u) + 0.30 * heads(at * 10.0, int3(10), 22u) + 0.15 * heads(at * 20.0, int3(20), 23u);
        detail.write(float4(saturate((shape - 0.5) * 1.6 + 0.5)), id);
        if (all(id == 0u)) { blank.write(float4(0.0), uint2(0)); }
    }

    // What is left of the sun at each place, to the power of 0.06: light that has been thrown about in the cloud gets far.
    kernel void lightClouds(uint3 id [[thread_position_in_grid]], constant CloudField &field [[buffer(1)]],
                            texture3d<float, access::write> light [[texture(0)]], texture3d<float> body [[texture(1)]]) {
        float3 at = (float3(id) + 0.5) / float3(light.get_width(), light.get_height(), light.get_depth());
        float3 way = field.sun.xzy / field.look.wwz;       // per metre
        float leave = min((1.0 - at.z) * field.look.z / max(field.sun.y, 0.05), 5000.0);
        constexpr int count = 18;
        float depth = 0.0, before = 0.0;
        for (int i = 1; i <= count; i++) {
            float share = float(i) / float(count), next = leave * share * share;
            depth += body.sample(endless, at + way * 0.5 * (before + next), level(0)).r * (next - before);
            before = next;
        }
        light.write(float4(exp(-0.06 * thickness * depth)), id);
    }

    // The sun that comes through to a place at the height where the clouds begin.
    kernel void shadeClouds(uint2 id [[thread_position_in_grid]], constant CloudField &field [[buffer(1)]],
                            texture2d<float, access::write> shade [[texture(0)]], texture3d<float> body [[texture(1)]]) {
        float2 at = (float2(id) + 0.5) / float2(shade.get_width(), shade.get_height());
        float leave = field.look.z / max(field.sun.y, 0.05);
        constexpr int count = 48;
        float depth = 0.0;
        for (int i = 0; i < count; i++) {
            float far = leave * (float(i) + 0.5) / float(count);
            depth += body.sample(endless, float3(at + field.sun.xz * far / field.look.w, (float(i) + 0.5) / float(count)), level(0)).r;
        }
        shade.write(float4(exp(-0.35 * thickness * depth * leave / float(count))), id);
    }

    // MARK: Looking at them

    // Light goes on mostly ahead: 1 on average over all directions.
    static float scattered(float along, float ahead) {
        float g2 = ahead * ahead;
        return (1.0 - g2) / pow(max(1.0 + g2 - 2.0 * ahead * along, 1e-3), 1.5);
    }

    static float noiseOf(float2 pixel) { return fract(52.9829189 * fract(dot(pixel, float2(0.06711056, 0.00583715)))); }

    kernel void marchClouds(uint2 id [[thread_position_in_grid]], constant ViewConstants &view [[buffer(0)]], constant CloudField &field [[buffer(1)]],
                            texture2d<float, access::write> light [[texture(0)]], texture2d<float, access::write> reach [[texture(1)]],
                            texture3d<float> body [[texture(2)]], texture3d<float> lit [[texture(3)]], texture3d<float> detail [[texture(4)]]) {
        float2 size = float2(light.get_width(), light.get_height());
        float2 screen = (float2(id) + 0.25 + 0.5 * field.rule.yz) / size * 2.0 - 1.0;
        float3 ray = normalize(view.forward.xyz + screen.x * view.right.xyz - screen.y * view.up.xyz);
        float base = field.look.y, deep = field.look.z, eye = field.place.z;

        float enter = 0.0, leave = field.rule.w;
        if (abs(ray.y) > 1e-5) {
            float a = (base - eye) / ray.y, b = (base + deep - eye) / ray.y;
            enter = max(min(a, b), 0.0);
            leave = min(max(a, b), leave);
        } else if (eye < base || eye > base + deep) { leave = 0.0; }
        if (leave <= enter) {
            light.write(float4(0.0), id);
            reach.write(float4(0.0), id);
            return;
        }

        float along = dot(ray, field.sun.xyz);
        // Three times round: straight from the sun, and after more and more turns, which spread it evenly.
        float once = mix(scattered(along, 0.72), scattered(along, -0.18), 0.45), twice = mix(1.0, scattered(along, 0.40), 0.6);
        float3 sun = float3(1.72, 1.62, 1.46) * sunTint(field.sun.y);
        float3 above = float3(0.36, 0.47, 0.66), below = float3(0.20, 0.215, 0.20);

        float3 sum = 0.0;
        float through = 1.0, first = -1.0, last = enter, middle = 0.0;
        float shortest = field.steps.y, share = field.steps.z;
        float start = fract(noiseOf(float2(id)) + field.rule.x);
        float t = enter + max(shortest, enter * share) * start, done = 0.0;
        bool isOutside = true;
        int misses = 0, count = int(field.steps.x);
        for (int i = 0; i < count && t < leave; i++) {
            float step = clamp(t * share, shortest, 700.0);
            float3 at = float3(field.place.xy + ray.xz * t / field.look.w, (eye + ray.y * t - base) / deep);
            float blur = log2(max(t * field.place.w / 75.0, 1.0));
            if (isOutside) {
                // In open air a coarse look with a long step is enough.
                if (body.sample(endless, at, level(blur + 1.0)).r < 0.003) { t += 2.5 * step; continue; }
                isOutside = false;
                misses = 0;
                if (t - 2.5 * step > done) { t = max(t - 2.5 * step, enter); continue; }
            }
            // Small steps where there is something to see, or its surface would be as rough as they are long.
            step = clamp(t * share * 0.36, shortest * 0.6, 260.0);
            done = t;
            float density = body.sample(endless, at, level(blur)).r;
            if (density > 0.004 && density < 0.93) {
                // Eaten away at the edge, most of all where a pixel can show it.
                float fine = saturate(1.0 - t / 30000.0);
                if (fine > 0.0) {
                    float3 metres = float3(at.xy * field.look.w, at.z * deep);
                    float torn = 1.0 - detail.sample(tiled3, metres / 750.0, level(log2(max(t * field.place.w / 11.7, 1.0)))).r;
                    if (t < 6000.0) {
                        float wisps = 1.0 - detail.sample(tiled3, metres / 187.5, level(log2(max(t * field.place.w / 2.9, 1.0)))).r;
                        torn = mix(torn, wisps, 0.34 * smoothstep(6000.0, 2500.0, t));
                    }
                    torn *= 0.80 * fine;
                    density = saturate((density - torn) / (1.0 - torn));
                }
            }
            if (density > 0.004) {
                misses = 0;
                float left = lit.sample(endless, at, level(0)).r;
                float l2 = left * left, l4 = l2 * l2, l8 = l4 * l4, l16 = l8 * l8;
                // At the very edge little light has been thrown back yet, which outlines the heads against each other.
                float edge = mix(1.0, saturate(0.35 + 2.4 * density), 0.55 * saturate(0.6 - 0.5 * along));
                float3 light_ = sun * (0.62 * l16 * once * edge + 0.38 * l4 * twice + 0.17 * left);
                light_ += mix(below, above, saturate(0.25 + 0.9 * at.z)) * (0.42 + 0.58 * saturate(at.z * 1.5));
                float passed = exp(-thickness * density * step);
                float taken = through * (1.0 - passed);
                sum += light_ * taken;
                middle += t * taken;
                through *= passed;
                if (first < 0.0 && through < 0.97) { first = t; }
                last = t + step;
                if (through < 0.015) { break; }
            } else if (++misses > 8) { isOutside = true; }
            t += step;
        }
        float cover = 1.0 - through;
        if (cover < 0.004) { sum = 0.0; cover = 0.0; } else {
            middle /= cover;
            sum = applyHaze(sum / cover, ray * middle, view) * cover;
            // The last of them melt into the haze.
            float fade = smoothstep(field.rule.w, 0.55 * field.rule.w, middle);
            sum *= fade;
            cover *= fade;
            if (through < 0.03) { cover = min(cover / 0.97, fade); }
        }
        if (first < 0.0) { first = last * 0.98; }
        light.write(float4(sum, cover), id);
        reach.write(float4(first, max(last, first + 40.0), 0.0, 0.0) * 0.001 * cover, id);
    }

    kernel void gatherClouds(uint2 id [[thread_position_in_grid]], constant ViewConstants &view [[buffer(0)]], constant CloudField &field [[buffer(1)]],
                             texture2d<float, access::write> light [[texture(0)]], texture2d<float, access::write> reach [[texture(1)]],
                             texture2d<float> freshLight [[texture(2)]], texture2d<float> freshReach [[texture(3)]],
                             texture2d<float> oldLight [[texture(4)]], texture2d<float> oldReach [[texture(5)]]) {
        float2 size = float2(light.get_width(), light.get_height()), fresh = float2(freshLight.get_width(), freshLight.get_height());
        float2 at = (float2(id) + 0.5) / size;
        // Where on the small picture this pixel lies, whose samples stand off their middles.
        float2 small = (at * fresh + 0.25 - 0.5 * field.rule.yz) / fresh;
        float4 now = freshLight.sample(framed, small);
        float2 span = freshReach.sample(framed, small).rg;
        float4 low = now, high = now;
        int2 home = int2(id / 2), limit = int2(fresh) - 1;
        float2 farther = float2(0.0);
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                uint2 spot = uint2(clamp(home + int2(x, y), int2(0), limit));
                float4 other = freshLight.read(spot);
                low = min(low, other);
                high = max(high, other);
                float2 far = freshReach.read(spot).rg;
                if (other.a > 0.05 && farther.y == 0.0) { farther = far / other.a; }
            }
        }
        bool isNew = all(float2(id & 1u) == field.rule.yz);
        if (isNew) { now = freshLight.read(id / 2u); span = freshReach.read(id / 2u).rg; }
        if (field.before.w > 0.5) {
            float2 screen = at * 2.0 - 1.0;
            float3 ray = normalize(view.forward.xyz + screen.x * view.right.xyz - screen.y * view.up.xyz);
            float2 own = now.a > 0.05 ? span / now.a : farther;
            float distance = own.y > 0.0 ? 500.0 * (own.x + own.y) : 20000.0;
            float4 then = field.past * float4(ray * distance + field.before.xyz, 1.0);
            float2 place = then.xy / max(then.w, 1e-4) * float2(0.5, -0.5) + 0.5;
            if (then.w > 0.0 && all(place > 0.0) && all(place < 1.0)) {
                float4 old = oldLight.sample(framed, place);
                float2 oldSpan = oldReach.sample(framed, place).rg;
                float4 room = 0.12 * (high - low) + 0.01;
                float4 kept = clamp(old, low - room, high + room);
                float trust = isNew ? 0.86 : 1.0;
                now = mix(now, kept, trust);
                span = mix(span, oldSpan * (old.a > 0.004 ? kept.a / old.a : 1.0), trust);
            }
        }
        light.write(max(now, 0.0), id);
        reach.write(float4(max(span, 0.0), 0.0, 0.0), id);
    }

    // MARK: Laying them over the picture

    struct CloudVertex {
        float4 position [[position]];
        float2 at;
        float2 screen;
        float sheet [[flat]];
    };

    vertex CloudVertex cloudVertex(uint id [[vertex_id]], uint which [[instance_id]]) {
        float2 corner = float2(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0);
        return { float4(corner, 0.5, 1.0), corner * float2(0.5, -0.5) + 0.5, corner, 2.0 - float(which) };     // the farthest first
    }

    struct CloudSheet {
        float4 color [[color(0)]];
        float depth [[depth(any)]];
    };

    fragment CloudSheet cloudFragment(CloudVertex in [[stage_in]], constant ViewConstants &view [[buffer(0)]],
                                      texture2d<float> clouds [[texture(11)]], texture2d<float> reach [[texture(12)]]) {
        float4 cloud = clouds.sample(framed, in.at);
        if (cloud.a < 0.003) { discard_fragment(); }
        float cover = min(cloud.a, 0.9995);
        float2 span = reach.sample(framed, in.at).rg / max(cloud.a, 1e-4) * 1000.0;
        float part = 1.0 - pow(1.0 - cover, 1.0 / 3.0);
        float jitter = noiseOf(in.position.xy) - 0.5;
        float distance = max(mix(span.x, span.y, (in.sheet + 0.5 + 0.9 * jitter) / 3.0), 0.5);
        float3 ray = view.forward.xyz + in.screen.x * view.right.xyz + in.screen.y * view.up.xyz;
        CloudSheet out;
        out.color = float4(cloud.rgb / cover, 1.0) * part;
        out.depth = 0.1 * length(ray) / distance;
        return out;
    }
    """
}
