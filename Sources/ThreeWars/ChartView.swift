import simd
import SkyCore

/// A window onto the printed sheet: which part of the country it shows, and where on the screen it lies. North is up.
struct ChartView {
    let area: Area
    let center: SIMD2<Double>       // m east and south of the middle of the sheet
    let metresPerPoint: Double
    /// Size of symbols and names, as in the menus.
    let unit: Float
    let ink: ChartInk

    init(area: Area, center: SIMD2<Double>, width: Double, unit: Float, darkness: Double = 0) {
        self.area = area
        self.center = center
        metresPerPoint = width / Double(area.extent.x)
        self.unit = unit
        ink = ChartInk(darkness: darkness)
    }

    /// Shows all the places given, with room to spare round them, m, and no more of the blank paper than it must.
    init(area: Area, showing places: [SIMD2<Double>], margin: Double, unit: Float, darkness: Double = 0) {
        let low = places.reduce(places.first ?? .zero, simd_min) - margin, high = places.reduce(places.first ?? .zero, simd_max) + margin
        let shape = Double(area.extent.x / area.extent.y)
        let width = max(high.x - low.x, (high.y - low.y) * shape)
        let room = simd_max(ChartGround.reach - SIMD2(width, width / shape) / 2, .zero)
        self.init(area: area, center: simd_clamp((low + high) / 2, -room, room), width: width, unit: unit, darkness: darkness)
    }

    func place(_ position: Vec3) -> SIMD2<Float> { place(SIMD2(position.x, position.z)) }

    func place(_ point: SIMD2<Double>) -> SIMD2<Float> {
        area.origin + area.extent / 2 + SIMD2<Float>((point - center) / metresPerPoint)
    }

    func points(_ metres: Double) -> Float { Float(metres / metresPerPoint) }

    /// `margin` in points, inward from the edges.
    func contains(_ spot: SIMD2<Float>, margin: Float = 0) -> Bool {
        all(spot .>= area.origin + margin) && all(spot .<= area.origin + area.extent - margin)
    }

    // MARK: Drawing inside the edges

    /// The country, and blank paper where the sheet ends.
    func ground(on hud: inout HUDCanvas) {
        hud.box(area.origin, area.extent, color: ink.paper)
        let reach = ChartGround.reach
        let low = simd_max(place(SIMD2(repeating: -reach)), area.origin)
        let high = simd_min(place(SIMD2(repeating: reach)), area.origin + area.extent)
        guard all(low .< high) else { return }
        func uv(_ spot: SIMD2<Float>) -> SIMD2<Float> {
            let metres = center + SIMD2<Double>(spot - area.origin - area.extent / 2) * metresPerPoint
            return SIMD2<Float>((metres / reach + 1) / 2)
        }
        let corners = [low, SIMD2(high.x, low.y), high, SIMD2(low.x, high.y)]
        hud.fill(corners, with: .map, uv: corners.map(uv), tint: ink.lamp)
    }

    func line(_ a: SIMD2<Float>, _ b: SIMD2<Float>, width: Float, color: SIMD4<Float>, on hud: inout HUDCanvas) {
        guard let (from, to) = clipped(a, b) else { return }
        hud.line(from, to, width: width, color: color)
    }

    func dashes(_ a: SIMD2<Float>, _ b: SIMD2<Float>, width: Float, dash: Float, gap: Float, color: SIMD4<Float>, on hud: inout HUDCanvas) {
        guard let (from, to) = clipped(a, b) else { return }
        let length = simd_distance(from, to)
        for start in stride(from: Float(0), to: length, by: dash + gap) {
            hud.line(simd_mix(from, to, SIMD2(repeating: start / length)),
                     simd_mix(from, to, SIMD2(repeating: min(start + dash, length) / length)), width: width, color: color)
        }
    }

    /// Dashed, and only what lies inside the edges.
    func circle(_ middle: SIMD2<Float>, radius: Float, width: Float, color: SIMD4<Float>, on hud: inout HUDCanvas) {
        let steps = max(24, 2 * Int(radius / (1.6 * unit)))
        for step in stride(from: 0, to: steps, by: 2) {
            let angles = [step, step + 1].map { Float($0) / Float(steps) * 2 * .pi }
            line(HUDCanvas.onDial(middle, radius: radius, angle: angles[0]), HUDCanvas.onDial(middle, radius: radius, angle: angles[1]),
                 width: width, color: color, on: &hud)
        }
    }

    /// The part of a line that lies inside the edges.
    private func clipped(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> (SIMD2<Float>, SIMD2<Float>)? {
        var enter: Float = 0, leave: Float = 1
        let way = b - a, low = area.origin, high = area.origin + area.extent
        for axis in 0..<2 {
            if way[axis] == 0 {
                if a[axis] < low[axis] || a[axis] > high[axis] { return nil }
                continue
            }
            let first = (low[axis] - a[axis]) / way[axis], second = (high[axis] - a[axis]) / way[axis]
            enter = max(enter, min(first, second))
            leave = min(leave, max(first, second))
        }
        return enter < leave ? (a + way * enter, a + way * leave) : nil
    }
}

/// Colors for the paper and whatever is drawn on it, linear.
struct ChartInk {
    /// Light on the paper: white by day, a dim red lamp at night.
    let lamp: SIMD4<Float>
    let paper: SIMD4<Float>
    let halo: SIMD4<Float>          // round the letters
    let black: SIMD4<Float>
    let brown: SIMD4<Float>
    let water: SIMD4<Float>
    let friend: SIMD4<Float>
    let foe: SIMD4<Float>
    let course: SIMD4<Float>
    let next: SIMD4<Float>

    init(darkness: Double) {
        let lamp = simd_mix(SIMD4(1, 1, 1, 1), SIMD4(0.36, 0.26, 0.17, 1), SIMD4(repeating: Float(darkness)))
        // The eye makes up for some of the dark, more for colors than for paper.
        let soft = simd_mix(SIMD4(1, 1, 1, 1), SIMD4(0.55, 0.42, 0.36, 1), SIMD4(repeating: Float(darkness)))
        self.lamp = lamp
        paper = SIMD4(0.84, 0.80, 0.64, 1) * lamp
        halo = SIMD4(0.90, 0.87, 0.74, 0.55) * lamp
        black = SIMD4(0.018, 0.016, 0.018, 1) * soft
        brown = SIMD4(0.13, 0.055, 0.020, 1) * soft
        water = SIMD4(0.020, 0.10, 0.20, 1) * soft
        friend = SIMD4(0.015, 0.085, 0.42, 1) * soft
        foe = SIMD4(0.52, 0.018, 0.012, 1) * soft
        course = SIMD4(0.30, 0.010, 0.19, 1) * soft
        next = SIMD4(1.0, 0.47, 0.03, 1) * soft
    }
}
