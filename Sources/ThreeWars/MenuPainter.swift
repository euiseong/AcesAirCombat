import simd
import SkyCore

struct Area {
    var origin: SIMD2<Float>
    var extent: SIMD2<Float>

    init(_ x: Float, _ y: Float, _ width: Float, _ height: Float) {
        origin = SIMD2(x, y)
        extent = SIMD2(width, height)
    }

    func contains(_ point: SIMD2<Float>) -> Bool {
        all(point .>= origin) && all(point .< origin + extent)
    }

    func meets(_ other: Area) -> Bool {
        all(origin .< other.origin + other.extent) && all(other.origin .< origin + extent)
    }
}

/// Colors and building blocks shared by every menu page.
struct MenuPainter {
    static let ink = SIMD4<Float>(0.93, 0.92, 0.87, 1)
    static let dim = SIMD4<Float>(0.62, 0.64, 0.64, 1)
    static let shade = SIMD4<Float>(0.008, 0.012, 0.018, 0.88)
    static let success = SIMD4<Float>(0.42, 0.80, 0.45, 1)
    static let failure = SIMD4<Float>(1.0, 0.33, 0.22, 1)
    static let caution = SIMD4<Float>(0.98, 0.80, 0.32, 1)

    static func accent(_ era: Era?) -> SIMD4<Float> {
        switch era {
        case .ww2: return SIMD4(1.0, 0.56, 0.14, 1)
        case .korea: return SIMD4(0.52, 0.78, 0.95, 1)
        case .vietnam: return SIMD4(0.98, 0.36, 0.20, 1)
        case nil: return SIMD4(0.93, 0.80, 0.52, 1)
        }
    }

    var canvas: HUDCanvas
    let accent: SIMD4<Float>
    /// What the mouse can hit, in the order of the page's entries.
    private(set) var targets: [Area] = []

    /// Grows with the window but never so small that Korean text gets hard to read.
    let unit: Float
    var margin: Float { 64 * unit }

    init(size: SIMD2<Float>, era: Era?) {
        canvas = HUDCanvas()
        canvas.size = size
        accent = Self.accent(era)
        unit = min(size.x / 1_280, size.y / 800).clamped(0.85, 1.6)
    }

    // MARK: Page furniture

    mutating func header(_ title: String, path: [String]) {
        let size = canvas.size
        canvas.gradient(Area(0, 0, size.x * 0.72, size.y), from: Self.shade, to: SIMD4(Self.shade.x, Self.shade.y, Self.shade.z, 0))
        canvas.box(SIMD2(margin, 60 * unit), SIMD2(38 * unit, 3), color: accent)
        canvas.text(path.joined(separator: "  ›  "), at: SIMD2(margin, 88 * unit), size: 13 * unit, color: Self.dim)
        canvas.text(title, at: SIMD2(margin, 136 * unit), size: 38 * unit, color: Self.ink)
    }

    mutating func footer(_ hint: String) {
        canvas.text(hint, at: SIMD2(margin, canvas.size.y - 30 * unit), size: 12.5 * unit, color: Self.dim)
    }

    mutating func panel(_ area: Area, opacity: Float = 0.80) {
        var color = Self.shade
        color.w = opacity
        canvas.box(area.origin, area.extent, color: color)
        canvas.box(area.origin, SIMD2(area.extent.x, 2), color: accent * SIMD4(1, 1, 1, 0.8))
    }

    // MARK: Things to choose

