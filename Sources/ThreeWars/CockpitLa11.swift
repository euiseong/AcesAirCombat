import Foundation
import simd

/// Lavochkin La-11, 1948. Places on the panel follow the technical description of 1950 and are good to a centimetre; `mm` is
/// from the middle of the panel.
extension Cockpits {
    static func la11(_ c: inout CockpitBuilder) {
        let grey = Finish(.paint, 0x6F7E82, gloss: 0.26, wear: 0.40)        // steel grey A-14
        let black = Finish(.paint, 0x1D1E20, gloss: 0.28, wear: 0.48), box = Finish(.paint, 0x18191A, gloss: 0.32, wear: 0.5)
        c.lamps = [Float3(-0.28, -0.20, -0.46), Float3(0.28, -0.20, -0.46)]
        c.walls([
            (-1.00, [(0.270, -0.215), (0.325, -0.37), (0.340, -0.58), (0.31, -0.80), (0.23, -0.97)]),
            (-0.72, [(0.312, -0.195), (0.358, -0.37), (0.372, -0.58), (0.34, -0.82), (0.26, -0.99)]),
            (-0.42, [(0.322, -0.180), (0.374, -0.36), (0.388, -0.58), (0.35, -0.82), (0.27, -0.99)]),
            (-0.12, [(0.322, -0.172), (0.376, -0.36), (0.390, -0.58), (0.35, -0.82), (0.27, -0.99)]),
            (0.18, [(0.316, -0.170), (0.370, -0.36), (0.382, -0.58), (0.34, -0.82), (0.26, -0.99)]),
            (0.46, [(0.300, -0.170), (0.350, -0.36), (0.360, -0.58), (0.32, -0.82), (0.25, -0.99)]),
        ], grey, frames: grey.dyed(0x647276), stringers: [1, 2])
        c.floor(-0.965, [(-1.00, 0.31), (0.45, 0.34)], Finish(.paint, 0x4F5B5E, gloss: 0.22, wear: 0.7))
        glazingLa11(&c, grey)
        c.coaming(
            edge: [Float3(0, -0.150, -0.600), Float3(0.12, -0.153, -0.600), Float3(0.21, -0.168, -0.595), Float3(0.310, -0.206, -0.580)],
            front: [Float3(0, -0.166, -0.985), Float3(0.10, -0.168, -0.975), Float3(0.19, -0.176, -0.89), Float3(0.316, -0.192, -0.62)],
            roll: 0.009, drop: (0.035, 0.05), Finish(.paint, 0x1B1C1D, gloss: 0.10, wear: 0.15), lip: .rubber)
        sightLa11(&c, box)
        panelLa11(&c, grey, black, box)
        leftSideLa11(&c, grey, box)
        rightSideLa11(&c, grey, box)

        c.stick(foot: Float3(0, -0.97, -0.34), hand: Float3(0, -0.480, -0.385), .soviet(Finish(.rubber, 0x1A1A1B, gloss: 0.25, wear: 0.1), hasGuard: false), tube: grey)
        c.pedals(y: -0.84, z: -0.93)
        let leather = Finish(.leather, 0x6B4630, gloss: 0.26, wear: 0.4)
        c.seat(y: -0.80, z: 0.13, width: 0.42, back: 0.56, Finish(.paint, 0x5C6A6E, gloss: 0.3, wear: 0.6), cushion: leather)
        for side: Float in [-1, 1] { c.cushion(.flat(side * 0.232, -0.570, -0.050), 0.050, 0.240, 0.024, leather) }
        behindLa11(&c, grey, leather)
    }

