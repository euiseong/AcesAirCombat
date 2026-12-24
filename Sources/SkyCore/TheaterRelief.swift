import Foundation
import simd

// The shape of the land in each theater. Distances are in metres; `inland` is the distance from the sea,
// negative offshore, and `bank` the distance from the edge of a river, negative on its water.

private extension NoiseSample {
    /// Adds the layers up, holding fine relief back where the coarser layers are already steep. That is roughly
    /// what water does to a landscape: smooth valley floors, rough slopes.
    @inline(__always)
    func eroded(_ height: SIMD4<Float>, sharpness: Float, slopeX: inout Float, slopeZ: inout Float) -> Float {
        var sum: Float = 0
        for i in 0..<4 {
            slopeX += self.slopeX[i] * height[i]
            slopeZ += self.slopeZ[i] * height[i]
            sum += value[i] * height[i] / (1 + sharpness * (slopeX * slopeX + slopeZ * slopeZ))
        }
        return sum
    }

    /// Fine relief of steep ground: rounded spurs with sharp little gullies between them.
    @inline(__always)
    func gullies(_ height: SIMD4<Float>) -> Float {
        // The bottom of each gully is rounded over about ten metres, or the grid it is drawn on would show as teeth.
        let across = 11.5 * (value * value + SIMD4(0.0018, 0.0078, 0.033, 0.13))
        let spurs = (across / (1 + across)).squareRoot() - 0.55
        return (spurs * height).sum()
    }

    /// 1 along the crest lines, falling to 0 on both sides.
    @inline(__always)
    func ridges(width: Float) -> SIMD4<Float> {
        let distance = (value * value + 0.0006).squareRoot()
        return simd_max(1 - distance * width, SIMD4(repeating: 0))
    }
}

@inline(__always)
private func square(_ x: Double) -> Double { x * x }

/// exp(-x) without the cost, for shapes where only the look matters.
@inline(__always)
private func fade(_ x: Double) -> Double {
    let t = max(1 - x * 0.25, 0)
    return square(square(t))
}

extension TheaterTerrain {

    // MARK: Europe: rolling farmland, winding rivers, a coast in the north

    @inline(__always)
    func europeRelief(_ x: Double, _ z: Double) -> Relief {
        let wide = simd_double(broad(x, z).value)
        let inland = z + 58_000 + wide[0] * 34_000 + wide[2] * 9_000 + wide[3] * 4_500
        guard inland > 0 else {
            let depth = min(-inland * 0.012, 60)
            return Relief(height: 0, depth: depth)
        }

        // Two rivers run north. The warp makes them wander enough to double back on themselves.
        let bent = x + wide[1] * 26_000 + wide[3] * 12_000 + wide[2] * 5_000
        let west = abs(bent + 40_000 - 0.22 * z), east = abs(bent - 38_000 + 0.30 * z)
        let halfWidth = 78 + 90 * (1 - smoothstep(inland, edge0: 0, edge1: 70_000)) + 900 * fade(inland / 2_400)
        let bank = min(west, east) * 0.8 - halfWidth
        let level = max(inland - 3_500, 0) * 0.0004

        let shoreDepth = -inland * 0.012, riverDepth = -bank * 0.04
        guard bank > 0 else {
            var river = Relief(height: level, depth: min(max(riverDepth, 0.01), 7))
            river.fresh = smoothstep(inland, edge0: 0, edge1: 2_500)
            return river
        }

        let upland = smoothstep(inland + wide[3] * 30_000, edge0: 8_000, edge1: 130_000)
        var sx: Float = 0, sz: Float = 0
        let up = Float(upland)
        let coarse = hills(x, z).eroded(SIMD4(120 + 260 * up, 80 + 150 * up, 46 + 62 * up, 20 + 20 * up), sharpness: 18, slopeX: &sx, slopeZ: &sz)
        let fine = detail(x, z).eroded(SIMD4(6.5, 2.4, 0.9, 0.35), sharpness: 30, slopeX: &sx, slopeZ: &sz)
        let brook = smoothstep(abs(wide[2] + 0.5 * wide[3]), edge0: 0.0, edge1: 0.11)
        let hill = softMax(24 + 60 * upland + Double(coarse) + 34 * brook, 8, soft: 14) * lerp(0.62, 1, brook) + Double(fine)

        // Most of the coast shelves gently; in places the downs end in a cliff.
        let cliff = smoothstep(wide[1] + wide[3] * 0.5, edge0: 0.04, edge1: 0.14)
        let shore = smoothstep(inland, edge0: 0, edge1: lerp(3_400, 130, cliff))
        let valley = smoothstep(bank, edge0: 0, edge1: 3_600)
        let banked = level + min(bank * 0.03, 1.8)
        var land = Relief(
            height: lerp(min(inland * 0.03, 1.5), banked + max(hill - level, 0) * valley, shore),
            depth: max(shoreDepth, riverDepth)
        )
        land.fresh = bank < inland ? 1 : 0
        land.rise = max(hill - 30, 0) * valley
        return land
    }

