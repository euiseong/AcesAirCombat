import Foundation
import simd

/// Yakovlev Yak-9P, 1948, all of metal. The panel is light grey, unlike any other Soviet fighter's here. `mm` is from the
/// middle of the panel; those of the side plates are counted along their surface.
extension Cockpits {
    static func yak9p(_ c: inout CockpitBuilder) {
        let grey = Finish(.paint, 0x66757D, gloss: 0.26, wear: 0.42)
        let light = Finish(.paint, 0xA3A8A8, gloss: 0.24, wear: 0.55), box = Finish(.paint, 0x1A1B1C, gloss: 0.32, wear: 0.5)
        let cord = Finish(.cloth, 0xB79B72, gloss: 0.10, wear: 0.1)
        c.lamps = [Float3(-0.27, -0.20, -0.46), Float3(0.27, -0.20, -0.46)]
        c.walls([
            (-1.00, [(0.250, -0.215), (0.300, -0.37), (0.315, -0.60), (0.29, -0.82), (0.21, -0.97)]),
            (-0.72, [(0.322, -0.195), (0.352, -0.37), (0.364, -0.60), (0.33, -0.83), (0.25, -0.99)]),
            (-0.42, [(0.332, -0.180), (0.374, -0.36), (0.386, -0.60), (0.35, -0.83), (0.26, -0.99)]),
            (-0.12, [(0.330, -0.172), (0.376, -0.36), (0.388, -0.60), (0.35, -0.83), (0.26, -0.99)]),
            (0.18, [(0.320, -0.170), (0.368, -0.36), (0.380, -0.60), (0.34, -0.83), (0.26, -0.99)]),
            (0.46, [(0.300, -0.170), (0.345, -0.36), (0.355, -0.60), (0.32, -0.83), (0.24, -0.99)]),
        ], grey, frames: grey.dyed(0x5C6A72), stringers: [1])
        c.floor(-0.965, [(-1.00, 0.29), (0.45, 0.34)], Finish(.paint, 0x4B565B, gloss: 0.22, wear: 0.7))
        glazingYak9P(&c, grey)
        c.coaming(
            edge: [Float3(0, -0.166, -0.610), Float3(0.12, -0.168, -0.608), Float3(0.20, -0.176, -0.595), Float3(0.315, -0.202, -0.545)],
            front: [Float3(0, -0.176, -0.985), Float3(0.10, -0.178, -0.975), Float3(0.17, -0.184, -0.90), Float3(0.318, -0.194, -0.58)],
            roll: 0.008, drop: (0.030, 0.05), Finish(.paint, 0x2A2D2F, gloss: 0.12, wear: 0.2))
        // To hold on to while climbing in: a tube along both sides of the shelf, bound with cord.
        for side: Float in [-1, 1] {
            let hold = [Float3(0.128, -0.168, -0.592), Float3(0.140, -0.146, -0.582), Float3(0.205, -0.150, -0.570), Float3(0.268, -0.162, -0.545), Float3(0.296, -0.178, -0.520), Float3(0.302, -0.202, -0.518)].map { Float3($0.x * side, $0.y, $0.z) }
            c.bound(hold, radius: 0.0105, cord)
        }
        sightYak9P(&c)
        panelYak9P(&c, grey, light, box)
        leftSideYak9P(&c, grey, box)
        rightSideYak9P(&c, grey, box)

        c.stick(foot: Float3(0, -0.97, -0.34), hand: Float3(0, -0.480, -0.385), .soviet(Finish(.leather, 0x8A5A3C, gloss: 0.22, wear: 0.4)), tube: grey)
        c.pedals(y: -0.84, z: -0.93, apart: 0.135)
        c.seat(y: -0.80, z: 0.13, width: 0.40, back: 0.56, Finish(.paint, 0x55636A, gloss: 0.3, wear: 0.6), cushion: Finish(.leather, 0x3B2A1E, gloss: 0.22, wear: 0.4))
        behindYak9P(&c, grey)
    }

