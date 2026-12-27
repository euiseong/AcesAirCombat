import simd

/// One stroke of a reticle. Matches SightMark in CockpitShaders. All sizes in mil: thousandths of the distance.
struct SightMark {
    var a: Float2
    var b: Float2
    var look: SIMD4<Float>

    static func dot(_ x: Float, _ y: Float, radius: Float) -> SightMark { SightMark(a: Float2(x, y), b: Float2(x, y), look: SIMD4(0, radius, 0, 0)) }

    static func line(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, width: Float = 1) -> SightMark {
        SightMark(a: Float2(x0, y0), b: Float2(x1, y1), look: SIMD4(0, width / 2, 0, 0))
    }

    /// `from` and `to` count clockwise from the top, degrees.
    static func ring(_ x: Float = 0, _ y: Float = 0, radius: Float, width: Float = 1, from: Float = 0, to: Float = 360) -> SightMark {
        SightMark(a: Float2(x, y), b: Float2(repeating: radius), look: SIMD4(1, width / 2, from * .pi / 180, (to - from) * .pi / 180))
    }

    static func diamond(_ x: Float, _ y: Float, width: Float, height: Float) -> SightMark {
        SightMark(a: Float2(x, y), b: Float2(width / 2, height / 2), look: SIMD4(2, 0, 0, 0))
    }
}

/// Matches Reflector in CockpitShaders.
struct Reflector {
    var origin: SIMD4<Float>
    var right: SIMD4<Float>
    var up: SIMD4<Float>
    var color: SIMD4<Float>
    var layer = SIMD4<Float>.zero       // x: 1 for the dark round the marks, 0 for their light
}

/// The picture a gunsight throws onto its glass, focused at infinity: it stays on the line of the guns wherever the
/// pilot holds his head, and is gone when he does not look through the glass.
struct Gunsight {
    static let mostMarks = 80

    var glass: Place            // the middle of the reflector
    var size: Float2            // width and height of the part that reflects, m
    var isRound = false
    var color: UInt32 = 0xFFB040
    /// The reticle for the readings of the moment: rings may follow the target's range.
    var reticle: (PanelReadings) -> [SightMark]

    var reflector: Reflector {
        let tone = Paint(color).linear
        return Reflector(origin: SIMD4(glass.origin, isRound ? 1 : 0), right: SIMD4(glass.right, size.x / 2), up: SIMD4(glass.up, size.y / 2),
                         color: SIMD4(tone.x, tone.y, tone.z, 1.1) * SIMD4(1.6, 1.6, 1.6, 1))
    }
}

extension CockpitBuilder {
    /// The slanted glass of a reflector sight, held by two arms or free, and with it the reticle. `glass` is its middle; its
    /// lower edge leans away from the pilot, because the light comes from below. `outline` is for glass that is neither
    /// round nor a rectangle, counter-clockwise from its middle.
    mutating func reflector(_ sight: Gunsight, thick: Float = 0.004, outline: [Float2]? = nil, frame: Finish? = .gunMetal) {
        self.sight = sight
        let place = sight.glass, size = sight.size
        let outline = outline ?? (sight.isRound ? Self.circle(size.x / 2, sides: 40) : Self.rectangle(size.x, size.y, corner: 0.006))
        let tint = Finish(.paint, 0xF9FBF9, gloss: 1, wear: 0)
        glass.flat(outline.map { place.point($0.x, $0.y) }, normal: place.out, tint, part: part)
        // The cut edge of thick glass is green and catches the light.
        let rim = [outline.map { place.point($0.x, $0.y, -thick) }, outline.map { place.point($0.x, $0.y) }]
        solid.skin(rim, Finish(.paint, 0x5E7F72, gloss: 0.9, wear: 0), part: part, wraps: true)
        guard let frame else { return }
        for side: Float in [-1, 1] {
            let x = side * (size.x / 2 + 0.003)
            strap([place.point(x, -size.y / 2 - 0.012, -thick / 2), place.point(x, -size.y * 0.12, -thick / 2)], normal: place.right, width: 0.014, thick: 0.004, bends: false, frame)
            screw(Place(origin: place.point(x + side * 0.002, -size.y * 0.22, -thick / 2), right: place.up * -side, up: place.out), 0, 0, size: 0.006, frame)
        }
    }

