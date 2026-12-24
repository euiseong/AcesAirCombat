import Foundation

public enum Surface: Sendable {
    case water, beach, farmland, forest, rock, snow, town, runway
}

public struct Airfield: Sendable {
    public let name: String
    public let center: Vec3
    public let heading: Double   // radians clockwise from north
    public let length: Double    // m
    public let width: Double     // m
    public let side: Side
}

/// The ground as the simulation and the renderer both see it. Sea level is height 0.
public protocol TerrainSource: Sendable {
    var theater: Theater { get }
    var airfields: [Airfield] { get }
    func height(x: Double, z: Double) -> Double
    func surface(x: Double, z: Double) -> Surface
    /// What the renderer draws: `relief` must agree with `height`.
    func relief(x: Double, z: Double) -> Relief
    func cover(x: Double, z: Double, relief: Relief, slope: Double) -> GroundCover
}

public extension TerrainSource {
    func relief(x: Double, z: Double) -> Relief {
        let isWater: Bool
        if case .water = surface(x: x, z: z) { isWater = true } else { isWater = false }
        return Relief(height: height(x: x, z: z), depth: isWater ? 64 : -64)
    }

    func cover(x: Double, z: Double, relief: Relief, slope: Double) -> GroundCover { GroundCover() }
}

public struct OpenSea: TerrainSource {
    public let theater: Theater
    public let airfields: [Airfield] = []

    public init(theater: Theater) { self.theater = theater }

    public func height(x: Double, z: Double) -> Double { 0 }
    public func surface(x: Double, z: Double) -> Surface { .water }
}
