import simd
import SkyCore

/// Draws the symbols of a mission on a view of the chart. Names go on last: each finds a free spot beside its symbol, off
/// the lines if it can, and those that find none are left out.
struct ChartPainter {
    private struct Name {
        let text: String
        let spot: SIMD2<Float>
        let gap: Float              // from the middle of the symbol to the text; 0 writes across the place itself
        let size: Float
        let color: SIMD4<Float>
        let isNeeded: Bool
    }

    let view: ChartView
    let side: Side                  // the player's
    private var names: [Name] = []
    private var taken: [(low: SIMD2<Float>, high: SIMD2<Float>)] = []
    private var lines: [(from: SIMD2<Float>, to: SIMD2<Float>)] = []

    private var unit: Float { view.unit }
    private var ink: ChartInk { view.ink }

    init(view: ChartView, side: Side) {
        self.view = view
        self.side = side
    }

    // MARK: The sheet

    /// The ground with a line every ten kilometres, or every fifty on a small scale.
    func sheet(on hud: inout HUDCanvas) {
        view.ground(on: &hud)
        let step = view.points(10_000) > 9 * unit ? 10_000.0 : 50_000
        let extent = SIMD2<Double>(view.area.extent) * view.metresPerPoint / 2
        let low = view.center - extent, high = view.center + extent
        let grid = ink.black * SIMD4(1, 1, 1, 0.13)
        for east in stride(from: (low.x / step).rounded(.up) * step, through: high.x, by: step) {
            view.line(view.place(SIMD2(east, low.y)), view.place(SIMD2(east, high.y)), width: 1, color: grid, on: &hud)
        }
        for south in stride(from: (low.y / step).rounded(.up) * step, through: high.y, by: step) {
            view.line(view.place(SIMD2(low.x, south)), view.place(SIMD2(high.x, south)), width: 1, color: grid, on: &hud)
        }
    }

    /// North and the scale, in the lower corners, unless something more important lies there.
    private mutating func margin(on hud: inout HUDCanvas) {
        let black = ink.black, foot = view.area.origin + SIMD2(0, view.area.extent.y)
        let north = foot + SIMD2(15, -13) * unit
        if isFree(north + SIMD2(0, -7) * unit, SIMD2(12, 18) * unit) {
            hud.fill([north + SIMD2(0, -22) * unit, north + SIMD2(5, -8) * unit, north + SIMD2(0, -11) * unit, north + SIMD2(-5, -8) * unit], color: black)
            write(tr("북", "N"), at: north + SIMD2(0, 5) * unit, size: 10.5 * unit, color: black, align: .center, on: &hud)
            take(north + SIMD2(0, -7) * unit, SIMD2(12, 18) * unit)
        }

        let length = [1.0, 2, 5, 10, 20, 50].last { view.points($0 * 1_000) <= 0.3 * view.area.extent.x } ?? 1
        let bar = view.points(length * 1_000), start = foot + SIMD2(view.area.extent.x - bar - 12 * unit, -11 * unit)
        let middle = start + SIMD2(bar / 2, -6 * unit), half = SIMD2(bar / 2 + 4 * unit, 13 * unit)
        guard isFree(middle, half) else { return }
        hud.box(start - SIMD2(1, 1), SIMD2(bar + 2, 4 * unit + 2), color: black)
        for part in 0..<4 {
            hud.box(start + SIMD2(bar * Float(part) / 4, 0), SIMD2(bar / 4, 4 * unit), color: part % 2 == 0 ? black : ink.paper)
        }
        write("\(Int(length)) km", at: start + SIMD2(bar / 2, -4 * unit), size: 10.5 * unit, color: black, align: .center, on: &hud)
        take(middle, half)
    }

    // MARK: Symbols

    /// These lie under the pilot's own way.
    mutating func friendlyRoutes(_ symbols: [MapSymbol], on hud: inout HUDCanvas) {
        for case .friendlyRoute(let route) in symbols { plannedRoute(route.map(view.place), color: ink.friend, on: &hud) }
    }

