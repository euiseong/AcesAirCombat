extension Shaders {
    /// Appended to `common`. Struct layouts must match CockpitMesh.swift, CockpitMount.swift and CockpitPass.swift.
    ///
    /// Everything happens in cockpit axes, metres from the pilot's eye. Daylight is the same as in AircraftShaders, so
    /// that the cockpit sits in the picture; what of the sky each corner sees was baked by CockpitBaker.
    static let cockpit = """
    struct CockpitVertex {
        packed_float3 position;
        uint color;                // sRGB, gloss in the top byte
        packed_float3 normal;
        uint tags;                 // part in the low 16 bits, kind above
        packed_float2 uv;
        float edge;
        float wear;
    };

    struct CockpitPart { float4 x; float4 y; float4 z; float4 last; };

    struct CockpitScene {
        float4x4 clip;             // cockpit to screen
        float4x4 shadow;           // cockpit to the sun's map
        float4x4 world;            // turns directions
        float4 eye;                // w: seconds
        float4 sun;                // w: what the night leaves of daylight
        float4 up;                 // the world's; w: how much of the sun comes in
        float4 flood;              // lamps; w: how many
        float4 glow;               // of luminous paint
        float4 lamps[4];
        float4 contacts[12];       // bearing, elevation, range, 0 nobody 1 foe 2 friend, +2 the target
    };

    constant uint kindMetal = 2, kindLeather = 3, kindRubber = 4, kindCloth = 5, kindWood = 6, kindLamp = 7;
    constant uint kindFace = 8, kindWindow = 9, kindDrum = 10, kindBall = 11, kindScope = 12, kindMirror = 13;

    static bool isPicture(uint kind) { return kind >= kindWindow && kind <= kindScope; }

    static float3 moved(float3 p, constant CockpitPart &part) {
        return float3(dot(part.x, float4(p, 1.0)), dot(part.y, float4(p, 1.0)), dot(part.z, float4(p, 1.0)));
    }

    struct CockpitVaryings {
        float4 position [[position]];
        float3 p;
        float3 rest;
        half3 n;
        half4 color;
        half4 sky;                 // the way most light comes from, and how much of it
        float2 uv;
        float edge;
        half wear;
        uint tags [[flat]];
    };

    static float3 placed(CockpitVertex v, constant CockpitPart *parts) {
        return isPicture(v.tags >> 16) ? float3(v.position) : moved(v.position, parts[v.tags & 0xFFFF]);
    }

    vertex CockpitVaryings cockpitVertex(uint id [[vertex_id]],
                                         device const CockpitVertex *vertices [[buffer(0)]],
                                         constant CockpitScene &scene [[buffer(1)]],
                                         constant CockpitPart *parts [[buffer(2)]],
                                         device const float4 *baked [[buffer(3)]]) {
        CockpitVertex v = vertices[id];
        CockpitVaryings out;
        out.rest = v.position;
        out.p = placed(v, parts);
        float3 n = v.normal;
        if (!isPicture(v.tags >> 16)) {
            constant CockpitPart &part = parts[v.tags & 0xFFFF];
            n = float3(dot(part.x.xyz, n), dot(part.y.xyz, n), dot(part.z.xyz, n));
        }
        out.n = half3(n);
        out.position = scene.clip * float4(out.p, 1.0);
        out.color = unpack_unorm4x8_srgb_to_half(v.color);
        out.sky = half4(baked[id]);
        out.uv = v.uv;
        out.edge = v.edge;
        out.wear = v.wear;
        out.tags = v.tags;
        return out;
    }

    // MARK: Light

    // The sky of `skyColor` and the land below, as one sees them in a dull mirror; without its costly curves.
    static half3 outside(half3 way, constant CockpitScene &scene, half blur) {
        half height = dot(way, half3(scene.up.xyz));
        half low = 1.0h + min(height, 0.0h), high = 1.0h - max(height, 0.0h);
        half3 ground = half3(0.115h, 0.135h, 0.105h) + 0.10h * low * low * low * low * low;
        half3 sky = mix(half3(0.038h, 0.145h, 0.45h), half3(0.50h, 0.68h, 0.86h), high * high * high);
        half glare = saturate(dot(way, half3(scene.sun.xyz)));
        glare *= glare; glare *= glare; glare *= glare;
        sky += half3(0.40h, 0.38h, 0.33h) * glare * glare * glare;
        return mix(ground, sky, smoothstep(-blur, blur, height));
    }

    // What a ray inside the cockpit meets: sky and ground, or a part of the cockpit.
    static half3 around(half3 way, half gloss, texturecube<half> surround, constant CockpitScene &scene) {
        constexpr sampler smooth(filter::linear, mip_filter::linear);
        half4 seen = surround.sample(smooth, float3(way), level((1.0h - gloss) * 4.5h));
        return outside(way, scene, mix(0.8h, 0.08h, gloss)) * (1.0h - seen.a) + seen.rgb * half(0.30 + 0.35 * scene.up.w);
    }

    static half sunlit(float3 p, half3 n, constant CockpitScene &scene, depth2d<float> map) {
        constexpr sampler test(filter::linear, address::clamp_to_edge, compare_func::less_equal);
        half slope = dot(n, half3(scene.sun.xyz));
        if (slope <= 0.0h) { return 0.0h; }
        // Lifting the point off its own surface keeps it from shading itself.
        float3 at = (scene.shadow * float4(p + float3(n) * (0.0065 - 0.004 * slope), 1.0)).xyz;
        // Nine soft taps side by side, so that no steps show along the edge.
        const float texel = 1.0 / 1024.0;
        half lit = 0.0h;
        for (int x = -1; x <= 1; x++) {
            for (int y = -1; y <= 1; y++) { lit += half((2 - abs(x)) * (2 - abs(y))) * map.sample_compare(test, at.xy + texel * float2(x, y), at.z); }
        }
        return lit * 0.0625h * slope;
    }

    // Lamps shining on the panel at night.
    static half3 lamplight(float3 p, half3 n, constant CockpitScene &scene) {
        half sum = 0.0h;
        for (int i = 0; i < int(scene.flood.w); i++) {
            float3 to = scene.lamps[i].xyz - p;
            float far = dot(to, to);
            sum += saturate(dot(n, half3(to * rsqrt(far))) * 0.8h + 0.2h) * half(0.10 / (far + 0.05));
        }
        return half3(scene.flood.rgb) * sum;
    }

    // Daylight from the sky that a corner sees, and light that has already been round the cockpit.
    static half3 ambient(half4 sky, half3 n, half open, constant CockpitScene &scene) {
        half3 from = normalize(sky.xyz + n * 0.01h);
        half3 skylight = mix(half3(0.10h, 0.105h, 0.09h), half3(0.30h, 0.39h, 0.52h), 0.5h + 0.5h * dot(from, half3(scene.up.xyz)));
        return skylight * open * 1.45h + half3(0.200h, 0.188h, 0.160h) * (half(0.50 + 0.80 * scene.up.w) * (0.40h + 0.60h * open));
    }

    // Direct sun where the cockpit is, under whatever clouds there are.
    static half3 sunHere(constant CockpitScene &scene, constant ViewConstants &back, texture2d<float> cloudShade) {
        float height = dot(scene.sun.xyz, scene.up.xyz);
        return half3(float3(1.22, 1.15, 1.02) * sunTint(height) * underClouds(cloudShade, float3(0.0), 0.0, back));
    }

    static float2 spread(float3 rest, half3 n) {
        half3 a = abs(n);
        return a.x > a.y && a.x > a.z ? rest.zy : a.y > a.z ? rest.xz : rest.xy;
    }

    // MARK: Pictures

    static float3 radarScreen(float2 at, float4 last, float3 tone, constant CockpitScene &scene) {
        float seconds = scene.eye.w;
        float px = max(fwidth(at.x), 1e-4);
        float light = 0.02;
        // Range lines and the middle line.
        for (int i = 1; i < 4; i++) { light += 0.10 * saturate(1.2 - abs(at.y - (-1.0 + 0.5 * float(i))) / px); }
        light += 0.10 * saturate(1.2 - abs(at.x) / px);
        float phase = fract(seconds * 0.55) * 2.0;
        float beam = phase < 1.0 ? phase * 1.8 - 0.9 : (2.0 - phase) * 1.8 - 0.9;
        float way = phase < 1.0 ? 1.0 : -1.0;
        float behind = (beam - at.x) * way;                 // how long ago the beam passed here
        light += 0.30 * exp(-abs(at.x - beam) * 40.0);
        light += behind > 0.0 ? 0.05 * exp(-behind * 4.0) : 0.0;
        for (int i = 0; i < 12; i++) {
            float4 other = scene.contacts[i];
            if (other.w < 0.5 || abs(other.x) > last.y || abs(other.y) > last.y || other.z > last.z) { continue; }
            float2 place = float2(other.x / last.y * 0.9, other.z / last.z * 1.8 - 0.9);
            float since = (beam - place.x) * way;
            if (since < 0.0) { since += 1.8 - 2.0 * place.x * way * 0.5; }
            float fade = 0.35 + 0.65 * exp(-since * 1.1);
            float2 d = abs(at - place);
            light += 1.1 * fade * smoothstep(0.055, 0.035, d.x) * smoothstep(0.030, 0.016, d.y);
            if (other.w > 2.5) {                             // the one he has locked
                float gate = smoothstep(0.012, 0.006, abs(d.x - 0.09)) * step(d.y, 0.085);
                light += 0.9 * gate;
            }
        }
        light *= 0.9 + 0.2 * hash(floor(at * 90.0) + floor(seconds * 24.0));
        return tone * light * (1.0 - smoothstep(0.90, 1.0, length(at)));
    }

    fragment half4 cockpitFragment(CockpitVaryings in [[stage_in]],
                                   constant CockpitScene &scene [[buffer(0)]],
                                   constant CockpitPart *parts [[buffer(1)]],
                                   constant ViewConstants &back [[buffer(2)]],
                                   texture2d<half> atlas [[texture(0)]],
                                   depth2d<float> shadow [[texture(1)]],
                                   texturecube<half> surround [[texture(2)]],
                                   texture2d<half> grain [[texture(3)]],
                                   texture2d<half> relief [[texture(4)]],
                                   texture2d<float> rear [[texture(5)]],
                                   texture2d<float> cloudShade [[texture(10)]]) {
        constexpr sampler print(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
        constexpr sampler tiled(filter::linear, mip_filter::linear, address::repeat, max_anisotropy(2));
        uint kind = in.tags >> 16;
        constant CockpitPart &part = parts[in.tags & 0xFFFF];
        half3 toEye = half3(normalize(scene.eye.xyz - in.p));
        half3 n = normalize(in.n);
        half gloss = in.color.a, metal = 0.0h, mark = 0.0h, light = 1.0h;
        half3 base = in.color.rgb, shine = half3(0.0h);

        if (kind < kindFace) {
            float2 flat = spread(in.rest, n);
            half4 blotch = grain.sample(tiled, flat / 0.37), fine = grain.sample(tiled, flat / 0.062);
            half2 bump = half2(0.0h);
            if (kind <= 1) {
                // Rubbed through along the edges, here a hair wide and there not at all.
                float width = in.wear * 0.0030h * saturate(blotch.r * 1.3h + fine.r * 1.1h - 0.95h);
                // At least a pixel wide and fainter instead, or the line breaks into dashes. A face that is all edge stays bare.
                float pixel = fwidth(in.edge), wide = max(width, pixel);
                half bare = half(saturate((wide + 1e-5 - max(in.edge, 0.0)) / (max(pixel, width * 0.25) + 1e-5)) * (pixel > 1e-6 ? saturate(2.0 * width / pixel) : 1.0));
                base *= 0.90h + 0.12h * blotch.r + 0.08h * fine.r;
                base = mix(base, base * 1.35h + 0.012h, 0.35h * in.wear * smoothstep(0.60h, 0.80h, blotch.g));   // scuffs
                if (kind == 1) { bump = (relief.sample(tiled, flat / 0.030).rg - 0.5h) * 1.1h; base *= 0.8h + 0.4h * fine.b; }
                // Dirt gathers where little light gets in and nobody wipes.
                base *= mix(half3(1.0h), half3(0.72h, 0.66h, 0.58h), smoothstep(0.42h, 0.10h, in.sky.w) * (0.3h + 0.6h * blotch.a));
                metal = bare;
                base = mix(base, half3(0.36h, 0.35h, 0.33h), bare);
                gloss = mix(gloss * (0.8h + 0.4h * blotch.g), 0.55h, bare);
            } else if (kind == kindMetal) {
                metal = 1.0h;
                base *= 0.80h + 0.30h * blotch.r;
                gloss *= 0.80h + 0.35h * fine.r;
            } else if (kind == kindLeather) {
                bump = (relief.sample(tiled, flat / 0.050).ba - 0.5h) * 1.3h;
                base *= 0.62h + 0.55h * blotch.r + 0.25h * (fine.a - 0.5h);
                base = mix(base, base * 1.7h + 0.01h, smoothstep(0.62h, 0.85h, blotch.g) * 0.5h);                // worn pale
                gloss *= 0.75h + 0.5h * blotch.g;
            } else if (kind == kindRubber) {
                base *= 0.85h + 0.3h * blotch.r;
            } else if (kind == kindCloth) {
                float2 yarn = flat / 0.0011;
                float width = max(fwidth(yarn.x), fwidth(yarn.y));
                half weave = width < 0.6 ? half(sin(yarn.x * 6.2832) * sin(yarn.y * 6.2832) * (1.0 - smoothstep(0.25, 0.6, width))) : 0.0h;
                base *= (0.80h + 0.35h * blotch.r) * (1.0h + 0.30h * weave);
            } else if (kind == kindWood) {
                base *= 0.70h + 0.5h * grain.sample(tiled, flat * float2(1.0, 0.08) / 0.05).r;
            } else {
                half facing = saturate(dot(n, toEye));
                shine = base * half(part.last.x) * (1.5h + 1.5h * facing * facing);
                base *= 0.30h;
            }
            if (kind == 1 || kind == kindLeather) {
                half3 side = normalize(cross(abs(n.y) < 0.9h ? half3(0, 1, 0) : half3(1, 0, 0), n));
                n = normalize(n + side * bump.x + cross(n, side) * bump.y);
            }
        } else if (kind == kindMirror) {
            // Curved glass takes in more: its normal was bent when it was built.
            float3 way = (scene.world * float4(float3(reflect(-toEye, n)), 0.0)).xyz;
            float3 seen = rearSample(rear, back, way) * 0.86;
            return half4(half3(seen + 0.012 * scene.sun.w), 1.0h);
        } else if (kind == kindScope) {
            shine = half3(radarScreen(in.uv, part.last, part.x.rgb, scene));
            base = half3(0.010h, 0.016h, 0.012h);
        } else {
            float2 at = in.uv, dx, dy;
            if (kind == kindFace) {
                dx = dfdx(at); dy = dfdy(at);
            } else if (kind == kindBall) {
                // Where the line of sight meets the globe that bulges through the opening.
                float3 look = normalize(scene.eye.xyz - in.p);
                float3 p = float3(dot(part.x, float4(in.p, 1.0)), dot(part.y, float4(in.p, 1.0)), dot(part.z, float4(in.p, 1.0)));
                float3 d = normalize(float3(dot(part.x.xyz, look), dot(part.y.xyz, look), dot(part.z.xyz, look)));
                float b = dot(p, d);
                float3 hit = normalize(p + d * (-b + sqrt(max(b * b - dot(p, p) + 1.0, 0.0))));
                float2 place = float2(atan2(hit.x, hit.z), asin(clamp(hit.y, -1.0, 1.0))) * 57.29578;
                at = part.last.xy + place * part.last.zw;
                float2 step = float2(length(fwidth(in.uv)) * 45.0) * abs(part.last.zw);
                dx = float2(step.x, 0.0); dy = float2(0.0, step.y);
                light = 1.0 - 0.55 * smoothstep(0.75, 1.0, length(in.uv));
            } else {
                at = float2(dot(part.x.xyw, float3(in.uv, 1.0)), dot(part.y.xyw, float3(in.uv, 1.0)));
                dx = dfdx(at); dy = dfdy(at);
                at = clamp(at, part.last.xy, part.last.zw);
                if (kind == kindDrum) {
                    float bend = in.uv.y / part.z.x;
                    light = 0.25 + 0.75 * sqrt(max(1.0 - 0.95 * bend * bend, 0.0));
                }
            }
            base = atlas.sample(print, at, gradient2d(dx, dy)).rgb;
            mark = 1.0h;
        }

        // Daylight, as in AircraftShaders.
        if (dot(n, toEye) < 0.0h && kind != kindScope) { n = -n; }
        half facing = saturate(dot(n, toEye)), open = in.sky.w * light;
        half lit = sunlit(in.p, n, scene, shadow) * light;
        half3 sunlight = sunHere(scene, back, cloudShade);
        half3 soft = ambient(in.sky, n, open, scene) * light;
        half3 color = base * (sunlight * lit + soft) * (1.0h - 0.70h * metal);

        half3 tint = mix(half3(0.04h), base, metal);
        half away = 1.0h - facing, far = away * away;
        half3 fresnel = tint + (1.0h - tint) * (far * far * away * (0.10h + 0.60h * gloss) * smoothstep(0.0h, 0.3h, open + 0.1h));
        // Dull surfaces mirror nothing in particular.
        half polish = smoothstep(0.30h, 0.42h, gloss + metal);
        half3 mirrored = polish > 0.0h ? mix(soft, around(reflect(-toEye, n), gloss, surround, scene), polish) : soft;
        color += mirrored * fresnel * (mix(0.30h, 1.0h, gloss) * mix(0.55h, 1.0h, saturate(open * 2.0h)));
        if (lit > 0.0h) {
            float power = exp2(2.0 + 7.5 * gloss);
            float glint = pow(saturate(dot(normalize(scene.sun.xyz + float3(toEye)), float3(n))), power) * (power + 6.0) / 26.0;
            color += sunlight * fresnel * half(min(glint, 10.0)) * lit * gloss;
        }
        color *= half(scene.sun.w);

        // Lamps and luminous paint.
        if (scene.flood.w > 0.5) {
            color += (base + tint * 0.3h) * lamplight(in.p, n, scene) * ((0.35h + 0.65h * saturate(open * 2.5h)) * light);
            half bright = dot(base, half3(0.35h, 0.45h, 0.20h));
            half3 hue = base / max(max(base.r, base.g), max(base.b, 0.02h));
            // Only what was never touched is luminous: the ink of dials, and their hands.
            half isInk = in.wear > 0.0h ? 0.0h : mark > 0.5h ? smoothstep(0.03h, 0.45h, bright) : kind == 0 ? smoothstep(0.25h, 0.5h, bright) : 0.0h;
            color += half3(scene.glow.rgb) * hue * (isInk * 0.75h * light);
        }
        return half4(min(color + shine, 30.0h), 1.0h);
    }

    // Words painted on a surface: lit like it, but only where there is paint.
    fragment half4 cockpitWordFragment(CockpitVaryings in [[stage_in]],
                                       constant CockpitScene &scene [[buffer(0)]],
                                       constant ViewConstants &back [[buffer(2)]],
                                       texture2d<half> atlas [[texture(0)]],
                                       depth2d<float> shadow [[texture(1)]],
                                       texture2d<float> cloudShade [[texture(10)]]) {
        constexpr sampler print(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
        half cover = atlas.sample(print, in.uv).a;
        half3 n = normalize(in.n), base = in.color.rgb;
        half3 color = base * (sunHere(scene, back, cloudShade) * sunlit(in.p, n, scene, shadow) + ambient(in.sky, n, in.sky.w, scene)) * half(scene.sun.w);
        if (scene.flood.w > 0.5) {
            color += base * lamplight(in.p, n, scene);
            color += half3(scene.glow.rgb) * (smoothstep(0.1h, 0.5h, dot(base, half3(0.35h, 0.45h, 0.20h))) * 0.30h);
        }
        return half4(color * cover, cover);
    }

    // MARK: Glass

    fragment half4 cockpitGlassFragment(CockpitVaryings in [[stage_in]],
                                        constant CockpitScene &scene [[buffer(0)]],
                                        depth2d<float> shadow [[texture(1)]],
                                        texturecube<half> surround [[texture(2)]],
                                        texture2d<half> grain [[texture(3)]]) {
        constexpr sampler tiled(filter::linear, mip_filter::linear, address::repeat);
        half3 toEye = half3(normalize(scene.eye.xyz - in.p));
        half3 n = normalize(in.n);
        if (dot(n, toEye) < 0.0h) { n = -n; }
        half slant = 1.0h - saturate(dot(n, toEye)), away = slant * slant;
        away *= away * slant;
        bool isDial = (in.tags >> 16) == kindFace;
        half3 back = reflect(-toEye, n), mirrored = isDial ? around(back, 1.0h, surround, scene) : outside(back, scene, 0.08h) * 0.5h;
        if (isDial) {            // the glass of a dial
            half share = 0.045h + 0.85h * away;
            half3 color = mirrored * share;
            float toSun = dot(float3(back), scene.sun.xyz);
            if (toSun > 0.98) { color += half(pow(saturate(toSun), 700.0) * 2.5) * sunlit(in.p, n, scene, shadow); }
            color += 0.006h * grain.sample(tiled, in.p.xy / 0.11).g;
            return half4(color * half(scene.sun.w), share);
        }
        half share = 0.030h + 0.70h * away;
        half3 color = mirrored * share;
        // Fine scratches and dust light up toward the sun.
        float toward = saturate(dot(-float3(toEye), scene.sun.xyz));
        if (toward > 0.3) {
            half dust = grain.sample(tiled, spread(in.p, n) / 0.23).g;
            color += half3(1.0h, 0.95h, 0.85h) * half(0.05 * pow(toward, 5.0) + 0.16 * pow(toward, 40.0)) * (0.5h + dust);
        }
        half3 tint = in.color.rgb;
        half loss = 1.0h - min(tint.r, min(tint.g, tint.b));
        color += (tint - (1.0h - loss)) * 0.45h;
        return half4(max(color, 0.0h) * half(scene.sun.w), saturate(share + loss));
    }

    // MARK: Gunsight

    struct Reflector {
        float4 origin;             // middle of the glass; w: 1 round, 0 square corners
        float4 right;              // w: half width
        float4 up;                 // w: half height
        float4 color;              // w: how far the light spreads round a line, mil
        float4 layer;              // x: 1 for the dark round the marks, 0 for their light
    };

    struct SightMark {
        float2 a;                  // mil from the line of the guns
        float2 b;
        float4 look;               // kind, half width, start and length of an arc
    };

    struct SightVaryings {
        float4 position [[position]];
        float2 mil [[center_no_perspective]];
        float2 glass;
        uint mark [[flat]];
    };

    // Each mark is a patch on the reflector, cut where the eye sees that part of the endless distance through it.
    vertex SightVaryings sightVertex(uint id [[vertex_id]], uint which [[instance_id]],
                                     constant CockpitScene &scene [[buffer(1)]],
                                     constant SightMark *marks [[buffer(2)]],
                                     constant Reflector &reflector [[buffer(3)]]) {
        SightMark mark = marks[which];
        float reach = mark.look.y + 3.2 * reflector.color.w;
        float2 low = min(mark.a, mark.b) - reach, high = max(mark.a, mark.b) + reach;
        if (mark.look.x > 0.5) { low = mark.a - mark.b - reach; high = mark.a + mark.b + reach; }
        float2 corner = float2(id == 1 || id == 2 || id == 4 ? 1.0 : 0.0, id == 2 || id == 4 || id == 5 ? 1.0 : 0.0);
        SightVaryings out;
        out.mil = mix(low, high, corner);
        out.mark = which;
        float3 way = float3(out.mil * 0.001, -1.0);
        float3 normal = cross(reflector.right.xyz, reflector.up.xyz);
        float along = dot(way, normal);
        float t = dot(reflector.origin.xyz - scene.eye.xyz, normal) / along;
        float3 p = scene.eye.xyz + way * t;
        out.glass = float2(dot(p - reflector.origin.xyz, reflector.right.xyz) / reflector.right.w,
                           dot(p - reflector.origin.xyz, reflector.up.xyz) / reflector.up.w);
        out.position = scene.clip * float4(p, 1.0);
        if (t <= 0.0 || abs(along) < 1e-4) { out.position = float4(0.0, 0.0, -1.0, 1.0); }
        return out;
    }

    fragment float4 sightFragment(SightVaryings in [[stage_in]],
                                  constant CockpitScene &scene [[buffer(0)]],
                                  constant SightMark *marks [[buffer(1)]],
                                  constant Reflector &reflector [[buffer(2)]]) {
        SightMark mark = marks[in.mark];
        float2 d = in.mil - mark.a;
        float away;
        if (mark.look.x < 0.5) {                       // a line, or a dot when both ends agree
            float2 line = mark.b - mark.a;
            float t = dot(line, line) > 1e-6 ? saturate(dot(d, line) / dot(line, line)) : 0.0;
            away = length(d - line * t) - mark.look.y;
        } else if (mark.look.x < 1.5) {                // a ring or a piece of one
            away = abs(length(d) - mark.b.x) - mark.look.y;
            if (mark.look.w < 6.28) {
                float angle = fract((atan2(d.x, d.y) - mark.look.z) / 6.2831853) * 6.2831853;
                if (angle > mark.look.w) {
                    float2 from = float2(sin(mark.look.z), cos(mark.look.z)) * mark.b.x;
                    float end = mark.look.z + mark.look.w;
                    float2 to = float2(sin(end), cos(end)) * mark.b.x;
                    away = min(length(d - from), length(d - to)) - mark.look.y;
                }
            }
        } else {                                       // a diamond
            float2 q = abs(d) / mark.b;
            away = (q.x + q.y - 1.0) * mark.b.x * mark.b.y / length(mark.b);
        }
        float px = max(length(float2(dfdx(in.mil.x), dfdy(in.mil.y))) * 0.7, 1e-4);
        float core = saturate(0.5 - away / px);
        float halo = exp(-max(away, 0.0) / reflector.color.w) * 0.22;
        float edge = reflector.origin.w > 0.5 ? length(in.glass) : max(abs(in.glass.x), abs(in.glass.y));
        float seen = 1.0 - smoothstep(0.96, 1.0, edge);
        // Against white cloud the light alone would not show, so it is a little darker close round the marks.
        if (reflector.layer.x > 0.5) { return float4(0.0, 0.0, 0.0, 0.62 * seen * (1.0 - smoothstep(0.8, 3.4, away)) * scene.sun.w); }
        // Turned down at night so that it does not blind.
        float level = (core + halo) * seen * mix(0.45, 1.0, scene.sun.w);
        return float4(saturate(reflector.color.rgb * level + core * seen * 0.05), core * seen);
    }

    // MARK: Shadow, and light baked once

    vertex float4 cockpitShadowVertex(uint id [[vertex_id]],
                                      device const CockpitVertex *vertices [[buffer(0)]],
                                      constant CockpitScene &scene [[buffer(1)]],
                                      constant CockpitPart *parts [[buffer(2)]]) {
        CockpitVertex v = vertices[id];
        float4 at = scene.shadow * float4(placed(v, parts), 1.0);
        return float4(at.x * 2.0 - 1.0, 1.0 - at.y * 2.0, at.z, 1.0);
    }

    struct Outline {
        float4 position [[position]];
        uint slice [[render_target_array_index]];
    };

    vertex Outline occluderVertex(uint id [[vertex_id]], uint which [[instance_id]],
                                  device const CockpitVertex *vertices [[buffer(0)]],
                                  constant float4x4 *looks [[buffer(1)]]) {
        Outline out;
        out.position = looks[which] * float4(float3(vertices[id].position), 1.0);
        out.slice = which;
        return out;
    }

    struct Seen {
        float4 position [[position]];
        float3 color;
        uint slice [[render_target_array_index]];
    };

    // The cockpit as its own mirrors and glasses see it.
    vertex Seen surroundVertex(uint id [[vertex_id]], uint which [[instance_id]],
                               device const CockpitVertex *vertices [[buffer(0)]],
                               constant float4x4 *looks [[buffer(1)]],
                               device const float4 *baked [[buffer(2)]]) {
        CockpitVertex v = vertices[id];
        Seen out;
        out.position = looks[which] * float4(float3(v.position), 1.0);
        bool isPrint = (v.tags >> 16) >= kindFace;
        out.color = (isPrint ? float3(0.02) : unpack_unorm4x8_srgb_to_float(v.color).rgb) * (0.25 + 1.5 * baked[id].w);
        out.slice = which;
        return out;
    }

    fragment float4 surroundFragment(Seen in [[stage_in]]) { return float4(in.color, 1.0); }

    struct Gathering {
        uint vertices;
        uint looks;
        uint isFirst;
        uint isLast;
    };

    // Adds up, for each corner, how much of the sky it sees in the directions of one batch.
    kernel void gatherSky(uint id [[thread_position_in_grid]],
                          device const CockpitVertex *vertices [[buffer(0)]],
                          constant float4x4 *looks [[buffer(1)]],
                          constant float4 *ways [[buffer(2)]],
                          constant Gathering &gathering [[buffer(3)]],
                          device float4 *baked [[buffer(4)]],
                          depth2d_array<float> depths [[texture(0)]]) {
        constexpr sampler test(filter::linear, address::clamp_to_edge, compare_func::less_equal);
        CockpitVertex v = vertices[id];
        float3 n = v.normal, p = float3(v.position) + n * 0.006;
        float4 sum = gathering.isFirst ? float4(0.0) : baked[id];
        for (uint i = 0; i < gathering.looks; i++) {
            float facing = dot(n, ways[i].xyz);
            if (facing <= 0.0) { continue; }
            float4 at = looks[i] * float4(p, 1.0);
            float open = depths.sample_compare(test, float2(at.x, -at.y) * 0.5 + 0.5, i, at.z);
            sum += float4(ways[i].xyz * open, open) * facing * ways[i].w;
        }
        if (gathering.isLast) { sum = float4(length(sum.xyz) > 1e-5 ? normalize(sum.xyz) : n, saturate(sum.w)); }
        baked[id] = sum;
    }
    """
}
