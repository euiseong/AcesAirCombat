import Foundation
import simd
import SkyCore

/// Country roads between the towns and villages of the map. Which roads there were is not known here, so each place is joined
/// to its neighbours the way old roads run: through the valleys, round the steep places and over the rivers where they are narrow.
/// The great bridges stand where they stood.
struct Roads {
    var lines: [[SIMD2<Float>]] = []

    private static let spacing = 200.0

    init(_ heights: Grid<Float>, _ shores: Shores, _ built: Grid<Float>, _ region: Region) {
        // Places at least some kilometres apart, the largest first.
        let around = built.blurred(4, times: 1)
        var places: [SIMD2<Double>] = []
        let apart = region.theater == .europe ? 3_800.0 : 3_200.0, cell = 4_000.0
        var known: [SIMD2<Int32>: [SIMD2<Double>]] = [:]
        func key(_ place: SIMD2<Double>) -> SIMD2<Int32> { SIMD2(Int32((place.x / cell).rounded(.down)), Int32((place.y / cell).rounded(.down))) }
        func neighbours(_ place: SIMD2<Double>, _ reach: Int32) -> [SIMD2<Double>] {
            let middle = key(place)
            var out: [SIMD2<Double>] = []
            for z in -reach...reach { for x in -reach...reach { out += known[SIMD2(middle.x &+ x, middle.y &+ z)] ?? [] } }
            return out
        }
        for index in built.cells.indices.filter({ built.cells[$0] > 0.4 }).sorted(by: { (around.cells[$1], $0) < (around.cells[$0], $1) }) {
            let place = built.place(index)
            guard max(abs(place.x), abs(place.y)) < GroundMap.reach - 1_000, neighbours(place, 1).allSatisfy({ simd_distance($0, place) >= apart }) else { continue }
            places.append(place)
            known[key(place), default: []].append(place)
        }

        // What it costs to cross each cell.
        let side = Int(2 * GroundMap.reach / Self.spacing) + 1
        let level = Grid<Float>(side: side, spacing: Self.spacing) { x, z in heights.sample(x, z) }
        let water = Grid<Float>(side: side, spacing: Self.spacing) { x, z in
            let inside = shores.distance.sample(x, z)
            guard inside > 0 else { return 0 }
            return shores.fresh.sample(x, z) < 0.5 ? 400 : 14
        }

        // Two places are neighbours when no third lies between them.
        for place in places {
            let close = neighbours(place, 4).filter { $0 != place && simd_distance($0, place) < 14_000 }
            for other in close {
                guard (other.x, other.y) > (place.x, place.y) else { continue }
                let length = simd_distance(other, place)
                guard !close.contains(where: { $0 != other && simd_distance($0, place) < length && simd_distance($0, other) < length }) else { continue }
                if let line = Self.way(from: place, to: other, level, water) { lines.append(line) }
            }
        }

        for bridge in region.bridges {
            let ends = [bridge.from, bridge.to].map { region.place(latitude: $0.latitude, longitude: $0.longitude) }
            // A little further on to the land at both ends, and from there to the nearest place on that bank.
            let along = simd_normalize(ends[1] - ends[0]) * 250, heads = [ends[0] - along, ends[1] + along]
            lines.append(heads.map { SIMD2<Float>($0) })
            for (head, other) in [(heads[0], heads[1]), (heads[1], heads[0])] {
                let near = neighbours(head, 2).filter { simd_distance($0, head) < simd_distance($0, other) }.min { simd_distance($0, head) < simd_distance($1, head) }
                if let near, simd_distance(near, head) > 300, let line = Self.way(from: head, to: near, level, water) { lines.append([SIMD2<Float>(head)] + line.dropFirst()) }
            }
        }
    }

    /// The cheapest way, looked for in a box a little larger than the two ends need.
    private static func way(from start: SIMD2<Double>, to end: SIMD2<Double>, _ level: Grid<Float>, _ water: Grid<Float>) -> [SIMD2<Float>]? {
        guard let first = level.index(start), let last = level.index(end) else { return nil }
        let side = level.side, margin = 14
        let left = max(min(first % side, last % side) - margin, 0), right = min(max(first % side, last % side) + margin, side - 1)
        let top = max(min(first / side, last / side) - margin, 0), bottom = min(max(first / side, last / side) + margin, side - 1)
        let wide = right - left + 1, high = bottom - top + 1
        func inner(_ index: Int) -> Int { (index / side - top) * wide + index % side - left }
        var cost = [Float](repeating: .infinity, count: wide * high), from = [Int32](repeating: -1, count: wide * high)
        var heap = Heap()
        cost[inner(first)] = 0
        heap.push(0, Int32(inner(first)))
        let goal = inner(last)
        while let (sum, cell) = heap.pop() {
            let here = Int(cell)
            if here == goal { break }
            guard sum <= cost[here] else { continue }
            let column = here % wide, row = here / wide, index = (row + top) * side + column + left
            for z in max(row - 1, 0)...min(row + 1, high - 1) {
                for x in max(column - 1, 0)...min(column + 1, wide - 1) where x != column || z != row {
                    let other = (z + top) * side + x + left, length: Float = x != column && z != row ? 1.414 : 1
                    let slope = (level.cells[other] - level.cells[index]) / (length * Float(spacing))
                    let next = sum + length * (1 + 260 * slope * slope + water.cells[other])
                    if next < cost[z * wide + x] {
                        cost[z * wide + x] = next
                        from[z * wide + x] = cell
                        heap.push(next, Int32(z * wide + x))
                    }
                }
            }
        }
        // Over the sea or over a mountain wall there is none.
        let length = Float(simd_distance(start, end) / spacing)
        guard cost[goal] < 9 * length + 60 else { return nil }
        var path = [goal]
        while from[path[path.count - 1]] >= 0 { path.append(Int(from[path[path.count - 1]])) }
        var points = path.reversed().map { SIMD2<Float>(level.place(($0 / wide + top) * side + $0 % wide + left)) }
        for _ in 0..<3 {
            let old = points
            for index in points.indices.dropFirst().dropLast() { points[index] = (old[index - 1] + 2 * old[index] + old[index + 1]) / 4 }
        }
        return Streams.simplified(points, within: 14).map { points[$0] }
    }
}