    /// Call after the pilot's own way: they stand on its line, but beside its points.
    mutating func sites(_ symbols: [MapSymbol], on hud: inout HUDCanvas) {
        for case .site(let site) in symbols { self.site(site, on: &hud) }
    }

    /// Airfields, landmarks and the margin of the sheet.
    mutating func places(_ symbols: [MapSymbol], on hud: inout HUDCanvas) {
        for case .airfield(let field, let isHome) in symbols { airfield(field, isHome: isHome, on: &hud) }
        margin(on: &hud)
        for case .landmark(let landmark) in symbols { self.landmark(landmark, on: &hud) }
    }

    /// Where a formation is going to be. The dashes run a little to its right, clear of the pilot's own line.
    mutating func plannedRoute(_ route: [SIMD2<Float>], color: SIMD4<Float>, on hud: inout HUDCanvas) {
        for (from, to) in zip(route, route.dropFirst()) where simd_distance(from, to) > 1 {
            let way = simd_normalize(to - from), aside = SIMD2(-way.y, way.x) * 4 * unit
            lines.append((from + aside, to + aside))
            view.dashes(from + aside, to + aside, width: 2.2 * unit, dash: 8 * unit, gap: 6 * unit, color: color, on: &hud)
        }
    }

    private mutating func airfield(_ field: Airfield, isHome: Bool, on hud: inout HUDCanvas) {
        let spot = view.place(field.center), color = field.side == side ? ink.friend : ink.foe
        guard view.contains(spot, margin: 12 * unit) else { return }
        let paper = ink.paper, heading = Float(field.heading)
        let half = max(view.points(field.length) / 2, 11 * unit)
        func runway(_ reach: Float, _ width: Float, _ color: SIMD4<Float>) {
            view.line(HUDCanvas.onDial(spot, radius: reach, angle: heading), HUDCanvas.onDial(spot, radius: -reach, angle: heading),
                      width: width, color: color, on: &hud)
        }
        if isHome { hud.disc(spot, radius: 13.5 * unit, color: paper); hud.circle(spot, radius: 12 * unit, width: 1.5 * unit, color: color) }
        runway(half + 1.5 * unit, 7 * unit, paper)
        hud.disc(spot, radius: 8.5 * unit, color: paper)
        hud.disc(spot, radius: 7 * unit, color: isHome ? color : paper)
        hud.circle(spot, radius: 7 * unit, width: 1.5 * unit, color: color)
        runway(half, 3.5 * unit, color)
        if isHome { runway(min(half, 6 * unit), 1.5 * unit, paper) }
        take(spot, SIMD2(repeating: 12 * unit))
        // Where a long name would fill the sheet from edge to edge, the full circle has to say that it is the base.
        let base = tr("\(field.name) (기지)", "\(field.name) (base)"), hasRoom = Typesetter.width(base, size: 12 * unit) < 0.72 * view.area.extent.x
        name(isHome && hasRoom ? base : field.name, at: spot, gap: 15 * unit, size: 12, color: color, isNeeded: isHome)
    }

