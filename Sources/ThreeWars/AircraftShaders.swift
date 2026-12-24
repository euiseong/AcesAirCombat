extension Shaders {
    /// Appended to `common`. Struct layouts must match AircraftPass.swift and AirframeMesh.swift.
    static let aircraft = """
    struct AirframeVertex {
        packed_float3 position;    // body axes, metres
        uint color;                // sRGB, gloss in the top byte
        packed_float3 normal;
        float skin;                // 1 on painted skin; other layers use it as a tag
        packed_float2 panel;       // whole numbers are panel lines; x is the hinge of a moving part
    };

    struct Placement {
        float4 right;              // body axes in world space, times the scale; w: offset from the camera
        float4 up;
        float4 back;
        float4 state;              // strength of the propeller disc, boost, gear, flaps
        float4 extra;              // m added along the normal, blade angle, flicker seed, propeller blur
    };

    struct Hinge {
        float4 pivot;              // w: angle, radians
        float4 axis;               // w: 0 gear, 1 flaps, 2 propeller, 3 fixed
    };

    struct Mark {
        float4 center;             // w: kind
        float4 u;                  // divided by the squared half extent, so dot() gives -1...1
        float4 v;
        float4 axis;               // outward; w: reach either side of the plane, metres
        float4 color;
    };

    struct Livery {
        float4 upper;
        float4 second;
        float4 third;
        float4 under;
        float4 rule;               // pattern, normal.y where the under color starts, pattern size, number of marks
        Mark marks[12];
    };

    struct SkinVertex {
        float4 position [[position]];
        float3 body;
        // Wing edges far away are slivers whose pixel centers lie outside the triangle. Reading these at the
        // centroid keeps them from being extrapolated, which shows up as black and white sparks.
        float3 normal [[centroid_perspective]];   // body axes
        float3 world [[centroid_perspective]];    // the same normal in world axes
        half4 color [[centroid_perspective]];
        float3 offset;             // from the camera
        float2 panel;
        float skin;
    };

    static SkinVertex placeOnScreen(float3 p, float3 n, AirframeVertex v, constant Placement &at, constant ViewConstants &view) {
        SkinVertex out;
        float3 world = at.right.xyz * n.x + at.up.xyz * n.y + at.back.xyz * n.z;
        p += n * at.extra.x;
        out.offset = at.right.xyz * p.x + at.up.xyz * p.y + at.back.xyz * p.z + float3(at.right.w, at.up.w, at.back.w);
        out.position = view.viewProjection * float4(out.offset, 1.0);
        out.body = p;
        out.normal = n;
        out.world = normalize(world);
        out.color = half4(unpack_unorm4x8_srgb_to_float(v.color));
        out.panel = v.panel;
        out.skin = v.skin;
        return out;
    }

    vertex SkinVertex airframeVertex(uint id [[vertex_id]], uint which [[instance_id]],
                                     device const AirframeVertex *vertices [[buffer(0)]],
                                     constant ViewConstants &view [[buffer(1)]],
                                     constant Placement *placements [[buffer(2)]]) {
        AirframeVertex v = vertices[id];
        return placeOnScreen(v.position, v.normal, v, placements[which], view);
    }

    static float3 turn(float3 p, float3 axis, float angle) {
        float c = cos(angle), s = sin(angle);
        return p * c + cross(axis, p) * s + axis * dot(axis, p) * (1.0 - c);
    }

    vertex SkinVertex hingedVertex(uint id [[vertex_id]], uint which [[instance_id]],
                                   device const AirframeVertex *vertices [[buffer(0)]],
                                   constant ViewConstants &view [[buffer(1)]],
                                   constant Placement *placements [[buffer(2)]],
                                   constant Hinge *hinges [[buffer(3)]]) {
        AirframeVertex v = vertices[id];
        constant Placement &at = placements[which];
        Hinge hinge = hinges[uint(v.panel.x + 0.5)];
        float angle = 0.0;
        bool visible = true;
        if (hinge.axis.w < 0.5) {
            angle = hinge.pivot.w * (1.0 - at.state.z);
            visible = at.state.z > 0.01;
        } else if (hinge.axis.w < 1.5) {
            angle = hinge.pivot.w * at.state.w;
            visible = at.state.w > 0.01;
        } else if (hinge.axis.w < 2.5) {
            angle = at.extra.y;
            visible = at.extra.w < 0.5;
        }
        float3 p = turn(float3(v.position) - hinge.pivot.xyz, hinge.axis.xyz, angle) + hinge.pivot.xyz;
        float3 n = turn(v.normal, hinge.axis.xyz, angle);
        v.panel = float2(0.5);
        SkinVertex out = placeOnScreen(p, n, v, at, view);
        out.skin = 0.0;
        if (!visible) { out.position = float4(0.0, 0.0, -1.0, 1.0); }   // all corners alike: nothing to fill
        return out;
    }

    // MARK: Light

    static float3 surroundings(float3 ray, float3 sun, float blur) {
        float3 ground = float3(0.115, 0.135, 0.105) + 0.10 * exp(ray.y * 6.0);
        float3 sky = skyColor(float3(ray.x, max(ray.y, 0.02), ray.z), sun);
        return mix(ground, sky, smoothstep(-blur, blur, ray.y));
    }

    static float3 shade(float3 base, float gloss, float3 n, float3 offset, float3 sun) {
        float3 toEye = -normalize(offset);
        float facing = saturate(dot(n, toEye));
        float metal = smoothstep(0.62, 0.80, gloss);
        float3 mirror = reflect(-toEye, n);

        float3 sunlight = float3(1.02, 0.97, 0.88);
        float3 skylight = mix(float3(0.10, 0.105, 0.09), float3(0.30, 0.39, 0.52), 0.5 + 0.5 * n.y);
        float lit = saturate(dot(n, sun));
        float3 color = base * (sunlight * lit + skylight) * (1.0 - 0.72 * metal);

        float3 around = surroundings(mirror, sun, mix(0.75, 0.10, gloss));
        // Rolled aluminium scatters the whole sky, so it looks grayer than a mirror would.
        around = mix(around, float3(dot(around, float3(0.33))), 0.45 * metal);
        float3 tint = mix(float3(0.04), base, metal);
        float3 fresnel = tint + (1.0 - tint) * pow(1.0 - facing, 5.0) * (0.15 + 0.55 * gloss);
        color += around * fresnel * mix(0.35, 1.0, gloss);

        float power = exp2(2.0 + 7.5 * gloss);
        float glint = pow(saturate(dot(normalize(sun + toEye), n)), power) * (power + 6.0) / 26.0;
        color += sunlight * fresnel * min(glint, 12.0) * lit * gloss;
        return color;
    }

    // MARK: Paint

    // `metres` is the size of a pixel. A pattern finer than that would shimmer, so it gives way to its average.
    static float3 liveryPaint(constant Livery &livery, float3 p, float3 n, float metres) {
        int pattern = int(livery.rule.x + 0.5);
        float edge = livery.rule.y, scale = livery.rule.z;
        float blend = smoothstep(0.15, 0.60, metres / scale);
        if (pattern == 0) { return livery.upper.rgb; }

        float2 place = (p.xz + p.y * float2(0.8, 0.55)) / scale;
        float wander = valueNoise(place * 1.3 + 40.0) - 0.5;
        float soft = max(fwidth(n.y), 0.05);
        if (pattern == 1) {
            return mix(livery.under.rgb, livery.upper.rgb, smoothstep(-soft, soft, n.y - edge + 0.18 * wander));
        }
        if (pattern == 2) {
            float3 color = mix(livery.second.rgb, livery.upper.rgb, smoothstep(0.25, 0.62, n.y));
            return mix(livery.under.rgb, color, smoothstep(edge - 0.14, edge + 0.14, n.y));
        }
        if (pattern == 3) {
            float zigzag = abs(fract(p.x * 0.31 + 0.2) - 0.5) * 2.6 + abs(fract(p.x * 0.17 + 0.6) - 0.5) * 2.0;
            float stripe = abs(fract((p.z + zigzag) / (scale * 2.0)) - 0.5) * 2.0;
            float width = max(fwidth(stripe), 0.01);
            float3 top = mix(livery.upper.rgb, livery.second.rgb, smoothstep(0.5 - width, 0.5 + width, stripe));
            float spots = valueNoise(place * 10.0) * 0.65 + valueNoise(place * 21.0 + 9.0) * 0.35;
            float cover = smoothstep(0.50, 0.66, spots + 0.30 * n.y + 0.02);
            cover = mix(cover, smoothstep(0.26, 0.92, 0.52 + 0.30 * n.y), smoothstep(0.03, 0.12, metres / scale));
            top = mix(top, 0.5 * (livery.upper.rgb + livery.second.rgb), blend);
            float3 side = mix(livery.under.rgb, livery.third.rgb, 0.75 * cover * smoothstep(-0.35, 0.05, n.y));
            return mix(side, top, smoothstep(0.38, 0.52, n.y + 0.12 * wander));
        }
        place += 7.4;   // a stretch of the noise that suits these wings, picked by eye
        float broad = valueNoise(place) * 0.72 + valueNoise(place * 2.3 + 11.0) * 0.28;
        float other = valueNoise(place * 1.1 + 23.0) * 0.72 + valueNoise(place * 2.5 + 61.0) * 0.28;
        float w1 = max(fwidth(broad), 0.012), w2 = max(fwidth(other), 0.012);
        float3 color = mix(livery.upper.rgb, livery.second.rgb, smoothstep(0.50 - w1, 0.50 + w1, broad));
        color = mix(color, livery.third.rgb, smoothstep(0.60 - w2, 0.60 + w2, other));
        color = mix(color, mix(0.5 * (livery.upper.rgb + livery.second.rgb), livery.third.rgb, 0.28), blend);
        return mix(livery.under.rgb, color, smoothstep(-soft, soft, n.y - edge + 0.30 * wander));
    }

    // MARK: Markings

    // Distance to a five-pointed star of radius r, point up; negative inside.
    static float starDistance(float2 p, float r) {
        const float2 k1 = float2(0.809016994375, -0.587785252292);
        const float2 k2 = float2(-k1.x, k1.y);
        p.x = abs(p.x);
        p -= 2.0 * max(dot(k1, p), 0.0) * k1;
        p -= 2.0 * max(dot(k2, p), 0.0) * k2;
        p.x = abs(p.x);
        p.y -= r;
        float2 ba = 0.381966 * float2(-k1.y, k1.x) - float2(0.0, 1.0);
        float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
        return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
    }

    static float boxDistance(float2 p, float2 half_) {
        float2 d = abs(p) - half_;
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
    }

    // Lays `ink` over what is there wherever `distance` is negative. `px` is one pixel in the same unit.
    static void lay(thread float4 &under, float3 ink, float distance, float px) {
        float cover = saturate(0.5 - distance / px);
        under = float4(mix(under.rgb, ink, cover), max(under.a, cover));
    }

    static float4 markInk(int kind, float2 p, float px) {
        const float3 white = float3(0.78, 0.78, 0.76), blue = float3(0.012, 0.028, 0.095), red = float3(0.44, 0.022, 0.022);
        const float3 yellow = float3(0.80, 0.52, 0.04), black = float3(0.010);
        float4 ink = float4(0.0);
        float disc = length(p) - 1.0;
        if (kind == 1 || kind == 2) {
            float bar = boxDistance(float2(abs(p.x) - 1.44, p.y - 0.059), float2(0.56, 0.25));
            ink.rgb = blue;
            lay(ink, blue, min(disc, bar - 0.125), px);
            lay(ink, white, max(bar, -disc), px);
            if (kind == 2) {
                float stripe = boxDistance(float2(abs(p.x) - 1.44, p.y - 0.059), float2(0.56, 0.084));
                lay(ink, red, max(stripe, -disc), px);
            }
            lay(ink, white, starDistance(p, 1.0), px);
        } else if (kind == 3) {
            float2 q = abs(p);
            ink.rgb = white;
            lay(ink, white, min(boxDistance(q, float2(1.0, 0.36)), boxDistance(q, float2(0.36, 1.0))), px);
            lay(ink, black, min(boxDistance(q, float2(1.0, 0.21)), boxDistance(q, float2(0.21, 1.0))), px);
        } else if (kind == 4) {
            ink.rgb = red;
            lay(ink, red, disc, px);
        } else if (kind == 5) {
            ink.rgb = white;
            lay(ink, white, disc, px);
            lay(ink, red, disc + 0.12, px);
        } else if (kind == 6) {
            float star = starDistance(p, 1.0);
            ink.rgb = red;
            lay(ink, red, star, px);
            lay(ink, white, star + 0.03, px);
            lay(ink, red, star + 0.085, px);
        } else if (kind == 7) {
            ink.rgb = blue;
            lay(ink, float3(0.02, 0.07, 0.30), disc, px);
            lay(ink, white, disc + 0.13, px);
            lay(ink, red, disc + 0.17, px);
            lay(ink, white, disc + 0.28, px);
            lay(ink, red, starDistance(p, 0.70), px);
        } else if (kind == 8) {
            float star = starDistance(p, 1.0);
            float bar = boxDistance(float2(abs(p.x) - 1.10, p.y - 0.06), float2(0.62, 0.23));
            ink.rgb = yellow;
            lay(ink, yellow, min(star, bar), px);
            lay(ink, red, min(star, bar) + 0.075, px);
        } else if (kind == 9) {
            float bar = boxDistance(float2(abs(p.x) - 1.36, p.y), float2(0.56, 0.30));
            ink.rgb = yellow;
            lay(ink, yellow, min(disc, bar), px);
            lay(ink, red, min(disc, max(bar, -disc)) + 0.075, px);
            lay(ink, yellow, starDistance(p, 0.74), px);
        }
        return ink;
    }

    // MARK: Fragments

    static float3 skinColor(SkinVertex in, constant ViewConstants &view, constant Livery &livery) {
        float3 n = normalize(in.normal);
        float3 base = float3(in.color.rgb);
        float gloss = in.color.a;
        float metres = max(length(fwidth(in.body)) * 0.7, 1e-5);   // covered by one pixel

        // Derivatives must be taken outside the branch.
        float2 cellWidth = max(fwidth(in.panel), 1e-5);
        float3 paint = liveryPaint(livery, in.body, n, metres);
        if (in.skin > 0.5) {
            base = paint;
            float2 toLine = abs(fract(in.panel - 0.5) - 0.5) / cellWidth;
            float halfWidth = 0.0055 / metres;
            float2 cover = saturate(halfWidth + 0.5 - toLine) * saturate(halfWidth * 2.0);
            float line = max(cover.x, cover.y);
            float tone = hash(floor(in.panel) + (in.body.x > 0.0 ? 5.0 : 71.0));
            float metal = smoothstep(0.62, 0.80, gloss);
            base *= mix(0.96 + 0.08 * tone, 0.90 + 0.12 * tone, metal);
            gloss -= metal * 0.04 * tone;
            base *= 1.0 - line * mix(0.42, 0.60, metal);

            int count = int(livery.rule.w + 0.5);
            for (int i = 0; i < count; i++) {
                constant Mark &mark = livery.marks[i];
                float3 d = in.body - mark.center.xyz;
                float2 at = float2(dot(d, mark.u.xyz), dot(d, mark.v.xyz));
                int kind = int(mark.center.w + 0.5);
                float reach = kind == 0 ? 1.0 : 2.2;
                if (abs(at.x) > reach || abs(at.y) > 1.1 || dot(n, mark.axis.xyz) < 0.3
                    || abs(dot(d, mark.axis.xyz)) > mark.axis.w) { continue; }
                float px = metres * length(mark.v.xyz);
                float4 ink = kind == 0 ? float4(mark.color.rgb, abs(at.y) < 1.0 ? 1.0 : 0.0) : markInk(kind, at, px);
                if (kind != 0) { ink.a *= 1.0 - smoothstep(0.7, 1.8, px); }   // gone once it is a pixel or two
                base = mix(base, ink.rgb, ink.a);
                gloss = mix(gloss, kind == 0 ? mark.color.a : min(gloss, 0.3), ink.a);
            }
        }
        float3 color = shade(base, gloss, normalize(in.world), in.offset, view.sun.xyz);
        return saturate(applyHaze(color, in.offset, view));
    }

    fragment float4 airframeFragment(SkinVertex in [[stage_in]],
                                     constant ViewConstants &view [[buffer(0)]],
                                     constant Livery &livery [[buffer(1)]]) {
        return float4(skinColor(in, view, livery), 1.0);
    }

    // The cockpit of the aircraft the camera sits in, seen from above. Body axes, metres.
    struct Opening {
        float front;
        float back;
        float floor_;              // skin above this belongs to the lid that is cut out, below it to what lies inside
        float hullFront;
        float halfWidth[16];       // from front to back
        packed_float3 hull[16];    // from the nose to half a metre behind the opening: middle, half height, half width
        packed_float3 camera;

        /// Metres from the edge of the opening, positive within; the corners are rounded.
        float within(float3 body) constant {
            float along = saturate((body.z - front) / (back - front)) * 15.0;
            int cell = min(int(along), 14);
            float side = mix(halfWidth[cell], halfWidth[cell + 1], along - float(cell));
            constexpr float corner = 0.08;
            float2 toEdge = float2(side - abs(body.x), min(body.z - front, back - body.z));
            return corner - length(max(corner - toEdge, 0.0));
        }

        /// 1 on the skin of the fuselage, less inside. Large ahead of the nose and behind the part that is known.
        float fuselage(float3 body) constant {
            float along = (body.z - hullFront) / (back + 0.5 - hullFront) * 15.0;
            if (along < 0.0 || along > 15.0) { return 9.0; }
            int cell = min(int(along), 14);
            float3 at = mix(float3(hull[cell]), float3(hull[cell + 1]), along - float(cell));
            return length(float2(body.x / at.z, (body.y - at.x) / at.y));
        }
    };

    struct InsideFragment {
        float4 color [[color(0)]];
        uint samples [[sample_mask]];
    };

    fragment InsideFragment insideFragment(SkinVertex in [[stage_in]], bool isOutside [[front_facing]],
                                           constant ViewConstants &view [[buffer(0)]],
                                           constant Livery &livery [[buffer(1)]],
                                           constant Opening &opening [[buffer(2)]]) {
        float3 skin = skinColor(in, view, livery);
        float within = opening.within(in.body);
        float open = saturate(within / max(fwidth(within), 1e-5) + 0.5);

        // Guns, engine and wing roots go on inside the fuselage, where nobody outside sees them. Here they would show,
        // and so would what lies ahead or behind down there, if the line of sight is in the fuselage where it leaves the opening.
        float3 camera = float3(opening.camera);
        float edge = clamp(in.body.z, opening.front, opening.back);
        bool isWithin = opening.fuselage(in.body) < (in.body.y < opening.floor_ && edge == in.body.z ? 1.02 : 0.94);
        if (edge != in.body.z && (camera.z - edge) * (in.body.z - edge) < 0.0) {
            isWithin = isWithin || opening.fuselage(mix(camera, in.body, (edge - camera.z) / (in.body.z - camera.z))) < 0.995;
        }

        InsideFragment out;
        bool isLid = isOutside && !isWithin && in.body.y > opening.floor_;
        out.samples = isLid ? (1u << uint((1.0 - open) * 4.0 + 0.5)) - 1u : 0xFu;
        float light = saturate(0.35 + 0.9 * (in.body.y - opening.floor_));
        out.color = float4(isOutside && !isWithin ? skin : float3(0.020, 0.023, 0.020) * light, 1.0);
        return out;
    }

    fragment float4 plainFragment(SkinVertex in [[stage_in]], constant ViewConstants &view [[buffer(0)]]) {
        float3 color = shade(float3(in.color.rgb), in.color.a, normalize(in.world), in.offset, view.sun.xyz);
        return float4(saturate(applyHaze(color, in.offset, view)), 1.0);
    }

    fragment float4 glassFragment(SkinVertex in [[stage_in]], constant ViewConstants &view [[buffer(0)]]) {
        float3 n = normalize(in.world);
        float3 toEye = -normalize(in.offset);
        float edge = pow(1.0 - saturate(dot(n, toEye)), 4.0);
        float mirrored = 0.07 + 0.80 * edge;
        float3 color = surroundings(reflect(-toEye, n), view.sun.xyz, 0.12) * mirrored;
        color += pow(saturate(dot(normalize(view.sun.xyz + toEye), n)), 500.0) * 3.0;
        float alpha = saturate(mirrored + 0.10);
        color = applyHaze(color / alpha, in.offset, view) * alpha;
        return float4(saturate(color), alpha);
    }

    // MARK: Propeller disc and flame

    struct GlowVertex {
        float4 position [[position]];
        float3 offset;
        float3 world;
        half4 color;
        float2 at;
        float tag [[flat]];
        float level [[flat]];      // blur of the propeller, or boost of the flame
        float seed [[flat]];
        float fade [[flat]];       // of the propeller disc with distance
    };

    vertex GlowVertex glowVertex(uint id [[vertex_id]], uint which [[instance_id]],
                                 device const AirframeVertex *vertices [[buffer(0)]],
                                 constant ViewConstants &view [[buffer(1)]],
                                 constant Placement *placements [[buffer(2)]],
                                 constant float &isFlame [[buffer(3)]]) {
        AirframeVertex v = vertices[id];
        constant Placement &at = placements[which];
        if (isFlame > 0.5) { v.position[2] = v.skin + (v.position[2] - v.skin) * (0.45 + 0.55 * at.state.y); }
        SkinVertex placed = placeOnScreen(v.position, v.normal, v, at, view);
        GlowVertex out;
        out.position = placed.position;
        out.offset = placed.offset;
        out.world = placed.world;
        out.color = placed.color;
        out.at = v.panel;
        out.tag = v.skin;
        out.level = isFlame > 0.5 ? at.state.y : at.extra.w;
        out.seed = at.extra.z;
        out.fade = at.state.x;
        if (out.level < 0.01) { out.position = float4(0.0, 0.0, -1.0, 1.0); }
        return out;
    }

    fragment float4 discFragment(GlowVertex in [[stage_in]], constant ViewConstants &view [[buffer(0)]]) {
        float r = length(in.at);
        if (r > 1.0) { discard_fragment(); }
        float blades = floor(in.tag);
        float chord = fract(in.tag) * smoothstep(0.05, 0.40, r) * (1.0 - 0.55 * smoothstep(0.75, 1.0, r));
        float share = saturate(blades * chord / (6.2832 * max(r, 0.12)));   // of a turn that is blade
        // A slow ghost of the blades, as the eye and a camera shutter pick up.
        float angle = atan2(in.at.x, in.at.y) - view.camera.w * 2.1 - in.seed;
        float ghost = pow(0.5 + 0.5 * cos(angle * blades), 5.0);
        float rim = max(fwidth(r), 1e-4);
        float alpha = share * (0.75 + 1.1 * ghost) * in.level * in.fade * smoothstep(1.0, 1.0 - 2.0 * rim, r);
        float3 base = mix(float3(in.color.rgb), float3(0.55, 0.38, 0.04), smoothstep(0.93, 0.95, r) * 0.4);
        float3 color = base * 1.1 + 0.03;
        color = applyHaze(color, in.offset, view);
        return float4(color, 1.0) * saturate(alpha);
    }

    fragment float4 flameFragment(GlowVertex in [[stage_in]], constant ViewConstants &view [[buffer(0)]]) {
        float t = in.at.x;
        float core = in.at.y;
        float facing = abs(dot(normalize(in.world), normalize(in.offset)));
        float flicker = 0.86 + 0.14 * valueNoise(float2(view.camera.w * 38.0 + in.seed * 7.0, t * 6.0));
        float through = (applyHaze(float3(1.0), in.offset, view) - applyHaze(float3(0.0), in.offset, view)).g;
        if (core > 1.5) {   // the fire in the pipe
            float r = saturate(3.0 - core);
            float3 fire = mix(float3(1.0, 0.86, 0.62), float3(0.95, 0.30, 0.05), smoothstep(0.1, 0.95, r));
            float away = saturate(dot(normalize(in.world), -normalize(in.offset)) * 2.0);
            return float4(fire * 1.15 * (1.0 - 0.75 * r * r * r) * away * flicker * in.level * through, 0.0);
        }
        float diamonds = 0.55 + 0.45 * cos(t * 34.0);
        float3 outer = mix(float3(1.0, 0.50, 0.16), float3(0.50, 0.22, 0.42), saturate(t * 1.4));
        float3 inner = mix(float3(1.0, 0.92, 0.75), float3(1.0, 0.62, 0.25), t) * (0.6 + 0.8 * diamonds);
        float strength = mix(0.42, 0.75, core) * pow(1.0 - t, 1.3) * pow(facing, 1.4) * flicker * in.level;
        strength *= through;
        return float4(mix(outer, inner, core) * strength, 0.0);
    }
    """
}
