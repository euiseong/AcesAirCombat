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

/// Ground and sea of one theater, computed from noise alone. The same point always gives the same answer.
/// It has the character of the real region, not its map, and goes on without end past the playable 200 km.
public struct TheaterTerrain: TerrainSource {
    public let theater: Theater
    public private(set) var airfields: [Airfield]

    let broad: NoiseBank
    let hills: NoiseBank
    let detail: NoiseBank
    let growth: NoiseBank

    // Airfields again, packed so that height() can rule them all out at once.
    private var padX = SIMD8<Double>(repeating: 1e9)
    private var padZ = SIMD8<Double>(repeating: 1e9)

    /// Ground that is dead level around the runway, and the distance over which it runs out into the landscape.
    static let padMargin = 260.0
    static let padHalfWidth = 420.0
    static let padBlend = 1_500.0

    public init(theater: Theater) {
        self.theater = theater
        switch theater {
        case .europe:
            broad = NoiseBank(SIMD4(27_000, 23_000, 6_800, 5_600), seed: 11)
            hills = NoiseBank(SIMD4(10_500, 4_900, 2_300, 1_150), seed: 23)
            detail = NoiseBank(SIMD4(540, 260, 125, 60), seed: 37)
            growth = NoiseBank(SIMD4(3_600, 1_350, 520, 9_000), seed: 41)
        case .pacific:
            broad = NoiseBank(SIMD4(9_500, 3_700, 1_500, 21_000), seed: 53)
            hills = NoiseBank(SIMD4(3_300, 1_700, 800, 390), seed: 61)
            detail = NoiseBank(SIMD4(420, 200, 96, 47), seed: 71)
            growth = NoiseBank(SIMD4(3_100, 1_200, 430, 700), seed: 83)
        case .korea:
            broad = NoiseBank(SIMD4(30_000, 25_000, 8_200, 4_700), seed: 97)
            hills = NoiseBank(SIMD4(6_800, 3_200, 1_500, 720), seed: 101)
            detail = NoiseBank(SIMD4(350, 170, 82, 41), seed: 113)
            growth = NoiseBank(SIMD4(2_600, 900, 340, 7_000), seed: 127)
        case .vietnam:
            broad = NoiseBank(SIMD4(33_000, 27_000, 8_800, 5_900), seed: 131)
            hills = NoiseBank(SIMD4(9_800, 4_600, 2_150, 1_020), seed: 149)
            detail = NoiseBank(SIMD4(480, 225, 108, 52), seed: 157)
            growth = NoiseBank(SIMD4(2_900, 1_000, 380, 8_000), seed: 167)
        }
        airfields = []

        // The land has to exist before a level place can be looked for on it.
        let placed = AirfieldPlan.plans(for: theater).map { $0.settle(on: self) }
        precondition(placed.count <= 8, "the packed airfield positions hold eight")
        airfields = placed
        for (index, field) in placed.enumerated() {
            padX[index] = field.center.x
            padZ[index] = field.center.z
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
        let dx = padX - x, dz = padZ - z
        let distances = dx * dx + dz * dz
        let nearest = distances.min()
        let reach = 4_000.0
        guard nearest < reach * reach else { return ground }
        for index in airfields.indices where distances[index] == nearest {
            let field = airfields[index]
            let weight = 1 - smoothstep(field.distanceFromPad(x: x, z: z), edge0: 0, edge1: Self.padBlend)
            guard weight > 0 else { break }
            ground.height = lerp(ground.height, field.center.y, weight)
            ground.rise *= 1 - weight
            ground.levelled = weight
        }
        return ground
    }

    @inline(__always)
    func naturalRelief(_ x: Double, _ z: Double) -> Relief {
        switch theater {
        case .europe: return europeRelief(x, z)
        case .pacific: return pacificRelief(x, z)
        case .korea: return koreaRelief(x, z)
        case .vietnam: return vietnamRelief(x, z)
        }
    }

    /// - Parameter slope: rise over run of the ground here, which the caller has usually worked out already
    public func cover(x: Double, z: Double, relief: Relief, slope: Double) -> GroundCover {
        guard relief.depth < 5 else { return GroundCover() }
        let x = Self.onMap(x), z = Self.onMap(z)
        var cover: GroundCover
        switch theater {
        case .europe: cover = europeCover(x, z, relief, slope)
        case .pacific: cover = pacificCover(x, z, relief, slope)
        case .korea: cover = koreaCover(x, z, relief, slope)
        case .vietnam: cover = vietnamCover(x, z, relief, slope)
        }
        // Farmland and trees come up to the edge of the airfield, though the ground is levelled well beyond it.
        let open = 1 - smoothstep(relief.levelled, edge0: 0.93, edge1: 0.995)
        cover.forest *= open
        cover.town *= open
        cover.farm *= open
        cover.road = lerp(GroundCover.farFromRoad, cover.road, open)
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
        if ground.fresh < 0.5 && ground.height < 2.5 && ground.depth > -2.5 && ground.levelled < 0.5 { return .beach }
        let cover = cover(x: x, z: z, relief: ground, slope: slope)
        if cover.town > 0.5 { return .town }
        if slope > 0.95 { return .rock }
        if cover.forest > 0.5 { return .forest }
        if theater == .korea {
            // As in the ground shader, less its noise: on the heights and on slopes that face away from the sun.
            let southward = -slopeZ / (1 + slope * slope).squareRoot()
            let cold = (ground.height - 900) / 1_100 - 1.3 * southward - max(slope - 0.55, 0) * 1.3
            if cold > 0.26 && ground.height > 300 { return .snow }
        }
        return slope > 0.7 ? .rock : .farmland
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
        let along = max(abs(place.along) - length / 2 - TheaterTerrain.padMargin, 0)
        let across = max(abs(place.across) - TheaterTerrain.padHalfWidth, 0)
        return (along * along + across * across).squareRoot()
    }
}

/// Where an airfield is wanted. The exact spot is the most level dry ground found nearby.
struct AirfieldPlan {
    let name: String
    let side: Side
    let x: Double, z: Double      // km
    let heading: Double           // degrees
    let length: Double, width: Double

