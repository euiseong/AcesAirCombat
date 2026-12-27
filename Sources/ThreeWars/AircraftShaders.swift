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
        float4 sunAcross;          // from body axes to the place in the picture that the sun takes of the aircraft
        float4 sunDown;
        float4 sunDepth;           // and to the depth there, plus 4 for every picture before this one; negative if there is none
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
        float open [[flat]];       // how much sun the clouds let through
        float3 inSun;              // place and depth in the picture of the sun
        float3 right [[flat]];     // body axes in the world, not of unit length
        float3 up [[flat]];
        float3 back [[flat]];
    };

    static float3 rowLean(float3 lean, SkinVertex in) {
        return (in.right * lean.x + in.up * lean.y + in.back * lean.z) / max(length(in.right), 1e-4);
    }

    static SkinVertex placeOnScreen(float3 p, float3 n, AirframeVertex v, constant Placement &at, constant ViewConstants &view, texture2d<float> cloudShade) {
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
        out.open = underClouds(cloudShade, float3(at.right.w, at.up.w, at.back.w), 0.0, view);
        out.right = at.right.xyz;
        out.up = at.up.xyz;
        out.back = at.back.xyz;
        out.inSun = float3(dot(at.sunAcross, float4(p, 1.0)), dot(at.sunDown, float4(p, 1.0)), dot(at.sunDepth, float4(p, 1.0)));
        return out;
    }

    vertex SkinVertex airframeVertex(uint id [[vertex_id]], uint which [[instance_id]],
                                     device const AirframeVertex *vertices [[buffer(0)]],
                                     constant ViewConstants &view [[buffer(1)]],
                                     constant Placement *placements [[buffer(2)]],
                                     texture2d<float> cloudShade [[texture(10)]]) {
        AirframeVertex v = vertices[id];
        return placeOnScreen(v.position, v.normal, v, placements[which], view, cloudShade);
    }

    static float3 turn(float3 p, float3 axis, float angle) {
        float c = cos(angle), s = sin(angle);
        return p * c + cross(axis, p) * s + axis * dot(axis, p) * (1.0 - c);
    }

    vertex SkinVertex hingedVertex(uint id [[vertex_id]], uint which [[instance_id]],
                                   device const AirframeVertex *vertices [[buffer(0)]],
                                   constant ViewConstants &view [[buffer(1)]],
                                   constant Placement *placements [[buffer(2)]],
                                   constant Hinge *hinges [[buffer(3)]],
                                   texture2d<float> cloudShade [[texture(10)]]) {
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
        SkinVertex out = placeOnScreen(p, n, v, at, view, cloudShade);
        out.skin = 0.0;
        if (!visible) { out.position = float4(0.0, 0.0, -1.0, 1.0); }   // all corners alike: nothing to fill
        return out;
    }

    // MARK: Light

    // How much of the sun reaches a place past the other parts of the same aircraft.
    static float pastOwnParts(SkinVertex in, depth2d_array<float> sunPictures) {
        if (in.inSun.z < 0.0) { return 1.0; }
        constexpr sampler nearer(filter::linear, address::clamp_to_edge, compare_func::greater_equal);
        uint slot = uint(in.inSun.z / 4.0 + 0.25);
        float depth = in.inSun.z - 4.0 * float(slot) + 0.0015;
        // Twelve looks on a turning spiral; each compares four neighbours.
        float turn = 6.2832 * fract(52.9829 * fract(dot(floor(in.position.xy), float2(0.06711, 0.00584))));
        float light = 0.0;
        for (int i = 0; i < 12; i++) {
            float angle = 2.39996 * float(i) + turn, reach = 2.3 * sqrt((float(i) + 0.5) / 12.0);
            light += sunPictures.sample_compare(nearer, in.inSun.xy + reach / 1024.0 * float2(cos(angle), sin(angle)), slot, depth);
        }
        return light / 12.0;
    }

    static float3 shade(float3 base, float gloss, float3 n, float3 offset, float open, constant ViewConstants &view) {
        float3 sun = view.sun.xyz;
        float3 toEye = -normalize(offset);
        float facing = saturate(dot(n, toEye));
        float metal = smoothstep(0.62, 0.80, gloss);
        float rough = mix(0.72, 0.17, gloss);
        float3 mirror = reflect(-toEye, n);

        float3 sunlight = float3(1.28, 1.19, 1.04) * sunTint(sun.y) * open;
        float3 skylight = mix(view.ground.rgb * 1.05 + 0.012, float3(0.27, 0.36, 0.50), 0.5 + 0.5 * n.y);
        float lit = saturate(dot(n, sun));
        // Rolled aluminium still scatters part of the light, unlike a mirror.
        float3 color = base * (sunlight * lit + skylight) * (1.0 - 0.70 * metal);

        float3 around = surroundings(mirror, mix(0.80, 0.07, gloss), view);
        around = mix(around, float3(dot(around, float3(0.30, 0.55, 0.15))), 0.22 * metal);
        float3 tint = mix(float3(0.04), base * 1.12, metal);
        float grazing = pow(1.0 - facing, 5.0);
        color += around * (tint + (max(float3(1.0 - rough), tint) - tint) * grazing) * mix(0.45, 1.0, gloss);

        // The sun in it, as wide as the surface is rough.
        float3 between = normalize(sun + toEye);
        float a = rough * rough, square = a * a;
        float nh = saturate(dot(n, between)), nv = max(facing, 0.05);
        float d = nh * nh * (square - 1.0) + 1.0;
        float spread = square / (3.14159 * d * d);
        float hidden = 0.25 / mix(lit * nv, 0.5 * (lit + nv), 0.5 + 0.5 * a);
        float3 fresnel = tint + (1.0 - tint) * pow(1.0 - saturate(dot(between, toEye)), 5.0);
        color += sunlight * fresnel * min(spread * min(hidden, 4.0), 14.0) * lit;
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
        if (kind == 10) {
            // Thickest close behind the pipes, then drawn out and torn by the airstream.
            float along = 0.5 + 0.5 * p.x, streaks = valueNoise(float2(along * 5.0, p.y * 9.0 + 3.0)) * 0.6 + valueNoise(float2(along * 11.0, p.y * 23.0)) * 0.4;
            float across = p.y / (0.55 + 0.45 * along);
            float thick = smoothstep(0.0, 0.10, along) * pow(1.0 - along, 0.8) * exp(-3.2 * across * across);
            ink = float4(0.030, 0.027, 0.024, saturate(0.95 * thick * (0.45 + 0.75 * streaks)) * step(abs(p.x), 1.0));
        } else if (kind == 1 || kind == 2) {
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

    static float3 skinColor(SkinVertex in, constant ViewConstants &view, constant Livery &livery, depth2d_array<float> sunPictures) {
        float3 n = normalize(in.normal), world = normalize(in.world);
        float3 base = float3(in.color.rgb);
        float gloss = in.color.a;
        float metres = max(length(fwidth(in.body)) * 0.7, 1e-5);   // covered by one pixel

        // Derivatives must be taken outside the branch.
        float2 cellWidth = max(fwidth(in.panel), 1e-5);
        float3 paint = liveryPaint(livery, in.body, n, metres);
        if (in.skin > 0.5) {
            base = paint;
            bool isWing = in.panel.y > 50.0;
            float metal = smoothstep(0.62, 0.80, gloss);
            float2 toLine = abs(fract(in.panel - 0.5) - 0.5) / cellWidth;     // pixels
            float2 halfWidth = float2(0.0040, 0.0040) / metres;
            // The gap before flaps, ailerons and rudder is wider than a seam.
            if (isWing && in.panel.y > 101.5) { halfWidth.y = 0.0110 / metres; }
            float2 cover = saturate(halfWidth + 0.5 - toLine) * saturate(halfWidth * 2.0);
            float line = max(cover.x, cover.y);
            float2 cell = floor(in.panel);
            float tone = hash(cell + (in.body.x > 0.0 ? 5.0 : 71.0)), other = hash(cell + (in.body.x > 0.0 ? 131.0 : 217.0));

            // Sheets are never quite flat, and no two lie quite alike. Polished metal gives that away.
            float close = saturate(1.6 - metres / 0.030);
            float3 lean = float3(tone - 0.5, 0.0, other - 0.5) * 0.050 + float3(sin(in.panel.y * 6.2832), 0.0, sin(in.panel.x * 6.2832)) * 0.016;
            lean *= mix(0.45, 1.0, metal) * close;
            world = normalize(world + rowLean(lean, in));

            // Weather: streaks along the airstream, dirt that gathers behind the seams, and paint worn off where the air strikes.
            float2 stream = float2(in.body.x * 5.0 + in.body.y * 7.0, in.body.z * 0.55);
            float streaks = valueNoise(stream) * 0.55 + valueNoise(stream * float2(3.1, 1.7) + 9.0) * 0.45;
            float mottle = valueNoise(in.body.xz * 1.7 + in.body.y * 1.3) * 0.5 + valueNoise(in.body.xz * 5.3 + in.body.y * 4.1 + 13.0) * 0.5;
            base *= mix(0.95 + 0.10 * tone, 0.90 + 0.14 * tone, metal);
            base *= 0.90 + 0.13 * mottle + 0.07 * streaks;
            float3 dirt = exp(-float3(toLine.x, toLine.y, 0.0) * metres / 0.028);
            base *= 1.0 - 0.13 * max(dirt.x, dirt.y) * (0.4 + streaks) * close;
            gloss -= metal * (0.05 * tone + 0.07 * streaks) + (1.0 - metal) * 0.05 * (mottle - 0.5);
            if (metal < 0.5 && metres < 0.05) {
                float chips = valueNoise(in.body.xy * 13.0 + in.body.z * 9.0) * 0.45 + valueNoise(in.body.xy * 38.0 + in.body.z * 27.0) * 0.35 + valueNoise(in.body.xy * 97.0 + in.body.z * 61.0) * 0.20;
                float worn = smoothstep(0.60, 0.72, chips + 0.16 * smoothstep(0.70, 1.0, -n.z) - 0.04) * smoothstep(0.55, 0.85, -n.z) * saturate(2.0 - metres / 0.012);
                base = mix(base, float3(0.42, 0.43, 0.44), 0.6 * worn);
                gloss = mix(gloss, 0.60, 0.6 * worn);
            }

            // Two rows of rivets beside every seam, and one across the middle of each sheet.
            float near = saturate(2.2 - metres / 0.0040);
            if (near > 0.0) {
                float2 pitch = float2(isWing ? 26.0 : 30.0, isWing ? 22.0 : 26.0);
                float2 half_ = abs(fract(in.panel) - 0.5) / cellWidth;
                float2 row = min(abs(toLine * metres - 0.020), half_ * metres);              // metres from the nearest row
                float2 bead = abs(fract(in.panel.yx * pitch.yx) - 0.5) / (cellWidth.yx * pitch.yx) * metres;
                float rivet = min(length(float2(row.x, bead.x)), length(float2(row.y, bead.y)));
                float head = 1.0 - smoothstep(0.0028 - 0.5 * metres, 0.0036 + 0.5 * metres, rivet);
                base *= 1.0 - 0.26 * head * near;
            }
            base *= 1.0 - line * mix(0.55, 0.68, metal);

            int count = int(livery.rule.w + 0.5);
            for (int i = 0; i < count; i++) {
                constant Mark &mark = livery.marks[i];
                float3 d = in.body - mark.center.xyz;
                float2 at = float2(dot(d, mark.u.xyz), dot(d, mark.v.xyz));
                int kind = int(mark.center.w + 0.5);
                float reach = kind == 0 || kind == 10 ? 1.0 : 2.2;
                if (abs(at.x) > reach || abs(at.y) > (kind == 10 ? 1.6 : 1.1) || abs(dot(d, mark.axis.xyz)) > mark.axis.w) { continue; }
                if (dot(n, mark.axis.xyz) < (kind == 10 ? 0.1 : 0.3)) { continue; }
                float px = metres * length(mark.v.xyz);
                float4 ink = kind == 0 ? float4(mark.color.rgb, abs(at.y) < 1.0 ? 1.0 : 0.0) : markInk(kind, at, px);
                if (kind != 0 && kind != 10) {
                    ink.a *= 1.0 - smoothstep(0.7, 1.8, px);      // gone once it is a pixel or two
                    ink.rgb *= (0.90 + 0.16 * mottle) * (1.0 - 0.45 * line);
                }
                base = mix(base, ink.rgb, ink.a);
                gloss = mix(gloss, kind == 0 ? mark.color.a : min(gloss, 0.3), ink.a);
            }
        }
        float open = in.open * (dot(world, view.sun.xyz) > 0.0 ? pastOwnParts(in, sunPictures) : 0.0);
        float3 color = shade(base, gloss, world, in.offset, open, view);
        return applyHaze(color, in.offset, view);
    }

    fragment float4 airframeFragment(SkinVertex in [[stage_in]],
                                     constant ViewConstants &view [[buffer(0)]],
                                     constant Livery &livery [[buffer(1)]],
                                     depth2d_array<float> sunPictures [[texture(0)]]) {
        return float4(skinColor(in, view, livery, sunPictures), 1.0);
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
                                           constant Opening &opening [[buffer(2)]],
                                           depth2d_array<float> sunPictures [[texture(0)]]) {
        float3 skin = skinColor(in, view, livery, sunPictures);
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

    fragment float4 plainFragment(SkinVertex in [[stage_in]], constant ViewConstants &view [[buffer(0)]],
                                  depth2d_array<float> sunPictures [[texture(0)]]) {
        float3 color = shade(float3(in.color.rgb), in.color.a, normalize(in.world), in.offset, in.open * pastOwnParts(in, sunPictures), view);
        return float4(applyHaze(color, in.offset, view), 1.0);
    }

    // Glass is laid over the clouds, so it has to know what of it they hide: `skin` carries that.
    vertex SkinVertex glassVertex(uint id [[vertex_id]], uint which [[instance_id]],
                                  device const AirframeVertex *vertices [[buffer(0)]],
                                  constant ViewConstants &view [[buffer(1)]],
                                  constant Placement *placements [[buffer(2)]],
                                  texture2d<float> cloudShade [[texture(10)]],
                                  texture2d<float> clouds [[texture(11)]], texture2d<float> cloudReach [[texture(12)]]) {
        AirframeVertex v = vertices[id];
        SkinVertex out = placeOnScreen(v.position, v.normal, v, placements[which], view, cloudShade);
        out.skin = throughClouds(out.offset, clouds, cloudReach, view);
        return out;
    }

    fragment float4 glassFragment(SkinVertex in [[stage_in]], constant ViewConstants &view [[buffer(0)]]) {
        float3 n = normalize(in.world);
        float3 toEye = -normalize(in.offset);
        float edge = pow(1.0 - saturate(dot(n, toEye)), 4.0);
        float mirrored = 0.07 + 0.80 * edge;
        float3 color = surroundings(reflect(-toEye, n), 0.06, view) * mirrored;
        color += pow(saturate(dot(normalize(view.sun.xyz + toEye), n)), 500.0) * 9.0 * in.open;
        float alpha = saturate(mirrored + 0.10);
        color = applyHaze(color / alpha, in.offset, view) * alpha;
        return float4(color, alpha) * in.skin;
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
                                 constant float &isFlame [[buffer(3)]],
                                 texture2d<float> cloudShade [[texture(10)]],
                                 texture2d<float> clouds [[texture(11)]], texture2d<float> cloudReach [[texture(12)]]) {
        AirframeVertex v = vertices[id];
        constant Placement &at = placements[which];
        if (isFlame > 0.5) { v.position[2] = v.skin + (v.position[2] - v.skin) * (0.45 + 0.55 * at.state.y); }
        SkinVertex placed = placeOnScreen(v.position, v.normal, v, at, view, cloudShade);
        GlowVertex out;
        out.position = placed.position;
        out.offset = placed.offset;
        out.world = placed.world;
        out.color = placed.color;
        out.at = v.panel;
        out.tag = v.skin;
        out.level = isFlame > 0.5 ? at.state.y : at.extra.w;
        out.seed = at.extra.z;
        float shown = throughClouds(float3(at.right.w, at.up.w, at.back.w), clouds, cloudReach, view);
        out.fade = at.state.x * shown;
        if (isFlame > 0.5) { out.level *= shown; }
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
