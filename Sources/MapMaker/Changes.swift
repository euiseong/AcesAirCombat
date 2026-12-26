import simd
import SkyCore

/// What people have made of the country since the war, and what was there before. The outlines are rough: a few hundred
/// metres off is good enough from the air.
struct Changes {
    /// Degrees north and east.
    typealias Outline = [(Double, Double)]

    /// Reservoirs that were still river valleys.
    var valleys: [(latitude: Double, longitude: Double, kilometres: Double)] = []
    /// Open-cast mines, the hills of their spoil and the lakes left in them. The country is drawn smoothly across.
    var mines: [(latitude: Double, longitude: Double, kilometres: Double)] = []
    /// Low land that has been won from the sea by filling.
    var fills: [Outline] = []
    /// Bays that have been dammed: water there was sea and the low land mud flats.
    var flats: [Outline] = []
    /// Low land that was a lake.
    var polders: [Outline] = []

    init(since region: Region) {
        switch region {
        case .ruhr:
            mines = [(51.06, 6.50, 6.5), (50.91, 6.50, 7), (50.87, 6.34, 4), (51.12, 6.60, 4)]
            // Flevoland.
            polders = [[(52.31, 5.05), (52.31, 5.24), (52.26, 5.36), (52.26, 5.46), (52.36, 5.62), (52.46, 5.83), (52.56, 5.90), (52.75, 5.60), (52.75, 5.05)]]
        case .ardennes:
            mines = [(51.06, 6.50, 6.5), (50.91, 6.50, 7), (50.87, 6.34, 4)]
        case .harz:
            mines = [(51.31, 11.88, 6), (51.62, 12.40, 7), (51.23, 12.38, 9), (51.36, 12.10, 4), (51.77, 11.43, 2.5), (52.14, 10.98, 4.5), (51.70, 12.42, 4), (51.13, 12.42, 5)]
        case .kanto:
            // Tokyo Bay, from Yokohama round to Kisarazu.
            fills = [[
                (35.44, 139.660), (35.49, 139.690), (35.52, 139.735), (35.55, 139.755), (35.60, 139.748), (35.625, 139.746), (35.645, 139.765), (35.662, 139.785),
                (35.657, 139.830), (35.655, 139.890), (35.680, 139.985), (35.660, 140.030), (35.630, 140.070), (35.600, 140.105), (35.575, 140.112),
                (35.530, 140.075), (35.490, 140.035), (35.440, 139.980), (35.385, 139.905), (35.33, 139.84), (35.38, 139.74), (35.40, 139.68),
            ]]
        case .suwon:
            flats = [
                [(37.505, 126.415), (37.505, 126.490), (37.440, 126.500), (37.425, 126.440), (37.450, 126.410)],                      // Yongjong-do
                [(37.425, 126.600), (37.432, 126.655), (37.385, 126.715), (37.320, 126.790), (37.260, 126.850), (37.225, 126.720), (37.280, 126.560)], // Songdo, Sihwa
                [(37.250, 126.690), (37.225, 126.850), (37.130, 126.900), (37.085, 126.780), (37.120, 126.680)],                      // Hwaong, Namyang
                [(37.010, 126.900), (36.960, 127.080), (36.860, 126.960), (36.840, 126.800), (36.930, 126.780)],                      // Asan, Sapkyo
                [(37.640, 126.560), (37.590, 126.680), (37.500, 126.680), (37.490, 126.620), (37.560, 126.560)],                      // Kimpo shore
                [(37.060, 126.560), (37.050, 126.680), (36.980, 126.700), (36.960, 126.560)],
            ]
            valleys = [(37.52, 127.32, 12), (37.945, 127.75, 14), (37.86, 127.69, 5), (37.73, 127.42, 3), (36.95, 128.02, 24)]
        case .hanoi:
            valleys = [(20.76, 105.10, 60), (21.83, 104.98, 28), (21.57, 105.70, 8), (21.33, 105.64, 5), (21.03, 105.46, 9)]
        case .thanhHoa:
            valleys = [(20.76, 105.10, 60), (19.87, 105.25, 20), (19.57, 105.55, 9), (21.03, 105.46, 9)]
        case .yalu:
            // The great lake behind the dam at Suiho is older than the war. These are not.
            valleys = [
                (40.06, 125.63, 14), (39.755, 125.67, 5), (40.06, 124.91, 5), (40.145, 124.67, 7), (39.91, 124.86, 3), (39.78, 125.03, 5), (39.82, 124.46, 3),
                (40.24, 123.77, 5), (40.12, 123.97, 7), (40.05, 123.75, 5), (40.05, 123.84, 5), (40.556, 126.03, 23), (39.606, 126.02, 6), (39.21, 125.87, 4), (39.02, 125.60, 6),
            ]
        case .leyte, .rabaul, .marianas, .okinawa, .normandy:
            break
        }
    }