    /// Armoured glass with a round top in a broad frame, a curved pane at each side, a tube as an arch, and the hood.
    private static func glazingLa11(_ c: inout CockpitBuilder, _ grey: Finish) {
        let front = Place.facing(0, 0.010, -0.735, tilt: -46)
        c.window(front, pane: CockpitBuilder.egg(0.300, 0.440, top: 2.1, foot: 6, narrow: 0.05), frame: CockpitBuilder.egg(0.396, 0.532, top: 2.2, foot: 6, narrow: 0.05).map { $0 + Float2(0, 0.004) },
                 swell: 0.012, depth: 0.034, rivets: 0.040, tint: 0xDDEAE2, grey)
        let arch = CockpitBuilder.arch(z: -0.490, half: 0.312, sill: -0.190, top: 0.225, square: 2.15, lean: 0.040)
        c.tube(arch, radius: 0.0185, sides: 16, grey)
        let edge = CockpitBuilder.egg(0.384, 0.520, top: 2.2, foot: 6, narrow: 0.05).map { front.point($0.x, $0.y + 0.004, 0.000) }
        for side: Float in [-1, 1] {
            func mirrored(_ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
            // Points from the foot upward: seventeen on the frame, as many on the arch.
            let near = (0...16).map { edge[(42 + $0) % 48] }
            let far = (0...16).map { arch[40 - Int((Float($0) * 14 / 16).rounded())] }
            let bulge = zip(near, far).map { a, b in (a + b) / 2 + Float3(0.022, 0.012, -0.012) }
            c.glass.skin([near.map(mirrored), zip(near, bulge).map { ($0 + $1) / 2 + Float3(0.007, 0.003, -0.004) }.map(mirrored), bulge.map(mirrored), zip(bulge, far).map { ($0 + $1) / 2 + Float3(0.007, 0.003, -0.004) }.map(mirrored), far.map(mirrored)],
                         Finish(.paint, 0xF6F9F6, gloss: 1, wear: 0), part: 0, side: .pilot, crease: 180)
            // The seam of the pane against the metal above it, and along the sill.
            c.bar([near[16], bulge[16] - Float3(0.006, 0.002, 0), far[16]].map(mirrored), width: 0.020, depth: 0.012, bends: true, screws: 0.035, grey)
            c.bar([edge[42], Float3(0.268, -0.196, -0.735), Float3(0.316, -0.188, -0.500)].map(mirrored), width: 0.030, depth: 0.028, bends: true, screws: 0.045, grey)
            let lug = c.box(Place.facing(side * 0.302, -0.150, -0.468, turn: side * -20), 0.034, 0.046, 0.010, corner: 0.006, grey)
            c.screws(lug, [(0, 0.012), (0, -0.012)], size: 0.008)
        }
        // Metal over the top, under the housing of the camera.
        let roof = (10...14).map { edge[$0] }, bow = [26, 23, 20, 17, 14].map { arch[$0] }
        c.skin([roof, zip(roof, bow).map { ($0 + $1) / 2 + Float3(0, 0.010, 0) }, bow], grey, side: .pilot)
        c.rivets(roof[1] + Float3(0.01, 0.004, 0.012), roof[3] + Float3(-0.01, 0.004, 0.012), normal: simd_normalize(Float3(0, -0.5, 1)), every: 0.022, grey)
        // The knob that throws the hood off hangs on a cable from the arch.
        c.tube([Float3(0, 0.205, -0.452), Float3(0, 0.168, -0.448)], radius: 0.0022, sides: 6, .steel)
        c.turned(Place.flat(0, 0.140, -0.448), [(0.0001, 0), (0.011, 0.003), (0.0145, 0.012), (0.012, 0.022), (0.005, 0.028), (0.0001, 0.029)], sides: 20, Finish(.paint, 0xB8231F, gloss: 0.5, wear: 0.2))

        func row(_ z: Float, _ half: Float, _ top: Float, _ lean: Float = 0) -> [Float3] { CockpitBuilder.arch(z: z, half: half, sill: -0.168, top: top, square: 2.2, lean: lean) }
        let hood = [row(-0.445, 0.316, 0.240, 0.040), row(-0.25, 0.318, 0.262, 0.015), row(-0.02, 0.314, 0.262), row(0.22, 0.306, 0.246)]
        c.bar(hood[0], width: 0.030, depth: 0.020, screws: 0.06, grey)
        c.bar(hood[0].map { $0 + Float3(0, -0.003, -0.022) }, width: 0.008, depth: 0.018, .rubber)
        c.dome(hood)
        c.bar(hood[3], width: 0.036, depth: 0.020, screws: 0.05, grey)
        // Behind it the glass is fixed and has no bars.
        let tail = [hood[3], row(0.52, 0.284, 0.196), row(0.82, 0.240, 0.110), row(1.10, 0.176, 0.000), row(1.32, 0.090, -0.100)]
        c.dome(tail)
        for side: Float in [-1, 1] {
            c.bar((hood + tail.dropFirst()).map { Float3($0[0].x * -side, -0.173, $0[0].z) }, width: 0.034, depth: 0.028, screws: 0.08, grey)
            // The handle to slide the hood.
            c.tube([Float3(side * 0.302, -0.010, -0.425), Float3(side * 0.277, -0.012, -0.412), Float3(side * 0.280, -0.082, -0.420), Float3(side * 0.308, -0.085, -0.435)], radius: 0.0055, bends: true, .steel)
        }
    }

    /// The first Soviet gyro sight: a box 20 cm wide with a padded bar across, two lenses that look up into one wide glass,
    /// and three levers below that cock the cannon.
    private static func sightLa11(_ c: inout CockpitBuilder, _ black: Finish) {
        let glass = Place.facing(0, 0.0, -0.505, tilt: -42), top: Float = -0.066, z: Float = -0.520
        let body = c.box(.facing(0, top - 0.056, z - 0.110), 0.200, 0.112, 0.140, corner: 0.016, round: 0.006, black)
        c.box(.facing(0, top - 0.100, z - 0.180), 0.150, 0.120, 0.090, corner: 0.012, round: 0.005, black)
        let deck = Place.flat(0, top, z - 0.030)
        for side: Float in [-1, 1] {
            let lens = deck.moved(side * 0.040, 0.004)
            c.turned(lens, [(0.034, 0), (0.034, 0.008), (0.031, 0.010), (0.028, 0.010), (0.028, 0.003)], sides: 32, black)
            c.turned(lens, [(0.028, 0.003), (0.017, 0.007), (0.0001, 0.009)], sides: 32, Finish(.paint, 0x1A2530, gloss: 1, wear: 0), crease: 90, wornEdges: false)
            // Cheeks that hold the glass.
            let cheek = Place(origin: Float3(side * 0.086, top, z - 0.012), right: Float3(0, 0, -side), up: Float3(0, 1, 0))
            c.slab(cheek, CockpitBuilder.softened([Float2(side * -0.040, -0.02), Float2(side * 0.040, -0.02), Float2(side * 0.030, 0.034), Float2(side * -0.006, 0.066), Float2(side * -0.022, 0.066), Float2(side * -0.040, 0.012)], radius: 0.008), height: 0.004, round: 0.001, black)
        }
        var sight = Gunsight(glass: glass, size: Float2(0.160, 0.092)) { r in
            let radius = r.targetRange.map { Float((5_000 / max($0, 1)).clamped(12, 52)) } ?? 26
            let diamonds = (0..<6).map { i -> SightMark in
                let at = Painter.onDial(radius + 2.2, Float(i) * 60)
                return .diamond(at.x, at.y, width: 3.0, height: 4.4)
            }
            // The fixed ring with its cross, and what the gyro moves.
            return [.ring(radius: 60, width: 1.2), .line(-68, 0, -52, 0, width: 1.2), .line(52, 0, 68, 0, width: 1.2), .line(0, 52, 0, 68, width: 1.2), .line(0, -68, 0, -52, width: 1.2),
                    .line(-7, 0, -3, 0), .line(3, 0, 7, 0), .line(0, 3, 0, 7), .line(0, -7, 0, -3), .dot(0, 0, radius: 1.2)] + diamonds
        }
        sight.color = 0xF6B24A
        c.reflector(sight, frame: nil)
        c.cushion(body.moved(0, 0.022, 0.003), 0.196, 0.044, 0.030, Finish(.leather, 0x1B1917, gloss: 0.25, wear: 0.1))
        let scale = c.box(body.moved(0, -0.026), 0.116, 0.032, 0.006, black)
        c.placard(scale, 0, 0.002, 0.096, 0.018) { p in
            p.fill(0x121212)
            for i in 0...14 { p.line(Float2(-0.042 + Float(i) * 0.006, -0.0075), Float2(-0.042 + Float(i) * 0.006, i % 2 == 0 ? -0.002 : -0.0045), width: 0.0005, Ink.white) }
            for (i, metres) in [7, 10, 15, 20, 25, 30, 35].enumerated() { p.text("\(metres)", Float2(-0.042 + Float(i) * 0.014, 0.0030), size: 0.0040, Ink.white) }
        }
        c.label("БАЗА ЦЕЛИ  М", scale, 0, -0.0110, size: 0.0026)
        for side: Float in [-1, 1] { c.knob(body, side * 0.082, -0.026, radius: 0.0115, at: side * 40, caption: side < 0 ? "ГИРО  НЕПОДВ" : "ЯРКОСТЬ", capSize: 0.0021, .bakelite) }
        let guns = c.box(.facing(0, top - 0.118, z - 0.050), 0.116, 0.016, 0.030, black)
        for i in -1...1 {
            c.lever(guns, Float(i) * 0.034, 0, length: 0.024, along: 180, knob: .ball, size: 0.0065, .red) { _ in 22 }
        }
    }

    private static func panelLa11(_ c: inout CockpitBuilder, _ grey: Finish, _ black: Finish, _ box: Finish) {
        c.slab(.facing(0, -0.375, -0.715, tilt: 6), CockpitBuilder.softened([Float2(-0.355, -0.22), Float2(0.355, -0.22), Float2(0.335, 0.11), Float2(0.260, 0.180), Float2(-0.260, 0.180), Float2(-0.335, 0.11)], radius: 0.03), height: 0.004, grey.dyed(0x414B4E))
        // Three plates: the middle one floats on rubber.
        let frame = Place.facing(0, -0.386, -0.668, tilt: 6)
        let middle = c.plate(frame.moved(0, 0, 0.006), CockpitBuilder.softened([Float2(-0.144, -0.172), Float2(0.144, -0.172), Float2(0.144, 0.168), Float2(-0.144, 0.168)], radius: 0.014), screws: 0, black)
        func side(_ s: Float) -> Place { c.plate(frame, CockpitBuilder.softened([Float2(s * 0.149, -0.165), Float2(s * 0.232, -0.140), Float2(s * 0.244, -0.110), Float2(s * 0.244, 0.120), Float2(s * 0.225, 0.150), Float2(s * 0.149, 0.166)], radius: 0.010), black) }
        let left = side(-1), right = side(1)
        for x: Float in [-0.132, 0.132] {
            for y: Float in [-0.160, 0.156] { c.turned(middle.moved(x, y), [(0.0085, 0), (0.0085, 0.002), (0.006, 0.005), (0.0001, 0.006)], sides: 18, .rubber) }
        }
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: abs(x) < 145 ? middle : x < 0 ? left : right, x / 1_000, y / 1_000, .russian) }

