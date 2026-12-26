import Foundation

public enum Surface: Sendable {
    case water, beach, farmland, forest, rock, snow, town, runway
}

public struct Airfield: Sendable {
    @Phrase public var name: String
    public let center: Vec3
    public let heading: Double   // radians clockwise from north
    public let length: Double    // m
    public let width: Double     // m
    public let side: Side
}

/// The ground as the simulation and the renderer both see it. Sea level is height 0.
public protocol TerrainSource: Sendable {
    var theater: Theater { get }
    /// Tells one country from another where both are real.
    var region: Region { get }
    var look: GroundLook { get }
    var airfields: [Airfield] { get }
    func height(x: Double, z: Double) -> Double
    func surface(x: Double, z: Double) -> Surface
    /// What the renderer draws: `relief` must agree with `height`.
    func relief(x: Double, z: Double) -> Relief
    func cover(x: Double, z: Double, relief: Relief, slope: Double) -> GroundCover
}

/// What the ground and the water are painted like.
public struct GroundLook: Hashable, Sendable {
    public var land: Theater
    public var sea: Theater
    /// Winter in Europe.
    public var isSnowy = false
}

public extension Region {
    var look: GroundLook {
        switch self {
        case .ardennes: return GroundLook(land: .europe, sea: .europe, isSnowy: true)
        // Straw-coloured fields and pines in February, beside a temperate sea.
        case .kanto: return GroundLook(land: .korea, sea: .europe)
        // Small green fields on limestone, inside coral reefs.
        case .okinawa: return GroundLook(land: .vietnam, sea: .pacific)
        default: return GroundLook(land: theater, sea: theater)
        }
    }
}

public extension TerrainSource {
    var region: Region { theater.home }
    var look: GroundLook { GroundLook(land: theater, sea: theater) }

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
