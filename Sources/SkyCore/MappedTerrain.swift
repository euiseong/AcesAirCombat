import Foundation
import simd

/// The lie of the land at one point, before anything grows on it.
public struct Relief: Sendable {
    /// Of the surface, water included.
    public var height: Double
    /// Of the water. Negative on land, and more so farther from the shore, so that its zero line is the waterline.
    public var depth: Double
    /// 1 on a river, 0 on the sea.
    public var fresh = 0.0
    /// Height above the nearest plain or valley floor.
    public var rise = 0.0
    /// 1 on an airfield, fading to 0 around it.
    public var levelled = 0.0

    public init(height: Double, depth: Double) {
        self.height = height
        self.depth = depth
    }
}

/// What covers the ground. 0.5 is the edge of a wood, a town or the farmland, so edges stay sharp when interpolated.
public struct GroundCover: Sendable {
    public var forest = 0.0
    public var town = 0.0
    public var farm = 0.0
    /// Metres to the middle of the nearest road, up to `GroundCover.farFromRoad`.
    public var road = GroundCover.farFromRoad

    public static let farFromRoad = 240.0

    public init() {}
}

/// The country of a region as it was measured, with what is too small for the measurements added by noise: gullies, the
/// ragged edges of woods. The same point always gives the same answer.
public struct MappedTerrain: TerrainSource {
    public let region: Region
    public private(set) var airfields: [Airfield]
    public var theater: Theater { region.theater }
    public var look: GroundLook { region.look }

    let ground: Ground
    private let detail: NoiseBank
    private let growth: NoiseBank

    // Airfields again, packed so that height() can rule them all out at once.
    private var padX = SIMD8<Double>(repeating: 1e9)
    private var padZ = SIMD8<Double>(repeating: 1e9)

    /// Ground that is dead level around the runway, and the distance over which it runs out into the landscape.
    static let padMargin = 260.0
    static let padHalfWidth = 420.0
    static let padBlend = 1_500.0

    /// Reads the map. The game shares the ones it has read: see `of`.
    public init(reading region: Region) {
        self.region = region
        ground = MapFolder.ground(of: region)
        let seed = UInt32(Region.allCases.firstIndex(of: region)!) * 40
        detail = NoiseBank(SIMD4(410, 220, 108, 52), seed: seed + 11)
        growth = NoiseBank(SIMD4(3_100, 1_150, 420, 8_000), seed: seed + 23)
        airfields = []

        // The land has to exist before a level place can be looked for on it.
        let placed = AirfieldPlan.plans(for: region).map { $0.settle(on: self) }
        precondition(placed.count <= 8, "the packed airfield positions hold eight")
        airfields = placed
        for (index, field) in placed.enumerated() {
            padX[index] = field.center.x
            padZ[index] = field.center.z
        }
    }

    /// Reads the map the first time it is asked for, which takes a moment, and keeps the last few.
    public static func of(_ region: Region) -> MappedTerrain { shelf.terrain(region) }

    /// The same without waiting: nil while it has not been read.
    public static func ifRead(_ region: Region) -> MappedTerrain? { shelf.terrainIfRead(region) }

    private static let shelf = Shelf()

    private final class Shelf: @unchecked Sendable {
        /// Each takes some 70 MB.
        private static let room = 3
        private let lock = NSCondition()
        private var terrains: [(region: Region, terrain: MappedTerrain)] = []
        private var reading: Set<Region> = []

        func terrainIfRead(_ region: Region) -> MappedTerrain? {
            lock.lock()
            defer { lock.unlock() }
            return terrains.first { $0.region == region }?.terrain
        }

        func terrain(_ region: Region) -> MappedTerrain {
            lock.lock()
            defer { lock.unlock() }
            while true {
                if let index = terrains.firstIndex(where: { $0.region == region }) {
                    // The latest wanted goes to the end.
                    if index < terrains.count - 1 { terrains.append(terrains.remove(at: index)) }
                    return terrains[terrains.count - 1].terrain
                }
                if reading.insert(region).inserted { break }
                lock.wait()
            }
            lock.unlock()
            let terrain = MappedTerrain(reading: region)
            lock.lock()
            reading.remove(region)
            terrains.append((region, terrain))
            if terrains.count > Self.room { terrains.removeFirst() }
            lock.broadcast()
            return terrain
        }
    }