    /// A square of armoured glass in its own frame behind the outer glazing, clear above it up to the arch, a trapezoid at
    /// each side, and the hood that slides back.
    private static func glazingYak9P(_ c: inout CockpitBuilder, _ grey: Finish) {
        func mirrored(_ p: Float3, _ side: Float) -> Float3 { Float3(p.x * side, p.y, p.z) }
        let foot = Float3(0.158, -0.172, -0.855), head = Float3(0.142, 0.112, -0.640)
        let slope = simd_normalize(head - foot), out = simd_normalize(simd_cross(Float3(1, 0, 0), Float3(0, slope.y, slope.z)))
        c.pane([mirrored(foot, -1), foot, head, mirrored(head, -1)], tint: 0xDCEAE1)
        // Seen at the edge the thick glass is green.
        for side: Float in [-1, 1] { c.bar([mirrored(foot, side) - out * 0.022 - Float3(side * 0.012, 0, 0), mirrored(head, side) - out * 0.022 - Float3(side * 0.012, 0, 0)], width: 0.005, depth: 0.030, Finish(.paint, 0x4B6B5E, gloss: 0.8, wear: 0)) }
        let arch = CockpitBuilder.arch(z: -0.480, half: 0.312, sill: -0.186, top: 0.212, square: 2.9, lean: 0.035)
        c.tube(arch, radius: 0.0150, sides: 16, grey)
        c.bar([mirrored(head, -1) - Float3(0.012, 0, 0), head + Float3(0.012, 0, 0)], width: 0.030, depth: 0.026, screws: 0.045, grey)
        c.bar([mirrored(foot, -1), foot], width: 0.024, depth: 0.030, grey)
        let sill = Float3(0.318, -0.182, -0.500), corner = arch[31]
        for side: Float in [-1, 1] {
            c.bar([mirrored(foot, side), mirrored(head, side)], width: 0.030, depth: 0.034, screws: 0.040, grey)
            // The bracket that bolts post and bar together.
            let bracket = c.box(Place(origin: mirrored(head, side) + Float3(-side * 0.020, -0.014, 0.012), right: Float3(1, 0, 0), up: Float3(0, slope.y, slope.z)), 0.052, 0.034, 0.006, corner: 0.006, grey)
            c.screws(bracket, [(-0.017, 0.008), (0.017, 0.008), (0, -0.009)], size: 0.007)
            // The side pane, the seam over it, and the sill.
            c.pane([mirrored(foot, side), mirrored(sill, side), mirrored(corner, side), mirrored(head, side)])
            c.bar([mirrored(head, side), mirrored(corner, side)], width: 0.018, depth: 0.018, screws: 0.05, grey)
            c.bar([mirrored(foot, side) - Float3(0, 0.006, 0), mirrored(Float3(0.258, -0.186, -0.700), side), mirrored(sill, side)], width: 0.028, depth: 0.028, bends: true, screws: 0.05, grey)
            for i in [34, 37] {     // clips on the arch
                let at = mirrored(arch[i], side), ahead = simd_normalize(mirrored(arch[i - 1], side) - at)
                c.bar([at - ahead * 0.008, at + ahead * 0.008], width: 0.040, depth: 0.036, grey)
            }
        }
        // The roof pane from the bar to the arch.
        let above = Array(arch[9...31])
        let bar = above.indices.map { simd_mix(mirrored(head, -1), head, Float3(repeating: Float($0) / 22)) }
        let raised = zip(bar, above).map { a, b in simd_mix(a, b, Float3(repeating: 0.5)) + Float3(0, 0.022, -0.006) }
        c.dome([bar, raised, above])
        // The ball on a cord that throws the hood off.
        c.tube([Float3(0.030, 0.198, -0.440), Float3(0.033, 0.175, -0.438), Float3(0.032, 0.152, -0.438)], radius: 0.0016, sides: 6, bends: true, Finish(.cloth, 0x8C7A58, gloss: 0.1, wear: 0))
        c.turned(Place.flat(0.032, 0.128, -0.438), (0...8).map { i in
            let a = Float.pi * (Float(i) / 8 - 0.5)
            return (max(cos(a), 0.01) * 0.0125, 0.0125 + sin(a) * 0.0125)
        }, sides: 20, Finish(.paint, 0xC22A22, gloss: 0.5, wear: 0.15), crease: 80, wornEdges: false)

        func row(_ z: Float, _ half: Float, _ top: Float, _ square: Float = 2.5, _ lean: Float = 0) -> [Float3] { CockpitBuilder.arch(z: z, half: half, sill: -0.168, top: top, square: square, lean: lean) }
        let hood = [row(-0.440, 0.316, 0.226, 2.9, 0.035), row(-0.25, 0.320, 0.250, 2.7, 0.015), row(-0.02, 0.316, 0.252), row(0.22, 0.308, 0.236)]
        c.bar(hood[0], width: 0.026, depth: 0.018, screws: 0.06, grey)
        c.bar(hood[0].map { $0 + Float3(0, -0.003, -0.020) }, width: 0.008, depth: 0.016, .rubber)
        c.dome(hood)
        c.bar(hood[3], width: 0.028, depth: 0.018, screws: 0.05, grey)
        let tail = [hood[3], row(0.50, 0.286, 0.186), row(0.80, 0.238, 0.095, 2.3), row(1.10, 0.166, -0.020, 2.2), row(1.34, 0.070, -0.125, 2.2)]
        c.dome(tail)
        for side: Float in [-1, 1] {
            c.bar((hood + tail.dropFirst()).map { Float3($0[0].x * -side, -0.173, $0[0].z) }, width: 0.032, depth: 0.028, screws: 0.08, grey)
        }
        c.tube([Float3(-0.306, -0.010, -0.420), Float3(-0.281, -0.012, -0.408), Float3(-0.283, -0.082, -0.416), Float3(-0.309, -0.085, -0.432)], radius: 0.0055, bends: true, .steel)
    }

