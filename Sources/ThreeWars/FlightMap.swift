import Foundation
import simd
import SkyCore

/// The map in flight: M goes through these in turn.
enum MapSize {
    case off, small, large

    var next: MapSize { self == .off ? .small : self == .small ? .large : .off }
}

/// The chart as the pilot uses it: the way, the own aircraft and the track flown, but nobody else in the air.
struct FlightMap {
    let size: MapSize
    let symbols: [MapSymbol]
    let route: [RoutePoint]
    let next: Int
    let side: Side
    let position: Vec3
    let velocity: Vec3
    let heading: Double
    let trail: [Vec3]
    let darkness: Double
    /// Autopilot and clock, for the large map, which covers the usual place for them.
    let status: String?
    /// Where the small one lies, if not in its usual place over the simple cockpit: see `corner`.
    var place: Area?

    /// How much country the small one shows, m.
    private static let smallWidth = 40_000.0
    /// Round the places on the large one, m.
    private static let margin = 13_000.0

    func paint(on hud: inout HUDCanvas) {
        let unit = Self.unit(in: hud.size), whole = area(in: hud.size), foot = foot(unit)
        let sheet = Area(whole.origin.x, whole.origin.y, whole.extent.x, whole.extent.y - foot)
        let view = size == .small
            ? ChartView(area: sheet, center: SIMD2(position.x, position.z), width: Self.smallWidth, unit: unit, darkness: darkness)
            : ChartView(area: sheet, showing: places, margin: Self.margin, unit: unit, darkness: darkness)

        // Nothing shines through: there may be a mark for an aircraft underneath.
        hud.removeTexts(in: whole)
        hud.box(whole.origin - 2, whole.extent + 4, color: SIMD4(0.012, 0.012, 0.014, 1))
        var chart = ChartPainter(view: view, side: side)
        chart.sheet(on: &hud)
        chart.friendlyRoutes(symbols, on: &hud)
        chart.route(route, next: next, on: &hud)
        chart.sites(symbols, on: &hud)
        chart.player(at: position, heading: heading, trail: trail, on: &hud)
        chart.places(symbols, on: &hud)
        chart.writeNames(on: &hud)
        paintFoot(Area(whole.origin.x, sheet.origin.y + sheet.extent.y, whole.extent.x, foot), unit: unit, on: &hud)
    }

    private static func unit(in canvas: SIMD2<Float>) -> Float { min(canvas.x / 1_280, canvas.y / 800).clamped(0.85, 1.6) }

    private func foot(_ unit: Float) -> Float { (size == .small ? 42 : 27) * unit }

    /// What the large one has to show.
    private var places: [SIMD2<Double>] { (route.map(\.position) + [position]).map { SIMD2($0.x, $0.z) } }

    /// Clear of the radar scope, the missile lines, the compass, the gauges and the gunsight. The large one covers the
    /// gunsight, but is no wider than the country it shows.
    func area(in canvas: SIMD2<Float>) -> Area {
        guard size == .large else { return place ?? Self.corner(in: canvas, onWall: false) }
        let unit = Self.unit(in: canvas), gauges = 2 * min(64, canvas.x / 20) + 18
        let widest = canvas.x - 204, height = canvas.y - 78 - gauges - 38, south = places.map(\.y)
        let shown = (south.max() ?? 0) - (south.min() ?? 0) + 2 * Self.margin
        let country = (height - foot(unit)) * Float(2 * ChartGround.reach / shown)
        return Area(20, 78, min(widest, max(country, 700 * unit)), height)
    }

    /// The place of the small one. Over the simple cockpit it stands at the right edge, between the radar scope and the
    /// gauges. In the real cockpit it lies in the lower right corner, on the wall of the cockpit, where it hides neither
    /// the sky nor a mirror: `glasses` are the mirrors as they hang while the pilot looks ahead, and under a long one
    /// that reaches down so far the map is smaller.
    static func corner(in canvas: SIMD2<Float>, onWall: Bool, clear glasses: [Area] = []) -> Area {
        if onWall {
            var width = min(canvas.y / 3, canvas.x / 2 - 120)
            func area() -> Area { Area(canvas.x - 20 - width, canvas.y - 20 - width * 1.1, width, width * 1.1) }
            for glass in glasses {
                let paper = area()
                guard glass.meets(Area(paper.origin.x - 8, paper.origin.y - 8, paper.extent.x + 8, paper.extent.y + 8)) else { continue }
                // Either its upper edge comes down below the mirror or its left edge moves past it, whichever leaves more.
                let below = (canvas.y - 28 - glass.origin.y - glass.extent.y) / 1.1, beside = canvas.x - 28 - glass.origin.x - glass.extent.x
                width = min(width, max(below, beside, 150))
            }
            return area()
        }
        let top: Float = 184, width = min(canvas.y / 3, canvas.y - 250 - top, canvas.x / 2 - 120)
        return Area(canvas.x - 20 - width, top, width, min(width * 1.1, canvas.y - 250 - top))
    }

    /// The next point in words: name, bearing, distance and minutes at the present speed.
    private func paintFoot(_ area: Area, unit: Float, on hud: inout HUDCanvas) {
        guard route.indices.contains(next) else { return }
        let point = route[next], away = point.position - position, distance = hypot(away.x, away.z)
        let bearing = Int((atan2(away.x, -away.z).degrees + 360).rounded()) % 360
        let speed = hypot(velocity.x, velocity.z)
        let minutes = speed > 30 ? "\(max(1, Int((distance / speed / 60).rounded())))분" : "– 분"
        let numbers = String(format: "방위 %03d   %@   %@", bearing, CombatHUD.range(distance), minutes)
        let ink = MenuPainter.ink, left = area.origin.x + 9 * unit, name = "\(next + 1)  \(point.name)"
        if size == .small {
            hud.text(name, at: SIMD2(left, area.origin.y + 17 * unit), size: 13 * unit, color: RouteMarks.color)
            hud.text(numbers, at: SIMD2(left, area.origin.y + 34 * unit), size: 12 * unit, color: ink)
        } else {
            let y = area.origin.y + 18.5 * unit
            hud.text(name, at: SIMD2(left, y), size: 14 * unit, color: RouteMarks.color)
            hud.text(numbers, at: SIMD2(left + Typesetter.width(name, size: 14 * unit) + 24 * unit, y), size: 13 * unit, color: ink)
            hud.text([status, "K 다음 지점   P 자동 조종   M 닫기"].compactMap { $0 }.joined(separator: "      "),
                     at: SIMD2(area.origin.x + area.extent.x - 9 * unit, y), size: 12 * unit, color: MenuPainter.dim, align: .right)
        }
    }
}