    public func height(x: Double, z: Double) -> Double { relief(x: x, z: z).height }

    /// Far beyond anything the game reaches the ground just repeats its last value. Whole-number cell indices would
    /// overflow out there, and a stray NaN from the simulation must not bring the game down.
    @inline(__always)
    private static func onMap(_ value: Double) -> Double { min(max(-2_000_000, value), 2_000_000) }

    public func relief(x: Double, z: Double) -> Relief {
        let x = Self.onMap(x), z = Self.onMap(z)
        var ground = naturalRelief(x, z)
        // Beyond its edge the map runs backwards. Mountains sink there, or a second Fuji would stand behind the first.
        let beyond = max(abs(x), abs(z)) - GroundMap.reach
        if beyond > 0 {
            let share = 1 - 0.85 * smoothstep(beyond, edge0: 0, edge1: 18_000)
            ground.height *= share
            ground.rise *= share
        }
        let dx = padX - x, dz = padZ - z
        let distances = dx * dx + dz * dz
        let nearest = distances.min()
        let reach = 4_000.0
        guard nearest < reach * reach else { return ground }
        for index in airfields.indices where distances[index] == nearest {
            let field = airfields[index], away = field.distanceFromPad(x: x, z: z)
            let weight = 1 - smoothstep(away, edge0: 0, edge1: Self.padBlend)
            guard weight > 0 else { break }
            // Streams and ponds have been led round the field; what is left of the water keeps its own level.
            let dry = 1 - smoothstep(away, edge0: 30, edge1: 220)
            if ground.depth > -3 && dry > 0 { ground.depth = lerp(ground.depth, -3, dry) }
            let share = ground.depth > 0 ? 0 : weight * smoothstep(-ground.depth, edge0: 0, edge1: 2.5)
            ground.height = lerp(ground.height, field.center.y, max(share, dry * weight))
            ground.rise *= 1 - weight
            ground.levelled = weight
        }
        return ground
    }

    /// The country without its airfields.
    @inline(__always)
    func naturalRelief(_ x: Double, _ z: Double) -> Relief {
        let u = Ground.folded(x), v = Ground.folded(z)
        let small = detail(x, z)
        // The shore is drawn on a grid of 50 m; a little noise takes the corners off.
        var inside = Double(ground.shore(u, v))
        if abs(inside) < 300 { inside += Double((small.value * SIMD4<Float>(0, 9, 9, 4)).sum()) }
        let fresh = Double(ground.freshness(u, v))

        let measured = ground.height(u, v)
        var land = Double(measured.height)
        let slope = Double((measured.east * measured.east + measured.south * measured.south).squareRoot())

        guard inside < 0 else {
            let sea = seaDepth(inside, small.value, x, z), river = min(inside * 0.03 + 0.01, 7)
            land = max(land, 0) * smoothstep(fresh, edge0: 0.35, edge1: 0.8)
            _ = ground.cutStreams(u, v, into: &land)
            var water = Relief(height: land, depth: lerp(sea, river, smoothstep(fresh, edge0: 0.2, edge1: 0.8)))
            water.fresh = fresh
            return water
        }

        // Spurs and gullies on the slopes, a gentle swell on the plains.
        let away = -inside
        let steep = smoothstep(slope, edge0: 0.05, edge1: 0.6)
        let shape = Double(small.gullies(SIMD4(5, 15, 9, 4))) * steep + Double((small.value * SIMD4<Float>(1.6, 0.8, 0.4, 0.2)).sum()) * (1 - steep)
        land += shape * smoothstep(away, edge0: 20, edge1: 260)
        land = max(land, 0)
        let depthPerMetre = lerp(0.015, 0.035, fresh)
        var depth = max(-away * depthPerMetre, -64)
        // At the sea the land begins at its level; along rivers the measurements themselves see to that.
        if fresh < 0.8 { land *= lerp(smoothstep(away, edge0: 0, edge1: 45), 1, smoothstep(fresh, edge0: 0.35, edge1: 0.8)) }
        // What the tide leaves bare.
        if land < 0.55 && fresh < 0.5 {
            let mud = 0.12 + 0.3 * max(Double(small.value[1] + 0.6 * small.value[2]) + 0.35, 0)
            land = max(land, min(mud, away * 0.01))
            depth = max(depth, -land - 0.02)
        }

        var out = Relief(height: land, depth: depth)
        out.fresh = fresh > 0.5 ? 1 : 0
        if let bank = ground.cutStreams(u, v, into: &out.height) {
            if bank <= 0 {
                out.depth = min(-bank * 0.06 + 0.01, 4)
                out.fresh = 1
                return out
            }
            if -bank * 0.05 > out.depth {
                out.depth = -bank * 0.05
                out.fresh = 1
            }
        }
        out.rise = max(out.height - Double(ground.floor(u, v)), 0)
        return out
    }

