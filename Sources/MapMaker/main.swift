import Foundation
import simd
import SkyCore

// Makes the maps of the game from the published measurements. Only needed to change a map: the finished ones are in Resources/Maps.
// Usage: MapMaker <folder with dem, wbm and cover> <folder for the maps> [region ...]

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = CommandLine.arguments
guard arguments.count > 2 else {
    print("Usage: MapMaker <measurements> <maps> [region ...]")
    exit(2)
}
let wanted = arguments.count > 3 ? arguments.dropFirst(3).compactMap(Region.init(rawValue:)) : Region.allCases
do {
    for region in wanted {
        let began = Date()
        func say(_ what: String) { print(String(format: "%@ %5.1f s  %@", region.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0), -began.timeIntervalSinceNow, what)) }
        let survey = try Survey(region, in: arguments[1]), changes = Changes(since: region)
        say("read")
        let shores = Shores(survey, changes)
        say("shores")
        let today = Cover.shares(survey, changes)
        let heights = Heights(survey, changes, shores, wood: today.wood, built: today.built)
        say("heights: trees \(heights.canopy) m, highest \(Int(heights.grid.cells.max() ?? 0)) m")
        let cover = Cover(today, of: region)
        say("cover: houses on \(Int(today.built.cells.reduce(0, +) / 100)) sq km today, \(Int(cover.built.cells.reduce(0, +) / 100)) then")
        let streams = Streams(region, heights.grid, shores)
        say("\(streams.lines.count) rivers, \(Int(streams.lines.map { simd_distance($0.points[0], $0.points[$0.points.count - 1]) }.reduce(0, +) / 1_000)) km")
        let roads = Roads(heights.grid, shores, cover.built, region)
        say("\(roads.lines.count) roads")

        let map = GroundMap(
            heights: heights.grid.cells.enumerated().map { index, height in
                shores.kind.cells[index] == 1 || shores.isFlat.cells[index] ? 0 : max(GroundMap.code(height: Double(height)), 1)
            },
            shores: shores.distance.cells.map { GroundMap.code(distance: Double($0)) },
            fresh: shores.fresh.cells.map { UInt8($0 * 255) },
            covers: heights.grid.cells.indices.map {
                let shares = SIMD4<Float>(cover.wood.cells[$0], cover.built.cells[$0], cover.farm.cells[$0], 0) * 255
                return SIMD4<UInt8>(clamping: SIMD4<Int32>(shares))
            },
            streams: streams.lines, roads: roads.lines
        )
        let file = URL(fileURLWithPath: arguments[2]).appendingPathComponent("\(region.rawValue).map")
        try map.write(to: file)
        let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        let again = try GroundMap(contentsOf: file)
        guard again.heights == map.heights, again.shores == map.shores, again.streams.count == map.streams.count, again.roads.count == map.roads.count else {
            throw Fault("the map of \(region.rawValue) does not read back as it was written")
        }
        say(String(format: "written, %.2f MB", Double(size) / 1e6))
    }
} catch {
    print("\(error)")
    exit(1)
}
