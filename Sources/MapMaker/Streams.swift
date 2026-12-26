import simd
import SkyCore

/// Rivers that are too narrow for the grids, found by letting water run down the measured heights.
struct Streams {
    var lines: [GroundMap.Stream] = []

    /// Square kilometres that make a river worth drawing.
    private static func least(_ region: Region) -> Float {
        switch region.theater {
        case .europe: return 110
        case .korea, .vietnam: return 130
        case .pacific: return 45
        }
    }

    /// Rivers widen with the land they drain; those that swell in the monsoon have wider beds.
    private static func halfWidth(_ area: Float, _ region: Region) -> Float {
        let share: Float
        switch region.theater {
        case .europe: share = 2.0
        case .pacific: share = 2.6
        case .korea: share = 3.0
        case .vietnam: share = 2.7
        }
        return max(share * powf(area, 0.4), 13) / 2
    }

    init(_ region: Region, _ heights: Grid<Float>, _ shores: Shores) {
        let side = heights.side, count = side * side
        let toShore = Grid<Float>(side: side, spacing: heights.spacing) { x, z in shores.distance.sample(x, z) }
        // Known water draws the rivers in, and the middle of it more than the banks.
        let bed = heights.map { index, height in
            let inside = toShore.cells[index]
            return height - (inside > 0 ? 25 + min(inside, 400) * 0.05 : inside > -60 ? 12 : 0)
        }

        // Flood the country from the sea and the edges of the map, always from the lowest place on. Every cell then drains
        // to the one it was reached from, and hollows fill to their brims.
        var filled = [Float](repeating: .infinity, count: count), next = [Int32](repeating: -1, count: count), order: [Int32] = []
        order.reserveCapacity(count)
        var heap = Heap()
        for index in 0..<count {
            let column = index % side, row = index / side
            if shores.kind.cells[index] == 1 || column == 0 || row == 0 || column == side - 1 || row == side - 1 {
                filled[index] = bed.cells[index]
                heap.push(bed.cells[index], Int32(index))
            }
        }
        var isDone = [Bool](repeating: false, count: count)
        while let (height, cell) = heap.pop() {
            let index = Int(cell), column = index % side, row = index / side
            order.append(cell)
            isDone[index] = true
            var lowest = Float.infinity
            let isEdge = next[index] < 0 && shores.kind.cells[index] != 1
            for z in max(row - 1, 0)...min(row + 1, side - 1) {
                for x in max(column - 1, 0)...min(column + 1, side - 1) {
                    let other = z * side + x
                    if other == index { continue }
                    if filled[other] == .infinity {
                        filled[other] = max(bed.cells[other], height + 0.0005)
                        next[other] = cell
                        heap.push(filled[other], Int32(other))
                    } else if isEdge, isDone[other], filled[other] < lowest, next[other] != cell {
                        // A river that comes on to the map here goes on into it.
                        lowest = filled[other]
                        next[index] = Int32(other)
                    }
                }
            }
        }

        var area = [Float](repeating: Float(heights.spacing * heights.spacing / 1e6), count: count)
        for inflow in region.inflows {
            let place = region.place(latitude: inflow.latitude, longitude: inflow.longitude), half = GroundMap.reach - heights.spacing
            guard let at = heights.index(simd_clamp(place, SIMD2(repeating: -half), SIMD2(repeating: half))) else { continue }
            var best = at
            for z in -50...50 {
                for x in -50...50 {
                    let column = at % side + x, row = at / side + z
                    guard (0..<side).contains(column), (0..<side).contains(row), bed.cells[row * side + column] < bed.cells[best] else { continue }
                    best = row * side + column
                }
            }
            area[best] += Float(inflow.area)
        }
        for cell in order.reversed() where next[Int(cell)] >= 0 { area[Int(next[Int(cell)])] += area[Int(cell)] }

        // From each spring down to the sea, the edge or a river that has been traced already.
        let least = Self.least(region)
        var isFed = [Bool](repeating: false, count: count)
        for index in 0..<count where area[index] >= least && next[index] >= 0 { isFed[Int(next[index])] = true }
        var isTraced = [Bool](repeating: false, count: count)
        let springs = (0..<count).filter { area[$0] >= least && !isFed[$0] }.sorted { filled[$0] > filled[$1] }
        for spring in springs {
            var path = [spring]
            isTraced[spring] = true
            while let here = path.last, next[here] >= 0 {
                let to = Int(next[here])
                path.append(to)
                if isTraced[to] || shores.kind.cells[to] == 1 { break }
                isTraced[to] = true
            }
            guard path.count > 6 else { continue }
            // Steps from cell to cell make a zigzag, so the line is drawn through the means of its neighbours.
            var points = path.map { SIMD2<Float>(heights.place($0)) }
            for _ in 0..<4 {
                let from = points
                for index in 1..<points.count - 1 { points[index] = (from[index - 1] + 2 * from[index] + from[index + 1]) / 4 }
            }
            var level = Float.infinity
            let levels = path.map { cell -> Float in
                level = min(level, heights.cells[cell] - 0.6)
                return max(level, 0)
            }
            let widths = path.map { Self.halfWidth(area[$0], region) }
            // Where the grid of the shores already shows the river there is nothing to add.
            var from = 0
            while from < path.count {
                func isShown(_ index: Int) -> Bool { toShore.cells[path[index]] > 45 }
                while from < path.count, isShown(from) { from += 1 }
                var to = from
                while to < path.count, !isShown(to) { to += 1 }
                if to - from > 4 {
                    // One step further at both ends, into the water that is shown.
                    let first = max(from - 1, 0), last = min(to, path.count - 1)
                    let kept = Self.simplified(Array(points[first...last]), within: 9).map { $0 + first }
                    lines.append(GroundMap.Stream(points: kept.map { points[$0] }, levels: kept.map { levels[$0] }, halfWidths: kept.map { widths[$0] }))
                }
                from = max(to, from + 1)
            }
        }
    }