    /// A vertical list. Returns the y just below it.
    @discardableResult
    mutating func list(
        _ entries: [(title: String, note: String)], focus: Int, at origin: SIMD2<Float>, width: Float, marks: Set<Int> = [], warnings: Set<Int> = []
    ) -> Float {
        var y = origin.y
        for (index, entry) in entries.enumerated() {
            let height = (entry.note.isEmpty ? 44 : 64) * unit
            let area = Area(origin.x, y, width, height)
            targets.append(area)
            let focused = index == focus
            if focused {
                canvas.gradient(area, from: accent * SIMD4(1, 1, 1, 0.30), to: accent * SIMD4(1, 1, 1, 0.02))
                canvas.box(area.origin, SIMD2(4, height), color: accent)
            }
            let color = focused ? Self.ink : Self.ink * SIMD4(0.78, 0.78, 0.78, 1)
            canvas.text(entry.title, at: SIMD2(origin.x + 18 * unit, y + 28 * unit), size: 20 * unit, color: color)
            if !entry.note.isEmpty {
                canvas.text(entry.note, at: SIMD2(origin.x + 18 * unit, y + 50 * unit), size: 12.5 * unit, color: Self.dim)
            }
            if marks.contains(index) {
                canvas.text(tr("완수", "Done"), at: SIMD2(origin.x + width - 14 * unit, y + 28 * unit), size: 13 * unit, color: Self.success, align: .right)
            }
            if warnings.contains(index) {
                canvas.text(tr("불리한 기체", "Poor match"), at: SIMD2(origin.x + width - 14 * unit, y + 50 * unit), size: 12.5 * unit, color: Self.caution, align: .right)
            }
            y += height + 6 * unit
        }
        return y
    }

    /// Tall cards side by side, each with a big number or name.
    mutating func cards(_ entries: [(heading: String, title: String, note: String, color: SIMD4<Float>)], focus: Int, top: Float) {
        let gap = 18 * unit
        let count = Float(entries.count)
        let width = min((canvas.size.x - 2 * margin - gap * (count - 1)) / count, 420 * unit)
        let height = min(canvas.size.y - top - 80 * unit, 330 * unit)
        for (index, entry) in entries.enumerated() {
            let area = Area(margin + Float(index) * (width + gap), top, width, height)
            targets.append(area)
            let focused = index == focus
            canvas.box(area.origin, area.extent, color: Self.shade * SIMD4(1, 1, 1, focused ? 1 : 0.72))
            if focused {
                canvas.gradient(Area(area.origin.x, area.origin.y + height * 0.55, width, height * 0.45),
                                top: entry.color * SIMD4(1, 1, 1, 0), bottom: entry.color * SIMD4(1, 1, 1, 0.26))
            }
            canvas.box(area.origin, SIMD2(width, focused ? 4 : 2), color: entry.color * SIMD4(1, 1, 1, focused ? 1 : 0.5))
            let x = area.origin.x + 24 * unit
            // A long one is written smaller.
            let room = width - 48 * unit, wide = Typesetter.width(entry.heading, size: 34 * unit)
            canvas.text(entry.heading, at: SIMD2(x, top + 74 * unit), size: 34 * unit * min(1, room / wide), color: entry.color * SIMD4(1, 1, 1, focused ? 1 : 0.7))
            let next = canvas.paragraph(entry.title, at: SIMD2(x, top + 116 * unit), width: width - 48 * unit, size: 19 * unit, color: Self.ink)
            canvas.paragraph(entry.note, at: SIMD2(x, next + 10 * unit), width: width - 48 * unit, size: 14.5 * unit, color: Self.dim)
        }
    }

    // MARK: Facts

    /// A labelled bar, `fraction` of the best in its class.
    mutating func bar(_ label: String, value: String, fraction: Float, at origin: SIMD2<Float>, width: Float) {
        canvas.text(label, at: origin, size: 13 * unit, color: Self.dim)
        canvas.text(value, at: origin + SIMD2(width, 0), size: 13 * unit, color: Self.ink, align: .right)
        let track = origin + SIMD2(0, 8 * unit)
        canvas.box(track, SIMD2(width, 4 * unit), color: SIMD4(1, 1, 1, 0.13))
        canvas.box(track, SIMD2(width * fraction.clamped(0, 1), 4 * unit), color: accent)
    }
}

extension HUDCanvas {
    mutating func gradient(_ area: Area, from left: SIMD4<Float>, to right: SIMD4<Float>) {
        quad(area, colors: (left, right, right, left))
    }

    mutating func gradient(_ area: Area, top: SIMD4<Float>, bottom: SIMD4<Float>) {
        quad(area, colors: (top, top, bottom, bottom))
    }
}

extension Float {
    func clamped(_ low: Float, _ high: Float) -> Float { min(max(self, low), high) }
}