        mount(.altimeterSoviet(radius: 0.0345), -95, 100)
        mount(.roseCompassSoviet(radius: 0.0345), 0, 95)
        mount(.beaconSoviet(radius: 0.0345), 95, 95)
        mount(.radioAltimeterSoviet([(0, -130), (60, 0), (120, 130)], isDouble: false, name: "РВ-2", radius: 0.0345), 190, 100)
        mount(.airspeedSoviet([(0, 0), (100, 10), (150, 60), (200, 90), (250, 120), (300, 180), (400, 210), (500, 240), (600, 270), (700, 300), (800, 330)], numbers: [100, 150, 200, 250, 300, 400, 500, 600, 700, 800], ticks: (10, 50), radius: 0.0345), -98, -5)
        mount(.horizonAGK(radius: 0.0500), 0, -30)
        mount(.climbSoviet(30, every: 10, fine: 2, radius: 0.0345), 98, 0)
        var fuel = Dial.gaugeSoviet("БЕНЗИН", unit: "ЛИТРЫ", [(0, -130), (1_050, 130)], ticks: (50, 150), numbers: [0, 150, 300, 450, 600, 750, 900, 1_050], radius: 0.0345) { $0.fuelMass / 0.74 }
        fuel.cover((0..<24).map { Painter.onDial(0.13, -Float($0) * 15) }, 0xA3201A)
        mount(fuel, 190, -5)
        mount(.boostSoviet(redline: 120, radius: 0.0345), -95, -108)
        mount(.tachometerTwoHands(redline: 2_600), 0, -124)
        mount(.engineUnitSoviet(top: .heatOfPiston, left: .oilOfPiston, right: .fuelOfPiston, radius: 0.0345), 95, -108)
        // The cylinder heads run hotter than what cools them.
        mount(.halfSoviet("ТЦТ", unit: "°C", 0, 350, every: 25, numbers: [0, 100, 200, 300], good: 180...215, redline: 250, center: 0xA3201A, radius: 0.0255) { 40 + max($0.coolant - 30, 0) * 2.1 }, 190, -90)
        mount(.clockRussian(), -194, 38)
        mount(.halfSoviet("ВА", unit: "ВОЛЬТ", 0, 30, every: 2, numbers: [0, 10, 20, 30], radius: 0.0255) { $0.rpm > 900 ? 28.1 : 24 }, -194, -32)

