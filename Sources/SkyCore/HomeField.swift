import Foundation
import simd

/// A runway used in one of its two directions.
public struct RunwayEnd: Sendable {
    public let field: Airfield
    /// The way aircraft roll, rad clockwise from north.
    public let heading: Double

    public var direction: Vec3 { Vec3(sin(heading), 0, -cos(heading)) }
    /// Where the runway begins.
    public var threshold: Vec3 { field.center - direction * (field.length / 2) }

    public init(field: Airfield, heading: Double) {
        self.field = field
        self.heading = heading.truncatingRemainder(dividingBy: 2 * .pi)
    }

    /// Metres past the threshold, and to the right of the middle line.
    public func place(_ position: Vec3) -> (along: Double, across: Double) {
        let offset = position - threshold
        return (simd_dot(offset, direction), simd_dot(offset, Bearing.right(of: direction)))
    }

    /// Slope of the line from the threshold that clears the hills on the way in, rad.
    public func approachSlope(over terrain: any TerrainSource, length: Double = 8_000) -> Double {
        slope(from: threshold, toward: -direction, over: terrain, length: length)
    }

    /// The same for the way out, from the far end.
    public func departureSlope(over terrain: any TerrainSource, length: Double = 8_000) -> Double {
        slope(from: field.center + direction * (field.length / 2), toward: direction, over: terrain, length: length)
    }

    private func slope(from start: Vec3, toward way: Vec3, over terrain: any TerrainSource, length: Double) -> Double {
        let right = Bearing.right(of: way)
        var steepest = -Double.infinity
        for distance in stride(from: 300.0, through: length, by: 150) {
            for side in [-1.0, 0, 1] {
                let place = start + way * distance + right * (side * (60 + 0.04 * distance))
                steepest = max(steepest, atan2(terrain.height(x: place.x, z: place.z) - field.center.y, distance))
            }
        }
        return steepest
    }
}

public extension Airfield {
    var ends: [RunwayEnd] { [RunwayEnd(field: self, heading: heading), RunwayEnd(field: self, heading: heading + .pi)] }
}

public extension Mission {
    /// The field the player belongs to. For landing practice that is one without hills in the way.
    func homeBase(for start: SortieStart, in terrain: any TerrainSource) -> Airfield? {
        start == .approach ? approachEnd(in: terrain)?.field : homeBase(in: terrain)
    }

    /// Where a player on the runway stands: at the end from which the assembly point needs the smaller turn, unless that way
    /// leads straight at a mountain and the other does not.
    func departureEnd(in terrain: any TerrainSource) -> RunwayEnd? {
        guard let start = flights.first?.start.position, let base = homeBase(in: terrain) else { return nil }
        let way = start - base.center
        let ends = base.ends.sorted { simd_dot($0.direction, way) > simd_dot($1.direction, way) }
        let slopes = ends.map { $0.departureSlope(over: terrain) }
        return slopes[0] > 5.0.radians && slopes[1] < slopes[0] / 2 ? ends[1] : ends[0]
    }

    /// The way in for a player who begins on the approach.
    func approachEnd(in terrain: any TerrainSource) -> RunwayEnd? {
        guard let home = homeBase(in: terrain) else { return nil }
        let clear = 2.5.radians
        let ends = terrain.airfields.filter { $0.side == side }.flatMap(\.ends).map { ($0, $0.approachSlope(over: terrain)) }
        let atHome = ends.filter { $0.0.field.name == home.name }.min { $0.1 < $1.1 }
        if let atHome, atHome.1 < clear { return atHome.0 }
        return ends.min { $0.1 < $1.1 }?.0
    }
}

public extension TerrainSource {
    /// The runway of one's own side that lies ahead, for an aircraft lined up well enough to land on it.
    func runwayAhead(of position: Vec3, velocity: Vec3, side: Side, within reach: Double = 10_000) -> RunwayEnd? {
        guard let course = velocity.horizontal else { return nil }
        return airfields.filter { $0.side == side }.flatMap(\.ends).first { end in
            let (along, across) = end.place(position)
            return along > -reach && along < 0.7 * end.field.length && abs(across) < 250 + 0.45 * max(-along, 0)
                && simd_dot(course, end.direction) > cos(40.0.radians)
        }
    }
}