    /// All names are invented.
    static func plans(for theater: Theater) -> [AirfieldPlan] {
        func plan(_ name: String, _ side: Side, _ x: Double, _ z: Double, _ heading: Double, _ length: Double, _ width: Double) -> AirfieldPlan {
            AirfieldPlan(name: name, side: side, x: x, z: z, heading: heading, length: length, width: width)
        }
        switch theater {
        case .europe:
            return [
                plan("라임브룩", .unitedStates, -72, -22, 95, 1_700, 46),
                plan("세인트오렐", .unitedStates, -58, 24, 60, 1_600, 46),
                plan("메이플힐", .unitedStates, -14, -30, 120, 1_500, 46),
                plan("발덴하임", .opponent, 62, 34, 80, 1_700, 50),
                plan("크로이츠펠트", .opponent, 30, 70, 45, 1_600, 50),
                plan("노이엔호프", .opponent, 80, -12, 110, 1_500, 50),
            ]
        case .pacific:
            return [
                plan("터너", .unitedStates, 36, 50, 100, 1_700, 50),
                plan("산호곶", .unitedStates, 90, 26, 60, 1_400, 46),
                plan("구로이와", .opponent, -36, -46, 80, 1_600, 50),
                plan("시라하마", .opponent, -92, -34, 130, 1_300, 46),
            ]
        case .korea:
            return [
                plan("송담", .unitedStates, -44, 58, 145, 2_500, 50),
                plan("은하리", .unitedStates, -40, 88, 160, 2_400, 50),
                plan("금곡", .unitedStates, 4, 62, 120, 2_200, 46),
                plan("청람", .opponent, -34, -88, 50, 2_300, 55),
                plan("백석", .opponent, 10, -96, 70, 2_200, 55),
                plan("노들", .opponent, -46, -34, 170, 2_000, 50),
            ]
        case .vietnam:
            return [
                plan("다오선", .unitedStates, 42, 90, 150, 3_000, 55),
                plan("해리건", .unitedStates, -80, 70, 100, 3_000, 55),
                plan("푸옌방", .opponent, 14, -12, 110, 2_800, 60),
                plan("동라이", .opponent, 48, 4, 70, 2_500, 55),
                plan("반쿠옛", .opponent, -14, 34, 130, 2_500, 55),
                plan("랑선", .opponent, 34, -38, 40, 2_300, 55),
            ]
        }
    }

    func settle(on terrain: TheaterTerrain) -> Airfield {
        let bearing = heading.radians
        let forward = (x: sin(bearing), z: -cos(bearing))
        let right = (x: cos(bearing), z: sin(bearing))
        let halfLength = length / 2 + TheaterTerrain.padMargin
        let halfWidth = TheaterTerrain.padHalfWidth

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

        var best = (x: x * 1_000, z: z * 1_000, height: 0.0, cost: Double.infinity)
        // Rings outward from the wanted place, so that ties go to the nearest one.
        for ring in 0..<30 {
            let radius = Double(ring) * 450
            let steps = max(1, ring * 6)
            for step in 0..<steps {
                let angle = 2 * Double.pi * Double(step) / Double(steps)
                let px = x * 1_000 + radius * cos(angle), pz = z * 1_000 + radius * sin(angle)
                if max(abs(px), abs(pz)) > 94_000 { continue }     // keep clear of the edge of the map
                let result = survey(px, pz)
                let cost = result.cost + radius * 0.002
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