        c.knob(left, -0.190, 0.110, radius: 0.0165, at: -50, caption: "АНТИОБЛ", capSize: 0.0028, marks: 6, .bakelite)
        c.guarded(left, -0.206, -0.096, "ВЕРХ", capSize: 0.0026)
        c.guarded(left, -0.176, -0.096, "НИЖН", capSize: 0.0026)
        c.label("ПУШКИ", left, -0.191, -0.120, size: 0.0030)
        c.lamp(middle, 0.050, 0.044, radius: 0.0055, 0xE4E0D2, caption: "МАРКЕР", capSize: 0.0022) { _ in false }
        c.lamp(middle, -0.050, 0.044, radius: 0.0055, 0xE8A020, caption: "СРЫВ", capSize: 0.0022) { $0.isStalling }
        c.lamp(right, 0.190, 0.049, radius: 0.0060, 0xD8281A, caption: "ОСТ 150 Л", capSize: 0.0024) { $0.fuelMass / 0.74 < 150 }
        c.lamp(right, 0.224, 0.049, radius: 0.0055, 0xD8281A, caption: "ПОЖАР", capSize: 0.0022) { $0.onFire }
        c.lamp(right, 0.163, -0.135, radius: 0.0055, 0xD8281A, caption: "ДАВЛ", capSize: 0.0022) { $0.oilPressure < 2e5 }