    /// The points that a line needs to stay within some metres of itself (Douglas and Peucker's method).
    static func simplified(_ points: [SIMD2<Float>], within tolerance: Float) -> [Int] {
        guard points.count > 2 else { return Array(points.indices) }
        var kept = [Bool](repeating: false, count: points.count), open = [(0, points.count - 1)]
        kept[0] = true
        kept[points.count - 1] = true
        while let (first, last) = open.popLast() {
            guard last - first > 1 else { continue }
            let along = points[last] - points[first], length = simd_length_squared(along)
            var worst = tolerance, at = -1
            for index in first + 1..<last {
                let offset = points[index] - points[first], share = length > 0 ? (simd_dot(offset, along) / length).clamped(0, 1) : 0
                let away = simd_length(offset - along * share)
                if away > worst { (worst, at) = (away, index) }
            }
            if at > 0 {
                kept[at] = true
                open += [(first, at), (at, last)]
            }
        }
        return points.indices.filter { kept[$0] }
    }
}

/// The lowest first.
struct Heap {
    private var items: [(Float, Int32)] = []

    mutating func push(_ key: Float, _ value: Int32) {
        items.append((key, value))
        var at = items.count - 1
        while at > 0 {
            let above = (at - 1) / 2
            guard items[at].0 < items[above].0 else { break }
            items.swapAt(at, above)
            at = above
        }
    }

    mutating func pop() -> (Float, Int32)? {
        guard let first = items.first else { return nil }
        let last = items.removeLast()
        guard !items.isEmpty else { return first }
        items[0] = last
        var at = 0
        while true {
            var least = at
            for below in [2 * at + 1, 2 * at + 2] where below < items.count && items[below].0 < items[least].0 { least = below }
            if least == at { return first }
            items.swapAt(at, least)
            at = least
        }
    }
}