    func europeCover(_ x: Double, _ z: Double, _ relief: Relief, _ slope: Double) -> GroundCover {
        let n = simd_double(growth(x, z).value)
        let dry = -relief.depth
        var cover = GroundCover()
        let shore = smoothstep(relief.height, edge0: 1.5, edge1: 5)
        let settled = settlements(
            x + n[1] * 700 + n[3] * 4_000, z + n[2] * 300 - n[3] * 3_000, spacing: 3_400, seed: 5, radius: 130...330, chance: 0.8, big: 9, bigRadius: 1_500, ragged: 1 + 1.5 * n[1] + 1.3 * n[2]
        )
        cover.town = settled.town * shore * (1 - smoothstep(slope, edge0: 0.12, edge1: 0.25))
        // Roads give up only where the ground gets steep.
        cover.road = settled.road + max(slope - 0.16, 0) * 60
        let woods = n[0] * 1.5 + n[1] * 0.8 + n[2] * 0.25 + relief.rise * 0.0022 + slope * 1.6 - 0.27
        cover.forest = ((0.5 + woods * 1.7) * shore).clamped(0, 1) * (1 - cover.town)
        cover.farm = (0.5 + (0.30 - slope) * 3).clamped(0, 1) * smoothstep(dry, edge0: 0.3, edge1: 1.5) * shore
        return cover
    }

    // MARK: Pacific: volcanic islands inside coral reefs

    private struct Island {
        var x, z, radius, peak: Double
        /// Offset of the lesser summit, as a fraction of the radius.
        var shoulderX = 0.0, shoulderZ = 0.0
    }

    /// Each island has a cell of the grid to itself, so that a point has only one to look at.
    @inline(__always)
    private func island(_ x: Double, _ z: Double) -> Island? {
        let cell = 62_000.0
        let i = Int32((x / cell).rounded(.down)), j = Int32((z / cell).rounded(.down))
        if i >= -2 && i < 2 && j >= -2 && j < 2 {
            // The middle of the map is composed by hand.
            switch (i, j) {
            case (-1, -1): return Island(x: -32_000, z: -34_000, radius: 12_500, peak: 1_650, shoulderX: 0.62, shoulderZ: 0.40)
            case (0, 0): return Island(x: 33_000, z: 34_000, radius: 11_800, peak: 1_280, shoulderX: -0.55, shoulderZ: 0.55)
            case (-1, 0): return Island(x: -27_000, z: 27_000, radius: 8_600, peak: 980, shoulderX: 0.85, shoulderZ: -0.10)
            case (0, -1): return Island(x: 38_000, z: -28_000, radius: 4_800, peak: 420, shoulderX: 0.2, shoulderZ: 1.0)
            case (1, 0): return Island(x: 88_000, z: 26_000, radius: 8_200, peak: 720, shoulderX: 0.5, shoulderZ: 0.75)
            case (-2, -1): return Island(x: -91_000, z: -30_000, radius: 8_200, peak: 760, shoulderX: -0.75, shoulderZ: 0.6)
            case (0, -2): return Island(x: 27_000, z: -92_000, radius: 6_400, peak: 560, shoulderX: 1.0, shoulderZ: -0.3)
            case (-1, 1): return Island(x: -30_000, z: 92_000, radius: 5_200, peak: 380, shoulderX: -0.9, shoulderZ: -0.5)
            case (-2, 1): return Island(x: -97_000, z: 95_000, radius: 9_800, peak: 1_100, shoulderX: 0.7, shoulderZ: 0.3)
            default: return nil
            }
        }
        let r = cellRandom(i, j, seed: 3)
        guard r[3] < 0.55 else { return nil }
        let radius = lerp(4_000, 11_500, r[2])
        return Island(
            x: (Double(i) + 0.5) * cell + (r[0] - 0.5) * 12_000, z: (Double(j) + 0.5) * cell + (r[1] - 0.5) * 12_000,
            radius: radius, peak: radius * lerp(0.06, 0.13, r[3] * 1.8), shoulderX: r[1] * 1.6 - 0.8, shoulderZ: 0.8 - r[2] * 1.6
        )
    }

