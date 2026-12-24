import simd

/// Reflector sights of German and Japanese fighters: a lamp in a box, a lens on top of it and one slanted glass.
extension CockpitBuilder {
    /// Revi 16 B. An upright cross with a mark at every degree, and a ring that a wing of 10 m fills at 100 m.
    /// - Parameters:
    ///   - x: middle of its glass, to the right of the pilot's eye
    ///   - ahead: how far the glass stands ahead of the eye
    ///   - body: height of the box under the lens; the holder of the Fw 190 hides most of it
    mutating func revi16(x: Float = 0, ahead: Float, body: Float = 0.115, _ paint: Finish) {
        let z = -ahead, top: Float = -0.052
        let dark = Finish(.paint, 0x1E1F21, gloss: 0.28, wear: 0.45)
        // The casting: a square foot, rounded shoulders, and the round tube of the lens.
        let front = box(.facing(x, top - 0.014 - body / 2, z - 0.052), 0.084, body, 0.092, corner: 0.014, round: 0.007, paint)
        turned(.flat(x, top - 0.022, z - 0.004), [(0.036, 0), (0.036, 0.008), (0.0315, 0.012), (0.0315, 0.022), (0.0275, 0.024), (0.0265, 0.020)], sides: 36, paint)
        turned(.flat(x, top - 0.022, z - 0.004), [(0.0265, 0.017), (0.016, 0.021), (0.0001, 0.0225)], sides: 32, Finish(.paint, 0x1A2530, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        // Toward the pilot: the lid of the lamp with its two screws, the plug and the dimmer.
        let lid = box(front.moved(-0.004, body * 0.10), 0.056, body * 0.46, 0.006, corner: 0.010, round: 0.002, paint)
        screws(lid, [(-0.020, 0), (0.020, 0)], size: 0.0065)
        label("Revi 16 B", lid, 0, 0.004, size: 0.0042)
        label("HELL     DUNKEL", front, 0, -body * 0.20, size: 0.0024)
        knob(front, 0.024, -body * 0.34, radius: 0.0085, at: -50, dark)
        turned(front.moved(-0.020, -body * 0.34), [(0.010, 0), (0.010, 0.010), (0.007, 0.012), (0.007, 0.018), (0.0001, 0.018)], sides: 20, dark)
        tube([front.point(-0.020, -body * 0.34, 0.016), front.point(-0.022, -body * 0.46, 0.022), front.point(-0.023, -body * 0.58, 0.006), front.point(-0.023, -body * 0.56, -0.06)], radius: 0.0040, bends: true, .rubber)

        // The U-shaped bracket holds the glass by its foot. A sun glass is folded down ahead of it.
        let glass = Place.facing(x, 0, z, tilt: -45), size = Float2(0.080, 0.090)
        let w = size.x / 2, h = size.y / 2
        reflector(Gunsight(glass: glass, size: size) { _ in Self.revi }, outline: [Float2(-w, -h), Float2(w, -h), Float2(w, h - 0.018), Float2(w - 0.018, h), Float2(-w + 0.018, h), Float2(-w, h - 0.018)], frame: nil)
        for side: Float in [-1, 1] {
            let foot = Float3(x + side * 0.036, top - 0.012, z - 0.020)
            strap([foot, foot + Float3(side * 0.0075, 0.014, -0.006), glass.point(side * (w + 0.0035), -h + 0.004, -0.002), glass.point(side * (w + 0.0035), -h + 0.036, -0.002)], normal: Float3(side, 0, 0), width: 0.013, thick: 0.004, dark)
            screw(Place(origin: glass.point(side * (w + 0.0058), -h + 0.024, -0.002), right: glass.up * -side, up: glass.out), 0, 0, size: 0.006)
        }
        tube([glass.point(-w, -h - 0.003, -0.002), glass.point(w, -h - 0.003, -0.002)], radius: 0.0032, dark)
        pane([Float3(x - 0.034, top + 0.004, z - 0.036), Float3(x + 0.034, top + 0.004, z - 0.036), Float3(x + 0.034, top - 0.010, z - 0.092), Float3(x - 0.034, top - 0.010, z - 0.092)], tint: 0x56605A)
        // Notch and blade for a dead lamp, on the left.
        box(.facing(x - 0.050, top - 0.004, z + 0.020), 0.012, 0.020, 0.003, corner: 0.001, dark)
        tube([Float3(x - 0.050, top - 0.012, z + 0.020), Float3(x - 0.050, top - 0.012, z - 0.070)], radius: 0.0028, dark)
        tube([Float3(x - 0.050, top - 0.012, z - 0.068), Float3(x - 0.050, top + 0.006, z - 0.068)], radius: 0.0012, sides: 6, dark)
    }

    private static let revi: [SightMark] = {
        var marks: [SightMark] = [.ring(radius: 50, width: 1.1), .line(-120, 0, 120, 0, width: 0.9), .line(0, -120, 0, 120, width: 0.9)]
        for i in 1...6 {
            let at = Float(i) * 17.45, half: Float = i % 5 == 0 ? 5 : 3
            for side: Float in [-1, 1] { marks += [.line(side * at, -half, side * at, half, width: 0.9), .line(-half, side * at, half, side * at, width: 0.9)] }
        }
        return marks
    }()

    /// Type 98 of the Navy: a small black box after the German pattern, with a pad toward the pilot's face.
    mutating func type98(x: Float = 0, ahead: Float) {
        sightJapan(x: x, ahead: ahead, box: Float2(0.064, 0.042), glass: Float2(0.070, 0.090), name: "九八式射爆照準器", marks: Self.crossAndRings([25, 50]))
    }

    /// Type 3 of the Army: larger, with one ring.
    mutating func type3(x: Float = 0, ahead: Float) {
        sightJapan(x: x, ahead: ahead, box: Float2(0.090, 0.050), glass: Float2(0.080, 0.090), name: "三式射爆照準器", marks: Self.crossAndRings([50]))
    }

    private mutating func sightJapan(x: Float, ahead: Float, box size: Float2, glass pane: Float2, name: String, marks: [SightMark]) {
        let z = -ahead, top: Float = -0.052
        let black = Finish(.paint, 0x1D1E1D, gloss: 0.32, wear: 0.42)
        let front = box(.facing(x, top - 0.012 - size.y / 2, z - 0.092), size.x, size.y, 0.098, corner: 0.010, round: 0.004, black)
        turned(.flat(x, top - 0.016, z - 0.004), [(0.0335, 0), (0.0335, 0.007), (0.0290, 0.010), (0.0290, 0.016), (0.0255, 0.018), (0.0245, 0.013)], sides: 32, black)
        turned(.flat(x, top - 0.016, z - 0.004), [(0.0245, 0.011), (0.015, 0.0145), (0.0001, 0.0158)], sides: 28, Finish(.paint, 0x1A2530, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        bar([Float3(x, top - 0.012 - size.y * 0.7, z - 0.080), Float3(x, top - 0.012 - size.y - 0.012, z - 0.210)], width: 0.030, depth: 0.014, black)
        cushion(front.moved(0, -size.y * 0.16), size.x * 0.86, size.y * 0.52, 0.016, .blackLeather)
        label(name, front, 0, size.y * 0.30, size: size.x * 0.058)
        knob(Place(origin: Float3(x + size.x / 2, top - 0.034, z - 0.020), right: Float3(0, 0, -1), up: Float3(0, 1, 0)), 0, 0, radius: 0.010, at: 30, marks: 5, black)

        // Two cheeks hold the glass; the smoked plate for shooting toward the sun lies folded ahead of it.
        let glass = Place.facing(x, 0, z, tilt: -45), w = pane.x / 2, h = pane.y / 2
        reflector(Gunsight(glass: glass, size: pane, color: 0xFFBE48) { _ in marks }, frame: nil)
        for side: Float in [-1, 1] {
            let foot = Float3(x + side * 0.0325, top - 0.008, z - 0.022)
            strap([foot, glass.point(side * (w + 0.0030), -h + 0.002, -0.002), glass.point(side * (w + 0.0030), -h + 0.040, -0.002)], normal: Float3(side, 0, 0), width: 0.012, thick: 0.0035, black)
            for y: Float in [0.012, 0.032] { screw(Place(origin: glass.point(side * (w + 0.0050), -h + y, -0.002), right: glass.up * -side, up: glass.out), 0, 0, size: 0.0050) }
        }
        tube([glass.point(-w, -h - 0.003, -0.002), glass.point(w, -h - 0.003, -0.002)], radius: 0.0030, black)
        let near = Float3(x, top + 0.002, z - 0.044), far = Float3(x, top - 0.010, z - 0.106), edge = Float3(w * 0.94, 0, 0)
        self.pane([near - edge, near + edge, far + edge, far - edge], tint: 0x4A524E)
        // Ring and post for a dead lamp, on the left.
        let left = x - size.x / 2 - 0.016
        tube([Float3(x - size.x / 2, top - 0.022, z - 0.010), Float3(left, top - 0.022, z - 0.010), Float3(left, top - 0.004, z - 0.010)], radius: 0.0022, sides: 8, black)
        tube((0...20).map { Float3(left, top + 0.007, z - 0.010) + Float3(sin(Float($0) * .pi / 10), cos(Float($0) * .pi / 10), 0) * 0.011 }, radius: 0.0010, sides: 6, black)
        tube([Float3(x - size.x / 2, top - 0.022, z - 0.150), Float3(left, top - 0.022, z - 0.150), Float3(left, top + 0.007, z - 0.150)], radius: 0.0014, sides: 6, black)
    }

    private static func crossAndRings(_ rings: [Float]) -> [SightMark] {
        var marks: [SightMark] = rings.map { .ring(radius: $0, width: 0.9) } + [.line(-85, 0, 85, 0, width: 0.8), .line(0, -85, 0, 85, width: 0.8)]
        for at: Float in [25, 50, 75] { for side: Float in [-1, 1] { marks += [.line(side * at, -3, side * at, 3, width: 0.8), .line(-3, side * at, 3, side * at, width: 0.8)] } }
        return marks
    }
}
