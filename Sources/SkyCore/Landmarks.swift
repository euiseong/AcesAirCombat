import Foundation
import simd

/// A place that is easy to recognise from the air and has a name on the map.
public struct Landmark: Sendable {
    public enum Kind: Sendable { case town, peak, island, bay, river, riverMouth }

    public let kind: Kind
    @Phrase public var name: String
    /// On the ground, or on the water.
    public let position: Vec3

    /// The named places of a region, the most important of each kind first. A bare sea has none.
    public static func all(in terrain: any TerrainSource) -> [Landmark] {
        guard terrain is MappedTerrain else { return [] }
        return known.landmarks(of: terrain)
    }

    private static let known = Atlas()

    private final class Atlas: @unchecked Sendable {
        private let lock = NSLock()
        private var found: [Region: [Landmark]] = [:]

        func landmarks(of terrain: any TerrainSource) -> [Landmark] {
            lock.lock()
            defer { lock.unlock() }
            if let known = found[terrain.region] { return known }
            let landmarks = terrain.region.places.map { Landmark($0, in: terrain) }
            found[terrain.region] = landmarks
            return landmarks
        }
    }

    private init(_ named: NamedPlace, in terrain: any TerrainSource) {
        kind = named.kind
        _name = named.phrase
        let wanted = terrain.region.place(latitude: named.latitude, longitude: named.longitude)
        let place: SIMD2<Double>
        switch named.kind {
        case .peak: place = Self.top(near: wanted, in: terrain)
        case .river: place = Self.water(near: wanted, in: terrain)
        case .town, .island, .bay, .riverMouth: place = wanted
        }
        position = Vec3(place.x, terrain.height(x: place.x, z: place.y), place.y)
    }

    /// The highest point within a few kilometres.
    private static func top(near wanted: SIMD2<Double>, in terrain: any TerrainSource) -> SIMD2<Double> {
        func height(_ place: SIMD2<Double>) -> Double { terrain.height(x: place.x, z: place.y) }
        var best = wanted, highest = height(wanted), step = 300.0
        for row in -12...12 {
            for column in -12...12 where row * row + column * column <= 144 {
                let place = wanted + SIMD2(Double(column), Double(row)) * step, here = height(place)
                if here > highest { (best, highest) = (place, here) }
            }
        }
        while step > 20 {
            step /= 2
            for way in [SIMD2(step, 0), SIMD2(-step, 0), SIMD2(0, step), SIMD2(0, -step)] {
                while height(best + way) > highest {
                    best += way
                    highest = height(best)
                }
            }
        }
        return best
    }

    /// The nearest fresh water, so that the name of a river stands beside it.
    private static func water(near wanted: SIMD2<Double>, in terrain: any TerrainSource) -> SIMD2<Double> {
        for ring in 0..<100 {
            let radius = Double(ring) * 60, steps = max(1, ring * 6)
            for step in 0..<steps {
                let angle = 2 * Double.pi * Double(step) / Double(steps), place = wanted + SIMD2(cos(angle), sin(angle)) * radius
                let ground = terrain.relief(x: place.x, z: place.y)
                if ground.depth > 0 && ground.fresh > 0.5 { return place }
            }
        }
        return wanted
    }
}