    @inline(__always)
    func pacificRelief(_ x: Double, _ z: Double) -> Relief {
        let open = Relief(height: 0, depth: 64)
        let wide = simd_double(broad(x, z).value)
        // The islets keep their own, smaller grid.
        guard let main = island(x, z) else { return isletRelief(x, z, wide) ?? open }
        let dx = x - main.x, dz = z - main.z
        let distance = (dx * dx + dz * dz).squareRoot()
        let sx2 = dx - main.shoulderX * main.radius, sz2 = dz - main.shoulderZ * main.radius
        let shoulder = (sx2 * sx2 + sz2 * sz2).squareRoot()
        let wobble = main.radius * (0.80 * wide[0] + 0.42 * wide[1]) + 700 * wide[2]
        let inland = softMax(main.radius - distance, main.radius * 0.62 - shoulder, soft: 1_800) - 500 - wobble
        guard inland > -5_500 else { return isletRelief(x, z, wide) ?? open }
        if inland <= 0 { return Relief(height: 0, depth: reefDepth(offshore: -inland, wide)) }

        // Lava ridges run from the summit to the sea: noise read around a circle hardly changes along the way down.
        let e = min(inland / main.radius, 1)
        let turn = wide[1] * 0.5 + wide[2] * 0.5
        let spoke = 4_300 / (distance * distance + 490_000).squareRoot()
        let spokes = hills(main.x + (dx + dz * turn) * spoke + dx * 0.30, main.z + (dz - dx * turn) * spoke + dz * 0.30)
        let crests = spokes.ridges(width: 2.6)
        let flank = hills(x, z), folds = flank.ridges(width: 2.4)
        let lava = Double(crests[0] * 0.34 + crests[1] * crests[0] * 0.16 + folds[0] * 0.30 + folds[1] * (0.10 + 0.22 * folds[0]))
        let second = max(1 - shoulder / (main.radius * 0.62), 0)
        let cone = main.peak * ((exp(2.7 * e) - 1) / (exp(2.7) - 1) + 0.42 * second * second)
        let middle = smoothstep(distance, edge0: 0, edge1: main.radius * 0.38)
        let body = cone * lerp(0.95, 0.30 + 1.25 * lava, middle)

        var sx: Float = 0, sz: Float = 0
        let steepness = Float((cone / 380).clamped(0.05, 1))
        let rough = flank.eroded(SIMD4(150, 130, 90, 46) * steepness, sharpness: 3, slopeX: &sx, slopeZ: &sz)
        let fine = detail(x, z).gullies(SIMD4(58, 28, 11, 4) * steepness)
        // An old crater at the top of the higher ones.
        let crater = main.peak > 600 ? 0.16 * main.peak * square(max(1 - distance / (main.radius * 0.075), 0)) : 0

        let plain = 2.2 + min(inland * 0.006, 14)
        let rise = softMax(body + Double(rough + fine) * smoothstep(inland, edge0: 200, edge1: 1_800) - crater, 0, soft: 6) - 3
        let beach = min(inland * 0.05, 1)
        var land = Relief(height: (plain + max(rise, 0) * smoothstep(inland, edge0: 40, edge1: 900)) * beach * min(1, 0.3 + inland * 0.02), depth: -inland * 0.05)
        land.rise = max(rise, 0)
        return land
    }

    /// Sand, a lagoon, the reef that breaks the swell, then the drop into deep water.
    @inline(__always)
    private func reefDepth(offshore: Double, _ wide: SIMD4<Double>) -> Double {
        let reef = 1_500 + 2_600 * max(wide[0] * 1.3 + wide[1] * 0.8 + 0.22, -0.3)
        let u = offshore / reef
        if u < 1 {
            let lagoon = 6.5 + 12 * wide[2]
            return min(offshore * 0.05, 0.9 + max(lagoon, 1) * 4 * u * (1 - u)) + 0.02
        }
        return min(0.92 + (offshore - reef) * 0.09, 64)
    }