    /// Still water smaller than this, in square kilometres, is newer than the war for the most part: gravel pits, farm ponds.
    static func smallestLake(_ region: Region) -> Double {
        switch region.theater {
        case .europe, .korea: return 1
        case .vietnam: return 0.6
        case .pacific: return 0.3
        }
    }
}

extension Region {
    typealias Point = (latitude: Double, longitude: Double)

    /// Bridges that were fought over, from bank to bank.
    var bridges: [(from: Point, to: Point)] {
        switch self {
        case .yalu: return [((40.1200, 124.3885), (40.1110, 124.3990))]             // Antung and Sinuiju
        case .thanhHoa: return [((19.8350, 105.7922), (19.8395, 105.7942))]         // Ham Rong
        case .hanoi: return [((21.0400, 105.8500), (21.0472, 105.8675))]            // Paul Doumer, now Long Bien
        case .suwon: return [((37.5130, 126.9432), (37.5235, 126.9500))]            // Seoul and Yongdungpo
        case .ruhr:
            return [
                ((50.9413, 6.9600), (50.9416, 6.9715)), ((51.2310, 6.7650), (51.2303, 6.7755)),       // Cologne, Düsseldorf
                ((51.8490, 5.8705), (51.8580, 5.8715)), ((51.9720, 5.9115), (51.9780, 5.9120)),       // Nijmegen, Arnhem
            ]
        case .ardennes: return [((50.5785, 7.2400), (50.5803, 7.2470)), ((50.9413, 6.9600), (50.9416, 6.9715))]    // Remagen, Cologne
        case .normandy, .harz, .rabaul, .marianas, .okinawa, .leyte, .kanto: return []
        }
    }

    /// Whether a place lies inside an outline.
    func outline(_ outline: Changes.Outline) -> @Sendable (Double, Double) -> Bool {
        let corners = outline.map { place(latitude: $0.0, longitude: $0.1) }
        let low = corners.reduce(SIMD2(repeating: Double.infinity)) { simd_min($0, $1) }, high = corners.reduce(-SIMD2(repeating: Double.infinity)) { simd_max($0, $1) }
        return { x, z in
            guard x >= low.x, x <= high.x, z >= low.y, z <= high.y else { return false }
            var isInside = false
            var last = corners[corners.count - 1]
            for corner in corners {
                if (corner.y > z) != (last.y > z), x < (last.x - corner.x) * (z - corner.y) / (last.y - corner.y) + corner.x { isInside.toggle() }
                last = corner
            }
            return isInside
        }
    }

    /// Square kilometres that a large river has already drained where it comes on to the map.
    var inflows: [(latitude: Double, longitude: Double, area: Double)] {
        switch self {
        case .normandy: return [(49.36, 1.10, 74_000)]
        case .ardennes: return [(49.62, 5.05, 7_500), (49.43, 6.36, 11_500), (50.36, 7.60, 138_000), (50.40, 4.45, 2_800)]
        case .ruhr: return [(50.62, 5.70, 20_500), (50.60, 7.22, 141_000), (51.62, 8.15, 2_500), (51.40, 8.20, 1_900), (50.80, 7.95, 1_000)]
        case .harz: return [(51.70, 12.95, 58_000), (51.08, 11.75, 17_000), (51.10, 12.80, 5_000), (52.40, 12.95, 16_000), (51.45, 9.60, 13_000), (51.30, 12.95, 2_000)]
        case .kanto: return [(36.30, 139.30, 5_000), (36.36, 139.95, 1_500)]
        case .yalu: return [(40.80, 125.65, 45_000), (40.05, 126.25, 4_500), (40.80, 124.35, 3_000)]
        case .suwon: return [(38.55, 127.05, 2_500), (38.40, 127.55, 3_500), (37.10, 128.30, 6_500), (38.15, 128.30, 1_800)]
        case .hanoi: return [(22.10, 104.45, 48_000), (21.05, 104.45, 45_000), (22.15, 105.10, 30_000), (22.15, 105.75, 1_500)]
        case .thanhHoa: return [(20.45, 104.60, 17_000), (21.15, 105.10, 50_000), (21.20, 105.60, 145_000), (19.75, 104.70, 6_000)]
        case .rabaul, .marianas, .okinawa, .leyte: return []
        }
    }
}
