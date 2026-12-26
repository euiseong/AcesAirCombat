import Dispatch
import Foundation
import simd
import SkyCore

/// Calls `body` for every number below `count`, on all cores.
func inParallel(_ count: Int, _ body: @Sendable (Int) -> Void) {
    DispatchQueue.concurrentPerform(iterations: count, execute: body)
}

/// A square of numbers around the middle of the map, `spacing` metres apart, rows from north to south.
struct Grid<Cell: Sendable>: Sendable {
    let side: Int
    let spacing: Double
    var cells: [Cell]

    init(side: Int, spacing: Double, _ cell: Cell) {
        self.side = side
        self.spacing = spacing
        cells = [Cell](repeating: cell, count: side * side)
    }

    /// Fills it from the place of each cell, in metres east and south.
    init(side: Int, spacing: Double, _ value: @Sendable (Double, Double) -> Cell) {
        self.side = side
        self.spacing = spacing
        cells = [Cell](unsafeUninitializedCapacity: side * side) { buffer, count in
            nonisolated(unsafe) let out = buffer.baseAddress!
            let half = Double(side / 2) * spacing
            inParallel(side) { row in
                for column in 0..<side {
                    (out + row * side + column).initialize(to: value(Double(column) * spacing - half, Double(row) * spacing - half))
                }
            }
            count = side * side
        }
    }

    subscript(_ column: Int, _ row: Int) -> Cell {
        get { cells[row * side + column] }
        set { cells[row * side + column] = newValue }
    }

    func place(_ index: Int) -> SIMD2<Double> {
        SIMD2(Double(index % side - side / 2), Double(index / side - side / 2)) * spacing
    }

    /// The nearest cell, or nil off the grid.
    func index(_ place: SIMD2<Double>) -> Int? {
        let column = Int((place.x / spacing).rounded()) + side / 2, row = Int((place.y / spacing).rounded()) + side / 2
        return (0..<side).contains(column) && (0..<side).contains(row) ? row * side + column : nil
    }

    func map<Other: Sendable>(_ change: @Sendable (Int, Cell) -> Other) -> Grid<Other> {
        cells.withUnsafeBufferPointer { cells in
            nonisolated(unsafe) let cells = cells
            let side = side
            var out = Grid<Other>(side: side, spacing: spacing, change(0, cells[0]))
            out.cells.withUnsafeMutableBufferPointer { buffer in
                nonisolated(unsafe) let buffer = buffer
                inParallel(side) { row in
                    for index in row * side..<(row + 1) * side { buffer[index] = change(index, cells[index]) }
                }
            }
            return out
        }
    }
}

extension Grid where Cell == Float {
    /// Averages over a square of 2·radius + 1 cells, `times` over. Three times comes close to a bell curve.
    func blurred(_ radius: Int, times: Int = 3) -> Grid {
        var out = self
        guard radius > 0 else { return out }
        for _ in 0..<times {
            for isRow in [true, false] { out = out.averaged(radius, alongRows: isRow) }
        }
        return out
    }

    private func averaged(_ radius: Int, alongRows: Bool) -> Grid {
        var out = self
        let side = side, step = alongRows ? 1 : side, line = alongRows ? side : 1
        cells.withUnsafeBufferPointer { cells in
            nonisolated(unsafe) let cells = cells
            out.cells.withUnsafeMutableBufferPointer { buffer in
                nonisolated(unsafe) let buffer = buffer
                inParallel(side) { index in
                    let start = index * line
                    func at(_ place: Int) -> Float { cells[start + min(max(place, 0), side - 1) * step] }
                    var sum: Double = 0
                    for place in -radius...radius { sum += Double(at(place)) }
                    for place in 0..<side {
                        buffer[start + place * step] = Float(sum / Double(2 * radius + 1))
                        sum += Double(at(place + radius + 1)) - Double(at(place - radius))
                    }
                }
            }
        }
        return out
    }

    /// Between the cells, linearly.
    func sample(_ x: Double, _ z: Double) -> Float {
        let u = min(max(x / spacing + Double(side / 2), 0), Double(side - 1) - 1e-6)
        let v = min(max(z / spacing + Double(side / 2), 0), Double(side - 1) - 1e-6)
        let column = Int(u), row = Int(v), a = Float(u - Double(column)), b = Float(v - Double(row))
        let north = self[column, row] * (1 - a) + self[column + 1, row] * a
        let south = self[column, row + 1] * (1 - a) + self[column + 1, row + 1] * a
        return north * (1 - b) + south * b
    }
}