    @inline(__always)
    private func isletRelief(_ x: Double, _ z: Double, _ wide: SIMD4<Double>) -> Relief? {
        let cell = 19_000.0
        let i = Int32((x / cell).rounded(.down)), j = Int32((z / cell).rounded(.down))
        let r = cellRandom(i, j, seed: 9)
        guard r[3] < 0.30 else { return nil }
        let dx = x - (Double(i) + 0.5) * cell - (r[0] - 0.5) * 7_000
        let dz = z - (Double(j) + 0.5) * cell - (r[1] - 0.5) * 7_000
        let distance = (dx * dx + dz * dz).squareRoot()
        let radius = lerp(500, 2_300, r[2])
        var inland = radius - distance - radius * (0.9 * wide[1] + 0.5 * wide[2])
        // An islet must not touch the main island or the edge of its own cell.
        guard distance < 5_900 else { return nil }
        inland -= square(smoothstep(distance, edge0: 3_000, edge1: 5_900)) * 3_000
        let atoll = r[3] < 0.16
        if atoll {
            // A ring of sand around a lagoon.
            let ring = radius * 1.35 - abs(distance - radius * 1.5 + radius * 0.5 * wide[1])
            inland = min(ring - radius * (1.18 + 0.5 * wide[2]), 420)
            if distance < radius * 1.4 && inland < 0 {
                return Relief(height: 0, depth: min(-inland * 0.02 + 0.02, 11))
            }
        }
        guard inland > 0 else {
            let depth = reefDepth(offshore: -inland * 1.4, wide)
            return depth >= 64 ? nil : Relief(height: 0, depth: depth)
        }
        let bumps = Double((detail(x, z).value * SIMD4<Float>(9, 4, 2, 1)).sum())
        let rocky = atoll ? 0 : max(inland - 120, 0) * lerp(0.02, 0.16, r[2])
        let top = min(inland * 0.03, 3.2) + rocky + max(bumps, 0) * min(rocky / 40, 1)
        var land = Relief(height: top, depth: -inland * 0.05)
        land.rise = rocky
        return land
    }

    func pacificCover(_ x: Double, _ z: Double, _ relief: Relief, _ slope: Double) -> GroundCover {
        let n = simd_double(growth(x, z).value)
        var cover = GroundCover()
        let shore = smoothstep(relief.height, edge0: 2.0, edge1: 3.4)
        // Kunai grass opens the jungle on some of the lower slopes.
        let grass = n[0] * 1.3 + n[1] * 0.9 + n[3] * 0.3 - smoothstep(relief.rise, edge0: 150, edge1: 450) * 0.6 - 0.10
        cover.forest = ((0.5 - grass * 2.4 + slope * 0.4) * shore).clamped(0, 1)
        let coast = 1 - smoothstep(relief.rise, edge0: 6, edge1: 25)
        // Copra plantations, in rows, on the flat ground behind the beaches.
        cover.farm = ((0.5 + (n[1] * 1.6 - n[0] - 0.02) * 2.5) * coast * shore * (1 - smoothstep(slope, edge0: 0.08, edge1: 0.2))).clamped(0, 1)
        let settled = settlements(
            x + n[2] * 200, z, spacing: 4_800, seed: 7, radius: 90...190, chance: 0.6, big: 0, bigRadius: 0, ragged: 1
        )
        cover.town = settled.town * coast * shore
        // One track around the island, a little way in from the beach.
        let inland = -relief.depth * 20
        cover.road = min(abs(inland - 520 - 700 * n[1]) + relief.rise * 6, GroundCover.farFromRoad)
        cover.forest *= 1 - cover.town
        return cover
    }

    // MARK: Korea: steep ridges in tight rows, a wide river in the north, mud flats in the west

