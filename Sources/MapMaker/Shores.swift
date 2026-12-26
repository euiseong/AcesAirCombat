import Foundation
import simd
import SkyCore

/// Where the water is, as it was in the years of the war.
struct Shores {
    /// On the grid of the finished map: metres to the nearest shore, positive on the water.
    var distance: Grid<Float>
    /// On the grid of the heights: 1 at sea, 2 on rivers and lakes, 0 on land.
    var kind: Grid<UInt8>
    var fresh: Grid<Float>
    /// On the grid of the heights: land that the tide covers.
    var isFlat: Grid<Bool>
    /// On the grid of the heights: reservoirs that were still valleys.
    var isDrowned: Grid<Bool>

    /// Twice as fine as the grid of the finished map.
    private static let spacing = 25.0, side = 9_601

    init(_ survey: Survey, _ changes: Changes) {
        let region = survey.region
        let fills = changes.fills.map(region.outline), flats = changes.flats.map(region.outline), polders = changes.polders.map(region.outline)
        // 0 land, 1 sea, 2 fresh water, 3 mud flats.
        var ground = Grid<UInt8>(side: Self.side, spacing: Self.spacing) { x, z in
            let cover = survey.cover(x, z), measured = survey.water(x, z)
            let isWet = cover == Class.water || cover == 0 && measured > 0
            if fills.contains(where: { $0(x, z) }) { return isWet || survey.height(x, z) < 12 ? 1 : 0 }
            if polders.contains(where: { $0(x, z) }) { return 2 }
            if flats.contains(where: { $0(x, z) }) {
                if isWet { return 1 }
                return survey.height(x, z) < 6.5 && cover != Class.trees ? 3 : 0
            }
            if isWet { return measured == 1 ? 1 : 2 }
            return measured == 1 && cover != Class.mangroves && cover != Class.trees && cover != Class.built ? 3 : 0
        }

        func circles(_ list: [(latitude: Double, longitude: Double, kilometres: Double)]) -> [(middle: SIMD2<Double>, radius: Double)] {
            list.map { (region.place(latitude: $0.latitude, longitude: $0.longitude), $0.kilometres * 1_000) }
        }
        let valleys = circles(changes.valleys), mines = circles(changes.mines)
        let cell = Self.spacing * Self.spacing / 1e6, least = Changes.smallestLake(region)
        func lies(_ index: Int, in circles: [(middle: SIMD2<Double>, radius: Double)]) -> Bool {
            let place = ground.place(index)
            return circles.contains { simd_distance($0.middle, place) < $0.radius }
        }
        /// Pieces of water, with the sea left out, and what share of each lies where something holds.
        func pieces(_ holds: (Int) -> Bool) -> (number: [Int32], size: [Double], share: [Double]) {
            let found = groups(of: ground.map { _, kind in kind == 1 || kind == 2 })
            var isSea = [Bool](repeating: false, count: found.sizes.count), asked = [Int](repeating: 0, count: found.sizes.count), held = asked
            for (index, group) in found.number.enumerated() where group > 0 {
                if ground.cells[index] == 1 { isSea[Int(group)] = true }
                if index % 7 == 0 {
                    asked[Int(group)] += 1
                    if holds(index) { held[Int(group)] += 1 }
                }
            }
            return (found.number.enumerated().map { isSea[Int($1)] ? 0 : Int32($1) }, found.sizes.map { Double($0) * cell },
                    held.indices.map { Double(held[$0]) / Double(max(asked[$0], 1)) })
        }

        // Reservoirs become valleys again.
        var isDrowned = Grid<Bool>(side: GroundMap.heightSide, spacing: GroundMap.heightSpacing, false)
        if !valleys.isEmpty {
            let lakes = pieces { lies($0, in: valleys) }
            for (index, piece) in lakes.number.enumerated() where piece > 0 && lakes.share[Int(piece)] > 0.5 && lakes.size[Int(piece)] > least {
                if let coarse = isDrowned.index(ground.place(index)) { isDrowned.cells[coarse] = true }
                ground.cells[index] = 0
            }
        }

        // The picture shows bridges as built-up land, which cuts a river in a town to pieces. Where the radar saw water, and
        // there is water on both sides, it runs on below. A dam is no bridge.
        ground = ground.map { index, kind in
            guard kind == 0 else { return kind }
            let row = index / Self.side, column = index % Self.side
            func isWater(_ dx: Int, _ dz: Int) -> Bool {
                (1...4).contains { away in
                    let x = column + dx * away, z = row + dz * away
                    guard (0..<Self.side).contains(x), (0..<Self.side).contains(z) else { return false }
                    let next = ground.cells[z * Self.side + x]
                    return next == 1 || next == 2
                }
            }
            guard [(1, 0), (0, 1), (1, 1), (1, -1)].contains(where: { isWater($0.0, $0.1) && isWater(-$0.0, -$0.1) }) else { return kind }
            let place = ground.place(index)
            if fills.contains(where: { $0(place.x, place.y) }) || lies(index, in: valleys) { return kind }
            let measured = survey.water(place.x, place.y)
            return measured == 0 ? kind : measured == 1 ? 1 : 2
        }

        // Ponds go, and so do specks of land in the water. What is left of a narrow river in the picture goes as well:
        // it is drawn as a line. A large river may be a small piece of water between two weirs, and stays.
        do {
            let ponds = pieces { index in
                let place = ground.place(index)
                return survey.water(place.x, place.y) == 3 && !lies(index, in: valleys)
            }
            for (index, piece) in ponds.number.enumerated() where piece > 0 {
                if ponds.size[Int(piece)] < (ponds.share[Int(piece)] > 0.6 ? 0.1 : least) || lies(index, in: mines) { ground.cells[index] = 0 }
            }
        }
        do {
            let found = groups(of: ground.map { _, kind in kind == 0 || kind == 3 })
            for (index, group) in found.number.enumerated() where group > 0 && Double(found.sizes[Int(group)]) * cell < 0.012 {
                ground.cells[index] = index > 0 && ground.cells[index - 1] > 0 ? ground.cells[index - 1] : 1
            }
        }

        let fine = ground
        func signed() -> Grid<Float> {
            var out = Grid<Float>(side: GroundMap.shoreSide, spacing: GroundMap.shoreSpacing, 0)
            let side = out.side
            for isWater in [true, false] {
                let away = distances(to: fine.map { _, kind in (kind == 1 || kind == 2) == isWater })
                out = out.map { index, value in
                    let row = index / side * 2, column = index % side * 2
                    let here = away.cells[row * Self.side + column]
                    // Half a cell from the middle of the last cell of one kind to the shore.
                    return here > 0 ? (isWater ? -(here - 12.5) : here - 12.5) : value
                }
            }
            return out
        }
        distance = signed()
        kind = Grid(side: GroundMap.heightSide, spacing: GroundMap.heightSpacing) { x, z in
            let found = fine.cells[fine.index(SIMD2(x, z))!]
            return found == 3 ? 0 : found
        }
        isFlat = Grid(side: GroundMap.heightSide, spacing: GroundMap.heightSpacing) { x, z in fine.cells[fine.index(SIMD2(x, z))!] == 3 }
        self.isDrowned = isDrowned

        let toSea = distances(to: kind.map { _, kind in kind == 1 }), toFresh = distances(to: kind.map { _, kind in kind == 2 })
        fresh = Grid(side: GroundMap.freshSide, spacing: GroundMap.freshSpacing) { x, z in
            ((toSea.sample(x, z) - toFresh.sample(x, z)) / 1_600 + 0.5).clamped(0, 1)
        }.blurred(1, times: 1)
    }
}