    private mutating func site(_ site: GroundSite, on hud: inout HUDCanvas) {
        let place = view.place(SIMD2(site.east, site.south) * 1_000), color = site.side == side ? ink.friend : ink.foe
        view.circle(place, radius: view.points(site.kind.range), width: 1.2 * unit, color: color * SIMD4(1, 1, 1, 0.75), on: &hud)
        guard view.contains(place, margin: 8 * unit) else { return }
        let aside = (0..<16).map { HUDCanvas.onDial(place, radius: Float($0 / 8 + 1) * 9 * unit, angle: Float($0) * .pi / 4) }
        let spot = ([place] + aside).first { isFree($0, SIMD2(repeating: 7 * unit)) && view.contains($0, margin: 8 * unit) } ?? place
        hud.disc(spot, radius: 6.5 * unit, color: ink.paper)
        if site.kind == .missiles {
            hud.fill([spot + SIMD2(0, -6) * unit, spot + SIMD2(5, 4) * unit, spot + SIMD2(-5, 4) * unit], color: color)
        } else {
            hud.line(spot + SIMD2(-4, -4) * unit, spot + SIMD2(4, 4) * unit, width: 2.2 * unit, color: color)
            hud.line(spot + SIMD2(-4, 4) * unit, spot + SIMD2(4, -4) * unit, width: 2.2 * unit, color: color)
        }
        take(spot, SIMD2(repeating: 7 * unit))
        name(site.kind == .missiles ? tr("미사일", "SAM") : tr("대공포", "Flak"), at: spot, gap: 10 * unit, size: 11, color: color)
    }

    private mutating func landmark(_ landmark: Landmark, on hud: inout HUDCanvas) {
        let spot = view.place(landmark.position)
        // A numbered point on the same place says its name already.
        guard view.contains(spot, margin: 4 * unit), !taken.contains(where: { all(spot .> $0.low) && all(spot .< $0.high) }) else { return }
        switch landmark.kind {
        case .town:
            hud.box(spot - 3 * unit, SIMD2(repeating: 6 * unit), color: ink.black)
            hud.box(spot - 1.6 * unit, SIMD2(repeating: 3.2 * unit), color: ink.paper)
            take(spot, SIMD2(repeating: 3 * unit))
            name(landmark.name, at: spot, gap: 6 * unit, size: 10.5, color: ink.black)
        case .peak:
            hud.fill([spot + SIMD2(0, -4) * unit, spot + SIMD2(4, 3) * unit, spot + SIMD2(-4, 3) * unit], color: ink.brown)
            take(spot, SIMD2(repeating: 3 * unit))
            name("\(landmark.name) \(Int(landmark.position.y))", at: spot, gap: 6 * unit, size: 10, color: ink.brown)
        case .island:
            name(landmark.name, at: spot, gap: 0, size: 11, color: ink.black)
        case .bay, .river, .riverMouth:
            name(landmark.name, at: spot, gap: 0, size: 10.5, color: ink.water)
        }
    }

    // MARK: The way

    /// `next` is nil on the ground, before the flight. The numbers keep off the airfields among the symbols and off each other.
    mutating func route(_ route: [RoutePoint], next: Int?, among symbols: [MapSymbol], on hud: inout HUDCanvas) {
        let spots = route.map { view.place($0.position) }, paper = ink.paper
        let fields = symbols.compactMap { symbol -> SIMD2<Float>? in
            guard case .airfield(let field, _) = symbol else { return nil }
            return view.place(field.center)
        }
        var numbers: [SIMD2<Float>] = []
        let around = [20, 30].flatMap { radius in (0..<8).map { HUDCanvas.onDial(.zero, radius: radius, angle: Float($0) * .pi / 4) } }
        for index in route.indices.dropFirst() {
            let isFlown = index < next ?? 0
            view.line(spots[index - 1], spots[index], width: 4.5 * unit, color: paper * SIMD4(1, 1, 1, isFlown ? 0.2 : 0.65), on: &hud)
        }
        for index in route.indices.dropFirst() {
            let isFlown = index < next ?? 0
            lines.append((spots[index - 1], spots[index]))
            view.line(spots[index - 1], spots[index], width: 2 * unit, color: ink.course * SIMD4(1, 1, 1, isFlown ? 0.35 : 1), on: &hud)
        }
        for (index, point) in route.enumerated() {
            // The number stands beside a runway, not on it.
            let wanted: [SIMD2<Float>] = point.kind == .home ? [SIMD2(15, -15), SIMD2(15, 15)] : point.kind == .takeOff ? [SIMD2(-15, -15), SIMD2(-15, 15)] : [.zero]
            let ways = (wanted + around).map { spots[index] + $0 * unit }.filter { view.contains($0, margin: 9 * unit) }
            let isNext = index == next, isPassed = index < next ?? 0
            guard view.contains(spots[index] + wanted[0] * unit, margin: 9 * unit), let spot = ways.first(where: { way in
                fields.allSatisfy { simd_distance($0, way) > 19.5 * unit } && numbers.allSatisfy { simd_distance($0, way) > 19.5 * unit }
            }) ?? ways.first else { continue }
            numbers.append(spot)
            // What it stands for, where it has moved aside.
            if wanted[0] == .zero, spot != spots[index] { hud.disc(spots[index], radius: 3 * unit, color: ink.course) }
            hud.disc(spot, radius: 9.5 * unit, color: paper * SIMD4(1, 1, 1, isPassed ? 0.6 : 1))
            hud.disc(spot, radius: 8 * unit, color: isNext ? ink.next : paper)
            hud.circle(spot, radius: 8 * unit, width: (isNext ? 2 : 1.4) * unit, color: ink.course * SIMD4(1, 1, 1, isPassed ? 0.45 : 1))
            hud.text("\(index + 1)", at: spot + SIMD2(0, 4) * unit, size: 11 * unit,
                     color: ink.black * SIMD4(1, 1, 1, isPassed ? 0.5 : 1), align: .center, rim: .zero)
            take(spot, SIMD2(repeating: 10 * unit))
            if point.kind != .home, point.kind != .takeOff {
                name(point.name, at: spot, gap: 12 * unit, size: 11.5, color: ink.course, isNeeded: isNext || next == nil, isFirst: isNext)
            }
        }
    }

