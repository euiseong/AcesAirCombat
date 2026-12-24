import simd

/// Gunsights of the American jets over Korea.
extension CockpitBuilder {
    /// K-14C of the Air Force and Mark 8 of the Navy: the gyro sight of the war in a bigger box. It has a fat pad for the
    /// pilot's forehead that nobody should hold on to. The fixed lens draws a cross in a ring of 35 mil, the other one a dot
    /// in six diamonds that close round the target.
    /// - Parameters:
    ///   - foot: how far under the lenses the box goes down before its narrow post, out of sight, stands on the coaming
    ///   - drum: the round housing at the left with the range on a drum, turned by a shaft from the throttle
    mutating func k14Jet(ahead: Float = 0.47, foot: Float = 0.100, drum: Bool = false) {
        let black = Finish(.paint, 0x2A2C2E, gloss: 0.28, wear: 0.5), pad = Finish(.leather, 0x181716, gloss: 0.22, wear: 0.05)
        let top: Float = -0.064, z = -ahead - 0.012
        box(.facing(0, top - foot / 2 - 0.004, z - 0.090), 0.172, foot, 0.090, corner: 0.014, round: 0.007, black)
        box(.facing(0, top - foot - 0.030, z - 0.125), 0.112, 0.070, 0.080, corner: 0.010, round: 0.005, black)
        let deck = Place.flat(0, top, z - 0.030)
        for side: Float in [-1, 1] {
            let lens = deck.moved(side * 0.034, 0.010)
            turned(lens, [(0.032, 0), (0.032, 0.008), (0.029, 0.010), (0.0262, 0.010), (0.0262, 0.003)], sides: 32, black)
            turned(lens, [(0.0262, 0.003), (0.016, 0.0070), (0.0001, 0.0086)], sides: 32, Finish(.paint, 0x1A2530, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        }
        var sight = Gunsight(glass: .facing(0, 0.004, -ahead, tilt: -42), size: Float2(0.122, 0.096)) { r in
            let radius = r.targetRange.map { Float((5_200 / max($0, 1)).clamped(10, 60)) } ?? 24
            let diamonds = (0..<6).map { i -> SightMark in
                let at = Painter.onDial(radius + 2.2, Float(i) * 60)
                return .diamond(at.x, at.y, width: 3.0, height: 4.4)
            }
            let cross = [(Float(1), Float(0)), (-1, 0), (0, 1), (0, -1)].map { x, y in SightMark.line(x * 3, y * 3, x * 8, y * 8) }
            return [.dot(0, 0, radius: 1.0), .ring(radius: 35, width: 0.9)] + cross + diamonds
        }
        sight.color = 0xF2B450
        reflector(sight, frame: nil)
        for side: Float in [-1, 1] {    // the cheeks that carry the glass
            let cheek = Place(origin: Float3(side * 0.0642, top, z - 0.020), right: Float3(0, 0, -side), up: Float3(0, 1, 0)), s = side
            slab(cheek, Self.softened([Float2(s * -0.045, -0.01), Float2(s * 0.045, -0.01), Float2(s * 0.038, 0.030), Float2(s * -0.012, 0.074), Float2(s * -0.030, 0.074), Float2(s * -0.045, 0.012)], radius: 0.008), height: 0.004, round: 0.001, black)
        }

        // The pad: half a cylinder lying across the face.
        let middle = Float3(0, top - 0.040, z + 0.012), radius: Float = 0.038
        loft((0...12).map { i in
            let u = Float(i) / 6 - 1, share = pow(max(1 - pow(abs(u), 9), 0.02), 0.5)
            return (0..<18).map { k in
                let a = 2 * Float.pi * Float(k) / 18
                return middle + Float3(u * 0.090, cos(a) * radius * share, max(sin(a), -0.05) * radius * share)
            }
        }, pad, crease: 80)
        label("NO HAND HOLD", .facing(0, middle.y, middle.z + radius), 0, 0.001, size: 0.0085, ink: 0xDCCB7E)

        // Wing spans on an arc under the pad, with the lever that sets them.
        let face = Place.facing(0, top - 0.098, z + 0.015)
        let scale = box(face, 0.128, 0.034, 0.008, corner: 0.004, black)
        placard(scale, 0, 0.003, 0.100, 0.017) { p in
            p.fill(0x121212)
            for i in 0...18 { p.line(Float2(-0.045 + Float(i) * 0.005, -0.0072), Float2(-0.045 + Float(i) * 0.005, i % 2 == 0 ? -0.002 : -0.0045), width: 0.0005, Ink.cream) }
            for i in 0...9 { p.text("\(30 + i * 10)", Float2(-0.045 + Float(i) * 0.010, 0.0030), size: 0.0034, Ink.cream) }
        }
        box(scale.moved(-0.040, 0.002, 0.001), 0.0035, 0.024, 0.011, corner: 0.001, .steel)
        label("SPAN FEET", scale, 0, -0.0105, size: 0.0028, ink: Ink.cream)
        knob(.wall(-1, 0.086, top - 0.035, z - 0.040), 0, 0, radius: 0.011, at: 40, black)
        if drum {
            let housing = Place.wall(1, -0.084, top - 0.045, z - 0.050)
            turned(housing, [(0.034, 0), (0.034, 0.020), (0.030, 0.026), (0.014, 0.028), (0.012, 0.034), (0.0001, 0.034)], sides: 32, black)
            let shaft = housing.point(0, 0, 0.032)
            tube([shaft, shaft + Float3(-0.030, -0.014, -0.012), shaft + Float3(-0.050, -0.070, -0.040), shaft + Float3(-0.052, -0.100, -0.062)], radius: 0.0055, bends: true, .rubber)
        }
    }

    /// The A-4 of the Sabre. It throws its picture straight onto the armoured glass, `glass` on that pane, so that only a low
    /// box stands in the view. Its radar finds the range by itself; locked up, the ring keeps to 100 mil.
    mutating func a4(top: Float, front: Float, glass: Place) {
        let black = Finish(.paint, 0x242628, gloss: 0.30, wear: 0.55)
        let z = front
        // The box, wider at the foot, and on it the hood round the lens.
        let head = box(.facing(0, top - 0.055, z - 0.150), 0.150, 0.085, 0.150, corner: 0.020, round: 0.008, black)
        let base = box(.facing(0, top - 0.108, z - 0.160), 0.184, 0.054, 0.172, corner: 0.012, round: 0.006, black)
        let deck = Place.flat(0, top - 0.013, z - 0.085)
        turned(deck, [(0.046, 0), (0.046, 0.010), (0.043, 0.013), (0.039, 0.013), (0.038, 0.001)], sides: 40, black)
        turned(deck, [(0.038, 0.001), (0.024, 0.006), (0.0001, 0.008)], sides: 40, Finish(.paint, 0x1B2632, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        sight = Gunsight(glass: glass, size: Float2(0.200, 0.300), color: 0xFFB347) { r in
            let radius = r.targetRange.map { Float((5_200 / max($0, 1)).clamped(16, 50)) } ?? 50
            return [.dot(0, 0, radius: 1.0)] + (0..<10).map { i -> SightMark in
                let at = Painter.onDial(radius, Float(i) * 36)
                return .diamond(at.x, at.y, width: 3.4, height: 4.6)
            }
        }
        // What the pilot sets: the span of the enemy on a small dial, and how bright the picture is.
        let span = Dial.spanA4()
        mount(span, on: head, 0, 0.004, Bezel(width: 0.004, height: 0.006, screws: 0))
        label("SPAN", head, -0.046, 0.022, size: 0.0030)
        knob(head, -0.046, 0.004, radius: 0.0105, at: -50, caption: "", marks: 7, black)
        lamp(head, 0.046, 0.010, radius: 0.0055, 0x37C84A, caption: "RADAR\nLOCK", capSize: 0.0024) { ($0.targetRange ?? 9_999) < 1_800 }
        knob(base, -0.066, 0.006, radius: 0.0095, at: 20, caption: "DIM", capSize: 0.0024, marks: 5, black)
        toggle(base, 0.066, 0.008, "FILAMENT", capSize: 0.0022)
        label("SIGHT  A-4", base, 0, 0.008, size: 0.0036)
        lever(base, 0.026, -0.004, length: 0.022, along: 90, knob: .ball, size: 0.0055, black) { _ in 22 }
        label("MECH CAGE", base, 0.026, -0.018, size: 0.0022)
    }
}

extension Dial {
    /// Span of the target in feet, on the head of the A-4.
    fileprivate static func spanA4() -> Dial {
        var d = Dial(radius: 0.0185, .american, ink: Ink.cream)
        d.scale([(30, -130), (120, 130)])
        d.ticks(every: 5, length: 0.10, width: 0.03)
        d.ticks(every: 10, length: 0.17, width: 0.045)
        d.numbers([30, 60, 90, 120], inset: 0.38, size: 0.21)
        d.word("FEET", 0, -0.34, size: 0.15)
        d.hand(.needle, length: 0.80, width: 0.12) { _ in 33 }
        return d
    }
}