/// Metres from every cell to the nearest one where `isGoal` is true, exactly (Felzenszwalb and Huttenlocher's method).
func distances(to isGoal: Grid<Bool>) -> Grid<Float> {
    let side = isGoal.side, far = Float(side * 4)
    var out = Grid<Float>(side: side, spacing: isGoal.spacing, 0)
    out.cells.withUnsafeMutableBufferPointer { buffer in
        nonisolated(unsafe) let buffer = buffer
        // Along each row first, in cells.
        isGoal.cells.withUnsafeBufferPointer { goal in
            nonisolated(unsafe) let goal = goal
            inParallel(side) { row in
                let start = row * side
                var since = far
                for column in 0..<side {
                    since = goal[start + column] ? 0 : min(since + 1, far)
                    buffer[start + column] = since
                }
                since = far
                for column in (0..<side).reversed() {
                    since = goal[start + column] ? 0 : min(since + 1, far)
                    buffer[start + column] = min(buffer[start + column], since)
                }
            }
        }
        // Then down the columns, a few side by side, as the lowest of the parabolas that stand on the row distances.
        let together = 16, spacing = Float(isGoal.spacing)
        inParallel((side + together - 1) / together) { group in
            let columns = group * together..<min((group + 1) * together, side), wide = columns.count
            var heights = [Float](repeating: 0, count: side * wide)
            for row in 0..<side { for (lane, column) in columns.enumerated() { heights[lane * side + row] = buffer[row * side + column] } }
            var feet = [Int](repeating: 0, count: side), starts = [Float](repeating: 0, count: side + 1)
            var result = [Float](repeating: 0, count: side * wide)
            for lane in 0..<wide {
                heights.withUnsafeBufferPointer { all in
                    func square(_ row: Int) -> Float { all[lane * side + row] * all[lane * side + row] }
                    var last = 0
                    feet[0] = 0
                    starts[0] = -.infinity
                    starts[1] = .infinity
                    for row in 1..<side {
                        var from: Float
                        repeat {
                            let foot = feet[last]
                            from = (square(row) - square(foot) + Float(row * row - foot * foot)) / Float(2 * (row - foot))
                            if from <= starts[last] { last -= 1 } else { break }
                        } while last >= 0
                        last += 1
                        feet[last] = row
                        starts[last] = from
                        starts[last + 1] = .infinity
                    }
                    var here = 0
                    for row in 0..<side {
                        while starts[here + 1] < Float(row) { here += 1 }
                        let away = Float(row - feet[here])
                        result[lane * side + row] = (away * away + square(feet[here])).squareRoot() * spacing
                    }
                }
            }
            for row in 0..<side { for (lane, column) in columns.enumerated() { buffer[row * side + column] = result[lane * side + row] } }
        }
    }
    return out
}

/// Groups of touching cells where `isMember` is true: the number of each cell's group from 1 up, 0 for none, and their sizes.
func groups(of isMember: Grid<Bool>) -> (number: [Int32], sizes: [Int]) {
    let side = isMember.side
    var number = [Int32](repeating: 0, count: side * side), sizes = [0]
    var stack: [Int32] = []
    isMember.cells.withUnsafeBufferPointer { member in
        number.withUnsafeMutableBufferPointer { number in
            for start in 0..<side * side where member[start] && number[start] == 0 {
                let group = Int32(sizes.count)
                var size = 0
                number[start] = group
                stack.append(Int32(start))
                while let cell = stack.popLast() {
                    size += 1
                    let index = Int(cell), column = index % side
                    @inline(__always) func visit(_ next: Int) {
                        if member[next] && number[next] == 0 {
                            number[next] = group
                            stack.append(Int32(next))
                        }
                    }
                    if column > 0 { visit(index - 1) }
                    if column < side - 1 { visit(index + 1) }
                    if index >= side { visit(index - side) }
                    if index < side * (side - 1) { visit(index + side) }
                }
                sizes.append(size)
            }
        }
    }
    return (number, sizes)
}
