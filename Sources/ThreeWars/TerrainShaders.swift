extension Shaders {
    /// Ground and sea. Compiled once per theater, with the theater number as a constant, so that each version
    /// carries only its own patterns.
    ///
    /// `Parcel`, `parcelAt`, `lotAt` and the constants they use have twins in GroundPattern.swift, which places
    /// hedgerow trees and houses. Change them together.
    static let terrain = """
    constant int theater [[function_constant(0)]];
    // Most patches hold neither water nor houses nor an airfield. Leaving those out altogether, rather than
    // skipping them at each pixel, saves registers and with them up to a fifth of the time.
    constant bool plain [[function_constant(1)]];
    // Aircraft near the ground throw their shadows on this patch.
    constant bool shadowed [[function_constant(2)]];
    constant bool europe = theater == 0;
    constant bool pacific = theater == 1;
    constant bool korea = theater == 2;
    constant bool vietnam = theater == 3;
    // The sea may be of another kind than the land: 0 a cold green one, 1 a warm one with reefs, 2 grey over mud flats,
    // 3 brown off a delta.
    constant int sea [[function_constant(3)]];
    constant bool clearSea = sea == 1;
    constant bool greySea = sea == 2;
    constant bool brownSea = sea == 3;
    constant bool coldSea = sea == 0;
    // Snow lies on the fields.
    constant bool snowy [[function_constant(4)]];

    struct GroundPatch {
        float2 origin;      // north-west corner of the tile, relative to the camera
        float2 corner;      // of this quarter of the tile, in quads
        float2 morph;       // distances over which the ground blends into the coarser level
        float spacing;      // metres between vertices
        uint slot;
        uint airfield;      // index, or 255
        uint shadows;       // of aircraft, one bit for each
        uint shadow;        // the one whose frame is to be painted
        uint unused;
    };

    struct AirfieldShape {
        float2 center;      // relative to the camera
        float2 forward;     // along the runway, toward its heading
        float2 half_;       // half the length and the width
        float number;       // painted at the near end
        float unused;
    };

    struct LandConstants {
        float2 fineOrigin;  // camera position within a 512 m square, which keeps small patterns steady
        float lift;         // height of the camera above the ground below it
        float unused;
        AirfieldShape airfields[8];
    };

    struct GroundVertex {
        float4 position [[position, invariant]];
        float3 offset;      // from the camera
        float2 grid;        // position in the tile, in quads
        float morph;
        half3 haze;         // what the air adds
        half3 through;      // how much of the ground still shows
        uint slot [[flat]];
        uint airfield [[flat]];
        uint shadows [[flat, function_constant(shadowed)]];
    };

    static GroundVertex groundPoint(uint id, GroundPatch patch, constant ViewConstants &view, constant LandConstants &land,
                                    const device float2 *heights) {
        uint2 step = uint2(id % 33, id / 33);
        float drop = 0.0;
        if (id >= 1089) {
            // A curtain below each side hides hairline gaps between neighbours of different detail.
            uint along = (id - 1089) % 33, side = (id - 1089) / 33;
            step = side == 0 ? uint2(along, 0) : side == 1 ? uint2(along, 32) : side == 2 ? uint2(0, along) : uint2(32, along);
            drop = patch.spacing * 0.7 + 1.0;
        }
        uint2 cell = uint2(patch.corner) + step;
        float2 height = heights[patch.slot * 4225 + cell.y * 65 + cell.x];
        float2 flat = patch.origin + float2(cell) * patch.spacing;
        float distance = sqrt(dot(flat, flat) + land.lift * land.lift);
        float morph = saturate((distance - patch.morph.x) / (patch.morph.y - patch.morph.x));

        GroundVertex out;
        out.offset = float3(flat.x, mix(height.x, height.y, morph) - view.camera.y - drop, flat.y);
        out.position = view.viewProjection * float4(out.offset, 1.0);
        out.grid = float2(cell);
        out.morph = morph;
        // Haze is linear in the colour behind it, so two samples per vertex are enough to know it everywhere.
        float3 haze = applyHaze(float3(0.0), out.offset, view);
        out.haze = half3(haze);
        out.through = half3(applyHaze(float3(1.0), out.offset, view) - haze);
        out.slot = patch.slot;
        out.airfield = patch.airfield;
        if (shadowed) { out.shadows = patch.shadows; }
        return out;
    }

    vertex GroundVertex groundVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                     constant ViewConstants &view [[buffer(0)]],
                                     constant LandConstants &land [[buffer(1)]],
                                     const device GroundPatch *patches [[buffer(2)]],
                                     const device float2 *heights [[buffer(3)]]) {
        return groundPoint(id, patches[instance], view, land, heights);
    }

    // The same with nothing but what lies in the frame round one shadow.
    struct ShadedGroundVertex {
        float4 position [[position, invariant]];
        float edges [[clip_distance]][4];
        float3 offset;
        float2 grid;
        float morph;
        half3 haze;
        half3 through;
        uint slot [[flat]];
        uint airfield [[flat]];
        uint shadows [[flat]];
    };

    vertex ShadedGroundVertex shadedGroundVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                                 constant ViewConstants &view [[buffer(0)]],
                                                 constant LandConstants &land [[buffer(1)]],
                                                 const device GroundPatch *patches [[buffer(2)]],
                                                 const device float2 *heights [[buffer(3)]],
                                                 constant AircraftShadow *shadows [[buffer(4)]]) {
        GroundPatch patch = patches[instance];
        GroundVertex point = groundPoint(id, patch, view, land, heights);
        constant AircraftShadow &shadow = shadows[patch.shadow];
        float2 at = float2(dot(shadow.across, float4(point.offset, 1.0)), dot(shadow.down, float4(point.offset, 1.0)));
        ShadedGroundVertex out;
        out.position = point.position;
        out.edges[0] = at.x;
        out.edges[1] = 1.0 - at.x;
        out.edges[2] = at.y;
        out.edges[3] = 1.0 - at.y;
        out.offset = point.offset;
        out.grid = point.grid;
        out.morph = point.morph;
        out.haze = point.haze;
        out.through = point.through;
        out.slot = point.slot;
        out.airfield = point.airfield;
        out.shadows = patch.shadows;
        return out;
    }

    static float squared(float x) { return x * x; }

    constant float3 sunlight = float3(2.05, 1.90, 1.62);

    static float3 skylight(float3 normal) {
        return mix(float3(0.17, 0.18, 0.16), float3(0.36, 0.46, 0.62), 0.5 + 0.5 * normal.y);
    }

    // Two numbers in 0...1 for a grid cell.
    static float2 hash2(float2 cell) {
        uint2 q = uint2(int2(cell)) * uint2(1597334673u, 3812015801u);
        uint n = (q.x ^ q.y) * 1597334673u;
        n ^= n >> 15;
        return float2(n & 0xFFFFu, n >> 16) / 65535.0;
    }

    static float2 turned(float2 p, float2 axis) { return float2(p.x * axis.x + p.y * axis.y, p.y * axis.x - p.x * axis.y); }

    // One field in a patchwork: irregular districts, each with its own direction, cut into blocks and strips.
    struct Parcel {
        float2 id;          // random numbers of the field
        float2 district;    // random numbers of the district
        float2 toEdge;      // metres to the nearest side, along the strip and across it
        float2 pixel;       // size of a pixel in the same directions
        float2 axis;        // direction of the strips
        float along;        // metres along the strip
        float across;
        float border;       // metres to the edge of the district
    };

    static Parcel parcelAt(float2 p, float2 dx, float2 dy, float districtSize, float2 block, float strips) {
        float2 g = p / districtSize;
        float2 base = floor(g - 0.5);
        // `hash2` of the four districts around, all at once: west, east, south-west, south-east.
        uint2 column = uint2(int(base.x) + int2(0, 1)) * 1597334673u, line_ = uint2(int(base.y) + int2(0, 1)) * 3812015801u;
        uint4 n = (column.xyxy ^ line_.xxyy) * 1597334673u;
        n ^= n >> 15;
        float4 east = base.x + float4(0.15, 1.15, 0.15, 1.15) + float4(n & 0xFFFFu) * (0.7 / 65535.0);
        float4 south = base.y + float4(0.15, 0.15, 1.15, 1.15) + float4(n >> 16) * (0.7 / 65535.0);
        float4 awayX = east - g.x, awayY = south - g.y;
        float4 d = awayX * awayX + awayY * awayY;
        float2 low = min(d.xz, d.yw), high = max(d.xz, d.yw);
        bool lower = low.y < low.x;
        bool right = lower ? d.w < d.z : d.y < d.x;
        float nearest = min(low.x, low.y), second = min(max(low.x, low.y), min(high.x, high.y));
        float2 home = base + float2(right, lower);
        float4 pair = lower ? float4(east.zw, south.zw) : float4(east.xy, south.xy);
        float2 middle = right ? pair.yw : pair.xz;
        uint2 twoSeeds = lower ? n.zw : n.xy;
        uint more = (right ? twoSeeds.y : twoSeeds.x) * 2654435769u;
        more ^= more >> 16;

        Parcel out;
        out.district = float2(more & 0xFFFFu, more >> 16) / 65535.0;
        out.axis = normalize(out.district - 0.5 + 1e-3);
        out.border = (sqrt(second) - sqrt(nearest)) * 0.5 * districtSize;

        float2 q = turned(p - middle * districtSize, out.axis);
        out.pixel = abs(turned(dx, out.axis)) + abs(turned(dy, out.axis));
        float2 size = block * (0.75 + 0.5 * out.district.yx);
        float row = floor(q.y / size.y);
        q.x += size.x * hash2(float2(row, home.x * 7.0 + home.y)).x;     // stagger the rows
        float2 cell = float2(floor(q.x / size.x), row);
        float2 inside = q - cell * size;
        float2 pick = hash2(cell + home * 57.0 + 19.0);
        float count = 1.0 + floor(pick.x * strips);
        float width = size.y / count;
        float strip = floor(inside.y / width);
        float2 local = float2(inside.x, inside.y - strip * width);
        out.toEdge = min(local, float2(size.x, width) - local);
        out.id = hash2(cell * 3.0 + float2(strip, home.x + home.y * 13.0));
        out.along = q.x;
        out.across = local.y;
        return out;
    }

    // 1 where neighbouring fields share a pixel, less what the border painted between them already covers. Fading to the
    // average of all fields there keeps the edges from turning into crawling stairs.
    static float seamOf(Parcel f, float borderHalf) {
        float2 pixel = max(f.pixel, 1e-3);
        float widest = max(pixel.x, pixel.y);
        float2 near = 1.0 - f.toEdge / pixel;
        return saturate(max(max(near.x, near.y), 1.0 - f.border / widest)) * (1.0 - min(1.0, 2.0 * borderHalf / widest));
    }

    // How much of a pixel a line covers; `distance` is measured to its middle.
    static float line(float distance, float halfWidth, float pixel) {
        pixel = max(pixel, 1e-3);
        return saturate((halfWidth - distance) / pixel + 0.5) * min(1.0, 2.0 * halfWidth / pixel);
    }

    // A house plot in a village: 0 outside the walls.
    struct Lot { float house; float street; float2 id; float2 block; float shade; };

    // Of length one to the last digit: the pattern counts from the middle of the map, a hundred kilometres away.
    constant float2 lotAxis = float2(0.921060994, 0.389418342);

    // Bends the streets, so that no town is a chessboard.
    static float2 townBend(float2 p) {
        return p + 40.0 * sin(p.yx / float2(168.0, 191.0)) + 330.0 * sin(p.yx / float2(2300.0, 1900.0) + float2(0.0, 1.9));
    }

    static Lot lotAt(float2 p, float2 lot, float2 house, float street, float2 pixel, float2 sun) {
        float2 q = turned(p, lotAxis), s = turned(sun, lotAxis);
        float2 cell = floor(q / lot);
        float2 inside = q - (cell + 0.5) * lot;
        Lot out;
        out.id = hash2(cell + 71.0);
        // Every fifth row and column of plots is a street.
        float2 every = cell - 5.0 * floor(cell / 5.0);
        // Measured to the middle of the street, so that it stays smooth from high up.
        float2 toStreet = abs(q - (5.0 * floor(q / (5.0 * lot)) + 0.5) * lot);
        out.street = max(line(toStreet.x, street, pixel.x), line(toStreet.y, street, pixel.y));
        out.block = hash2(floor(cell / 5.0) + 313.0);
        float2 half_ = house * (0.8 + 0.4 * out.id.y) * 0.5;
        if (out.id.x > 0.5) { half_ = half_.yx; }
        float2 edge = saturate((half_ - abs(inside)) / pixel + 0.5);
        bool built = out.id.x * out.id.y < 0.55 && every.x > 0.5 && every.y > 0.5 && out.block.x >= 0.13;   // else a park
        out.house = built ? edge.x * edge.y : 0.0;
        float2 shifted = saturate((half_ - abs(inside + s * 5.0)) / pixel + 0.5);
        out.shade = built ? shifted.x * shifted.y * (1.0 - out.house) : 0.0;
        return out;
    }

    constexpr sampler tileSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    constexpr sampler noiseSampler(coord::normalized, address::repeat, filter::linear, mip_filter::linear, max_anisotropy(2));

    // Noise at several scales, read once and used by whichever patterns need it.
    struct Detail {
        float4 small;       // repeats every 64 m
        float4 medium;      // 512 m
        float4 large;       // 8 km
        float relief;       // how much the medium noise faces the sun
        float crown;        // the same for the tree crowns
    };

    struct Place {
        float2 p;           // world position, metres
        float2 dx, dy;      // change per pixel
        float pixel;        // size of a pixel on the ground, along its longer side
        float distance;
        float y;            // height above the sea
        float3 normal;
        float farm, wood, town, road;
        float dry;          // metres above, or away from, the nearest water
        float2 sun;         // horizontal direction toward the sun
    };

    static float3 farmland(Place at, Detail n, thread float &wet, thread float &shade, thread float &seam) {
        wet = 0.0;
        if (europe) {
            Parcel f = parcelAt(at.p, at.dx, at.dy, 1700.0, float2(430.0, 340.0), 3.6);
            seam = seamOf(f, 2.7);
            float pick = f.id.x;
            float3 color = pick < 0.24 ? float3(0.250, 0.195, 0.078)      // ripe wheat
                         : pick < 0.44 ? float3(0.082, 0.128, 0.034)      // roots and beans
                         : pick < 0.74 ? float3(0.112, 0.152, 0.046)      // pasture
                         : pick < 0.86 ? float3(0.185, 0.178, 0.078)      // hay
                         :               float3(0.150, 0.108, 0.066);     // ploughed
            color *= 0.84 + 0.32 * f.id.y;
            float rows = 0.5 + 0.5 * cos(f.across * 0.52);
            color *= 1.0 - 0.16 * rows * saturate(1.0 - f.pixel.y / 5.0) * (pick < 0.74 && pick >= 0.44 ? 0.2 : 1.0);
            color *= (0.86 + 0.28 * n.small.r) * (0.84 + 0.32 * n.medium.r);
            float edge = min(f.toEdge.x, f.toEdge.y);
            float edgePixel = f.toEdge.x < f.toEdge.y ? f.pixel.x : f.pixel.y;
            float hedged = f.district.y < 0.72 ? 1.0 : 0.35;
            float hedge = line(edge, 2.7, edgePixel) * hedged;
            // The hedge darkens a strip of the field on the side away from the sun.
            shade = line(abs(edge - 5.2), 2.5, edgePixel) * hedged * 0.35;
            return mix(color, float3(0.030, 0.052, 0.016) * (0.6 + 0.8 * n.small.g), hedge);
        }
        if (korea) {
            // Small terraced plots after the harvest: straw, bare earth and a little snow in the furrows.
            Parcel f = parcelAt(at.p, at.dx, at.dy, 640.0, float2(120.0, 84.0), 3.0);
            seam = seamOf(f, 1.1);
            float pick = f.id.x;
            float3 color = pick < 0.45 ? float3(0.215, 0.170, 0.098) : pick < 0.80 ? float3(0.158, 0.120, 0.076) : float3(0.120, 0.112, 0.060);
            color *= 0.82 + 0.36 * f.id.y;
            color *= 0.9 + 0.2 * cos(f.across * 2.1) * saturate(1.0 - f.pixel.y / 1.4);
            float edge = min(f.toEdge.x, f.toEdge.y);
            float edgePixel = f.toEdge.x < f.toEdge.y ? f.pixel.x : f.pixel.y;
            float bund = line(edge, 1.1, edgePixel);
            shade = 0.0;
            color = mix(color, float3(0.105, 0.086, 0.054), bund * 0.8);
            float frost = smoothstep(0.60, 0.85, n.large.a * 0.85 + n.medium.r * 0.2) * step(0.3, f.id.y);
            return mix(color, float3(0.52, 0.54, 0.58), frost * 0.40 * smoothstep(0.15, 0.95, n.small.r + 0.3 * f.id.x));
        }
        if (pacific) {
            // Coconut palms in rows on sandy ground; the trees themselves are drawn near the camera.
            Parcel f = parcelAt(at.p, at.dx, at.dy, 1500.0, float2(420.0, 380.0), 1.5);
            seam = 0.0;
            float2 rows = 0.5 + 0.5 * cos(float2(f.along, f.across) * 0.698);
            float near = saturate(1.0 - max(f.pixel.x, f.pixel.y) / 4.0);
            float3 color = mix(float3(0.100, 0.135, 0.045), float3(0.200, 0.180, 0.092), n.medium.r * 0.7);
            color = mix(color, float3(0.040, 0.078, 0.022), mix(0.42, rows.x * rows.y * 1.4, near));
            shade = 0.0;
            float lane = line(min(f.toEdge.x, f.toEdge.y), 3.0, max(f.pixel.x, f.pixel.y));
            return mix(color, float3(0.33, 0.29, 0.19), lane * 0.7);
        }
        // Paddies at every stage at once: flooded, green and ripe, between low banks.
        Parcel f = parcelAt(at.p, at.dx, at.dy, 1150.0, float2(165.0, 120.0), 4.0);
        seam = seamOf(f, 1.0);
        float pick = f.id.x;
        float3 color = pick < 0.42 ? float3(0.072, 0.124, 0.028)
                     : pick < 0.66 ? float3(0.112, 0.150, 0.040)
                     : pick < 0.80 ? float3(0.190, 0.170, 0.060)
                     :               float3(0.048, 0.050, 0.032);
        // Rows of seedlings.
        color *= 0.92 + 0.16 * cos(f.across * 3.1) * saturate(1.0 - f.pixel.y / 0.9);
        color *= 0.85 + 0.30 * f.id.y;
        color *= 0.90 + 0.20 * n.small.r;
        wet = pick >= 0.80 ? 0.70 : pick < 0.42 ? 0.25 * f.id.y : 0.0;
        float edge = min(f.toEdge.x, f.toEdge.y);
        float edgePixel = f.toEdge.x < f.toEdge.y ? f.pixel.x : f.pixel.y;
        float bund = line(edge, 1.0, edgePixel);
        float dike = line(f.border, 3.5, max(f.pixel.x, f.pixel.y));
        wet *= 1.0 - max(bund, dike);
        shade = 0.0;
        color = mix(color, float3(0.120, 0.115, 0.058), bund * 0.75);
        // Canals run along the district borders beside a dirt track.
        float canal = line(abs(f.border - 9.0), 3.2, max(f.pixel.x, f.pixel.y));
        wet = max(wet, canal * 0.8);
        color = mix(color, float3(0.105, 0.080, 0.050), canal);
        return mix(color, float3(0.225, 0.150, 0.090), dike * 0.8);
    }

    // What the patchwork adds up to once a pixel holds several fields. `wet` is the flooded share.
    static float3 farmlandFromAfar(Detail n, thread float &wet) {
        wet = vietnam ? 0.13 : 0.0;
        float3 color = europe ? float3(0.128, 0.143, 0.054) : korea ? float3(0.172, 0.137, 0.080)
                     : pacific ? float3(0.092, 0.115, 0.042) : float3(0.090, 0.112, 0.036);
        return color * (0.70 + 0.35 * n.large.a + 0.25 * n.medium.r);
    }

    static float3 openGround(Place at, Detail n) {
        float blotch = n.medium.r * 0.6 + n.large.r * 0.5 - 0.05;
        if (europe) { return mix(float3(0.092, 0.130, 0.042), float3(0.168, 0.165, 0.074), blotch); }
        if (pacific) { return mix(float3(0.098, 0.150, 0.036), float3(0.205, 0.205, 0.078), blotch); }
        if (korea) {
            // Scrub and dead grass thin out toward bare soil on the steep parts.
            float3 scrub = mix(float3(0.112, 0.094, 0.054), float3(0.190, 0.152, 0.090), blotch);
            return mix(scrub, float3(0.075, 0.072, 0.040), smoothstep(0.52, 0.72, n.medium.a) * 0.6);
        }
        return mix(float3(0.082, 0.128, 0.034), float3(0.170, 0.165, 0.066), blotch);
    }

    static float3 woodland(Place at, Detail n) {
        float crown = n.medium.g;
        float3 low, high;
        if (snowy) { low = float3(0.024, 0.028, 0.020); high = float3(0.092, 0.084, 0.070); }
        else if (europe) { low = float3(0.018, 0.034, 0.011); high = float3(0.062, 0.100, 0.030); }
        else if (korea) { low = float3(0.014, 0.026, 0.014); high = float3(0.044, 0.066, 0.032); }
        else if (pacific) { low = float3(0.014, 0.034, 0.009); high = float3(0.058, 0.108, 0.024); }
        else { low = float3(0.013, 0.032, 0.010); high = float3(0.052, 0.098, 0.024); }
        float3 color = mix(low, high, crown * 0.75 + n.medium.a * 0.35);
        // Some trees and some stands stand out from the rest.
        color *= 0.72 + 0.36 * n.large.a + 0.28 * n.medium.r;
        color = mix(color, color * float3(1.35, 1.18, 0.80), smoothstep(0.55, 0.85, n.large.r));
        return color * (1.0 + 1.5 * n.crown);
    }

    static float3 settlement(Place at, Detail n, thread float &shade) {
        float2 pixel = max(abs(turned(at.dx, lotAxis)) + abs(turned(at.dy, lotAxis)), 0.05);
        float coarse = smoothstep(9.0, 24.0, max(pixel.x, pixel.y));
        // Toward the middle of a city yards and paving take the place of gardens.
        float dense = smoothstep(0.80, 1.0, at.town);
        float3 yard = europe ? float3(0.135, 0.122, 0.106) : korea ? float3(0.128, 0.114, 0.096) : float3(0.150, 0.124, 0.094);
        float3 garden = mix(openGround(at, n) * 0.85, yard * (0.8 + 0.4 * n.medium.a), 0.75 * dense);
        float3 street = europe ? float3(0.165, 0.158, 0.145) : vietnam ? float3(0.190, 0.148, 0.104) : float3(0.200, 0.170, 0.125);
        float3 roofA = europe ? float3(0.300, 0.112, 0.062) : korea ? float3(0.225, 0.180, 0.110) : pacific ? float3(0.200, 0.170, 0.105) : float3(0.225, 0.118, 0.076);
        float3 roofB = europe ? float3(0.150, 0.130, 0.122) : korea ? float3(0.085, 0.085, 0.088) : pacific ? float3(0.150, 0.125, 0.080) : float3(0.195, 0.165, 0.110);
        // The roofs of the real houses hide the painted ones, which are smaller close by so as not to peep out.
        float2 house = (europe ? float2(13, 9.5) : float2(9.5, 6.5)) * mix(0.75, 1.0, smoothstep(500.0, 1500.0, at.distance));
        Lot lot = lotAt(townBend(at.p), europe ? float2(21, 26) : float2(18, 21), house, europe ? 4.4 : 3.4, pixel, at.sun);
        float3 roof = mix(roofA, roofB, step(0.60, lot.id.y)) * (0.75 + 0.5 * lot.id.x);
        float3 color = mix(garden, street, lot.street * 0.9);
        color = mix(color, roof, lot.house);
        shade = lot.shade * 0.45 * (1.0 - coarse);
        // From higher up the houses melt into blocks, some green, some packed with roofs.
        float3 blur = mix(garden, mix(roofA, roofB, lot.block.y), (lot.block.x < 0.13 ? 0.0 : 0.22 + 0.40 * lot.block.x) + 0.24 * dense) * (0.75 + 0.5 * n.medium.a);
        return mix(color, mix(blur, street, lot.street * 0.55), coarse);
    }

    static float3 rockFace(Place at, Detail n) {
        float layers = 0.5 + 0.5 * sin(at.y * 0.20 + n.medium.r * 9.0);
        float3 dark, light;
        if (europe) { dark = float3(0.105, 0.096, 0.080); light = float3(0.260, 0.240, 0.200); }     // slate and sandstone
        else if (pacific) { dark = float3(0.058, 0.044, 0.034); light = float3(0.145, 0.105, 0.075); } // lava
        else if (korea) { dark = float3(0.092, 0.080, 0.066); light = float3(0.190, 0.165, 0.135); }  // granite
        else { dark = float3(0.078, 0.082, 0.070); light = float3(0.250, 0.240, 0.205); }             // limestone
        return mix(dark, light, saturate(0.55 * n.medium.a + 0.30 * layers + 0.5 * n.small.r - 0.2));
    }

    static float3 shoreGround(Place at, Detail n) {
        float3 sand = coldSea ? float3(0.360, 0.300, 0.190) : clearSea ? float3(0.640, 0.570, 0.420)
                    : greySea ? float3(0.160, 0.138, 0.105) : float3(0.330, 0.255, 0.170);
        float dark = greySea ? 0.55 : 0.62;
        float moist = 1.0 - smoothstep(0.0, greySea ? 1.0 : 0.6, at.dry + (n.medium.r - 0.5) * 0.4);
        return sand * mix(1.0, dark, moist) * (0.86 + 0.28 * n.small.r);
    }

    // Seven-segment figures: top, upper left, upper right, middle, lower left, lower right, bottom.
    constant uint figureSegments[10] = { 0x77, 0x24, 0x5D, 0x6D, 0x2E, 0x6B, 0x7B, 0x25, 0x7F, 0x6F };

    // Runway, taxiway and hard standings. `across` runs to the right of the runway heading.
    static float4 airfieldPaint(AirfieldShape field, Place at, float3 offset, Detail n) {
        float2 away = offset.xz - field.center;
        float2 q = float2(dot(away, field.forward), dot(away, float2(-field.forward.y, field.forward.x)));
        if (abs(q.x) > field.half_.x + 420.0 || abs(q.y) > 520.0) { return 0.0; }
        float2 forward = field.forward, right = float2(-forward.y, forward.x);
        float2 pixel = max(float2(abs(dot(at.dx, forward)) + abs(dot(at.dy, forward)), abs(dot(at.dx, right)) + abs(dot(at.dy, right))), 0.02);
        float2 halfSize = field.half_;
        float3 pave = europe ? float3(0.205, 0.200, 0.185) : pacific ? float3(0.420, 0.375, 0.290)
                    : korea ? float3(0.170, 0.165, 0.155) : float3(0.225, 0.220, 0.205);
        // Concrete slabs, stains and, along the middle, rubber.
        float3 color = pave * (0.80 + 0.40 * n.small.r) * (0.90 + 0.2 * n.medium.a);
        float2 slab = abs(fract(q / 7.5) - 0.5) * 7.5;
        color *= 1.0 - 0.22 * max(line(3.75 - slab.x, 0.09, pixel.x), line(3.75 - slab.y, 0.09, pixel.y)) * (pacific ? 0.0 : 1.0);
        float wheel = exp(-squared(max(abs(q.y) - 3.0, 0.0) / 4.0)) * smoothstep(halfSize.x, halfSize.x - 260.0, abs(q.x)) * smoothstep(halfSize.x - 900.0, halfSize.x - 420.0, abs(q.x));
        color *= 1.0 - 0.50 * wheel * (0.6 + 0.6 * n.small.b);

        float2 inside = halfSize - abs(q);
        float runway = saturate(inside.x / pixel.x + 0.5) * saturate(inside.y / pixel.y + 0.5);

        // Paint, seen from the end it belongs to.
        float end = halfSize.x - abs(q.x);
        float side = q.x > 0.0 ? -q.y : q.y;
        float paint = 0.0;
        float dash = fract(q.x / 60.0) * 60.0;
        paint = max(paint, line(abs(dash - 18.0), 18.0, pixel.x) * line(abs(q.y), 0.45, pixel.y) * step(95.0, end));
        paint = max(paint, line(abs(abs(q.y) - halfSize.y + 1.6), 0.45, pixel.y));
        if (end < 46.0 && end > 5.0) {
            float bar = abs(fract(q.y / 3.6) - 0.5) * 3.6;
            paint = max(paint, line(abs(end - 24.0), 14.0, pixel.x) * line(bar, 0.9, pixel.y) * step(abs(q.y), halfSize.y - 3.5) * step(1.8, abs(q.y)));
        }
        paint = max(paint, line(abs(end - 320.0), 22.0, pixel.x) * line(abs(abs(q.y) - 8.0), 2.6, pixel.y));
        if (end > 58.0 && end < 82.0) {
            // Two seven-segment figures, 18 m tall, read by a pilot on the approach.
            float number = q.x > 0.0 ? field.number + 18.0 : field.number;
            number = number > 36.5 ? number - 36.0 : number;
            float up = (end - 61.0) / 18.0;
            for (int figure = 0; figure < 2; figure++) {
                int digit = figure == 0 ? int(number / 10.0) : int(number) % 10;
                float x = (side - (figure == 0 ? -6.2 : 1.7)) / 4.5;
                if (x < -0.25 || x > 1.25 || up < -0.05 || up > 1.05) { continue; }
                uint lit = figureSegments[digit];
                float2 px = float2(pixel.y / 4.5, pixel.x / 18.0);
                float h = 0.055, v = 0.16;
                float mark = 0.0;
                if (lit & 0x01u) { mark = max(mark, line(abs(up - 0.97), h, px.y) * line(abs(x - 0.5), 0.5, px.x)); }
                if (lit & 0x02u) { mark = max(mark, line(abs(x), v, px.x) * line(abs(up - 0.75), 0.25, px.y)); }
                if (lit & 0x04u) { mark = max(mark, line(abs(x - 1.0), v, px.x) * line(abs(up - 0.75), 0.25, px.y)); }
                if (lit & 0x08u) { mark = max(mark, line(abs(up - 0.5), h, px.y) * line(abs(x - 0.5), 0.5, px.x)); }
                if (lit & 0x10u) { mark = max(mark, line(abs(x), v, px.x) * line(abs(up - 0.25), 0.25, px.y)); }
                if (lit & 0x20u) { mark = max(mark, line(abs(x - 1.0), v, px.x) * line(abs(up - 0.25), 0.25, px.y)); }
                if (lit & 0x40u) { mark = max(mark, line(abs(up - 0.03), h, px.y) * line(abs(x - 0.5), 0.5, px.x)); }
                paint = max(paint, mark);
            }
        }
        color = mix(color, float3(0.62, 0.62, 0.58), paint * runway * (0.72 + 0.28 * n.small.b));

        // A parallel taxiway with links, an apron, and round hard standings on the far side of it.
        float taxi = line(abs(q.y - 150.0), 9.0, pixel.y) * step(abs(q.x), halfSize.x);
        float links = min(min(abs(q.x - halfSize.x + 9.0), abs(q.x + halfSize.x - 9.0)), abs(q.x));
        taxi = max(taxi, line(links, 9.0, pixel.x) * step(0.0, q.y) * step(q.y, 158.0));
        float apron = saturate((230.0 - abs(q.x + 120.0)) / pixel.x + 0.5) * line(abs(q.y - 205.0), 46.0, pixel.y);
        float2 stand = float2(abs(fract(q.x / 130.0) - 0.5) * 130.0, q.y - 222.0);
        float pads = line(length(stand), 19.0, max(pixel.x, pixel.y)) * step(150.0, abs(q.x + 120.0) - 100.0) * step(abs(q.x), halfSize.x - 60.0);
        pads = max(pads, line(stand.x, 5.0, pixel.x) * step(150.0, q.y) * step(q.y, 222.0) * step(250.0, abs(q.x + 120.0)) * step(abs(q.x), halfSize.x - 60.0));
        float other = max(max(taxi, apron), pads);
        float cover = max(runway, other);
        return float4(color * (runway >= other ? 1.0 : 0.88), cover);
    }

    static float3 seaColor(Place at, Detail n, float depth, float fresh, float hidden, float3 view, constant ViewConstants &scene, texture2d<float> waves) {
        float time = scene.camera.w;
        // Swell, waves and ripples drift in slightly different directions.
        float rough = 1.0 - 0.62 * fresh;
        // Each layer is turned and sized so that their repeats never meet; gusts vary the strength of all.
        constexpr float2 a = float2(0.8746, 0.4848), b = float2(-0.3090, 0.9511), c = float2(0.5736, -0.8192);
        float3 long_ = waves.sample(noiseSampler, turned(at.p, a) / 611.0 + time * float2(0.0050, 0.0021)).xyz;
        float3 mid = waves.sample(noiseSampler, turned(at.p, b) / 127.0 + time * float2(-0.013, 0.008)).xyz;
        float3 short_ = waves.sample(noiseSampler, turned(at.p, c) / 19.0 + time * float2(0.047, 0.035)).xyz;
        float gust = 0.55 + 0.9 * n.large.r;
        rough *= gust;
        // The reef breaks the swell: the lagoon inside it lies calmer.
        if (clearSea) { rough *= mix(0.55, 1.0, smoothstep(2.0, 14.0, depth)); }
        // From high up the repeats of the two longer layers would show as a weave, so they fade before that.
        float farLong = mix(0.25, 1.0, exp(-at.pixel / 9.0)), farMid = exp(-at.pixel / 3.5);
        float2 slope = farLong * 0.20 * float2(long_.x * a.x - long_.y * a.y, long_.x * a.y + long_.y * a.x)
                     + farMid * 0.30 * float2(mid.x * b.x - mid.y * b.y, mid.x * b.y + mid.y * b.x)
                     + 0.36 * float2(short_.x * c.x - short_.y * c.y, short_.x * c.y + short_.y * c.x);
        slope *= rough;
        // What the mipmaps have averaged away still scatters light: hand it to the glitter instead.
        float resolved = exp(-at.pixel / 1.6) * 0.45 + exp(-at.pixel / 14.0) * 0.30;
        float variance = mix(0.015, 0.006, saturate(resolved)) * rough * rough + 0.0015;
        float3 normal = normalize(float3(-slope.x, 1.0, -slope.y));

        float3 deep = coldSea ? float3(0.011, 0.036, 0.046) : clearSea ? float3(0.003, 0.034, 0.082)
                    : greySea ? float3(0.030, 0.050, 0.048) : float3(0.014, 0.050, 0.058);
        float3 river = coldSea ? float3(0.030, 0.044, 0.034) : greySea ? float3(0.022, 0.050, 0.060)
                     : brownSea ? float3(0.160, 0.112, 0.054) : deep;
        float3 body = mix(deep, river, fresh);
        // Silt from the river tints the sea off the delta, and mud the shallow flats.
        if (brownSea) { body = mix(body, float3(0.100, 0.082, 0.054), (1.0 - fresh) * 0.75 * exp(-depth / 7.0)); }
        if (greySea) { body = mix(body, float3(0.085, 0.080, 0.058), (1.0 - fresh) * 0.8 * exp(-depth / 5.0)); }
        body *= 0.82 + 0.36 * n.large.a;
        // Much of what lights the water from within comes in as sunlight too.
        float light = 0.75 * (1.0 - 0.35 * hidden) + 0.55 * scene.sun.y * (1.0 - hidden), foam = 1.0 - 0.65 * hidden;
        float3 absorb = clearSea ? float3(0.42, 0.066, 0.052) : brownSea ? float3(1.6, 1.8, 2.2) : greySea ? float3(1.6, 1.5, 1.9) : float3(0.75, 0.42, 0.50);
        float3 bed = clearSea ? float3(0.52, 0.50, 0.38) * (0.70 + 0.5 * n.medium.a) : float3(0.24, 0.20, 0.13);
        if (clearSea) {
            // Coral heads darken the bottom in patches.
            bed = mix(bed, float3(0.13, 0.14, 0.085), smoothstep(0.50, 0.72, n.medium.r) * smoothstep(0.7, 2.0, depth));
        }
        float3 through = exp(-absorb * depth * 1.9);
        float3 color = body * light + bed * through * (sunlight * sunTint(scene.sun.y) * 0.5 * (1.0 - hidden) + 0.3) * (1.0 - fresh * 0.6);

        float facing = max(dot(normal, view), 0.0);
        float fresnel = 0.02 + 0.98 * pow(1.0 - max(facing, 0.0) * 0.94 - 0.06, 5.0);
        float3 mirrored = reflect(-view, normal);
        mirrored.y = abs(mirrored.y) + 0.04 * rough;
        // Muddy, sheltered water mirrors the sky less than open sea.
        color = mix(color, skyColor(normalize(mirrored), float3(0.0, -1.0, 0.0)), fresnel * (1.0 - (brownSea ? 0.60 : 0.2) * fresh));

        // Glitter: the share of small facets tilted just right to show the sun.
        float3 halfway = normalize(view + scene.sun.xyz);
        float2 tilt = halfway.xz / max(halfway.y, 0.05) + slope;
        float spread = exp(-dot(tilt, tilt) / (2.0 * variance)) / (6.283 * variance * pow(max(halfway.y, 0.05), 4.0));
        float mirror = 0.02 + 0.98 * pow(1.0 - saturate(dot(halfway, view)), 5.0);
        float glitter = 4.0 * spread * mirror / (4.0 * max(view.y, 0.12)) * smoothstep(0.0, 0.05, view.y);
        // Levelled off, or low sun paths would burn out into a white sheet.
        color += float3(1.0, 0.95, 0.84) * sunTint(scene.sun.y) * 2.6 * glitter / (4.2 + glitter) * (1.0 - hidden);

        // Surf on the beach and where the swell breaks on a reef.
        if (fresh < 0.5) {
            float phase = depth * (clearSea ? 5.5 : 7.0) + time * 0.55 + n.medium.r * 7.0;
            float surf = smoothstep(0.55, 1.0, sin(phase)) * (1.0 - smoothstep(0.35, 1.15, depth)) + (1.0 - smoothstep(0.02, 0.12, depth));
            surf *= smoothstep(0.25, 0.60, n.small.r * 0.6 + n.medium.a * 0.5) * (greySea ? 0.12 : 0.85);
            color = mix(color, float3(0.80, 0.83, 0.84) * foam, saturate(surf) * 0.8);
            // Whitecaps far out.
            float crest = (long_.z * 0.6 + mid.z * 0.7 + short_.z * 0.25) * gust;
            float cap = smoothstep(0.52, 0.68, crest) * smoothstep(0.35, 0.65, n.small.b + short_.z * 0.4) * smoothstep(6.0, 30.0, depth);
            cap *= 1.0 - smoothstep(0.8, 3.0, at.pixel);     // smaller than a pixel they would only flicker
            color = mix(color, float3(0.62, 0.66, 0.68) * foam, cap * 0.7);
        }
        return color;
    }

    fragment float4 groundFragment(GroundVertex in [[stage_in]],
                                   constant ViewConstants &view [[buffer(0)]],
                                   constant LandConstants &land [[buffer(1)]],
                                   texture2d_array<float> shapes [[texture(0)]],
                                   texture2d_array<float> shores [[texture(1)]],
                                   texture2d_array<float> coarseShapes [[texture(2)]],
                                   texture2d_array<float> coarseShores [[texture(3)]],
                                   texture2d<float> noise [[texture(4)]],
                                   texture2d<float> waves [[texture(5)]],
                                   texture2d_array<float> lowlands [[texture(6)]],
                                   texture2d_array<float> coarseLowlands [[texture(7)]],
                                   constant AircraftShadow *shadows [[buffer(2), function_constant(shadowed)]],
                                   texture2d<float> outlines [[texture(8), function_constant(shadowed)]],
                                   texture2d<float> cloudShade [[texture(10)]]) {
        float2 fineAt = (in.grid * 2.0 + 0.5) / 129.0;
        float2 coarseAt = (in.grid + 0.5) / 65.0;
        float4 shape = shapes.sample(tileSampler, fineAt, in.slot, level(0));
        float2 shore = shores.sample(tileSampler, fineAt, in.slot, level(0)).xy;
        if (in.morph > 0.0) {
            shape = mix(shape, coarseShapes.sample(tileSampler, coarseAt, in.slot, level(0)), in.morph);
            shore = mix(shore, coarseShores.sample(tileSampler, coarseAt, in.slot, level(0)).xy, in.morph);
        }
        float depth = shore.x * 64.0;

        Place at;
        at.p = view.camera.xz + in.offset.xz;
        at.dx = dfdx(in.offset.xz);
        at.dy = dfdy(in.offset.xz);
        at.pixel = max(length(at.dx), length(at.dy));
        at.distance = length(in.offset);
        at.y = view.camera.y + in.offset.y;
        float2 lean = shape.xy * 2.0 - 1.0;
        at.normal = float3(lean.x, sqrt(max(1.0 - dot(lean, lean), 0.0)), lean.y);
        at.farm = shape.w;
        at.wood = saturate(shape.z * 2.0 - 1.0);
        at.town = saturate(1.0 - shape.z * 2.0);
        at.road = shore.y * 240.0;
        at.dry = -depth;
        at.sun = normalize(view.sun.xz);

        float2 rising = float2(dfdx(in.offset.y), dfdy(in.offset.y));
        float2 fine = land.fineOrigin + in.offset.xz;
        Detail n;
        n.medium = noise.sample(noiseSampler, fine / 512.0);
        // Pushed about by the medium noise and weaker from higher up, or its 64 m repeat would quilt the fields.
        n.small = noise.sample(noiseSampler, fine / 64.0 + 0.11 * n.medium.ra);
        n.small = mix(n.small, float4(0.5, 0.66, 0.5, 0.5), 0.7 * smoothstep(0.10, 0.6, at.pixel));
        n.large = noise.sample(noiseSampler, at.p / 8192.0);
        // How the noise falls away over five metres toward the sun, from its change between neighbouring pixels.
        float2 rise = float2(n.medium.r + 0.6 * n.medium.a, n.medium.g);
        float area = at.dx.x * at.dy.y - at.dx.y * at.dy.x;
        float2 steps = float2(at.sun.x * at.dy.y - at.sun.y * at.dy.x, at.dx.x * at.sun.y - at.dx.y * at.sun.x)
                     / (abs(area) > 1e-7 ? area : 1e-7);
        float2 fall = -5.0 * (steps.x * dfdx(rise) + steps.y * dfdy(rise));
        if (at.pixel < 0.30) {
            // Right in front of the camera neighbouring pixels differ by less than the texture can resolve, which would
            // show as moire. Look half a metre ahead instead.
            float4 ahead = noise.sample(noiseSampler, (fine + at.sun * 0.5) / 512.0, level(0));
            fall = mix(10.0 * (rise - float2(ahead.r + 0.6 * ahead.a, ahead.g)), fall, smoothstep(0.12, 0.30, at.pixel));
        }
        fall = clamp(fall, -0.5, 0.5);
        n.relief = fall.x;
        n.crown = fall.y;

        float hidden = 0.0;     // share of the sun that aircraft keep off
        if (shadowed) { hidden = hiddenSun(in.offset, dfdx(in.offset), dfdy(in.offset), in.shadows, shadows, outlines); }
        float clouded = 1.0 - underClouds(cloudShade, in.offset, max(log2(at.pixel / 47.0), 0.0), view);
        hidden = 1.0 - (1.0 - hidden) * (1.0 - clouded);

        float3 toEye = -in.offset / at.distance;
        float edge = max(fwidth(depth), 1e-4);
        float waterCover = plain ? 0.0 : saturate(depth / edge + 0.5);
        float3 color = 0.0;

        if (waterCover < 1.0) {
            float woodEdge = max(fwidth(at.wood), 0.05);
            float wood = saturate((at.wood - 0.5 + (n.medium.a - 0.5) * 0.22 + (n.medium.g - 0.5) * 0.12 + (n.small.g - 0.5) * 0.20) / woodEdge + 0.5);
            float slope = sqrt(dot(lean, lean)) / max(at.normal.y, 0.05);
            float shade = 0.0, wet = 0.0;
            float3 albedo = openGround(at, n);
            float bumps = korea ? 1.4 : 0.8;

            if (at.farm > 0.25 && wood < 1.0) {
                float fieldShade = 0.0;
                float merged = korea || vietnam ? smoothstep(50.0, 130.0, at.pixel) : smoothstep(130.0, 300.0, at.pixel), farWet;
                float3 field = farmlandFromAfar(n, farWet);
                if (merged < 1.0) {
                    float seam;
                    float3 near = farmland(at, n, wet, fieldShade, seam);
                    merged = max(merged, seam);
                    field = mix(near, field, merged);
                    fieldShade *= 1.0 - merged;
                }
                wet = mix(wet, farWet, merged);
                float share = smoothstep(0.42, 0.58, at.farm + (n.medium.a - 0.5) * 0.2);
                albedo = mix(albedo, field, share);
                wet *= share;
                shade = fieldShade * share;
                bumps *= 1.0 - 0.8 * share;
            }
            // Tufts, clods and stones, which is all that a pilot down low has to judge the height by.
            albedo *= 0.62 + 0.40 * n.small.b + 0.36 * n.small.g + 0.16 * n.small.a;

            if (at.dry < 4.0 && at.farm < 0.6) {
                // Not `at.y`, which follows the triangles and jumps with them; see TerrainTiles.lowland.
                float low = lowlands.sample(tileSampler, fineAt, in.slot, level(0)).r;
                if (in.morph > 0.0) { low = mix(low, coarseLowlands.sample(tileSampler, coarseAt, in.slot, level(0)).r, in.morph); }
                float sandy = (1.0 - smoothstep(0.7, 2.4, low * 8.0 - (greySea || clearSea ? 0.4 : 0.0))) * (1.0 - smoothstep(1.6, 3.4, at.dry));
                // Bars in the big rivers lie above sea level.
                if (brownSea || greySea) { sandy = max(sandy, (1.0 - smoothstep(0.25, 0.8, at.dry)) * (1.0 - at.farm) * 0.8); }
                albedo = mix(albedo, shoreGround(at, n), sandy);
                bumps *= 1.0 - sandy;
                wet = max(wet, greySea ? sandy * 0.35 * (1.0 - smoothstep(0.0, 0.5, at.dry)) : 0.0);
            }

            if (at.pixel < 6.0 && wood < 1.0) {
                // The edge of a wood throws a shadow.
                float2 shift = at.sun * 11.0 / 129.0 * (length(dfdx(in.grid)) / max(length(at.dx), 1e-4)) * 2.0;
                float beside = saturate(shapes.sample(tileSampler, fineAt + shift, in.slot, level(0)).z * 2.0 - 1.0);
                // The tile knows nothing of what lies past its sides. Fade out before them, or the border would show.
                float2 inside = min(fineAt, 1.0 - fineAt) - 0.5 / 129.0;
                beside *= smoothstep(0.0, length(shift), min(inside.x, inside.y));
                shade = max(shade, saturate((beside - 0.5) * 9.0) * (1.0 - wood) * 0.62 * smoothstep(6.0, 3.0, at.pixel));
            }

            if (!plain && at.town > 0.2) {
                float townShade = 0.0;
                float3 town = settlement(at, n, townShade);
                float share = smoothstep(0.42, 0.56, at.town + (n.medium.a - 0.5) * 0.45);
                albedo = mix(albedo, town, share);
                shade = max(shade * (1.0 - share), townShade * share);
                wet *= 1.0 - share;
            }

            if (at.road < 60.0) {
                float pixel = max(fwidth(at.road), 0.02);
                float half_ = europe ? 3.6 : 3.0;
                float road = line(at.road + (n.medium.r - 0.5) * 2.0, half_, pixel) * (1.0 - smoothstep(6000.0, 13000.0, at.distance));
                float3 surface = europe ? float3(0.225, 0.205, 0.170) : korea ? float3(0.250, 0.210, 0.150) : pacific ? float3(0.420, 0.350, 0.240) : float3(0.270, 0.165, 0.095);
                float open = europe ? 1.0 - 0.6 * wood : 1.0 - 0.85 * wood;
                albedo = mix(albedo, surface * (0.85 + 0.3 * n.small.r), road * open);
                wet *= 1.0 - road;
            }

            if (wood > 0.0) { albedo = mix(albedo, woodland(at, n), wood); }
            wet *= 1.0 - wood;
            shade *= 1.0 - wood;

            float bare = vietnam ? smoothstep(1.25, 1.85, slope + (n.medium.a - 0.5) * 1.0 + (n.medium.r - 0.5) * 0.5)
                       : pacific ? smoothstep(1.05, 1.60, slope + (n.medium.a - 0.5) * 0.9)
                       : europe ? smoothstep(0.55, 0.85, slope + (n.medium.a - 0.5) * 0.3)
                       : smoothstep(0.80, 1.35, slope + (n.medium.a - 0.5) * 0.9 + (n.large.a - 0.5) * 0.4);
            if (bare > 0.0) {
                float3 rock = rockFace(at, n);
                if (at.pixel < 8.0) {
                    // Everything else is painted from above, which smears on a steep face. Cracks and ledges are laid on from
                    // the side instead, along whichever axis the rock faces, and flattened so that they run level.
                    float southward = smoothstep(0.42, 0.58, abs(lean.y) / max(abs(lean.x) + abs(lean.y), 1e-3));
                    constexpr float2 size = float2(64.0, 53.0);
                    float4 east = 0.5, south = 0.5;
                    if (southward < 1.0) {
                        east = noise.sample(noiseSampler, float2(fine.y, at.y) / size,
                                            gradient2d(float2(at.dx.y, rising.x) / size, float2(at.dy.y, rising.y) / size));
                    }
                    if (southward > 0.0) {
                        south = noise.sample(noiseSampler, float2(fine.x, at.y) / size,
                                             gradient2d(float2(at.dx.x, rising.x) / size, float2(at.dy.x, rising.y) / size));
                    }
                    float4 face = mix(east, south, southward);
                    float ledges = 1.1 * (face.r - 0.5) + 0.9 * (face.g - 0.5) + 0.8 * (face.a - 0.5) + 0.5 * (face.b - 0.5);
                    rock *= max(1.0 + 1.1 * ledges * smoothstep(8.0, 3.0, at.pixel), 0.35);
                }
                albedo = mix(albedo, rock, bare);
            }
            bumps = mix(bumps, 1.8, bare);

            if (korea) {
                // Snow stays on the heights and, lower down, where the sun does not reach.
                float cold = (at.y - 900.0) / 1100.0 + at.normal.z * -1.3 + (n.large.a - 0.5) * 1.2 + (n.medium.a - 0.5) * 1.1 - max(slope - 0.55, 0.0) * 1.3;
                float snow = smoothstep(0.10, 0.42, cold) * smoothstep(250.0, 450.0, at.y) * (1.0 - 0.55 * smoothstep(0.3, 0.7, at.wood));
                // No brighter than this, or full sun burns it out and the slopes lose their shape.
                albedo = mix(albedo, float3(0.40, 0.42, 0.46), snow * 0.92);
                bumps *= 1.0 - 0.55 * snow;
            }

            if (snowy) {
                // Deep on the high ground and thin in the valleys, with the furrows, the hedges and the roads showing through.
                float lying = smoothstep(60.0, 420.0, at.y + (n.large.a - 0.5) * 260.0) * 0.62 + 0.36 + (n.medium.a - 0.5) * 0.55 + (n.small.a - 0.5) * 0.25;
                lying = smoothstep(0.30, 0.75, lying) * (1.0 - 0.68 * wood) * (1.0 - 0.40 * smoothstep(0.42, 0.56, at.town));
                lying *= 1.0 - 0.55 * line(at.road, 3.4, max(fwidth(at.road), 0.02));
                albedo = mix(albedo, float3(0.40, 0.42, 0.46), lying * 0.86);
                bumps *= 1.0 - 0.45 * lying;
            }

            if (!plain && in.airfield < 8) {
                // Mown grass around the runway, worn where traffic crosses it.
                AirfieldShape field = land.airfields[in.airfield];
                float4 paint = airfieldPaint(field, at, in.offset, n);
                albedo = mix(albedo, paint.rgb, paint.a);
                bumps *= 1.0 - paint.a;
            }

            // Colour drifts slowly across the country, so that no two places look quite alike.
            albedo *= 0.84 + 0.32 * n.large.r;

            shade = 1.0 - (1.0 - shade) * (1.0 - hidden);

            float sunny = saturate(dot(at.normal, view.sun.xyz) * (1.0 + 0.9 * bumps * n.relief) + 0.10 * bumps * n.relief);
            float3 lit = albedo * (sunlight * sunTint(view.sun.y) * sunny * (1.0 - shade) + skylight(at.normal) * (1.0 - 0.3 * shade));
            if (wet > 0.01) {
                float grazing = 0.03 + 0.97 * pow(1.0 - saturate(toEye.y), 5.0);
                float3 mirrored = float3(-toEye.x, abs(toEye.y) + 0.03, -toEye.z);
                lit = mix(lit, skyColor(normalize(mirrored), view.sun.xyz), saturate(wet * grazing * 1.5));
            }
            color = lit;
        }
        if (!plain && waterCover > 0.0) {
            float3 water = seaColor(at, n, max(depth, 0.0), at.farm, hidden, toEye, view, waves);
            // Bridges: roads simply carry on over the water.
            if (at.road < 12.0 && !clearSea) {
                float bridge = line(at.road, 4.0, max(fwidth(at.road), 0.02)) * (1.0 - smoothstep(5000.0, 9000.0, at.distance));
                water = mix(water, float3(0.26, 0.25, 0.23), bridge);
            }
            color = mix(color, water, waterCover);
        }
        return float4(min(color * float3(in.through) + float3(in.haze), 40.0), 1.0);
    }
    """
}