    /// Off the shore, m. The measurements stop at the water, so this is what such coasts are like.
    @inline(__always)
    private func seaDepth(_ offshore: Double, _ small: SIMD4<Float>, _ x: Double, _ z: Double) -> Double {
        switch look.sea {
        case .europe: return min(offshore * 0.012 + 0.01, 60)
        case .vietnam: return min(offshore * 0.0035 + 0.02, 40)
        case .korea: return min(0.02 + offshore * 0.0022 + max(offshore - 4_000, 0) * 0.006, 60)
        case .pacific:
            // Sand, a lagoon, the reef that breaks the swell, then the drop into deep water.
            guard offshore < 5_000 else { return 64 }
            let wide = growth(x, z).value
            let reef = 420 + 1_500 * max(Double(wide[0]) * 1.3 + Double(wide[1]) * 0.8 + 0.15, 0)
            let share = offshore / reef
            if share < 1 {
                let lagoon = 5 + 10 * Double(wide[2])
                return min(offshore * 0.05, 0.9 + max(lagoon, 1) * 4 * share * (1 - share)) + 0.02
            }
            return min(0.92 + (offshore - reef) * 0.09, 64)
        }
    }

    /// - Parameter slope: rise over run of the ground here, which the caller has usually worked out already
    public func cover(x: Double, z: Double, relief: Relief, slope: Double) -> GroundCover {
        let x = Self.onMap(x), z = Self.onMap(z)
        // Nothing stands in deep water but bridges.
        if relief.depth > 1 {
            var cover = GroundCover()
            cover.road = min(ground.road(Ground.folded(x), Ground.folded(z)), GroundCover.farFromRoad)
            return cover
        }
        let wide = simd_double(growth(x, z).value), small = simd_double(detail(x, z).value)
        // The picture has cells of 100 m. Bending it hides their rows, and noise gives the edges bays and spits.
        let u = Ground.folded(x + small[1] * 60 + wide[2] * 70), v = Ground.folded(z + small[2] * 60 - wide[1] * 70)
        let share = simd_double(ground.cover(u, v)), ragged = small[1] * 0.35 + small[2] * 0.3
        let dry = -relief.depth
        var cover = GroundCover()
        let shore = smoothstep(relief.height, edge0: 0.5, edge1: look.land == .pacific ? 3 : 1.6) * smoothstep(dry, edge0: 0.2, edge1: 1.2)
        cover.town = (0.5 + (share.y - 0.5) * 1.5 + ragged * 0.6).clamped(0, 1) * shore * (1 - smoothstep(slope, edge0: 0.16, edge1: 0.32))
        cover.farm = (0.5 + (share.z - 0.42) * 1.7 + ragged * 0.6).clamped(0, 1) * shore * (1 - smoothstep(slope, edge0: 0.22, edge1: 0.45))
        var wood = 0.5 + (share.x - 0.5) * 1.6 + ragged
        switch region.theater {
        case .korea:
            // The hills were cut bare for fuel; pines were left on the shaded and the steeper slopes.
            wood = min(wood, 0.5 + (wide[0] * 1.5 + wide[1] + wide[2] * 0.5 + slope * 0.6 - 0.16 - smoothstep(relief.height, edge0: 750, edge1: 1_150) * 0.4) * 2.2)
        case .vietnam:
            // Jungle came down to the foot of the hills.
            wood = max(wood, 0.5 + smoothstep(relief.rise, edge0: 30, edge1: 130) * 0.9 - 0.55 + wide[1] * 1.4 + ragged)
        case .europe, .pacific:
            break
        }
        cover.forest = wood.clamped(0, 1) * shore * (1 - cover.town)
        cover.farm *= 1 - 0.8 * smoothstep(cover.forest, edge0: 0.5, edge1: 0.7)
        cover.road = ground.road(Ground.folded(x), Ground.folded(z)) + max(slope - 0.22, 0) * 80
        // Farmland and trees come up to the edge of the airfield, though the ground is levelled well beyond it.
        let open = 1 - smoothstep(relief.levelled, edge0: 0.93, edge1: 0.995)
        cover.forest *= open
        cover.town *= open
        cover.farm *= open
        cover.road = lerp(GroundCover.farFromRoad, min(cover.road, GroundCover.farFromRoad), open)
        return cover
    }