        // Between panel and walls, low: rounds on the left, blind plates and switches on the right.
        let low = c.plate(.facing(-0.196, -0.606, -0.640, tilt: 18, turn: 10), CockpitBuilder.rectangle(0.150, 0.062, corner: 0.008), black)
        c.mount(.roundsSoviet("ЛЕВЫЕ") { Double($0.rounds ?? 0) * 2 / 3 }, on: low, -0.040, 0.002, .russian)
        c.mount(.roundsSoviet("ПРАВАЯ") { Double($0.rounds ?? 0) / 3 }, on: low, 0.022, 0.002, .russian)
        c.button(low, 0.060, 0.002, radius: 0.0060, caption: "СБРОС", capSize: 0.0026, .bakelite)
        let start = c.plate(.facing(0.196, -0.606, -0.640, tilt: 18, turn: -10), CockpitBuilder.rectangle(0.150, 0.062, corner: 0.008), black)
        c.knob(start, -0.044, 0.004, radius: 0.0165, at: 60, caption: "МАГНЕТО", capSize: 0.0030, marks: 4, .bakelite)
        c.button(start, 0.004, 0.004, radius: 0.0085, caption: "СТАРТЕР", capSize: 0.0028, .red)
        c.toggles(start, 0.034, 0.006, apart: 0.024, ["АККУМ", "ФКП"], capSize: 0.0026)