    @inline(__always)
    func koreaRelief(_ x: Double, _ z: Double) -> Relief {
        let wide = simd_double(broad(x, z).value)
        let inland = x + 64_000 + 0.10 * z + wide[0] * 38_000 + wide[2] * 17_000 + wide[3] * 9_000

        let northAxis = z + 72_000 - 0.10 * x + wide[1] * 22_000 + wide[3] * 5_500
        let mouth = fade(max(inland + 2_000, 0) / 5_000)
        let north = abs(northAxis) * 0.9 - (560 + 420 * wide[2] + 1_500 * mouth)
        let south = abs(z - 34_000 + wide[0] * 30_000 - wide[3] * 8_000) * 0.8 - (150 + 1_200 * mouth)
        let bank = min(north, south)
        let level = max(inland - 5_000, 0) * 0.00026

        guard inland > 0 else {
            // Flats that the tide leaves bare, cut by winding channels.
            let offshore = -inland
            let texture = hills(x, z).value
            let creek = Double(min(abs(texture[2]) * 9, 1) * min(abs(texture[3]) * 7 + 0.35, 1))
            let flat = 0.75 - square(offshore / 6_800) * 1.5 + wide[3] * 1.8 * min(offshore / 1_500, 1)
            let cut = (1 - creek) * 2.2 * smoothstep(offshore, edge0: 150, edge1: 1_200)
            let bed = min(flat - cut, 0.75) - max(offshore - 7_000, 0) * 0.006
            let depth = max(-bed, -bank * 0.012)
            return Relief(height: max(-depth, 0), depth: min(depth, 60))
        }
        guard bank > 0 else {
            var river = Relief(height: level, depth: min(-bank * 0.02 + 0.01, 7))
            // Sand banks in the shallower river bends.
            let bar = wide[3] * 2.4 + wide[2] * 1.6 - 0.62
            if bar > 0 {
                river.depth -= bar * 30 * smoothstep(-bank, edge0: 60, edge1: 220)
                if river.depth < 0 { river.height += min(-river.depth * 0.3, 1.2) }
            }
            river.fresh = 1
            return river
        }

        // Ridge lines lean north-north-east; squeezing the noise across them packs them tighter.
        let u = x * 0.94 + z * 0.34, v = (z * 0.94 - x * 0.34) * 0.58
        let coarse = hills(u, v), crest = coarse.ridges(width: 2.5)
        let high = smoothstep(inland + wide[1] * 50_000, edge0: -30_000, edge1: 95_000)
        let beyond = 1 - 0.55 * smoothstep(-northAxis, edge0: 0, edge1: 9_000)
        let size = lerp(520, 1_900, high) * beyond
        let spine = Double(crest[0] * (0.35 + 0.65 * crest[0]))
        let spur = Double(crest[1]), rib = Double(crest[2]), gully = Double(crest[3])
        var mass = spine * 0.52 + spur * (0.14 + 0.32 * spine) + rib * (0.04 + 0.22 * spine) + gully * 0.09 * spine
        // Winding valleys link the basins, the way streams cut through the ridges.
        let thread = abs(wide[2] + 0.55 * wide[3])
        mass = mass * lerp(0.30, 1, smoothstep(thread, edge0: 0.0, edge1: 0.24)) - (0.27 - 0.15 * high)
        let flanks = detail(x, z)
        let fine = Double(flanks.gullies(SIMD4(62, 30, 13, 5)))
        let rough = smoothstep(mass, edge0: 0.0, edge1: 0.25)
        let mountain = softMax(size * mass, 0, soft: 9) - 2 + fine * rough * lerp(0.5, 1.25, high)

        let floor = 3 + inland * 0.0010
        let plain = smoothstep(bank, edge0: 250, edge1: north < south ? 3_400 : 2_400)
        let shore = smoothstep(inland, edge0: 0, edge1: 900)
        let banked = level + min(bank * 0.012, 2)
        let relief = (max(floor - banked, 0) + max(mountain, 0)) * plain
        var land = Relief(height: 0.75 * (1 - shore) + (banked + relief) * shore, depth: max(-inland * 0.01 - 0.75, -bank * 0.02))
        land.rise = max(mountain, 0) * plain
        land.fresh = bank < inland ? 1 : 0
        return land
    }

    func koreaCover(_ x: Double, _ z: Double, _ relief: Relief, _ slope: Double) -> GroundCover {
        let n = simd_double(growth(x, z).value)
        var cover = GroundCover()
        let shore = smoothstep(relief.height, edge0: 1.6, edge1: 3.5)
        let valley = 1 - smoothstep(relief.rise + slope * 90, edge0: 14, edge1: 55)
        cover.farm = (valley * shore * smoothstep(-relief.depth, edge0: 0.5, edge1: 2.5)).clamped(0, 1)
        let settled = settlements(
            x + n[1] * 500 + n[3] * 2_500, z + n[2] * 250 - n[3] * 2_000, spacing: 3_000, seed: 13, radius: 90...240, chance: 0.75, big: 14, bigRadius: 1_700, ragged: 1 + 1.5 * n[1] + 1.3 * n[2]
        )
        cover.town = settled.town * valley * shore
        cover.road = settled.road + max(relief.rise - 6, 0) * 1.2 + max(slope - 0.07, 0) * 300
        // Pine is left mostly on the shaded and steeper slopes; much of the rest was cut for fuel.
        let pine = n[0] * 1.5 + n[1] * 1.0 + n[2] * 0.5 + slope * 0.35 - 0.20 - smoothstep(relief.height, edge0: 750, edge1: 1_150) * 0.4
        cover.forest = ((0.5 + pine * 2.2) * (1 - valley) * shore).clamped(0, 1)
        return cover
    }