    /// The reflector sight PBP-1A: a slim tube on a bracket with a small glass, whose rings are for targets that cross at
    /// 400 and 600 km/h. Ring and post at its left serve when the lamp has burnt out.
    private static func sightYak9P(_ c: inout CockpitBuilder) {
        let olive = Finish(.paint, 0x6B7064, gloss: 0.30, wear: 0.5), dark = Finish(.paint, 0x1A1B1B, gloss: 0.3, wear: 0.4)
        let glass = Place.facing(0, 0.0, -0.515, tilt: -42), top: Float = -0.052, z: Float = -0.532
        // The tube leans a little; lens on top, lamp at the foot.
        let tube = Place.flat(0, top - 0.190, z - 0.006)
        c.turned(tube, [(0.0001, 0), (0.017, 0.002), (0.021, 0.010), (0.021, 0.052), (0.026, 0.060), (0.026, 0.110), (0.0305, 0.124), (0.0305, 0.176), (0.0285, 0.190), (0.0245, 0.190), (0.0245, 0.180)], sides: 32, olive)
        c.turned(tube, [(0.0245, 0.180), (0.014, 0.185), (0.0001, 0.187)], sides: 32, Finish(.paint, 0x1A2530, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        for y: Float in [0.056, 0.118] { c.turned(tube.moved(0, 0, y), [(0.0285, 0), (0.0315, 0.002), (0.0315, 0.006), (0.0285, 0.008)], sides: 32, dark) }
        c.box(.facing(0, top - 0.150, z - 0.070), 0.044, 0.050, 0.050, corner: 0.006, olive)
        c.cushion(.facing(0, top - 0.142, z + 0.020), 0.058, 0.060, 0.022, Finish(.leather, 0x4A3222, gloss: 0.25, wear: 0.3))
        c.knob(.wall(-1, 0.030, top - 0.060, z - 0.006), 0, 0, radius: 0.0095, at: 30, .bakelite)
        c.tube([Float3(0.020, top - 0.176, z), Float3(0.036, top - 0.170, z - 0.030), Float3(0.040, top - 0.140, z - 0.070), Float3(0.040, top - 0.118, z - 0.095)], radius: 0.0040, sides: 8, bends: true, .rubber)
        var sight = Gunsight(glass: glass, size: Float2(0.060, 0.070)) { _ in
            let ticks = [-40, -30, -20, -10, 10, 20, 30, 40].flatMap { at -> [SightMark] in
                let half: Float = at % 20 == 0 ? 4 : 2, at = Float(at)
                return [.line(at, -half, at, half), .line(-half, at, half, at)]
            }
            return [.line(-105, 0, 105, 0), .line(0, -105, 0, 105), .ring(radius: 70, width: 1.2), .ring(radius: 105, width: 1.2)] + ticks
        }
        sight.color = 0xF6B24A
        let round = [Float2(-0.030, -0.035), Float2(0.030, -0.035)] + (0...12).map { i in
            let a = Float.pi * Float(i) / 12
            return Float2(cos(a) * 0.030, 0.012 + sin(a) * 0.023)
        }
        c.reflector(sight, outline: round, frame: nil)
        for side: Float in [-1, 1] {
            c.strap([Float3(side * 0.0315, top - 0.030, z - 0.006), Float3(side * 0.0325, top + 0.004, z - 0.008), glass.point(side * 0.0325, -0.034), glass.point(side * 0.0325, 0.004)], normal: Float3(side, 0, 0), width: 0.011, thick: 0.003, bends: false, olive)
        }
        // Ring and post.
        let rod = Float3(-0.052, top - 0.030, z)
        c.tube([Float3(-0.030, top - 0.034, z), rod, rod + Float3(0, 0.028, 0)], radius: 0.0022, sides: 8, dark)
        c.tube((0...24).map { rod + Float3(sin(Float($0) * .pi / 12) * 0.0115, 0.0395 + cos(Float($0) * .pi / 12) * 0.0115, 0) }, radius: 0.0010, sides: 6, dark)
        for along in [Float3(0.0115, 0, 0), Float3(0, 0.0115, 0)] { c.tube([rod + Float3(0, 0.0395, 0) - along, rod + Float3(0, 0.0395, 0) + along], radius: 0.0006, sides: 5, dark) }
        c.tube([Float3(-0.030, top - 0.034, z - 0.020), Float3(-0.0535, top - 0.034, z - 0.130), Float3(-0.0535, top + 0.006, z - 0.130)], radius: 0.0018, sides: 6, dark)
    }

    private static func panelYak9P(_ c: inout CockpitBuilder, _ grey: Finish, _ light: Finish, _ box: Finish) {
        c.slab(.facing(0, -0.375, -0.725, tilt: 5), CockpitBuilder.softened([Float2(-0.335, -0.24), Float2(0.335, -0.24), Float2(0.318, 0.12), Float2(0.240, 0.175), Float2(-0.240, 0.175), Float2(-0.318, 0.12)], radius: 0.03), height: 0.004, grey.dyed(0x333A3D))
        let middle = c.plate(.facing(0, -0.375, -0.668, tilt: 5), CockpitBuilder.softened([Float2(-0.152, -0.110), Float2(-0.105, -0.176), Float2(0.105, -0.176), Float2(0.152, -0.110), Float2(0.152, 0.166), Float2(-0.152, 0.166)], radius: 0.024), light)
        // The side plates turn toward the pilot and are cut away over his knees.
        func side(_ s: Float) -> Place {
            c.plate(middle.moved(s * 0.154, 0, -0.003).swung(s * -38), CockpitBuilder.softened([Float2(0.002, 0.162), Float2(0.120, 0.158), Float2(0.226, 0.140), Float2(0.226, -0.278), Float2(0.160, -0.278), Float2(0.002, -0.150)].map { Float2($0.x * s, $0.y) }, radius: 0.014), light)
        }
        let left = side(-1), right = side(1)
        func spot(_ x: Float, _ y: Float) -> (Place, Float, Float) {
            x < -153 ? (left, (x + 154) / 1_000, y / 1_000) : x > 153 ? (right, (x - 154) / 1_000, y / 1_000) : (middle, x / 1_000, y / 1_000)
        }
        func mount(_ dial: Dial, _ x: Float, _ y: Float, _ bezel: Bezel = .russian) { let (at, u, v) = spot(x, y); c.mount(dial, on: at, u, v, bezel) }
        func lamp(_ x: Float, _ y: Float, _ ink: UInt32, _ caption: String = "", isOn: @escaping (PanelReadings) -> Bool) {
            let (at, u, v) = spot(x, y)
            c.lamp(at, u, v, radius: 0.0060, ink, isOn: isOn)
            if !caption.isEmpty { word(caption, x, y - 14) }
        }
        /// Black words, because the paint is light.
        func word(_ text: String, _ x: Float, _ y: Float, size: Float = 0.0032) { let (at, u, v) = spot(x, y); c.label(text, at, u, v, size: size, ink: 0x17181A) }

        mount(.altimeterSoviet(radius: 0.0345), -92, 108)
        mount(.beaconSoviet(aircraft: 0xD9C27A, radius: 0.0345), 0, 112)
        mount(.clockRussian(), 90, 110)
        mount(.airspeedSoviet([(0, 0), (100, 45), (150, 75), (200, 105), (250, 135), (300, 180), (400, 210), (500, 240), (600, 270), (700, 300), (800, 330)], numbers: [100, 150, 200, 250, 300, 400, 500, 600, 700, 800], ticks: (10, 50), radius: 0.0345), -104, 8)
        // A scalloped rim round the horizon.
        for i in 0..<12 {
            let a = Painter.onDial(0.0510, Float(i) * 30 + 15)
            c.turned(middle.moved(a.x, a.y + 0.008), [(0.0085, 0), (0.0085, 0.004), (0.0070, 0.006), (0.0001, 0.006)], sides: 14, box)
        }
        c.mount(.horizonKEAG(radius: 0.0460), on: middle, 0, 0.008, Bezel(shape: .round, width: 0.0075, height: 0.010, finish: box, screws: 0))
        mount(.climbSoviet(30, every: 10, fine: 2, radius: 0.0345), 104, 8)
        mount(.gyroDrumSoviet(radius: 0.0345), -82, -90)
        mount(.tachometerTwoHands(redline: 3_200), 3, -115)
        mount(.boostSoviet(redline: 114, radius: 0.0345), 84, -90)

        mount(.gaugeRussian("ВОЗДУХ", unit: "КГ/СМ²", [(0, -150), (80, 150)], every: 5, numbers: [0, 20, 40, 60, 80], good: 40...50, radius: 0.0255) { _ in 47 }, -200, 105)
        mount(.breathSoviet(shutter: 0xDDD3B2, radius: 0.0255), -200, 32)
        mount(.gaugeRussian("БЕНЗИН", unit: "ЛИТРЫ", [(0, -130), (700, 130)], every: 50, numbers: [0, 200, 400, 600], redline: 100, radius: 0.0255) { $0.fuelMass / 0.74 }, -285, 70)
        mount(.gaugeRussian("АВАР ВОЗД", unit: "КГ/СМ²", [(0, -150), (80, 150)], every: 5, numbers: [0, 20, 40, 60, 80], radius: 0.0255) { _ in 52 }, 200, 105)
        let tuning = c.box(right.moved(0.149, 0.082), 0.076, 0.076, 0.004, corner: 0.006, box)
        c.screws(tuning, [(-0.033, -0.033), (0.033, -0.033), (0.033, 0.033), (-0.033, 0.033)], size: 0.006)
        c.mount(.gaugeSoviet("АРК-5", unit: "КГЦ", [(50, -140), (600, 140)], ticks: (10, 50), numbers: [50, 150, 250, 350, 450, 600], radius: 0.0310) { _ in 318 }, on: tuning, 0, 0, Bezel(shape: .round, width: 0.0045, height: 0.006, screws: 0))
        mount(.gaugeRussian("ВОДА", unit: "°C", [(0, -150), (125, 150)], every: 5, numbers: [0, 25, 50, 75, 100, 125], good: 80...100, redline: 115, radius: 0.0255) { $0.coolant }, 200, 32)
        mount(.halfSoviet("АМПЕРЫ", unit: "", -10, 40, every: 5, numbers: [0, 20, 40], radius: 0.0255) { $0.rpm > 900 ? 18 : -4 }, 306, 0)
        mount(.engineUnitSoviet(top: .heatOfPiston, left: .oilOfPiston, right: .fuelOfPiston, radius: 0.0345), 206, -56)

        // Left, below: gear, its lamps, ignition, starter and the buttons that charge the guns.
        c.gearSlot(left.moved(-0.052, -0.052), height: 0.092, box, title: "", stops: ["УБР", "НЕЙТР", "ВЫП"])
        word("ШАССИ", -206, -106, size: 0.0044)
        for (x, name) in [(Float(-290), "ЛЕВ"), (-262, "ПРАВ")] {
            lamp(x, -145, 0xE02A18) { $0.gear < 0.98 }
            lamp(x, -164, 0x38C850, name) { $0.gear > 0.98 }
        }
        let (_, u, v) = spot(-276, -194)
        c.button(left, u, v, radius: 0.0050, .bakelite)
        word("КОНТР", -276, -207, size: 0.0028)
        for (x, y, name) in [(Float(-298), Float(-62), "ЛЕВ"), (-262, -62, "ПРАВ"), (-280, -92, "МОТОР")] {
            let (at, u, v) = spot(x, y)
            c.button(at, u, v, radius: 0.0080, .red)
            word(name, x, y - 16)
        }
        word("ПЕРЕЗАРЯДКА", -280, -44, size: 0.0034)
        let ignition = c.box(left.moved(-0.186, -0.168), 0.058, 0.058, 0.010, corner: 0.026, round: 0.003, box)
        c.knob(ignition, 0, 0, radius: 0.0135, at: 60, caption: "", marks: 4, .bakelite)
        for (i, name) in ["0", "1", "2", "1+2"].enumerated() { let at = Painter.onDial(0.0225, -90 + Float(i) * 60); c.label(name, ignition, at.x, at.y, size: 0.0044) }
        word("ЗАЖИГАНИЕ", -340, -135, size: 0.0032)
        let starter = spot(-340, -108)
        c.button(starter.0, starter.1, starter.2, radius: 0.0100, .bakelite)
        word("СТАРТЕР", -340, -126, size: 0.0030)
        for (x, name) in [(Float(-358), "ПРИЦЕЛ"), (-324, "УФО")] {
            let (at, u, v) = spot(x, -230)
            c.knob(at, u, v, radius: 0.0120, at: x < -340 ? 40 : -50, .bakelite)
            word(name, x, -254)
        }
        c.toggles(left.moved(-0.150, 0.008), -0.040, 0, apart: 0.026, ["", "", "", ""])
        for (i, name) in ["АККУМ", "ГЕНЕР", "ПВД", "АНО"].enumerated() { word(name, -344 + Float(i) * 26, -7, size: 0.0026) }

        // Right, below: the box of the radio, and lamps.
        let radio = c.box(right.moved(0.156, -0.098), 0.090, 0.092, 0.024, corner: 0.006, round: 0.003, box)
        c.mount(.gaugeRussian("КАНАЛ", unit: "", [(0, -135), (9, 135)], every: 1, numbers: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], radius: 0.0200) { _ in 4 }, on: radio, -0.014, 0.018, Bezel(shape: .round, width: 0.003, height: 0.005, screws: 0))
        c.knob(radio, 0.030, 0.026, radius: 0.0080, at: 20, .bakelite)
        c.knob(radio, -0.022, -0.028, radius: 0.0095, at: 70, caption: "ГРОМК", capSize: 0.0026, .bakelite)
        c.knob(radio, 0.020, -0.028, radius: 0.0095, at: -30, caption: "НАСТР", capSize: 0.0026, .bakelite)
        lamp(250, 118, 0xD8281A, "ПОЖАР") { $0.onFire }
        lamp(250, 62, 0xD8281A, "МАСЛО") { $0.oilPressure < 2e5 }
        lamp(254, -10, 0xE8A020, "СРЫВ") { $0.isStalling }
        lamp(-245, 118, 0xD8281A, "ОСТ 100 Л") { $0.fuelMass / 0.74 < 100 }
        let switches = right.moved(0.170, -0.205)
        c.toggles(switches, -0.032, 0.006, apart: 0.026, ["", "", ""])
        c.toggles(switches, -0.012, -0.036, apart: 0.026, ["", ""])
        for (i, name) in ["РСИ", "АРК", "СРО"].enumerated() { word(name, 292 + Float(i) * 26, -214, size: 0.0028) }
        for (i, name) in ["ФКП", "ФАРА"].enumerated() { word(name, 312 + Float(i) * 26, -256, size: 0.0028) }

        // A compass on the shelf, right of the sight.
        let at = Place.facing(0.098, -0.128, -0.640, tilt: -4)
        c.turned(at, [(0.018, -0.040), (0.0265, -0.028), (0.0265, 0), (0.024, 0.003)], sides: 28, box)
        c.mount(.gyroDrumSoviet(name: "КИ-11", letters: ["С", "В", "Ю", "З"], radius: 0.0215), on: at, 0, 0, Bezel(shape: .round, width: 0.0035, height: 0.005, screws: 0))
        c.box(.facing(0.098, -0.160, -0.660), 0.022, 0.026, 0.026, box)
    }

    private static func leftSideYak9P(_ c: inout CockpitBuilder, _ grey: Finish, _ box: Finish) {
        let cream = Finish(.paint, 0xE6E2D8, gloss: 0.4, wear: 0.2), yellow = Finish(.paint, 0xD9A520, gloss: 0.4, wear: 0.2), red = Finish(.paint, 0xC22A22, gloss: 0.4, wear: 0.2)
        c.quadrant(c.wall(-1, -0.390, -0.215, off: 0.012), width: 0.190, height: 0.140, box, sweep: 60, [
            (.ball, 0.0110, 0.098, red, "СТОП-КРАН", { _ in 0.92 }),
            (.ball, 0.0110, 0.104, cream, "ВЫСОТНЫЙ КОРРЕКТОР", { _ in 0.60 }),
            (.disc, 0.0165, 0.118, .bakelite, "ВИНТ", { $0.throttleLever * 0.35 + 0.55 }),
            (.barrel, 0.0180, 0.142, yellow, "ГАЗ", { $0.throttleLever * 0.85 + $0.boost * 0.15 }),
        ])
        // The big wheel for the elevator's trim stands high ahead of the levers.
        c.wheel(.wall(-1, -0.345, -0.445, -0.395), 0, 0, radius: 0.085, Finish(.paint, 0x7C888C, gloss: 0.35, wear: 0.5), spokes: 5, degrees: { $0.stick.y * 20 })
        c.label("ТРИММЕР РУЛЯ ВЫСОТЫ", c.wall(-1, -0.345, -0.335, off: 0.002), 0, 0, size: 0.0040)
        let blower = c.box(c.wall(-1, -0.278, -0.250, off: 0.008), 0.080, 0.036, 0.014, box)
        c.lever(blower, -0.016, 0, length: 0.034, along: 90, knob: .ball, size: 0.0085, .bakelite) { $0.altitude > 2_700 ? 25 : -25 }
        c.label("НАГНЕТАТЕЛЬ  1 2", blower, 0, 0.0125, size: 0.0030)

        let top = c.console(-1, inner: 0.230, outer: 0.378, top: -0.610, bottom: -0.96, from: -0.40, to: 0.30, grey)
        let flaps = c.box(top.moved(0.006, -0.050), 0.066, 0.120, 0.016, box)
        c.lever(flaps, -0.010, 0, length: 0.090, knob: .flap, size: 0.013, .aluminium) { 28 - $0.flapLever * 56 }
        for (i, name) in ["ПОДНЯТЬ", "НЕЙТР", "ОПУСТИТЬ"].enumerated() { c.label(name, flaps, 0.016, 0.044 - Float(i) * 0.044, size: 0.0032) }
        c.label("ЩИТКИ", top, 0.006, -0.122, size: 0.0046)
        c.wheel(top.moved(0.004, 0.170), 0, 0, radius: 0.036, .bakelite, caption: "ТРИММЕР РУЛЯ НАПРАВЛЕНИЯ", degrees: { $0.pedals * 30 })
        let pump = c.box(top.moved(0.006, 0.072), 0.100, 0.050, 0.014, box)
        c.knob(pump, -0.026, 0.004, radius: 0.0130, at: 45, caption: "БЕНЗОКРАН", capSize: 0.0030, marks: 4, .red)
        c.toggles(pump, 0.014, 0.004, apart: 0.024, ["ПОМПА", "ЗАЛИВ"], capSize: 0.0026)
        c.panelLamp(Float3(-0.336, -0.262, -0.450), toward: Float3(0.45, -0.25, -0.50))
        c.pipes(-1, [-0.212], from: -0.50, to: 0.42, radius: 0.0060, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.530, -0.546, -0.562], from: -0.74, to: 0.34, radius: 0.0045, .aluminium)
        c.pocket(c.wall(-1, -0.450, 0.080), 0.170, 0.140)
        c.placard(c.wall(-1, -0.290, -0.045, off: 0.004), 0, 0, 0.110, 0.060) { p in
            p.fill(0xD9D5C6)
            p.text("ПРЕДЕЛЬНЫЕ СКОРОСТИ", Float2(0, 0.022), size: 0.0042, 0x8E1C14)
            for (i, line) in ["ПИКИРОВАНИЕ   720", "ШАССИ   320", "ЩИТКИ   260", "МОТОР 3200 ОБ/МИН   5 МИН"].enumerated() { p.text(line, Float2(0, 0.0115 - Float(i) * 0.0092), size: 0.0042, 0x181818) }
        }
    }