    /// Friends in the air whom the player has to guard: three dots side by side.
    mutating func formation(at position: Vec3, on hud: inout HUDCanvas) {
        let spot = view.place(position)
        guard view.contains(spot, margin: 9 * unit) else { return }
        let dots = [SIMD2<Float>(0, -4), SIMD2(-5.5, 3.5), SIMD2(5.5, 3.5)].map { spot + $0 * unit }
        for dot in dots { hud.disc(dot, radius: 4.4 * unit, color: ink.paper) }
        for dot in dots { hud.disc(dot, radius: 3 * unit, color: ink.friend) }
        take(spot, SIMD2(repeating: 9 * unit))
    }

    /// The way flown so far, and the aircraft with its nose where it points.
    mutating func player(at position: Vec3, heading: Double, trail: [Vec3], on hud: inout HUDCanvas) {
        let spots = trail.map(view.place) + [view.place(position)]
        for (from, to) in zip(spots, spots.dropFirst()) {
            view.line(from, to, width: 1.4 * unit, color: ink.friend * SIMD4(1, 1, 1, 0.85), on: &hud)
        }
        let spot = view.place(position)
        guard view.contains(spot, margin: 6 * unit) else { return }
        func arrow(_ size: Float, _ color: SIMD4<Float>) {
            let tip = HUDCanvas.onDial(spot, radius: size, angle: Float(heading)), notch = HUDCanvas.onDial(spot, radius: -0.35 * size, angle: Float(heading))
            for wing: Float in [2.45, -2.45] {
                hud.fill([tip, HUDCanvas.onDial(spot, radius: size, angle: Float(heading) + wing), notch], color: color)
            }
        }
        arrow(14.5 * unit, ink.paper)
        arrow(11 * unit, ink.friend)
        take(spot, SIMD2(repeating: 11 * unit))
    }

    // MARK: Names

    mutating func take(_ middle: SIMD2<Float>, _ half: SIMD2<Float>) { taken.append((middle - half, middle + half)) }

    private func isFree(_ middle: SIMD2<Float>, _ half: SIMD2<Float>) -> Bool { covered(middle, half) == 0 }