    // MARK: Vietnam: a river delta between jungle mountains and the sea, limestone towers

    @inline(__always)
    func vietnamRelief(_ x: Double, _ z: Double) -> Relief {
        let wide = simd_double(broad(x, z).value)
        let inland = 73_000 - x - 0.18 * z + wide[0] * 28_000 + wide[2] * 8_000 + wide[3] * 6_000

        // The river comes down from the north-west and splits in the delta.
        let downstream = 0.86 * x + 0.51 * z
        let axis = 0.86 * z - 0.51 * x - 7_500 + wide[1] * 21_000 + wide[3] * 11_000
        let mouth = fade(max(inland, 0) / 6_000)
        let main = abs(axis) * 0.8 - (430 + 200 * wide[2] + 900 * mouth)
        let parted = downstream - 6_000
        let branch = parted > 0 ? abs(axis + parted * 0.55) * 0.75 - (150 + 500 * mouth) : .infinity
        let bank = min(main, branch)
        let level = max(inland - 8_000, 0) * 0.00005

        let karst = karstTower(x, z, wide)
        guard inland > 0 else {
            if karst > 3 {
                var stack = Relief(height: karst - 3, depth: -(karst - 3) * 0.2)
                stack.rise = karst
                return stack
            }
            let sea = -inland * 0.0035
            return Relief(height: 0, depth: min(max(sea, -bank * 0.01) + 0.02, 40))
        }
        guard bank > 0 else {
            var river = Relief(height: level, depth: min(-bank * 0.02 + 0.01, 8))
            let bar = wide[3] * 2.2 + wide[2] * 1.8 - 0.66
            if bar > 0 {
                river.depth -= bar * 34 * smoothstep(-bank, edge0: 80, edge1: 260)
                if river.depth < 0 { river.height += min(-river.depth * 0.3, 1.5) }
            }
            river.fresh = 1
            return river
        }

        // High country west and north, with a basin left open in the south-west.
        let west = smoothstep(-x + wide[0] * 34_000 + 0.10 * z, edge0: 30_000, edge1: 78_000)
        let north = smoothstep(-z + wide[1] * 30_000 - 0.12 * x, edge0: 44_000, edge1: 92_000)
        let basin = 1 - smoothstep((square(x + 80_000) + square(z - 70_000)).squareRoot() + wide[3] * 22_000 + wide[2] * 14_000, edge0: 9_000, edge1: 26_000)
        let high = max(west, north) * (1 - basin)
        let ridge = longRidge(x, z, wide)

        var mountain = 0.0, fine = 0.0
        if high > 0 || ridge > 0 || karst > 0 {
            let crest = hills(x, z).ridges(width: 2.3)
            fine = Double(detail(x, z).gullies(SIMD4(72, 34, 14, 5)))
            let spine = Double(crest[0]), spur = Double(crest[1]), rib = Double(crest[2]), gully = Double(crest[3])
            let shape = spine * 0.50 + spur * (0.16 + 0.32 * spine) + rib * (0.05 + 0.22 * spine) + gully * 0.10 * spine
            let thread = smoothstep(abs(wide[2] + 0.55 * wide[3]), edge0: 0.0, edge1: 0.24)
            let body = lerp(900, 2_700, high) * smoothstep(high, edge0: 0, edge1: 0.10)
                * (shape * lerp(0.55, 1, thread) - lerp(0.68, 0.10, min(high * 1.25, 1)))
            let wall = ridge * (0.52 + 0.62 * spur + 0.34 * rib + 0.10 * gully)
            mountain = softMax(body, wall, soft: 40) - 20
            mountain += fine * smoothstep(mountain, edge0: 10, edge1: 220) * 1.15
        }

        let dry = smoothstep(bank, edge0: 0, edge1: 350)
        let levee = 2.0 * fade(bank / 350) * min(bank * 0.02, 1)
        let undulation = Double((detail(x, z).value * SIMD4<Float>(0.9, 0.4, 0.15, 0.05)).sum())
        let plain = level + min(bank * 0.01, 1.6) + (1 + inland * 0.00012 + undulation) * dry + levee
        let shore = smoothstep(inland, edge0: 0, edge1: 700)
        let hill = max(mountain, 0) * smoothstep(bank, edge0: 100, edge1: 2_600)
        let tower = karst * dry * (1 - smoothstep(mountain, edge0: 150, edge1: 500))
        var land = Relief(height: plain * shore + hill + tower, depth: max(-inland * 0.01, -bank * 0.02))
        land.rise = hill + tower
        land.fresh = bank < inland ? 1 : 0
        return land
    }

