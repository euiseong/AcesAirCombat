import Foundation
import simd
import SkyCore

/// The measurements under one map, joined from the squares they are published in.
struct Survey: Sendable {
    let region: Region
    /// Whole degrees, the south-west corner of the first square and the number of squares.
    private let south: Int, west: Int, rows: Int, columns: Int
    /// Posts every 3 seconds of arc, from the north-west corner.
    private let heights: [Float]
    /// 1 at sea, 2 on lakes, 3 on rivers.
    private let waters: [UInt8]
    private static let posts = 1_200

    /// Classes of ground every 1/6000 of a degree.
    private let coverSouth: Double, coverWest: Double, coverRows: Int, coverColumns: Int
    private let classes: [UInt8]
    private static let fine = 6_000.0

    init(_ region: Region, in folder: String) throws {
        self.region = region
        let half = GroundMap.reach + 1_500
        let low = region.coordinates(of: SIMD2(-half, half)), high = region.coordinates(of: SIMD2(half, -half))
        let south = Int(low.latitude.rounded(.down)), west = Int(low.longitude.rounded(.down))
        let rows = Int(high.latitude.rounded(.down)) - south + 1, columns = Int(high.longitude.rounded(.down)) - west + 1
        (self.south, self.west, self.rows, self.columns) = (south, west, rows, columns)

        func name(_ latitude: Int, _ longitude: Int) -> String {
            String(format: "%@%02d%@%03d", latitude < 0 ? "S" : "N", abs(latitude), longitude < 0 ? "W" : "E", abs(longitude))
        }
        let posts = Self.posts, across = columns * posts, down = rows * posts
        /// Squares that are all sea have no file.
        func join(_ kind: String, empty: Float) throws -> [Float] {
            var out = [Float](repeating: empty, count: across * down)
            for row in 0..<rows {
                for column in 0..<columns {
                    let path = "\(folder)/\(kind)/\(name(south + rows - 1 - row, west + column)).tif"
                    guard FileManager.default.fileExists(atPath: path) else { continue }
                    let square = try Tiff(contentsOf: path)
                    guard square.height == posts else { throw Fault("\(path) has \(square.height) rows") }
                    // North of 50 degrees there are fewer posts in a row.
                    let share = Double(square.width) / Double(posts), isClass = kind == "wbm"
                    for y in 0..<posts {
                        for x in 0..<posts {
                            let at = Double(x) * share, left = Int(at), part = Float(at - Double(left))
                            let a = square.values[y * square.width + left], b = square.values[y * square.width + min(left + 1, square.width - 1)]
                            out[(row * posts + y) * across + column * posts + x] = isClass ? (part < 0.5 ? a : b) : a + (b - a) * part
                        }
                    }
                }
            }
            return out
        }
        heights = try join("dem", empty: 0)
        waters = try join("wbm", empty: 1).map { UInt8($0) }

        // The land cover comes in squares of three degrees, of which only the blocks under the maps have been fetched.
        coverSouth = low.latitude
        coverWest = low.longitude
        let coverRows = Int((high.latitude - low.latitude) * Self.fine) + 1, coverColumns = Int((high.longitude - low.longitude) * Self.fine) + 1
        (self.coverRows, self.coverColumns) = (coverRows, coverColumns)
        let block = 1_024, wide = 18_000
        var classes = [UInt8](repeating: 0, count: coverRows * coverColumns)
        func whole(_ degrees: Double) -> Int { Int((degrees / 3).rounded(.down)) * 3 }
        for latitude in stride(from: whole(low.latitude), through: whole(high.latitude), by: 3) {
            for longitude in stride(from: whole(low.longitude), through: whole(high.longitude), by: 3) {
                let path = "\(folder)/cover/\(name(latitude, longitude))"
                for file in (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? [] {
                    let numbers = file.split(whereSeparator: { "_.".contains($0) }).compactMap { Int($0) }
                    guard numbers.count == 2 else { continue }
                    // Cells of the map's own picture where this block begins.
                    let top = Int(((high.latitude - Double(latitude + 3)) * Self.fine).rounded()) + numbers[0] * block
                    let left = Int(((Double(longitude) - low.longitude) * Self.fine).rounded()) + numbers[1] * block
                    guard top < coverRows, top + block > 0, left < coverColumns, left + block > 0 else { continue }
                    let cells = try inflate([UInt8](Data(contentsOf: URL(fileURLWithPath: "\(path)/\(file)")))[...], size: block * block)
                    let xs = max(0, -left)..<min(block, coverColumns - left, wide - numbers[1] * block)
                    for y in max(0, -top)..<min(block, coverRows - top, wide - numbers[0] * block) where !xs.isEmpty {
                        for x in xs { classes[(top + y) * coverColumns + left + x] = cells[y * block + x] }
                    }
                }
            }
        }
        self.classes = classes
    }

    private func post(_ x: Double, _ z: Double) -> (column: Double, row: Double) {
        let place = region.coordinates(of: SIMD2(x, z))
        return ((place.longitude - Double(west)) * Double(Self.posts), (Double(south + rows) - place.latitude) * Double(Self.posts))
    }

    /// Metres above the sea, through the posts around in a smooth curve.
    func height(_ x: Double, _ z: Double) -> Float {
        let (column, row) = post(x, z), left = Int(column.rounded(.down)), top = Int(row.rounded(.down))
        func weights(_ t: Float) -> SIMD4<Float> {
            SIMD4(((2 - t) * t - 1) * t, (3 * t - 5) * t * t + 2, ((4 - 3 * t) * t + 1) * t, (t - 1) * t * t) / 2
        }
        let wide = columns * Self.posts, high = rows * Self.posts
        let across = weights(Float(column - Double(left))), down = weights(Float(row - Double(top)))
        var sum: Float = 0
        for y in 0..<4 {
            for x in 0..<4 {
                sum += heights[min(max(top + y - 1, 0), high - 1) * wide + min(max(left + x - 1, 0), wide - 1)] * across[x] * down[y]
            }
        }
        return sum
    }

    func water(_ x: Double, _ z: Double) -> UInt8 {
        let (column, row) = post(x, z)
        let wide = columns * Self.posts, high = rows * Self.posts
        return waters[min(max(Int(row.rounded()), 0), high - 1) * wide + min(max(Int(column.rounded()), 0), wide - 1)]
    }

    /// A class of WorldCover, or 0 out at sea.
    func cover(_ x: Double, _ z: Double) -> UInt8 {
        let place = region.coordinates(of: SIMD2(x, z))
        let row = Int((coverSouth + Double(coverRows) / Self.fine - place.latitude) * Self.fine), column = Int((place.longitude - coverWest) * Self.fine)
        guard (0..<coverRows).contains(row), (0..<coverColumns).contains(column) else { return 0 }
        return classes[row * coverColumns + column]
    }
}

enum Class {
    static let trees: UInt8 = 10, shrubs: UInt8 = 20, grass: UInt8 = 30, crops: UInt8 = 40, built: UInt8 = 50
    static let bare: UInt8 = 60, water: UInt8 = 80, marsh: UInt8 = 90, mangroves: UInt8 = 95
}