    /// How much of a box others have taken, square points.
    private func covered(_ middle: SIMD2<Float>, _ half: SIMD2<Float>) -> Float {
        taken.reduce(0) { sum, other in
            let shared = simd_min(middle + half, other.high) - simd_max(middle - half, other.low)
            return sum + max(shared.x, 0) * max(shared.y, 0)
        }
    }

    mutating func name(
        _ text: String, at spot: SIMD2<Float>, gap: Float, size: Float, color: SIMD4<Float>, isNeeded: Bool = false, isFirst: Bool = false
    ) {
        let name = Name(text: text, spot: spot, gap: gap, size: size * unit, color: color, isNeeded: isNeeded)
        if isFirst { names.insert(name, at: 0) } else { names.append(name) }
    }

    /// Call once everything else is on the map.
    mutating func writeNames(on hud: inout HUDCanvas) {
        for name in names {
            let half = SIMD2(Typesetter.width(name.text, size: name.size) / 2 + 2, name.size * 0.62)
            func ways(_ gap: Float) -> [SIMD2<Float>] {
                let aside = gap + half.x, above = gap + half.y
                return [
                    SIMD2(aside, 0), SIMD2(-aside, 0), SIMD2(0, above), SIMD2(0, -above),
                    SIMD2(0.8 * aside, 0.8 * above), SIMD2(-0.8 * aside, 0.8 * above), SIMD2(0.8 * aside, -0.8 * above), SIMD2(-0.8 * aside, -0.8 * above),
                ]
            }
            func inside(_ ways: [SIMD2<Float>]) -> [SIMD2<Float>] {
                ways.map { name.spot + $0 }.filter { view.contains($0 - half, margin: 2) && view.contains($0 + half, margin: 2) }
            }
            let near = inside(name.gap == 0 ? [.zero, SIMD2(0, 1.5 * half.y), SIMD2(0, -1.5 * half.y)] : ways(name.gap))
            var free = near.filter { isFree($0, half) }
            if free.isEmpty, name.isNeeded {
                // Further off. On the smallest sheets there may be no room at all; a name over a number helps nobody.
                let low = view.area.origin + half + 2, high = view.area.origin + view.area.extent - half - 2
                let shifts: [Float] = [-0.9, -0.45, 0, 0.45, 0.9]
                let far = [Float(0), 1.2, 2.4, 3.6, 5, 6.5].flatMap { step -> [SIMD2<Float>] in
                    let gap = name.gap + step * name.size
                    let rows = shifts.flatMap { [SIMD2($0 * half.x, gap + half.y), SIMD2($0 * half.x, -gap - half.y)] }
                    return (ways(gap) + rows).map { simd_clamp(name.spot + $0, simd_min(low, high), high) }
                }
                free = far.filter { isFree($0, half) }
            }
            guard let middle = free.first(where: { !isCrossed($0, half) }) ?? free.first else { continue }
            take(middle, half)
            write(name.text, at: middle + SIMD2(0, name.size * 0.36), size: name.size, color: name.color, align: .center, on: &hud)
        }
        names = []
    }

    /// Whether a line runs through a box, found by walking along the line.
    private func isCrossed(_ middle: SIMD2<Float>, _ half: SIMD2<Float>) -> Bool {
        lines.contains { line in
            let way = line.to - line.from, square = max(simd_length_squared(way), 1e-3)
            // Only the stretch near the box matters, and it is walked in steps smaller than the box.
            let nearest = simd_dot(middle - line.from, way) / square, reach = simd_length(half) / square.squareRoot()
            return stride(from: max(0, nearest - reach), through: min(1, nearest + reach), by: max(half.y / square.squareRoot() / 2, 1e-4)).contains {
                all(simd_abs(line.from + way * $0 - middle) .< half)
            }
        }
    }

    private func write(_ text: String, at spot: SIMD2<Float>, size: Float, color: SIMD4<Float>, align: HUDAlignment, on hud: inout HUDCanvas) {
        hud.text(text, at: spot, size: size, color: color, align: align, rim: ink.halo)
    }
}