    /// A single narrow ridge north-west of the delta, long enough to follow home.
    @inline(__always)
    private func longRidge(_ x: Double, _ z: Double, _ wide: SIMD4<Double>) -> Double {
        let ax = -60_000.0, az = -49_000.0, bx = -8_000.0, bz = -18_000.0
        let dx = bx - ax, dz = bz - az, lengthSquared = dx * dx + dz * dz
        let t = ((x - ax) * dx + (z - az) * dz) / lengthSquared
        guard t > -0.2 && t < 1.2 else { return 0 }
        let offX = x - ax - t * dx, offZ = z - az - t * dz
        let side = (offX * offX + offZ * offZ).squareRoot() * (offX * dz > offZ * dx ? 1 : -1) + wide[3] * 4_500 + wide[2] * 2_500
        let across = square(side / 2_300)
        guard across < 6 else { return 0 }
        let ends = smoothstep(t, edge0: -0.1, edge1: 0.18) * (1 - smoothstep(t, edge0: 0.75, edge1: 1.08))
        return 1_150 * ends * square(max(1 - across / 6, 0)) / (1 + across)
    }

    /// Steep limestone towers in two fields: south-west of the delta, and standing in the sea in the north-east.
    @inline(__always)
    private func karstTower(_ x: Double, _ z: Double, _ wide: SIMD4<Double>) -> Double {
        let southWest = 1 - (square(x + 40_000) + square(z - 58_000)).squareRoot() / 21_000
        let bay = 1 - (square(x - 84_000) + square(z + 42_000)).squareRoot() / 20_000
        let field = max(southWest, bay)
        guard field > 0 else { return 0 }

        // Towers stay inside their own grid cell; bending the grid hides it.
        let cell = 1_150.0
        let px = x + wide[3] * 2_600 + wide[2] * 1_500, pz = z + wide[2] * 3_000 - wide[3] * 1_200
        let i = Int32((px / cell).rounded(.down)), j = Int32((pz / cell).rounded(.down))
        let r = cellRandom(i, j, seed: 21)
        guard r[3] < 0.35 + field * 0.7 else { return 0 }
        let dx = px - (Double(i) + 0.5 + (r[0] - 0.5) * 0.24) * cell, dz = pz - (Double(j) + 0.5 + (r[1] - 0.5) * 0.24) * cell
        let radius = lerp(150, 330, r[2])
        let distanceSquared = dx * dx + dz * dz
        guard distanceSquared < square(cell * 0.38) else { return 0 }
        let bumps = simd_double(detail(x * 0.9, z * 0.9).value)
        let distance = distanceSquared.squareRoot() + radius * (0.34 * bumps[0] + 0.24 * bumps[1])
        let wall = 1 - smoothstep(distance, edge0: radius * 0.16, edge1: radius)
        let apron = 0.12 * (1 - smoothstep(distance, edge0: radius * 0.8, edge1: cell * 0.36))
        // The cell edge must see nothing of the tower at all.
        let inside = 1 - smoothstep(distanceSquared.squareRoot(), edge0: cell * 0.30, edge1: cell * 0.38)
        let top = lerp(110, 430, (0.6 * r[0] + 0.5 * r[2] * r[1] + 0.1).clamped(0, 1)) * min(field * 4, 1)
        return top * (wall * (0.88 + 0.5 * bumps[1] + 0.3 * bumps[2]) + apron) * inside
    }