        // On the shelf at the left the small compass.
        let at = Place.facing(-0.168, -0.118, -0.610, tilt: -4)
        c.turned(at, [(0.018, -0.040), (0.0265, -0.028), (0.0265, 0), (0.024, 0.003)], sides: 28, box)
        c.mount(.gyroDrumSoviet(name: "КИ-11", letters: ["С", "В", "Ю", "З"], radius: 0.0215), on: at, 0, 0, Bezel(shape: .round, width: 0.0035, height: 0.005, screws: 0))
        c.box(.facing(-0.168, -0.152, -0.630), 0.022, 0.026, 0.026, box)
    }

    private static func leftSideLa11(_ c: inout CockpitBuilder, _ grey: Finish, _ box: Finish) {
        let rubber = Finish(.rubber, 0x222322, gloss: 0.2, wear: 0), knob = Finish(.paint, 0x131313, gloss: 0.5, wear: 0.2)
        // Lamps of the gear: red while it is up, green when it is down, one for the tail wheel.
        let lamps = c.box(c.wall(-1, -0.270, -0.500, off: 0.044).leaned(6).swung(-40), 0.104, 0.062, 0.012, box)
        for (i, name) in ["ЛЕВОЕ", "ПРАВОЕ"].enumerated() {
            let x = -0.034 + Float(i) * 0.030
            c.lamp(lamps, x, 0.014, radius: 0.0062, 0xE02A18) { $0.gear < 0.98 }
            c.lamp(lamps, x, -0.006, radius: 0.0062, 0x38C850, caption: name, capSize: 0.0026) { $0.gear > 0.98 }
        }
        c.lamp(lamps, 0.030, -0.006, radius: 0.0062, 0x38C850, caption: "ХВОСТ", capSize: 0.0026) { $0.gear > 0.98 }
        c.label("ШАССИ", lamps, 0.030, 0.014, size: 0.0040)

        c.quadrant(c.wall(-1, -0.430, -0.360, off: 0.012), width: 0.180, height: 0.140, box, sweep: 60, [
            (.disc, 0.017, 0.118, knob, "ВИНТ", { $0.throttleLever * 0.35 + 0.55 }),
            (.barrel, 0.0185, 0.142, knob, "ГАЗ", { $0.throttleLever * 0.85 + $0.boost * 0.15 }),
        ])
        c.label("МАЛЫЙ      НОМИНАЛ      ФОРСАЖ", c.wall(-1, -0.336, -0.310, off: 0.002), 0, 0, size: 0.0044)
        let row = c.plate(c.wall(-1, -0.262, -0.250, off: 0.010).leaned(8), CockpitBuilder.rectangle(0.250, 0.050, corner: 0.006), thick: 0.012, box)
        c.toggles(row, -0.105, 0.004, apart: 0.030, ["ПРИЦЕЛ", "ГЕНЕР", "ПОМПА", "ТРИМ", "ПВД", "АНО", "ФАРА", "УФО"], capSize: 0.0026)

        let top = c.console(-1, inner: 0.225, outer: 0.380, top: -0.600, bottom: -0.96, from: -0.52, to: 0.30, grey)
        // Trim wheels, the gear's lever ahead of them and the flaps' behind.
        c.wheel(.wall(-1, -0.292, -0.660, -0.200), 0, 0.055, radius: 0.062, knob, degrees: { $0.stick.y * 20 })
        c.label("ТРИММЕР РУЛЯ ВЫСОТЫ", top, 0.026, 0.020, size: 0.0032)
        c.wheel(top.moved(0.028, -0.080), 0, 0, radius: 0.034, knob, caption: "ТРИММЕР РУЛЯ НАПРАВЛЕНИЯ", degrees: { $0.pedals * 30 })
        let gear = c.box(top.moved(0.012, 0.320), 0.062, 0.120, 0.016, box)
        c.lever(gear, -0.008, 0, length: 0.110, knob: .ball, size: 0.0150, .red) { 30 - $0.gearLever * 60 }
        for (i, name) in ["УБР", "НЕЙТР", "ВЫП"].enumerated() { c.label(name, gear, 0.016, 0.044 - Float(i) * 0.044, size: 0.0040) }
        c.label("ШАССИ", top, 0.012, 0.248, size: 0.0046)
        let flaps = c.box(top.moved(-0.010, -0.225), 0.062, 0.110, 0.016, box)
        c.lever(flaps, -0.008, 0, length: 0.095, knob: .flap, size: 0.013, .aluminium) { 28 - $0.flapLever * 56 }
        for (i, name) in ["0°", "30°", "60°"].enumerated() { c.label(name, flaps, 0.016, 0.040 - Float(i) * 0.040, size: 0.0040) }
        c.label("ЩИТКИ", top, -0.010, -0.292, size: 0.0046)
        c.panelLamp(Float3(-0.330, -0.345, -0.575), toward: Float3(0.60, -0.10, -0.32))
        c.pipes(-1, [-0.212], from: -0.74, to: 0.34, radius: 0.0060, rubber)
        c.pipes(-1, [-0.520, -0.535, -0.550], from: -0.74, to: 0.34, radius: 0.0045, .aluminium)
        c.pocket(c.wall(-1, -0.440, 0.060), 0.190, 0.140)
        c.placard(c.wall(-1, -0.290, 0.040, off: 0.004), 0, 0, 0.110, 0.060) { p in
            p.fill(0x151515)
            p.text("ПРЕДЕЛЬНЫЕ СКОРОСТИ", Float2(0, 0.022), size: 0.0042, Ink.white)
            for (i, line) in ["ПИКИРОВАНИЕ   750", "ШАССИ   320", "ЩИТКИ 60°   300", "ФОНАРЬ ОТКР   400"].enumerated() { p.text(line, Float2(0, 0.0115 - Float(i) * 0.0092), size: 0.0042, Ink.white) }
        }
    }

    private static func rightSideLa11(_ c: inout CockpitBuilder, _ grey: Finish, _ box: Finish) {
        let rubber = Finish(.rubber, 0x222322, gloss: 0.2, wear: 0), knob = Finish(.paint, 0x131313, gloss: 0.5, wear: 0.2)
        // The doors of the engine and the coolers.
        c.quadrant(c.wall(1, -0.430, -0.420, off: 0.012), width: 0.170, height: 0.125, box, sweep: 60, [
            (.ball, 0.0115, 0.100, knob, "МАСЛОРАДИАТОР", { _ in 0.55 }),
            (.ball, 0.0115, 0.112, .aluminium, "ЮБКА КАПОТА", { _ in 0.35 }),
            (.ball, 0.0115, 0.100, .red, "АНТИОБЛЕДЕНИТЕЛЬ", { _ in 0.05 }),
        ])
        // Crank of the hood.
        c.wheel(c.wall(1, -0.330, -0.230), 0, 0, radius: 0.048, box, spokes: 3, caption: "ФОНАРЬ")
        c.turned(c.wall(1, -0.296, -0.230, off: 0.026), [(0.0085, 0), (0.0085, 0.030), (0.0070, 0.034), (0.0001, 0.034)], sides: 16, .bakelite)
        let radio = c.box(c.wall(1, -0.420, -0.040, off: 0.008).leaned(8), 0.180, 0.110, 0.055, corner: 0.008, round: 0.003, box)
        c.mount(.gaugeRussian("РСИ-6", unit: "МГЦ", [(3.75, -130), (5, 130)], every: 0.05, numbers: [3.8, 4.2, 4.6, 5.0], digits: 1, radius: 0.026) { _ in 4.32 }, on: radio, -0.044, 0.010, Bezel(shape: .round, width: 0.004, height: 0.006, screws: 0))
        c.knob(radio, 0.012, 0.018, radius: 0.0140, at: 30, caption: "НАСТРОЙКА", capSize: 0.0024, .bakelite)
        c.knob(radio, 0.058, 0.018, radius: 0.0140, at: -60, caption: "ГРОМКОСТЬ", capSize: 0.0024, .bakelite)
        c.toggles(radio, 0.010, -0.030, apart: 0.026, ["ВКЛ", "ТЛФ", "ТЛГ"], capSize: 0.0026)

        let top = c.console(1, inner: 0.225, outer: 0.380, top: -0.600, bottom: -0.96, from: -0.52, to: 0.30, grey)
        let oxygen = c.turnedBox(top.moved(0, 0.250), radius: 0.046, height: 0.044, box)
        c.mount(.gaugeRussian("КП-14", unit: "АТМ", [(0, -120), (20, 120)], every: 1, numbers: [0, 10, 20], radius: 0.022) { _ in 11 }, on: oxygen, 0, 0.004, Bezel(shape: .round, width: 0.005, height: 0.007, screws: 0))
        c.wheel(top.moved(0.050, 0.150), 0, 0, radius: 0.020, Finish(.paint, 0x2C62A0, gloss: 0.4, wear: 0.3), caption: "О₂")
        c.hose([Float3(0.285, -0.592, -0.31), Float3(0.250, -0.575, -0.20), Float3(0.230, -0.550, -0.06), Float3(0.210, -0.48, 0.03), Float3(0.180, -0.40, 0.07)], Finish(.rubber, 0x4A5048, gloss: 0.2, wear: 0))
        let guide = c.box(top.moved(0.004, 0.030), 0.120, 0.110, 0.030, box)
        c.knob(guide, -0.026, 0.014, radius: 0.017, at: 110, caption: "АРК-5", capSize: 0.0036, marks: 4, .bakelite)
        c.knob(guide, 0.030, 0.022, radius: 0.010, at: -30, caption: "РАМКА", .bakelite)
        c.toggles(guide, 0.018, -0.022, apart: 0.026, ["РВ-2", "СРО"], capSize: 0.0026)
        // The hatch to the camera.
        let hatch = c.plate(top.moved(0, -0.170), CockpitBuilder.rectangle(0.130, 0.150, corner: 0.014), thick: 0.003, screws: 0.055, grey.dyed(0x647276))
        c.handle(hatch, 0, 0, width: 0.040, length: 0.014, .steel, caption: "ФКП С-13")
        c.lever(c.wall(1, -0.250, -0.470, off: 0.004), 0, 0, length: 0.050, along: 180, knob: .bar, size: 0.013, .red) { _ in 22 }
        c.label("АВАР ВЫПУСК ШАССИ", c.wall(1, -0.222, -0.455, off: 0.001), 0, 0, size: 0.0036)
        c.panelLamp(Float3(0.330, -0.300, -0.560), toward: Float3(-0.60, -0.10, -0.32))
        c.pipes(1, [-0.212], from: -0.74, to: 0.34, radius: 0.0060, rubber)
        c.pipes(1, [-0.520, -0.535], from: -0.74, to: 0.34, radius: 0.0055, .aluminium)
        c.placard(c.wall(1, -0.275, 0.060, off: 0.004), 0, 0, 0.100, 0.050) { p in
            p.fill(0xD9D5C6)
            p.text("БЕНЗИН Б-100/130", Float2(0, 0.012), size: 0.0062, 0x8E1C14)
            p.text("МАСЛО МС-20   75 Л", Float2(0, -0.004), size: 0.0050, 0x181818)
        }
    }

    /// Armoured glass behind the head, a plate of steel below it, and the shelf under the fixed glass.
    private static func behindLa11(_ c: inout CockpitBuilder, _ grey: Finish, _ leather: Finish) {
        let steel = Finish(.paint, 0x5A686C, gloss: 0.3, wear: 0.5)
        c.armouredGlass(.behind(0, 0.045, 0.300, tilt: 8), CockpitBuilder.egg(0.330, 0.230, top: 2.4, foot: 6, narrow: 0.08), grey)
        c.slab(.behind(0, -0.345, 0.262, tilt: 10), CockpitBuilder.softened([Float2(-0.225, -0.42), Float2(0.225, -0.42), Float2(0.225, 0.10), Float2(0.185, 0.268), Float2(-0.185, 0.268), Float2(-0.225, 0.10)], radius: 0.04), height: 0.009, steel)
        c.headrest(.behind(0, -0.105, 0.235, tilt: 8), 0.200, 0.090, plate: steel, pad: leather)
        let deck = Place.flat(0, -0.186, 0.86)
        c.shelf([(0.38, 0.292), (0.64, 0.274), (0.90, 0.228), (1.16, 0.152), (1.32, 0.072)], y: -0.176, grey)
        for y: Float in [-0.12, 0.10, 0.30] { c.rivets(deck.point(-0.18 - y * 0.1, y, 0.010), deck.point(0.18 + y * 0.1, y, 0.010), normal: Float3(0, 1, 0), every: 0.036, grey) }
        // The hatch at the left and the loop aerial.
        let hatch = c.plate(deck.moved(-0.140, 0.200, 0.010), CockpitBuilder.rectangle(0.170, 0.200, corner: 0.020), thick: 0.003, screws: 0.06, grey)
        c.handle(hatch, 0.050, 0, width: 0.036, length: 0.014, .steel)
        c.turned(deck.moved(0.080, 0.060, 0.010), [(0.075, 0), (0.075, 0.010), (0.060, 0.014), (0.060, 0.034), (0.050, 0.044), (0.0001, 0.048)], sides: 28, Finish(.paint, 0x26282A, gloss: 0.4, wear: 0.3))
    }
}