    public func surface(x: Double, z: Double) -> Surface {
        if airfields.contains(where: { $0.isRunway(x: x, z: z) }) { return .runway }
        let ground = relief(x: x, z: z)
        if ground.depth > 0 { return .water }
        let step = 8.0
        let slopeX = (height(x: x + step, z: z) - height(x: x - step, z: z)) / (2 * step)
        let slopeZ = (height(x: x, z: z + step) - height(x: x, z: z - step)) / (2 * step)
        let slope = (slopeX * slopeX + slopeZ * slopeZ).squareRoot()
        if ground.fresh < 0.5 && ground.height < 2.5 && ground.depth > -1.2 && ground.levelled < 0.5 { return .beach }
        let cover = cover(x: x, z: z, relief: ground, slope: slope)
        if cover.town > 0.5 { return .town }
        if slope > 0.95 { return .rock }
        if cover.forest > 0.5 { return .forest }
        if look.land == .korea {
            // As in the ground shader, less its noise: on the heights and on slopes that face away from the sun.
            let southward = -slopeZ / (1 + slope * slope).squareRoot()
            let cold = (ground.height - 900) / 1_100 - 1.3 * southward - max(slope - 0.55, 0) * 1.3
            if cold > 0.26 && ground.height > 300 { return .snow }
        }
        if look.isSnowy && ground.height > 300 { return .snow }
        return slope > 0.7 ? .rock : .farmland
    }
}

private extension NoiseSample {
    /// Fine relief of steep ground: rounded spurs with sharp little gullies between them.
    @inline(__always)
    func gullies(_ height: SIMD4<Float>) -> Float {
        // The bottom of each gully is rounded over about ten metres, or the grid it is drawn on would show as teeth.
        let across = 11.5 * (value * value + SIMD4(0.0018, 0.0078, 0.033, 0.13))
        let spurs = (across / (1 + across)).squareRoot() - 0.55
        return (spurs * height).sum()
    }
}

public extension Airfield {
    /// Position along the runway and to its right, seen from the middle and looking down `heading`.
    func runwayCoordinates(x: Double, z: Double) -> (along: Double, across: Double) {
        let east = x - center.x, south = z - center.z
        let s = sin(heading), c = cos(heading)
        return (east * s - south * c, east * c + south * s)
    }

    func isRunway(x: Double, z: Double) -> Bool {
        let place = runwayCoordinates(x: x, z: z)
        return abs(place.along) <= length / 2 && abs(place.across) <= width / 2
    }

    internal func distanceFromPad(x: Double, z: Double) -> Double {
        let place = runwayCoordinates(x: x, z: z)
        let along = max(abs(place.along) - length / 2 - MappedTerrain.padMargin, 0)
        let across = max(abs(place.across) - MappedTerrain.padHalfWidth, 0)
        return (along * along + across * across).squareRoot()
    }
}

/// Where an airfield was, or is wanted. The exact spot is the most level dry ground found nearby.
public struct AirfieldPlan: Sendable {
    let name: Phrase
    public let side: Side
    public let latitude: Double, longitude: Double
    let heading: Double           // degrees
    let length: Double, width: Double
    /// The base was real, but lay far beyond the edge of the map. This one stands in for it.
    public internal(set) var isInvented = false

