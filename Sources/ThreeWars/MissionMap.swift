import simd
import SkyCore

/// The briefing map: the chart of the theater with what headquarters expects to happen.
struct MissionMap {
    let mission: Mission
    private let symbols: [MapSymbol]
    private let route: [RoutePoint]
    /// Everything that has to be on it, m.
    private let places: [SIMD2<Double>]

    init(_ mission: Mission, terrain: any TerrainSource) {
        self.mission = mission
        symbols = mission.mapSymbols(on: terrain)
        route = mission.route(from: .air, terrain: terrain)
        var places = route.filter { $0.kind != .home }.map { SIMD2($0.position.x, $0.position.z) }
        for flight in mission.flights {
            places.append(SIMD2(flight.start.east, flight.start.south) * 1_000)
            if case .route(let points, _) = flight.duty { places += points.map { SIMD2($0.east, $0.south) * 1_000 } }
        }
        self.places = places + mission.sites.map { SIMD2($0.east, $0.south) * 1_000 }
    }

    func paint(in area: Area, on painter: inout MenuPainter) {
        let unit = painter.unit
        let view = ChartView(area: area, showing: places, margin: 8_000, unit: unit)
        painter.canvas.box(area.origin - 2, area.extent + 4, color: SIMD4(0.012, 0.012, 0.014, 0.9))
        var chart = ChartPainter(view: view, side: mission.side)
        chart.sheet(on: &painter.canvas)
        for flight in mission.flights where flight.side != mission.side {
            guard case .route(let route, _) = flight.duty else { continue }
            chart.plannedRoute(([flight.start] + route).map { view.place(SIMD2($0.east, $0.south) * 1_000) }, color: view.ink.foe, on: &painter.canvas)
        }
        chart.friendlyRoutes(symbols, on: &painter.canvas)
        chart.route(route, next: nil, among: symbols, on: &painter.canvas)
        chart.sites(symbols, on: &painter.canvas)
        for flight in mission.flights where flight.id != "lead" {
            let type = flight.aircraft.flatMap { Roster.aircraft($0)?.spec.name } ?? flight.callsign
            chart.flight("\(type) ×\(flight.count)" + (flight.arrival > 0 ? tr(" (나중에)", " (later)") : ""), at: SIMD2(flight.start.east, flight.start.south) * 1_000,
                         heading: flight.heading.radians, isFriend: flight.side == mission.side, on: &painter.canvas)
        }
        chart.places(symbols, on: &painter.canvas)
        chart.writeNames(on: &painter.canvas)
    }
}

private extension ChartPainter {
    /// Only a briefing has these: where a flight is expected to appear, and which way it will be going.
    mutating func flight(_ text: String, at place: SIMD2<Double>, heading: Double, isFriend: Bool, on hud: inout HUDCanvas) {
        let spot = view.place(place), unit = view.unit, color = isFriend ? view.ink.friend : view.ink.foe
        for (size, shade) in [(12 * unit, view.ink.paper), (9 * unit, color)] {
            hud.fill([
                HUDCanvas.onDial(spot, radius: size, angle: Float(heading)),
                HUDCanvas.onDial(spot, radius: size * 0.8, angle: Float(heading) + 2.5),
                HUDCanvas.onDial(spot, radius: size * 0.8, angle: Float(heading) - 2.5),
            ], color: shade)
        }
        take(spot, SIMD2(repeating: 9 * unit))
        name(text, at: spot, gap: 11 * unit, size: 11.5, color: color, isNeeded: true)
    }
}