extension Float {
    func clamped(_ low: Float, _ high: Float) -> Float { min(max(self, low), high) }
}

/// The heights, without trees and mines, with level water.
struct Heights {
    var grid: Grid<Float>
    /// What had to be taken off for the tops of the trees, m.
    let canopy: Float

    init(_ survey: Survey, _ changes: Changes, _ shores: Shores, wood: Grid<Float>, built: Grid<Float>) {
        let region = survey.region, side = GroundMap.heightSide
        let raw = Grid<Float>(side: side, spacing: GroundMap.heightSpacing) { x, z in survey.height(x, z) }

        // The radar saw the tops of the trees. How high they stand is measured where a wood ends on level ground.
        var steps: [Float] = []
        for row in stride(from: 4, to: side - 4, by: 3) {
            for column in stride(from: 4, to: side - 4, by: 3) {
                for (dx, dz) in [(1, 0), (0, 1)] {
                    let difference = wood[column + dx, row + dz] - wood[column - dx, row - dz]
                    guard abs(difference) > 0.85 else { continue }
                    // The slope of the ground itself, from both sides.
                    let before = raw[column - dx, row - dz] - raw[column - 3 * dx, row - 3 * dz], after = raw[column + 3 * dx, row + 3 * dz] - raw[column + dx, row + dz]
                    guard abs(before) < 6, abs(after) < 6 else { continue }
                    steps.append((raw[column + dx, row + dz] - raw[column - dx, row - dz] - (before + after) / 2) * (difference > 0 ? 1 : -1))
                }
            }
        }
        steps.sort()
        let canopy = steps.count > 200 ? steps[steps.count / 2].clamped(0, region.theater == .europe ? 18 : 12) : 0
        self.canopy = canopy
        let soft = wood.blurred(1, times: 1)
        var land = raw.map { index, height in height - canopy * soft.cells[index] - 3 * built.cells[index] }

        // Houses, hedges and the noise of the radar leave lumps on plains, which are smoothed away; hills are left alone.
        let mean = land.blurred(2, times: 1)
        let rough = land.map { index, height in (height - mean.cells[index]) * (height - mean.cells[index]) }.blurred(3, times: 2)
        let smooth = land.blurred(2, times: 2)
        land = land.map { index, height in
            let share = ((max(rough.cells[index], 0).squareRoot() - 1.2) / 4.5).clamped(0, 1)
            return smooth.cells[index] + (height - smooth.cells[index]) * share
        }

        // Mines: the ground runs smoothly from one side to the other.
        for mine in changes.mines {
            let middle = region.place(latitude: mine.latitude, longitude: mine.longitude), radius = mine.kilometres * 1_000
            let reach = Int(radius / GroundMap.heightSpacing) + 1
            let column = Int((middle.x / GroundMap.heightSpacing).rounded()) + side / 2, row = Int((middle.y / GroundMap.heightSpacing).rounded()) + side / 2
            var inside: [Int] = []
            for z in max(1, row - reach)..<max(1, min(side - 1, row + reach)) {
                for x in max(1, column - reach)..<max(1, min(side - 1, column + reach)) where simd_distance(land.place(z * side + x), middle) < radius { inside.append(z * side + x) }
            }
            guard !inside.isEmpty else { continue }
            let members = Set(inside)
            var rim: Float = 0, count: Float = 0
            for cell in inside { for next in [cell - 1, cell + 1, cell - side, cell + side] where !members.contains(next) { rim += land.cells[next]; count += 1 } }
            for cell in inside { land.cells[cell] = rim / max(count, 1) }
            for _ in 0..<reach * 6 { for cell in inside {
                let around = land.cells[cell - 1] + land.cells[cell + 1] + land.cells[cell - side] + land.cells[cell + side]
                land.cells[cell] += 1.85 * (around / 4 - land.cells[cell])
            } }
        }

        // Reservoirs: the slopes of the shores go on down until they meet.
        if shores.isDrowned.cells.contains(true) {
            let depth = distances(to: shores.isDrowned.map { _, isDrowned in !isDrowned })
            land = land.map { index, height in height - min(0.30 * depth.cells[index], 25 + 0.12 * depth.cells[index]) }
        }

        // Rivers and lakes are level, and as low as the lowest of the measurements on them.
        let water = shores.kind
        let near = Grid<Bool>(side: side, spacing: GroundMap.heightSpacing) { x, z in shores.distance.sample(x, z) > -70 }
        var levels = land
        for alongRows in [true, false] {
            let from = levels, step = alongRows ? 1 : side
            levels = from.map { index, height in
                guard near.cells[index] else { return height }
                var low = height
                for away in -2...2 {
                    let next = index + away * step
                    if from.cells.indices.contains(next), near.cells[next] { low = min(low, from.cells[next]) }
                }
                return low
            }
        }
        let weights = near.map { _, near in near ? Float(1) : 0 }
        let sum = levels.map { index, height in height * weights.cells[index] }.blurred(3, times: 2), share = weights.blurred(3, times: 2)
        let isFlat = shores.isFlat
        grid = land.map { index, height in
            if water.cells[index] == 1 || isFlat.cells[index] { return 0 }
            // Land below the sea is behind dikes; here it lies just above.
            if near.cells[index] && shores.kind.cells[index] == 2 || near.cells[index] && share.cells[index] > 0.25 && height < 1.5 + sum.cells[index] / share.cells[index] {
                return max(sum.cells[index] / share.cells[index], 0.6)
            }
            return max(height, 0.6)
        }
    }
}