    public static func plans(for region: Region) -> [AirfieldPlan] {
        let sizes: (length: Double, width: Double)
        switch region.theater {
        case .europe: sizes = (1_600, 46)
        case .pacific: sizes = (1_500, 46)
        case .korea: sizes = (2_300, 50)
        case .vietnam: sizes = (2_800, 55)
        }
        func real(_ korean: String, _ english: String, _ side: Side, _ latitude: Double, _ longitude: Double, _ heading: Double) -> AirfieldPlan {
            AirfieldPlan(name: Phrase(korean, english), side: side, latitude: latitude, longitude: longitude, heading: heading, length: sizes.length, width: sizes.width)
        }
        func invented(_ latitude: Double, _ longitude: Double, _ heading: Double) -> AirfieldPlan {
            var plan = real("전방 기지(가상)", "Forward base (fictional)", .unitedStates, latitude, longitude, heading)
            plan.isInvented = true
            return plan
        }
        switch region {
        case .normandy:
            return [
                real("생피에르뒤몽", "Saint-Pierre-du-Mont", .unitedStates, 49.387, -0.950, 90), real("뵈즈빌", "Beuzeville", .unitedStates, 49.420, -1.300, 50),
                real("르몰레", "Le Molay", .unitedStates, 49.255, -0.885, 40),
                real("카르피케", "Carpiquet", .opponent, 49.173, -0.450, 125), real("보몽르로제", "Beaumont-le-Roger", .opponent, 49.100, 0.770, 50),
                real("알랑송", "Alençon", .opponent, 48.450, 0.110, 70),
            ]
        case .ardennes:
            return [
                real("플로렌", "Florennes", .unitedStates, 50.243, 4.646, 80), real("생트롱", "Saint-Trond", .unitedStates, 50.790, 5.200, 60),
                real("잔트바일러", "Sandweiler", .unitedStates, 49.627, 6.212, 60),
                real("본항겔라어", "Bonn-Hangelar", .opponent, 50.769, 7.163, 110), real("쾰른반", "Cologne-Wahn", .opponent, 50.866, 7.143, 140),
                real("벵거로어", "Wengerohr", .opponent, 49.970, 6.940, 50),
            ]
        case .ruhr:
            return [
                real("아슈", "Asch", .unitedStates, 51.000, 5.590, 60), real("마스트리흐트", "Maastricht", .unitedStates, 50.914, 5.777, 40),
                real("트벤테", "Twente", .opponent, 52.276, 6.889, 60), real("라이네", "Rheine", .opponent, 52.291, 7.387, 100),
                real("도르트문트", "Dortmund", .opponent, 51.518, 7.613, 60), real("뒤셀도르프", "Düsseldorf", .opponent, 51.281, 6.757, 50),
            ]
        case .harz:
            return [
                invented(52.42, 10.12, 90),
                real("마그데부르크동", "Magdeburg-Ost", .opponent, 52.074, 11.690, 90), real("할버슈타트", "Halberstadt", .opponent, 51.920, 11.050, 90),
                real("쾨텐", "Köthen", .opponent, 51.720, 11.950, 70), real("바굼", "Waggum", .opponent, 52.319, 10.556, 80),
            ]
        case .rabaul:
            return [
                invented(-4.15, 152.45, 120),
                real("라쿠나이", "Lakunai", .opponent, -4.220, 152.185, 150), real("부나카나우", "Vunakanau", .opponent, -4.335, 152.050, 120),
                real("라포포", "Rapopo", .opponent, -4.350, 152.315, 160), real("토베라", "Tobera", .opponent, -4.390, 152.240, 140),
            ]
        case .marianas:
            return [
                real("이즐리", "Isely", .unitedStates, 15.119, 145.729, 70),
                real("우시곶", "Ushi Point", .opponent, 15.075, 145.638, 90), real("로타", "Rota", .opponent, 14.174, 145.243, 90),
                real("아가냐", "Agana", .opponent, 13.484, 144.797, 60),
            ]
        case .okinawa:
            return [
                real("욘탄", "Yontan", .unitedStates, 26.395, 127.740, 20), real("가데나", "Kadena", .unitedStates, 26.356, 127.768, 50),
                real("도쿠노시마", "Tokunoshima", .opponent, 27.836, 128.881, 10),
            ]
        case .leyte:
            return [
                real("타클로반", "Tacloban", .unitedStates, 11.228, 125.028, 0), real("둘라그", "Dulag", .unitedStates, 10.950, 125.010, 90),
                real("발렌시아", "Valencia", .opponent, 11.100, 124.590, 160), real("라훅", "Lahug", .opponent, 10.330, 123.905, 50),
            ]
        case .kanto:
            return [
                real("아쓰기", "Atsugi", .opponent, 35.455, 139.450, 0), real("조후", "Chofu", .opponent, 35.672, 139.528, 170),
                real("모바라", "Mobara", .opponent, 35.440, 140.310, 50), real("가스미가우라", "Kasumigaura", .opponent, 36.035, 140.193, 50),
            ]
        case .yalu:
            return [
                invented(39.42, 125.55, 10),
                real("랑터우(안둥)", "Langtou (Antung)", .opponent, 40.025, 124.287, 0), real("다둥거우", "Tatungkou", .opponent, 39.900, 124.120, 30),
                real("의주", "Uiju", .opponent, 40.150, 124.500, 60),
            ]
        case .suwon:
            return [real("김포", "Kimpo", .opponent, 37.558, 126.790, 140), real("수원", "Suwon", .opponent, 37.240, 127.007, 150)]
        case .hanoi:
            return [
                invented(20.36, 105.72, 140),
                real("푹옌", "Phuc Yen", .opponent, 21.221, 105.807, 110), real("자럼", "Gia Lam", .opponent, 21.041, 105.886, 30),
                real("깹", "Kep", .opponent, 21.394, 106.261, 70), real("옌바이", "Yen Bai", .opponent, 21.730, 104.850, 140), real("호아락", "Hoa Lac", .opponent, 21.035, 105.490, 80),
            ]
        case .thanhHoa:
            return [real("바이트엉", "Bai Thuong", .opponent, 19.902, 105.468, 130), real("호아락", "Hoa Lac", .opponent, 21.035, 105.490, 80)]
        }
    }