    private static func rightSideYak9P(_ c: inout CockpitBuilder, _ grey: Finish, _ box: Finish) {
        c.wheel(.wall(1, 0.347, -0.440, -0.395), 0, 0, radius: 0.085, Finish(.paint, 0x6B5C2E, gloss: 0.35, wear: 0.5), spokes: 5)
        c.label("ВОДОРАДИАТОР", c.wall(1, -0.340, -0.340, off: 0.002), 0, 0, size: 0.0044)
        let radio = c.box(c.wall(1, -0.400, -0.180, off: 0.008).leaned(8), 0.180, 0.130, 0.058, corner: 0.008, round: 0.003, box)
        c.mount(.gaugeRussian("РСИ-6", unit: "МГЦ", [(3.75, -130), (5, 130)], every: 0.05, numbers: [3.8, 4.2, 4.6, 5.0], digits: 1, radius: 0.028) { _ in 4.32 }, on: radio, -0.044, 0.018, Bezel(shape: .round, width: 0.004, height: 0.006, screws: 0))
        c.knob(radio, 0.014, 0.026, radius: 0.0150, at: 30, caption: "НАСТРОЙКА", capSize: 0.0026, .bakelite)
        c.knob(radio, 0.060, 0.026, radius: 0.0150, at: -60, caption: "АНТЕННА", capSize: 0.0026, .bakelite)
        c.toggles(radio, -0.060, -0.036, apart: 0.028, ["ВКЛ", "ТЛФ", "ТЛГ", "СВЕТ", "ПОМЕХИ"], capSize: 0.0026)

        let top = c.console(1, inner: 0.230, outer: 0.378, top: -0.610, bottom: -0.96, from: -0.40, to: 0.30, grey)
        // A red wheel like a star: air for the gear in an emergency.
        let star = top.moved(-0.004, 0.265)
        c.turned(star, [(0.018, 0), (0.018, 0.010), (0.009, 0.012), (0.009, 0.026)], sides: 18, .steel)
        c.slab(star.moved(0, 0, 0.022), CockpitBuilder.softened((0..<10).map { i in
            let a = Float.pi / 2 + Float(i) * .pi / 5
            return Float2(cos(a), sin(a)) * (i % 2 == 0 ? 0.034 : 0.019)
        }, radius: 0.006), height: 0.012, round: 0.003, Finish(.paint, 0xC22A22, gloss: 0.45, wear: 0.3))
        c.label("АВАР ВЫПУСК ШАССИ", star, 0, -0.045, size: 0.0036)
        let oxygen = c.turnedBox(top.moved(0, 0.125), radius: 0.046, height: 0.044, box)
        c.mount(.gaugeRussian("КП-14", unit: "АТМ", [(0, -120), (20, 120)], every: 1, numbers: [0, 10, 20], radius: 0.022) { _ in 11 }, on: oxygen, 0, 0.004, Bezel(shape: .round, width: 0.005, height: 0.007, screws: 0))
        c.hose([Float3(0.292, -0.600, -0.180), Float3(0.255, -0.580, -0.100), Float3(0.232, -0.540, 0.000), Float3(0.205, -0.46, 0.060), Float3(0.180, -0.40, 0.080)], Finish(.rubber, 0x4A5048, gloss: 0.2, wear: 0))
        let codes = c.box(top.moved(0.004, -0.040), 0.110, 0.110, 0.030, box)
        c.knob(codes, -0.024, 0.016, radius: 0.016, at: 100, caption: "КОД СРО", capSize: 0.0030, marks: 6, .bakelite)
        c.guarded(codes, 0.030, 0.016, "ВЗРЫВ", capSize: 0.0028)
        c.toggles(codes, -0.026, -0.030, apart: 0.026, ["ВКЛ", "БЕДСТ", "СВЕТ"], capSize: 0.0026)
        c.panelLamp(Float3(0.336, -0.262, -0.450), toward: Float3(-0.45, -0.25, -0.50))
        c.pipes(1, [-0.212], from: -0.50, to: 0.42, radius: 0.0060, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(1, [-0.530, -0.546], from: -0.74, to: 0.34, radius: 0.0055, .aluminium)
        c.placard(c.wall(1, -0.300, 0.040, off: 0.004), 0, 0, 0.100, 0.046) { p in
            p.fill(0x151515)
            p.text("РАДИО", Float2(0, 0.012), size: 0.0050, Ink.white)
            p.text("РСИ-6М   АРК-5", Float2(0, -0.004), size: 0.0050, Ink.white)
        }
    }

    /// Armoured glass and seat back, and the low deck under the clear tail of the hood.
    private static func behindYak9P(_ c: inout CockpitBuilder, _ grey: Finish) {
        let steel = Finish(.paint, 0x515E64, gloss: 0.3, wear: 0.5)
        c.armouredGlass(.behind(0, 0.040, 0.295, tilt: 9), CockpitBuilder.egg(0.300, 0.220, top: 3.0, foot: 5, narrow: 0.16), thick: 0.068, frame: 0.018, grey)
        c.slab(.behind(0, -0.345, 0.262, tilt: 10), CockpitBuilder.softened([Float2(-0.215, -0.42), Float2(0.215, -0.42), Float2(0.215, 0.10), Float2(0.170, 0.268), Float2(-0.170, 0.268), Float2(-0.215, 0.10)], radius: 0.04), height: 0.009, steel)
        c.headrest(.behind(0, -0.112, 0.232, tilt: 9), 0.170, 0.075, plate: steel, pad: Finish(.leather, 0x3B2A1E, gloss: 0.26, wear: 0.4))
        let deck = Place.flat(0, -0.190, 0.86)
        c.shelf([(0.38, 0.292), (0.64, 0.274), (0.90, 0.224), (1.16, 0.142), (1.33, 0.058)], y: -0.180, grey)
        for y: Float in [-0.20, 0.02, 0.24] { c.rivets(deck.point(-0.14 - (y + 0.2) * 0.2, y, 0.010), deck.point(0.14 + (y + 0.2) * 0.2, y, 0.010), normal: Float3(0, 1, 0), every: 0.034, grey) }
        c.box(deck.moved(0.060, 0.250, 0.010), 0.200, 0.150, 0.070, corner: 0.010, round: 0.004, Finish(.crackle, 0x24262A, gloss: 0.25, wear: 0.4))
        for side: Float in [-1, 1] { c.tube([Float3(side * 0.140, -0.06, 0.360), Float3(side * 0.150, -0.18, 0.560)], radius: 0.010, grey) }
    }
}
