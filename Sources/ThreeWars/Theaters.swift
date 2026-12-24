import SkyCore

/// The ground of each theater, built once and shared by the map, the battle and the renderer.
enum Theaters {
    private static let all: [Theater: any TerrainSource] = Dictionary(
        uniqueKeysWithValues: Theater.allCases.map { ($0, TheaterTerrain(theater: $0)) }
    )

    static func terrain(_ theater: Theater) -> any TerrainSource { all[theater] ?? OpenSea(theater: theater) }
}