    func settle(on terrain: MappedTerrain) -> Airfield {
        let bearing = heading.radians
        let forward = (x: sin(bearing), z: -cos(bearing))
        let right = (x: cos(bearing), z: sin(bearing))
        let halfLength = length / 2 + MappedTerrain.padMargin
        let halfWidth = MappedTerrain.padHalfWidth

        /// Average height of the ground to be levelled, and how unsuitable it is.
        func survey(_ centerX: Double, _ centerZ: Double) -> (height: Double, cost: Double) {
            var low = Double.infinity, high = -Double.infinity, total = 0.0, wet = 0.0
            for along in -3...3 {
                for across in -2...2 {
                    // The outer points lie in the slope that joins the field to the country around it.
                    let u = Double(along) / 2 * halfLength, v = Double(across) * (halfWidth + 350)
                    let ground = terrain.naturalRelief(centerX + forward.x * u + right.x * v, centerZ + forward.z * u + right.z * v)
                    low = min(low, ground.height)
                    high = max(high, ground.height)
                    total += ground.height
                    // Water next to the field is fine, water on it is not.
                    let onField = abs(along) <= 2 && abs(across) <= 1
                    if ground.depth > (onField ? -1.5 : 0) { wet += onField ? 400 : 25 }
                }
            }
            return (max(total / 35, 3.5), high - low + wet)
        }

        let wanted = terrain.region.place(latitude: latitude, longitude: longitude)
        var best = (x: wanted.x, z: wanted.y, height: 0.0, cost: Double.infinity)
        // Rings outward from the wanted place, so that ties go to the nearest one. A real field stays close to where it was.
        for ring in 0..<(isInvented ? 30 : 16) {
            let radius = Double(ring) * (isInvented ? 450 : 200)
            let steps = max(1, ring * 6)
            for step in 0..<steps {
                let angle = 2 * Double.pi * Double(step) / Double(steps)
                let px = wanted.x + radius * cos(angle), pz = wanted.y + radius * sin(angle)
                if max(abs(px), abs(pz)) > 94_000 { continue }     // keep clear of the edge of the map
                let result = survey(px, pz)
                let cost = result.cost + radius * (isInvented ? 0.002 : 0.008)
                if cost < best.cost { best = (px, pz, result.height, cost) }
            }
            if best.cost < 12 { break }
        }
        return Airfield(
            name: name, center: Vec3(best.x, best.height, best.z), heading: bearing,
            length: length, width: width, side: side
        )
    }
}
