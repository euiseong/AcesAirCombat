import Foundation
import simd

/// Where the player's sortie begins.
public enum SortieStart: Sendable {
    /// In formation, close to the action.
    case air
    /// Standing at the end of the home runway with the engine running.
    case runway
    /// On the final approach to the home runway, wheels up, nothing else in the air.
    case approach
}

/// One of the places the player's flight is to pass, as drawn on the pilot's map.
public struct RoutePoint: Sendable {
    public enum Kind: Sendable {
        case takeOff, assembly
        /// A place to fly over on the way.
        case turn
        /// Where a goal is likely to be met.
        case objective
        case home
    }

    public let kind: Kind
    public let name: String
    /// Its height is the one to fly at.
    public let position: Vec3

    public init(kind: Kind, name: String, position: Vec3) {
        self.kind = kind
        self.name = name
        self.position = position
    }

    /// Generous: a pilot looks for a place, not for a coordinate.
    public func isReached(by craft: Combatant, over terrain: any TerrainSource) -> Bool {
        let place = craft.position
        if kind == .takeOff { return place.y > terrain.height(x: place.x, z: place.z) + 60 }
        return hypot(place.x - position.x, place.z - position.z) < max(2_500, 10 * simd_length(craft.velocity))
    }
}

public extension Mission {
    /// The nearest field of the player's own side.
    func homeBase(in terrain: any TerrainSource) -> Airfield? {
        guard let start = flights.first?.start.position else { return nil }
        return terrain.airfields.filter { $0.side == side }.min {
            simd_distance($0.center * Vec3(1, 0, 1), start * Vec3(1, 0, 1)) < simd_distance($1.center * Vec3(1, 0, 1), start * Vec3(1, 0, 1))
        }
    }

    /// Out, to where the fight is expected, and home again.
    func route(from start: SortieStart, terrain: any TerrainSource) -> [RoutePoint] {
        guard let lead = flights.first else { return [] }
        return RoutePlanner(mission: self, lead: lead, base: homeBase(for: start, in: terrain), terrain: terrain).route(from: start)
    }
}