    func vietnamCover(_ x: Double, _ z: Double, _ relief: Relief, _ slope: Double) -> GroundCover {
        let n = simd_double(growth(x, z).value)
        var cover = GroundCover()
        let shore = smoothstep(relief.height, edge0: 0.6, edge1: 1.6)
        let flat = (1 - smoothstep(relief.rise, edge0: 5, edge1: 28)) * (1 - smoothstep(slope, edge0: 0.06, edge1: 0.16))
        cover.farm = (flat * shore * smoothstep(-relief.depth, edge0: 0.4, edge1: 2.0)).clamped(0, 1)
        var settled = settlements(
            x + n[1] * 600 + n[3] * 3_600, z + n[2] * 300 - n[3] * 2_800, spacing: 2_500, seed: 17, radius: 110...280, chance: 0.9, big: 0, bigRadius: 0, ragged: 1 + 1.6 * n[1] + 1.4 * n[2]
        )
        // The one real city, on the south bank where the river divides.
        let city = 1 - (square(x - 8_000) + square(z - 17_500)).squareRoot() / (4_200 + n[0] * 3_500 + n[2] * 1_200)
        // Fields, groves and ponds reach in between its quarters, more so toward the outskirts.
        let gaps = max(n[1] * 2.4 + n[2] * 1.6 + 0.35 - max(city, 0) * 0.6, 0)
        settled.town = max(settled.town, (0.5 + city * 4 - gaps * 1.6).clamped(0, 1))
        cover.town = settled.town * flat * shore
        cover.road = settled.road + relief.rise * 3
        // Groves stand around the villages; everything that is not flat is jungle.
        let grove = n[1] * 1.2 + n[2] * 1.0 + n[0] * 0.5 - 0.30 + settled.near * 0.45
        cover.forest = max((0.5 + grove * 2.4) * flat, 1 - flat).clamped(0, 1) * shore * (1 - cover.town)
        return cover
    }

    // MARK: Villages, towns and the roads between them

    /// One settlement in every grid cell, joined by road to its neighbours east and south.
    private func settlements(
        _ x: Double, _ z: Double, spacing: Double, seed: UInt32, radius: ClosedRange<Double>, chance: Double, big: UInt32, bigRadius: Double, ragged: Double
    ) -> (town: Double, near: Double, road: Double) {
        let u = x / spacing, v = z / spacing
        let i = Int32(u.rounded(.down)), j = Int32(v.rounded(.down))
        var places: (SIMD8<Double>, SIMD8<Double>, SIMD2<Double>) = (.zero, .zero, .zero)
        var roads = UInt32(0)
        var town = 0.0, near = 0.0

        // Offsets are from the point asked about, in metres.
        @inline(__always) func place(_ index: Int) -> SIMD2<Double> {
            index == 8 ? places.2 : SIMD2(places.0[index], places.1[index])
        }
        for index in 0..<9 {
            let ci = i &+ Int32(index % 3) - 1, cj = j &+ Int32(index / 3) - 1
            let r = cellRandom(ci, cj, seed: seed)
            let offset = SIMD2((Double(ci) + 0.1 + 0.8 * r[0] - u) * spacing, (Double(cj) + 0.1 + 0.8 * r[1] - v) * spacing)
            if index == 8 { places.2 = offset } else { places.0[index] = offset.x; places.1[index] = offset.y }
            // Which roads exist depends only on the cell they start from.
            if r[2] < 0.62 { roads |= 1 << UInt32(index) }
            if r[3] < 0.62 { roads |= 1 << UInt32(index + 9) }
            guard r[3] < chance else { continue }
            var size = lerp(radius.lowerBound, radius.upperBound, r[2])
            if big > 0 && UInt32(r[0] * 4_096) % big == 0 { size = bigRadius * (0.6 + 0.4 * r[2]) }
            let distance = simd_length(offset)
            town = max(town, (0.5 + (size * ragged - distance) / 220).clamped(0, 1))
            near = max(near, 1 - distance / (size * 2.6))
        }

        var closest = Double.infinity
        @inline(__always) func measure(_ a: SIMD2<Double>, _ b: SIMD2<Double>) {
            let run = b - a
            let t = (-simd_dot(a, run) / simd_dot(run, run)).clamped(0, 1)
            closest = min(closest, simd_length_squared(a + run * t))
        }
        for row in 0..<3 {
            for column in 0..<3 {
                let index = row * 3 + column
                if column < 2 && roads & (1 << UInt32(index)) != 0 { measure(place(index), place(index + 1)) }
                if row < 2 && roads & (1 << UInt32(index + 9)) != 0 { measure(place(index), place(index + 3)) }
            }
        }
        return (town, max(near, 0), min(closest.squareRoot(), GroundCover.farFromRoad))
    }
}
