import Dispatch
import Foundation
import SkyCore

/// The ground of each region, read from its map when it is first wanted and shared by the map, the battle and the renderer.
enum Countries {
    /// Waits for the map if need be.
    static func terrain(_ region: Region) -> any TerrainSource { MappedTerrain.of(region) }

    /// The ground if it is there already. If not, it is read in the background.
    static func terrainIfReady(_ region: Region) -> (any TerrainSource)? {
        if let terrain = MappedTerrain.ifRead(region) { return terrain }
        prepare(region)
        return nil
    }

    static func prepare(_ region: Region) {
        guard asked.insert(region) else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            _ = MappedTerrain.of(region)
            asked.remove(region)
        }
    }

    private static let asked = Asked()

    private final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var regions: Set<Region> = []

        func insert(_ region: Region) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return regions.insert(region).inserted
        }

        func remove(_ region: Region) {
            lock.lock()
            regions.remove(region)
            lock.unlock()
        }
    }
}