    /// The gyro sight K-14. `eye` is how far ahead of the pilot its glass stands. Its two lenses look up side by side into
    /// one glass: a fixed cross, and a dot in a ring of six diamonds that closes round the wing tips of the target.
    mutating func k14(ahead: Float = 0.50) {
        let black = Finish(.paint, 0x232526, gloss: 0.28, wear: 0.5), pad = Finish(.leather, 0x1A1817, gloss: 0.25, wear: 0.1)
        let glass = Place.facing(0, 0.0, -ahead, tilt: -42)
        let top: Float = -0.068, z = -ahead - 0.012
        // The body with its rounded shoulders, and the box of the gyro ahead of it.
        box(.flat(0, top - 0.075, z - 0.030), 0.150, 0.130, 0.075, corner: 0.018, round: 0.008, black)
        box(.flat(0, top - 0.110, z - 0.120), 0.125, 0.110, 0.095, corner: 0.012, round: 0.006, black)
        let deck = Place.flat(0, top, z - 0.030)
        for side: Float in [-1, 1] {
            let lens = deck.moved(side * 0.031, 0.012)
            turned(lens, [(0.030, 0), (0.030, 0.007), (0.027, 0.009), (0.0245, 0.009), (0.0245, 0.003)], sides: 30, black)
            turned(lens, [(0.0245, 0.003), (0.015, 0.0065), (0.0001, 0.0080)], sides: 30, Finish(.paint, 0x1A2530, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        }
        reflector(Gunsight(glass: glass, size: Float2(0.125, 0.092)) { r in
            // Half the span of a fighter, as an angle at its distance.
            let radius = r.targetRange.map { Float((5_200 / max($0, 1)).clamped(12, 50)) } ?? 24
            let diamonds = (0..<6).map { i -> SightMark in
                let at = Painter.onDial(radius + 2.2, Float(i) * 60)
                return .diamond(at.x, at.y, width: 3.0, height: 4.4)
            }
            return [.dot(0, 0, radius: 1.1), .line(-7, 0, -3, 0), .line(3, 0, 7, 0), .line(0, 3, 0, 7), .line(0, -7, 0, -3)] + diamonds
        }, frame: nil)
        // The cheeks that carry the glass.
        for side: Float in [-1, 1] {
            let cheek = Place(origin: Float3(side * 0.0655, top, z - 0.020), right: Float3(0, 0, -side), up: Float3(0, 1, 0))
            let s = side
            slab(cheek, Self.softened([Float2(s * -0.045, -0.02), Float2(s * 0.045, -0.02), Float2(s * 0.038, 0.030), Float2(s * -0.010, 0.066), Float2(s * -0.026, 0.066), Float2(s * -0.045, 0.012)], radius: 0.008), height: 0.004, round: 0.001, black)
        }
        // What faces the pilot: the pad, the scale of wing spans with its lever, a dimmer.
        let face = Place.facing(0, top - 0.038, z + 0.036)
        cushion(face.moved(0, 0.016), 0.150, 0.030, 0.022, pad)
        let scale = box(face.moved(0, -0.022, -0.004), 0.120, 0.030, 0.007, corner: 0.004, black)
        placard(scale, 0, 0.003, 0.090, 0.015) { p in
            p.fill(0x121212)
            for i in 0...10 { p.line(Float2(-0.040 + Float(i) * 0.008, -0.0065), Float2(-0.040 + Float(i) * 0.008, i % 2 == 0 ? -0.002 : -0.004), width: 0.0005, Ink.cream) }
            for (i, feet) in [30, 40, 50, 60, 80, 100].enumerated() { p.text("\(feet)", Float2(-0.040 + Float(i) * 0.016, 0.0022), size: 0.0034, Ink.cream) }
        }
        box(scale.moved(-0.018, 0.002, 0.001), 0.004, 0.022, 0.009, corner: 0.001, .steel)
        label("SPAN FEET", scale, 0, -0.0095, size: 0.0026, ink: Ink.cream)
        knob(.wall(1, 0.075, top - 0.030, z - 0.030), 0, 0, radius: 0.010, at: 40, black)
    }

    /// The big sight of the MiG-21 (ASP-PFD) and, without its padded box, of the later MiGs before it. `x` is its middle.
    mutating func aspRussian(x: Float = 0, ahead: Float = 0.47, box size: Float3 = Float3(0.142, 0.084, 0.20), glass pane: Float2 = Float2(0.120, 0.100)) {
        let black = Finish(.paint, 0x1C1D1F, gloss: 0.30, wear: 0.45), pad = Finish(.leather, 0x1A1918, gloss: 0.25, wear: 0.1)
        let top = -pane.y / 2 * 0.74 - 0.022, z = -ahead
        let body = box(.facing(x, top - size.y / 2, z - size.z + 0.05), size.x, size.y, size.z - 0.012, corner: 0.022, round: 0.008, black)
        // The pad on the face, with the window for the target's size between two wheels under it.
        let face = body.moved(0, size.y * 0.16)
        cushion(face, size.x * 0.94, size.y * 0.50, 0.020, pad)
        let low = body.moved(0, -size.y * 0.27)
        let window = box(low, 0.052, 0.022, 0.004, corner: 0.003, black)
        placard(window, 0, 0, 0.044, 0.015) { p in
            p.fill(0xE6E3D6)
            for i in 0...8 { p.line(Float2(-0.018 + Float(i) * 0.0045, -0.006), Float2(-0.018 + Float(i) * 0.0045, i % 2 == 0 ? -0.0015 : -0.0035), width: 0.0004, 0x101010) }
            for (i, metres) in [8, 12, 20, 28].enumerated() { p.text("\(metres)", Float2(-0.0155 + Float(i) * 0.0105, 0.0025), size: 0.0042, 0x101010) }
            p.line(Float2(0.004, -0.007), Float2(0.004, 0.007), width: 0.0006, Ink.red)
        }
        for side: Float in [-1, 1] { knob(low, side * size.x * 0.33, 0, radius: 0.013, at: side * 40, black) }
        label("БАЗА  М", low, 0, -0.0175, size: 0.0030)
        let deck = Place.flat(x, top, z - 0.035)
        turned(deck, [(0.049, 0), (0.049, 0.010), (0.046, 0.013), (0.041, 0.013), (0.041, 0.004)], sides: 40, black)
        turned(deck, [(0.041, 0.004), (0.026, 0.010), (0.0001, 0.013)], sides: 40, Finish(.paint, 0x1B2830, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        var sight = Gunsight(glass: .facing(x, 0.004, z - 0.018, tilt: -40), size: pane) { r in
            // Eight short marks close round the target; without one they stand for a missile's cone.
            let radius = r.targetRange.map { Float((5_000 / max($0, 1)).clamped(10, 60)) } ?? 42
            let marks = (0..<8).map { i -> SightMark in
                let a = Float(i) * 45, from = Painter.onDial(radius, a), to = Painter.onDial(radius + (i % 2 == 0 ? 6 : 3.5), a)
                return .line(from.x, from.y, to.x, to.y, width: 1.3)
            }
            return [.dot(0, 0, radius: 1.2), .line(-6, 0, -3, 0), .line(3, 0, 6, 0), .line(0, 3, 0, 6), .line(0, -6, 0, -3)] + marks
        }
        sight.color = 0xFF8A3C
        reflector(sight, thick: 0.006)
        // The camera that films what the sight sees.
        box(.facing(x + size.x * 0.5 + 0.020, top + 0.012, z - 0.13), 0.036, 0.050, 0.12, corner: 0.006, black)
        turned(.facing(x + size.x * 0.5 + 0.020, top + 0.012, z - 0.010), [(0.014, 0), (0.014, 0.014), (0.011, 0.016), (0.0001, 0.016)], sides: 20, .gunMetal)
    }
}
