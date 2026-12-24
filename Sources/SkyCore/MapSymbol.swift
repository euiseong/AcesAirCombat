/// What a map of a mission shows besides the ground. There is no case for an aircraft: what the pilot carries on the
/// knee was printed before take-off, and nobody marks on it who is in the air.
public enum MapSymbol: Sendable {
    case airfield(Airfield, isHome: Bool)
    case landmark(Landmark)
    case site(GroundSite)
    /// The way friends in formation are planned to take, as laid down at the briefing.
    case friendlyRoute([Vec3])

    /// Everywhere it is drawn.
    public var places: [Vec3] {
        switch self {
        case .airfield(let field, _): return [field.center]
        case .landmark(let landmark): return [landmark.position]
        case .site(let site): return [Vec3(site.east * 1_000, 0, site.south * 1_000)]
        case .friendlyRoute(let route): return route
        }
    }
}

public extension Mission {
    /// The most important first: when names get in each other's way, the later ones are left out.
    func mapSymbols(from start: SortieStart = .air, on terrain: any TerrainSource) -> [MapSymbol] {
        let home = homeBase(for: start, in: terrain)
        var symbols = flights.compactMap { flight -> MapSymbol? in
            guard flight.side == side, case .route(let route, _) = flight.duty else { return nil }
            return .friendlyRoute([flight.start.position] + route.map(\.position))
        }
        symbols += terrain.airfields.filter { $0.name == home?.name }.map { .airfield($0, isHome: true) }
        symbols += sites.map { .site($0) }
        symbols += terrain.airfields.filter { $0.name != home?.name }.map { .airfield($0, isHome: false) }
        symbols += Landmark.all(in: terrain).map { .landmark($0) }
        return symbols
    }
}
