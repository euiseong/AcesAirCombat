import Foundation
import simd

/// Lockheed F-80C Shooting Star, 1950. Green walls and seat, black sills and consoles, an egg of armoured glass in front of
/// a slim hoop. `x` and `y` in millimetres are from the middle of the panel, as its instruments were measured.
extension Cockpits {
    static func f80c(_ c: inout CockpitBuilder) {
        let green = Finish(.paint, 0x66703B, gloss: 0.22, wear: 0.55)
        let black = Finish(.crackle, 0x1C1C1E, gloss: 0.20, wear: 0.45)
        let box = Finish(.paint, 0x1B1C1E, gloss: 0.32, wear: 0.60)
        c.night = .ultraviolet
        c.lamps = [Float3(-0.30, -0.24, -0.44), Float3(0.30, -0.24, -0.44), Float3(0, -0.30, -0.42)]

        // MARK: The room
        c.walls([
            (-1.02, [(0.200, -0.340), (0.260, -0.42), (0.275, -0.62), (0.26, -0.86), (0.21, -1.02)]),
            (-0.78, [(0.300, -0.290), (0.360, -0.40), (0.392, -0.60), (0.37, -0.86), (0.30, -1.02)]),
            (-0.50, [(0.350, -0.214), (0.395, -0.38), (0.412, -0.60), (0.38, -0.86), (0.31, -1.02)]),
            (-0.20, [(0.362, -0.192), (0.403, -0.37), (0.416, -0.60), (0.38, -0.86), (0.31, -1.02)]),
            (0.12, [(0.360, -0.190), (0.402, -0.37), (0.414, -0.60), (0.38, -0.86), (0.31, -1.02)]),
            (0.44, [(0.342, -0.190), (0.382, -0.37), (0.394, -0.60), (0.36, -0.86), (0.30, -1.02)]),
        ], green, frames: green.dyed(0x5B6637), stringers: [1], rivetedTo: -0.50)
        c.floor(-1.01, [(-1.00, 0.30), (0.43, 0.36)], Finish(.paint, 0x5E6838, gloss: 0.24, wear: 0.95))
        windscreenF80(&c, black)
        c.k14Jet(ahead: 0.56, foot: 0.100)

        panelF80(&c, black, box)
        subPanelF80(&c, box)
        leftSideF80(&c, black, box)
        rightSideF80(&c, black, box)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -1.00, -0.34), hand: Float3(0, -0.440, -0.40), .american, tube: box)
        c.pedals(y: -0.85, z: -0.90)
        c.ejectionSeat(y: -0.85, z: 0.14, width: 0.42, back: 0.60, lean: 12, head: Float2(0.22, 0.15), green.dyed(0x707A40), cushion: Finish(.cloth, 0x6A6646, gloss: 0.05, wear: 0),
                       headrest: Finish(.leather, 0x33302A, gloss: 0.28, wear: 0.3), handles: [.arms])
        behindF80(&c, green, box)
    }

    /// Flat armoured glass in the shape of an egg, curved glass from there to a single slim hoop, and a bubble in one piece.
    private static func windscreenF80(_ c: inout CockpitBuilder, _ black: Finish) {
        let dark = Finish(.paint, 0x26282A, gloss: 0.34, wear: 0.60), rubber = Finish(.rubber, 0x141516, gloss: 0.2, wear: 0)
        let length: Float = 0.600, widest: Float = 0.225
        let pane = Place(origin: Float3(0, -0.290, -1.000), right: Float3(1, 0, 0), up: simd_normalize(Float3(0, 0.402, 0.446)))
        /// Left foot, up and over the round top, right foot.
        func egg(_ off: Float, lift: Float = 0) -> [Float3] {
            (0...48).map { i in
                let u = Float(i) / 24 - 1, side: Float = u < 0 ? -1 : 1, climb = 1 - abs(u)
                let foot: Float = 0.30        // share of the points on the straight flank
                let x, y: Float
                if climb < foot {
                    y = widest * climb / foot
                    x = 0.142 + 0.044 * sin(.pi / 2 * climb / foot)
                } else {
                    let a = Float.pi / 2 * (climb - foot) / (1 - foot)
                    y = widest + (length - widest) * sin(a)
                    x = 0.186 * pow(max(cos(a), 0), 0.92)
                }
                let away = simd_normalize(Float2(x, max(y - widest, 0) * 0.55 + 0.0001))
                return pane.point(side * (x + away.x * off), y + away.y * off, lift)
            }
        }
        let rim = egg(0)
        c.pane(rim.reversed(), tint: 0xE4EFE6)
        c.bar(egg(0.014), width: 0.036, depth: 0.052, dark)
        c.bar(egg(-0.0065, lift: 0.012), width: 0.007, depth: 0.040, rubber)
        c.bolts(egg(0.016), every: 0.046, stand: 0.0265)
        c.bar([rim[48] + Float3(0.02, 0, 0), rim[0] - Float3(0.02, 0, 0)], width: 0.026, depth: 0.050, dark)

        let hoop = CockpitBuilder.arch(z: -0.470, half: 0.346, sill: -0.205, top: 0.170, square: 2.0, lean: 0.030, points: 48)
        var side = CockpitBuilder.blown(egg(0.022), hoop, bulge: 0.034, rows: 8)
        for i in side.indices {     // the foot of the glass keeps to the round of the nose
            let t = Float(i) / 8, out = 0.034 * sin(.pi * t)
            side[i][0].x -= out
            side[i][48].x += out
        }
        c.dome(side)
        let foot = side.map { $0[48] }
        for turn: Float in [-1, 1] {
            c.bar(foot.map { Float3($0.x * turn, $0.y - 0.004, $0.z) }, width: 0.022, depth: 0.028, screws: 0.05, black.dyed(0x232426))
        }
        c.bar(hoop, width: 0.026, depth: 0.030, dark)
        c.bolts(hoop, every: 0.075, stand: 0.0155, size: 0.0030)
        c.coaming(
            edge: [Float3(0, -0.196, -0.610), Float3(0.10, -0.199, -0.608), Float3(0.20, -0.214, -0.602), Float3(0.285, -0.246, -0.595), Float3(0.335, -0.300, -0.585), Float3(0.372, -0.400, -0.575)],
            front: [Float3(0, -0.293, -0.995), Float3(0.140, -0.293, -0.995)] + [2, 4, 5, 6].map { foot[$0] - Float3(0, 0.006, 0) },
            roll: 0.009, drop: (0.024, 0.080), Finish(.crackle, 0x18191A, gloss: 0.08, wear: 0.1), lip: Finish(.rubber, 0x1A1A1A, gloss: 0.16, wear: 0))

        let hood = [(Float(-0.448), Float(0.350), Float(0.180), Float(0.030)), (-0.30, 0.356, 0.216, 0.02), (-0.12, 0.362, 0.238, 0), (0.10, 0.362, 0.240, 0), (0.34, 0.350, 0.216, 0), (0.60, 0.318, 0.164, 0), (0.88, 0.262, 0.092, 0), (1.14, 0.180, 0.008, 0), (1.34, 0.080, -0.086, 0), (1.40, 0.010, -0.180, 0)].map { z, half, top, lean in
            CockpitBuilder.arch(z: z, half: half, sill: -0.192, top: top, square: 2.1, lean: lean, points: 48)
        }
        c.dome(hood)
        c.skin([hoop, hood[0]], rubber, side: .pilot)
        c.bar(hood[0], width: 0.012, depth: 0.014, dark)
        for side: Float in [-1, 1] {
            c.bar(hood.map { Float3($0[0].x * -side, -0.198, $0[0].z) }, width: 0.026, depth: 0.030, isPlain: true, screws: 0.16, black.dyed(0x202123))
            // The black sill that arms rest on.
            let sill = [Float3(side * 0.350, -0.218, -0.47)] + hood[1...8].map { Float3(side * ($0[48].x - 0.004), -0.208, $0[48].z) }
            c.bar(sill, width: 0.052, depth: 0.018, isPlain: true, Finish(.paint, 0x1B1C1E, gloss: 0.34, wear: 0.95))
        }
        // The sense aerial of the radio compass, a wire along the top of the bubble.
        c.tube([Float3(0, 0.168, -0.425), Float3(0, 0.204, -0.28), Float3(0, 0.226, -0.10), Float3(0, 0.231, 0.10), Float3(0, 0.206, 0.34), Float3(0, 0.154, 0.60), Float3(0, 0.082, 0.88), Float3(0, -0.002, 1.14), Float3(0, -0.096, 1.34), Float3(0, -0.206, 1.360)], radius: 0.0011, sides: 6, bends: true, Finish(.paint, 0x3A3128, gloss: 0.3, wear: 0))
        for (y, z) in [(Float(0.226), Float(-0.10)), (0.231, 0.10), (0.206, 0.34), (0.154, 0.60)] { c.box(.flat(0, y - 0.004, z), 0.010, 0.018, 0.006, corner: 0.002, .bakelite) }
    }

    // MARK: The panel

    private static func panelF80(_ c: inout CockpitBuilder, _ black: Finish, _ box: Finish) {
        c.slab(.facing(0, -0.60, -0.745), CockpitBuilder.softened([Float2(-0.390, -0.40), Float2(0.390, -0.40), Float2(0.385, 0.20), Float2(0.27, 0.35), Float2(-0.27, 0.35), Float2(-0.385, 0.20)], radius: 0.05), height: 0.004, black.dyed(0x101112))
        let half = [Float2(0.380, -0.112), Float2(0.380, -0.022), Float2(0.328, 0.010), Float2(0.326, 0.098), Float2(0.270, 0.152), Float2(0.150, 0.178)]
        let outline = half + half.reversed().map { Float2(-$0.x, $0.y) }
        let panel = c.plate(.facing(0, -0.437, -0.700, tilt: 5), CockpitBuilder.softened(outline, radius: 0.026), black)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000) }
        func lamp(_ x: Float, _ y: Float, _ ink: UInt32, _ name: String = "", _ isOn: @escaping (PanelReadings) -> Bool) { c.lamp(panel, x / 1_000, y / 1_000, ink, caption: name, capSize: 0.0022, isOn: isOn) }

        mount(.gaugeUS("FREE AIR", unit: "°C", [(-70, -140), (50, 140)], every: 5, numbers: [-60, -30, 0, 30]) { 15 - 0.0065 * min($0.altitude, 11_000) }, -240, 92)
        mount(.turnAndSlipKorea(), -172, 93)
        mount(.attitudeKorea(inches: 2.75, seen: 26), -86, 90)
        mount(.altimeterKorea(), -238, 13)
        mount(.airspeedKorea([(50, 15), (100, 30), (200, 90), (300, 150), (400, 180), (500, 225), (600, 270), (700, 330)], numbers: [100, 200, 300, 400, 500, 600, 700], unit: "M.P.H.", redline: 580, hasDrum: false, limitHand: 580), -153, 6)
        mount(.climbUS(), -68, -2)
        mount(.slavedCompassKorea(ink: 0xCFE0F2), 180, 52)
        mount(.radioCompassKorea(beacon: 205), 274, 43)
        mount(.exhaustKorea([(0, 0), (10, -175)], numbers: [0, 2, 4, 6, 8, 10], good: 4...6.5, redline: 7.4, wordsAt: 0.34), 124, -32)
        mount(.tachometerKorea(), 217, -43)
        mount(.gaugeUS("FUEL", unit: "PSI", [(0, 210), (600, 510)], every: 20, numbers: [0, 100, 200, 300, 400, 500, 600]) { 30 + 480 * pow($0.rpmShare, 2.4) }, 307, -52)
        mount(.oxygenBlinkerUS(), -346, -66)
        mount(.gaugeUS("OXYGEN", unit: "PSI", [(0, -135), (500, 135)], every: 50, numbers: [0, 100, 300, 500], redline: 60) { _ in 390 }, -290, -76)
        c.knob(panel, -0.086, 0.0475, radius: 0.0060, at: 20)       // sets the bar of the horizon
        c.knob(panel, -0.270, -0.0235, radius: 0.0050, at: -30)
        c.knob(panel, 0.150, 0.0140, radius: 0.0050, at: 40)

        // What to do and in which order fills the middle of the panel.
        c.placard(panel, 0.026, 0.036, 0.092, 0.168) { p in
            p.fill(0x0E0F10)
            p.rect(0, 0, 0.0885, 0.1645, Ink.cream)
            p.rect(0, 0, 0.0873, 0.1633, 0x0E0F10)
            p.text("CHECK LIST", Float2(0, 0.0755), size: 0.0050, Ink.cream)
            func list(_ title: String, _ top: Float, _ rows: [String]) {
                p.text(title, Float2(0, top), size: 0.0040, Ink.cream)
                p.line(Float2(-0.024, top - 0.0034), Float2(0.024, top - 0.0034), width: 0.0004, Ink.cream)
                for (i, row) in rows.enumerated() { p.row(row, -0.041, top - 0.0080 - Float(i) * 0.0061, size: 0.0030, Ink.cream) }
            }
            list("BEFORE TAKE-OFF", 0.0665, ["FUEL    FUSELAGE & TIPS ON", "TRIM    LIGHT ON", "FLAPS    70 % DOWN", "AIL BOOST    ON", "CANOPY    LOCKED", "HARNESS    LOCKED", "BRAKES    HOLD TO 100 %"])
            list("BEFORE LANDING", 0.0110, ["FUEL    FULLEST TANK", "GEAR    BELOW 195 M.P.H.", "GEAR LIGHTS    3 GREEN", "FLAPS    DOWN", "BOOST PRESS    1000 PSI", "FINAL    145 M.P.H."])
            list("LIMITS", -0.0385, ["MACH    0.80", "TIP TANKS    500 M.P.H.", "TAIL PIPE    700 °C", "R.P.M.    100 %", "INVERTED    15 SEC"])
        }

        c.placard(panel, 0.112, 0.118, 0.058, 0.040) { p in
            p.fill(0xE2DDCC)
            p.text("AIRSPEED  M.P.H.", Float2(0, 0.0135), size: 0.0032, 0x181818)
            for (i, row) in ["IND    200   300   400   500", "TRUE  198   296   395   492"].enumerated() { p.text(row, Float2(0, 0.0045 - Float(i) * 0.0080), size: 0.0029, 0x181818) }
            p.text("TIP TANKS ON", Float2(0, -0.0135), size: 0.0026, 0xA8231A)
        }

        // Wheels on the left shoulder of the panel, fire on the right one.
        for (x, y, name) in [(Float(-298), Float(116), "L"), (-281, 129, "NOSE"), (-262, 138, "R")] { lamp(x, y, 0x37C84A, name) { $0.gear > 0.98 } }
        lamp(-240, 144, 0xE02A18, "UNSAFE") { $0.gear > 0.02 && $0.gear < 0.98 || $0.gear < 0.98 && $0.throttle < 0.2 && $0.airspeed < 90 }
        lamp(262, 104, 0xE02A18, "FIRE") { $0.onFire }
        lamp(296, 98, 0xE8A020, "OVERHEAT") { $0.onFire || $0.exhaust > 740 }
        c.button(panel, 0.230, 0.112, radius: 0.0045, caption: "TEST", .bakelite)
        // The last way to get the wheels down, and the lights in the sight.
        c.turned(panel.moved(-0.232, -0.082), [(0.016, 0), (0.016, 0.004), (0.007, 0.006), (0.007, 0.016), (0.0150, 0.020), (0.0165, 0.026), (0.0130, 0.032), (0.0001, 0.034)], sides: 28, .red)
        c.label("PUSH  EMERG HYD", panel, -0.232, -0.1045, size: 0.0024)
        c.knob(panel, -0.166, -0.078, radius: 0.0135, at: -40, marks: 3, box)
        c.label("FIXED     GYRO\nGUN SIGHT", panel, -0.166, -0.100, size: 0.0024)
        c.toggles(panel, -0.110, -0.078, apart: 0.026, ["GUNS", "CAMERA", "SIGHT"], capSize: 0.0022)
        c.guarded(panel, 0.000, -0.080, "BOMB\nROCKET")
        c.toggles(panel, 0.034, -0.078, apart: 0.024, ["ARM", "SALVO"], capSize: 0.0022)
    }

    /// Worn grey metal that slopes toward the pilot, cut out round his knees.
    private static func subPanelF80(_ c: inout CockpitBuilder, _ box: Finish) {
        let grey = Finish(.paint, 0x54585B, gloss: 0.30, wear: 0.95)
        let half = [Float2(0.108, -0.092), Float2(0.150, -0.030), Float2(0.215, -0.010), Float2(0.258, -0.026), Float2(0.292, -0.060), Float2(0.366, -0.060), Float2(0.370, 0.092)]
        let sub = c.plate(.facing(0, -0.628, -0.648, tilt: 33), CockpitBuilder.softened(half + half.reversed().map { Float2(-$0.x, $0.y) }, radius: 0.016), grey)
        /// `y` as measured, from the middle of the upper panel.
        func at(_ y: Float) -> Float { (y + 203) / 1_000 }
        let rim = Bezel(width: 0.004, height: 0.006)
        c.mount(.accelerometerKorea([(-5, -128), (0, -5), (12, 290)], numbers: [-4, -2, 0, 2, 4, 6, 8, 10], limits: (-3, 7.33)), on: sub, -0.296, at(-172), rim)
        c.mount(.clockUS(), on: sub, -0.056, at(-140), rim)
        c.mount(.gaugeUS("HYD", unit: "PSI", [(0, 210), (2_000, 510)], every: 100, numbers: [0, 500, 1_000, 1_500, 2_000], good: 900...1_100) { $0.rpmShare > 0.2 ? 1_000 : 0 }, on: sub, -0.056, at(-204), rim)
        c.mount(.fuelQuantityKorea([(0, 200), (240, 520)], every: 10, numbers: [0, 40, 80, 120, 160, 200, 240], unit: "U.S. GAL", inches: 1.95, low: 40) { min($0.fuelMass.pounds / 6.5, 207) }, on: sub, 0.090, at(-146), rim)
        c.mount(.fuelUsedKorea(full: 425), on: sub, 0.062, at(-220), Bezel(width: 0.0035, height: 0.005, screws: 0))
        c.mount(.gaugeUS("OIL", unit: "PSI", [(0, 210), (100, 510)], every: 5, numbers: [0, 20, 40, 60, 80, 100], good: 20...50) { $0.oilPressure / 5.4e5 * 40 }, on: sub, 0.328, at(-150), rim)

        c.lamp(sub, 0.140, at(-128), 0xE02A18, caption: "FUEL\nLOW", capSize: 0.0024) { $0.fuelMass.pounds / 6.5 < 80 }
        c.guarded(sub, 0.204, at(-150), "JATO")
        for x: Float in [0.176, 0.232] { c.lamp(sub, x, at(-150), 0xE02A18, caption: x < 0.2 ? "ARMED" : "READY", capSize: 0.0022) { _ in false } }
        c.lamp(sub, 0, at(-240), 0x37C84A, caption: "ELEV TRIM\nNEUTRAL", capSize: 0.0024) { $0.isOnWheels }
        c.handle(sub, 0.006, at(-140), width: 0.046, length: 0.032, box, caption: "PARKING BRAKE")
        c.toggles(sub, -0.252, at(-150), apart: 0.026, ["GEN", "BATT", "INVERT", "PITOT", "FUEL P"])
        c.toggles(sub, -0.236, at(-190), apart: 0.026, ["START", "IGN"])
        c.toggles(sub, 0.262, at(-134), apart: 0.024, ["WING", "TIP"])
        c.toggles(sub, 0.262, at(-178), apart: 0.024, ["LE", "FUS"])
        c.label("FUEL TANKS", sub, 0.274, at(-118), size: 0.0030)
        c.label("FUEL USED", sub, 0.062, at(-196), size: 0.0026)

        // The pedestal: bearings to a beacon.
        let pedestal = c.box(.facing(0, -0.850, -0.700, tilt: 10), 0.170, 0.300, 0.060, corner: 0.012, Finish(.paint, 0x5E6838, gloss: 0.22, wear: 0.7))
        let radio = c.box(pedestal.moved(0, 0.050), 0.148, 0.150, 0.014, corner: 0.006, box)
        c.label("RADIO COMPASS  AN/ARN-6", radio, 0, 0.066, size: 0.0036)
        let tuning = Dial.tuningKorea()
        c.mount(tuning, on: radio, -0.030, 0.022, Bezel(width: 0.004, height: 0.005, screws: 0))
        c.wheel(radio, 0.040, 0.024, radius: 0.019, box, caption: "TUNE")
        c.knob(radio, -0.046, -0.044, radius: 0.0105, at: -30, caption: "BAND", marks: 4)
        c.knob(radio, 0.0, -0.044, radius: 0.0105, at: 40, caption: "FUNCTION", marks: 4)
        c.knob(radio, 0.046, -0.044, radius: 0.0105, at: 10, caption: "AUDIO", marks: 5)
        // The loop that throws off the hood, and its fellow for the tanks at the tips.
        c.yellowLoop(Float3(-0.166, -0.622, -0.610), caption: "TIP TANKS")
        c.yellowLoop(Float3(0.166, -0.622, -0.610), caption: "CANOPY")
    }

    // MARK: The sides

    private static func leftSideF80(_ c: inout CockpitBuilder, _ black: Finish, _ box: Finish) {
        let cable = Finish(.rubber, 0x1A1B1B, gloss: 0.2, wear: 0), tubes = Finish(.paint, 0x747D45, gloss: 0.3, wear: 0.4)
        let top = c.console(-1, inner: 0.235, outer: 0.408, top: -0.600, bottom: -1.00, from: -0.50, to: 0.34, black)
        let quadrant = c.wall(-1, -0.505, -0.240, off: 0.014)
        c.quadrant(quadrant, width: 0.220, height: 0.160, box, sweep: 56, [
            (.disc, 0.000, 0.080, .bakelite, "", { _ in 0.35 }),
        ])
        c.label("CLOSED     IDLE                 OPEN", quadrant.moved(0, 0, 0.0635), 0, 0.054, size: 0.0036)
        c.label("FRICTION", quadrant.moved(0, 0, 0.0635), 0, 0.030, size: 0.0030)
        c.twistGrip(quadrant.moved(0, -0.052, 0.0205), reach: 0.142, inboard: 0.060, sweep: 56, Finish(.rubber, 0x17181A, gloss: 0.3, wear: 0)) { $0.throttleLever }
        // Flaps beside the throttle.
        let flaps = c.box(top.moved(0.040, 0.165), 0.060, 0.100, 0.014, box)
        c.label("FLAPS", flaps, 0, 0.043, size: 0.0038)
        c.label("UP", flaps, 0.020, 0.024, size: 0.0030)
        c.label("DOWN", flaps, 0.018, -0.026, size: 0.0030)
        c.lever(flaps, -0.004, 0, length: 0.040, along: 0, knob: .flap, size: 0.012, box) { 24 - $0.flapLever * 48 }
        // A red cylinder lets go of everything under the wings.
        let stores = top.moved(0.052, 0.050)
        c.turned(stores, [(0.017, 0), (0.017, 0.006), (0.009, 0.010), (0.009, 0.026)], sides: 24, box)
        c.turned(stores.moved(0, 0, 0.026), [(0.001, 0), (0.0165, 0), (0.0175, 0.004), (0.0175, 0.050), (0.0155, 0.054), (0.001, 0.055)], sides: 28, .red)
        c.label("SALVO\nSTORES", top, 0.050, 0.016, size: 0.0032)

        // Wheels, low and well forward, and behind them the boost of the ailerons.
        let gear = c.plate(.facing(-0.332, -0.606, -0.556, tilt: 42, turn: 18), CockpitBuilder.rectangle(0.140, 0.150, corner: 0.014), black)
        c.label("LANDING GEAR", gear, 0, 0.064, size: 0.0040)
        let slot = c.box(gear.moved(-0.016, 0.002), 0.026, 0.096, 0.005, box)
        c.label("UP", gear, 0.016, 0.040, size: 0.0040)
        c.label("DOWN", gear, 0.018, -0.040, size: 0.0040)
        c.lever(slot, 0, 0, length: 0.085, knob: .wheel, size: 0.020, box) { 30 - $0.gearLever * 60 }
        c.button(gear, 0.048, 0.006, radius: 0.0065, caption: "RELEASE", .red)
        let boost = c.plate(c.wall(-1, -0.450, -0.400, off: 0.012), CockpitBuilder.rectangle(0.080, 0.105, corner: 0.010), black)
        c.label("AILERON BOOST", boost, 0, 0.043, size: 0.0034)
        c.label("ON", boost, 0.026, 0.028, size: 0.0032)
        c.label("OFF", boost, 0.026, -0.034, size: 0.0032)
        c.lever(boost, 0, 0, length: 0.060, knob: .ball, size: 0.0105, .red) { _ in 26 }
        let cabin = c.plate(c.wall(-1, -0.400, -0.060, off: 0.010), CockpitBuilder.rectangle(0.150, 0.080, corner: 0.010), black)
        c.label("COCKPIT PRESSURE", cabin, 0, 0.032, size: 0.0034)
        c.lever(cabin, -0.044, -0.004, length: 0.046, knob: .bar, size: 0.007, .aluminium) { _ in -20 }
        c.knob(cabin, 0.004, 0.002, radius: 0.012, at: 40, caption: "HOT - COLD", marks: 5)
        c.knob(cabin, 0.046, 0.002, radius: 0.012, at: -60, caption: "DEFROST", marks: 5)

        // Along the console: trim, oxygen, air for the suit.
        let trim = c.box(top.moved(-0.030, 0.060), 0.092, 0.110, 0.016, box)
        c.wheel(trim, 0, 0.010, radius: 0.030, .bakelite, caption: "RUDDER TRIM")
        let tanks = c.box(top.moved(0.004, -0.075), 0.150, 0.125, 0.018, box)
        c.label("FUEL SELECTOR", tanks, 0, 0.054, size: 0.0036)
        c.knob(tanks, -0.034, 0.010, radius: 0.020, at: 90, caption: "OFF  FUS  ALL", capSize: 0.0028, marks: 4)
        c.guarded(tanks, 0.028, 0.020, "EMERG\nPUMP")
        c.guarded(tanks, 0.056, 0.020, "TIP\nDUMP")
        c.lamp(tanks, 0.040, -0.034, 0xE8A020, caption: "I-16 PUMP", capSize: 0.0024) { $0.isDamaged }
        let oxygen = c.box(top.moved(0.004, -0.225), 0.150, 0.130, 0.030, Finish(.paint, 0x5F6C3C, gloss: 0.3, wear: 0.7))
        c.label("OXYGEN REGULATOR  D-2", oxygen, 0, 0.056, size: 0.0036, ink: Ink.cream)
        c.turned(oxygen.moved(-0.030, 0.006), [(0.033, 0), (0.033, 0.010), (0.028, 0.014), (0.001, 0.015)], sides: 32, box)
        c.lever(oxygen, 0.034, 0.020, length: 0.036, along: 90, knob: .bar, size: 0.006, .red) { _ in -30 }
        c.lever(oxygen, 0.034, -0.026, length: 0.036, along: 90, knob: .bar, size: 0.006, .aluminium) { _ in 24 }
        c.hose([oxygen.point(-0.030, -0.045, 0.002), oxygen.point(0.010, -0.075, 0.050), Float3(-0.225, -0.520, 0.12), Float3(-0.190, -0.460, 0.04), Float3(-0.165, -0.430, 0.09)], rings: 120, Finish(.rubber, 0x66735A, gloss: 0.16, wear: 0))

        c.pipes(-1, [-0.262], from: -0.62, to: 0.42, radius: 0.0070, tubes)
        c.pipes(-1, [-0.284, -0.297], from: -0.90, to: 0.42, radius: 0.0042, cable)
        c.pipes(-1, [-0.555], from: -0.50, to: 0.42, radius: 0.0055, .aluminium)
        c.placard(c.wall(-1, -0.345, -0.300, off: 0.003), 0, 0, 0.115, 0.046) { p in
            p.fill(0x121314)
            p.text("CAUTION", Float2(0, 0.0155), size: 0.0048, Ink.yellow)
            for (i, row) in ["OPEN THROTTLE SLOWLY BELOW 60 % R.P.M.", "DO NOT EXCEED MACH 0.80", "KEEP TIP TANKS EVEN"].enumerated() { p.text(row, Float2(0, 0.0055 - Float(i) * 0.0082), size: 0.0034, Ink.cream) }
        }
        c.pocket(c.wall(-1, -0.420, 0.200), 0.200, 0.140)
        c.panelLamp(Float3(-0.340, -0.222, -0.520), toward: Float3(0.34, -0.34, -0.30))
    }

    private static func rightSideF80(_ c: inout CockpitBuilder, _ black: Finish, _ box: Finish) {
        let cable = Finish(.rubber, 0x1A1B1B, gloss: 0.2, wear: 0), tubes = Finish(.paint, 0x747D45, gloss: 0.3, wear: 0.4)
        let top = c.console(1, inner: 0.235, outer: 0.408, top: -0.600, bottom: -1.00, from: -0.50, to: 0.34, black)
        // Under the right foot of the hoop: the motor of the hood.
        let hood = c.plate(c.wall(1, -0.320, -0.440, off: 0.012), CockpitBuilder.rectangle(0.090, 0.074, corner: 0.010), black)
        c.label("CANOPY", hood, 0, 0.028, size: 0.0040)
        c.toggle(hood, -0.020, 0.002, "CLOSE", above: "OPEN", size: 1.2)
        c.toggle(hood, 0.020, 0.002, "LDG LT", above: "EXT", size: 1.2)
        // Two rows of breakers and one of switches, one plate behind the other along the wall.
        let fuses = c.plate(c.wall(1, -0.440, -0.330, off: 0.012), CockpitBuilder.rectangle(0.250, 0.128, corner: 0.010), thick: 0.010, black)
        c.label("CIRCUIT BREAKERS", fuses, 0, 0.056, size: 0.0040)
        c.breakers(fuses, -0.110, 0.036, columns: 11, rows: 4, apart: Float2(0.022, 0.026), names: ["RADIO", "COMP", "IFF", "TRIM", "GEAR", "FLAP", "SIGHT", "GUNS", "BOMB", "LTS", "HEAT"])
        let lights = c.plate(c.wall(1, -0.430, -0.080, off: 0.012), CockpitBuilder.rectangle(0.210, 0.120, corner: 0.010), thick: 0.010, black)
        c.label("LIGHTS", lights, 0, 0.050, size: 0.0040)
        c.toggles(lights, -0.080, 0.024, apart: 0.032, ["POSITION", "TAIL", "TAXI", "LANDING", "FUSEL", "CODE"])
        for (i, name) in ["PANEL", "CONSOLE", "ULTRAVIOLET", "RED"].enumerated() { c.knob(lights, -0.072 + Float(i) * 0.048, -0.022, radius: 0.0125, at: [40, -20, 70, -60][i], caption: name, marks: 6) }

        // At the front of the console, turned to the pilot: the height in the cabin, volts and load.
        let front = c.plate(.facing(0.332, -0.606, -0.556, tilt: 42, turn: -18), CockpitBuilder.rectangle(0.140, 0.150, corner: 0.014), black)
        let rim = Bezel(width: 0.004, height: 0.006)
        c.mount(.cabinAltimeterKorea(), on: front, -0.032, 0.038, rim)
        c.mount(.gaugeUS("VOLTS", unit: "D.C.", [(0, -120), (30, 120)], every: 1, numbers: [0, 10, 20, 30], good: 26...29) { $0.rpmShare > 0.25 ? 28 : 23.5 }, on: front, 0.030, 0.038, rim)
        c.mount(.loadmeterKorea(), on: front, -0.032, -0.030, rim)
        c.knob(front, 0.032, -0.026, radius: 0.014, at: 30, caption: "RHEOSTAT", marks: 6)
        // Radios, one after the other.
        c.radioBox(top.moved(-0.006, 0.170), 0.150, 0.150, 0.040, "COMMAND SET  AN/ARC-3", channels: 8, at: 65, switches: ["T/R", "GUARD", "TONE", "ADF"], box)
        let iff = c.box(top.moved(-0.006, 0.014), 0.150, 0.130, 0.034, black)
        c.label("IFF  AN/APX-6", iff, 0, 0.055, size: 0.0040)
        c.knob(iff, -0.038, 0.014, radius: 0.017, at: -60, caption: "MASTER", marks: 5)
        c.toggles(iff, 0.012, 0.024, apart: 0.026, ["MODE 2", "MODE 3"])
        c.guarded(iff, 0.030, -0.030, "DESTRUCT")
        c.lamp(iff, -0.004, -0.032, 0xE8A020, caption: "REPLY") { $0.isHunted }
        let map = c.box(top.moved(-0.006, -0.160), 0.150, 0.190, 0.026, Finish(.paint, 0x5F6C3C, gloss: 0.24, wear: 0.7))
        c.label("MAP CASE", map, 0, 0.078, size: 0.0046, ink: Ink.cream)
        c.box(map.moved(0, -0.070), 0.034, 0.012, 0.006, .steel)
        c.painted(map.moved(-0.004, 0.006, 0.0004), CockpitBuilder.rectangle(0.112, 0.112, corner: 0.002), 0xD2CBB2, gloss: 0.08)
        c.placard(map, -0.004, 0.006, 0.108, 0.108) { p in
            p.fill(0xD6D0B8)
            p.text("RADIO FACILITIES", Float2(0, 0.044), size: 0.0052, 0x20303C)
            for i in 0..<11 {
                let y = 0.034 - Float(i) * 0.0076
                p.line(Float2(-0.048, y - 0.0036), Float2(0.048, y - 0.0036), width: 0.0003, 0x7C7A6A)
                p.row("STN \(["A", "B", "C", "D", "E", "F", "G", "H", "J", "K", "L"][i])", -0.047, y, size: 0.0036, 0x282828)
                p.text("\(210 + i * 17)", Float2(0.004, y), size: 0.0036, 0x282828)
                p.text("CH \(["A", "B", "C", "D"][i % 4])", Float2(0.036, y), size: 0.0036, 0x282828)
            }
        }
        c.pipes(1, [-0.262], from: -0.62, to: 0.42, radius: 0.0070, tubes)
        c.pipes(1, [-0.284, -0.297, -0.310], from: -0.38, to: 0.42, radius: 0.0042, cable)
        c.pipes(1, [-0.555], from: -0.50, to: 0.42, radius: 0.0055, .aluminium)
        // The crank for the hood when there is no current.
        let crank = c.wall(1, -0.360, 0.130, off: 0.010)
        c.turned(crank, [(0.024, 0), (0.024, 0.008), (0.010, 0.012), (0.010, 0.026), (0.0001, 0.027)], sides: 28, .steel)
        c.strap([crank.point(0, 0, 0.022), crank.point(0.052, 0.044, 0.026)], normal: crank.out, width: 0.014, thick: 0.005, bends: false, .steel)
        c.turned(crank.moved(0.052, 0.044, 0.028), [(0.001, 0), (0.0095, 0), (0.0110, 0.012), (0.0100, 0.040), (0.0001, 0.043)], sides: 20, .bakelite)
        c.label("HAND CRANK", crank, 0, -0.036, size: 0.0034)
        c.panelLamp(Float3(0.340, -0.222, -0.520), toward: Float3(-0.34, -0.34, -0.30))
        c.tube([Float3(0.300, -0.580, 0.26), Float3(0.262, -0.540, 0.17), Float3(0.236, -0.560, 0.06), Float3(0.215, -0.52, 0.01), Float3(0.195, -0.43, 0.06)], radius: 0.0105, sides: 14, bends: true, Finish(.rubber, 0x33352F, gloss: 0.16, wear: 0))
    }

    /// The round green plate that shields the pilot's head, and the deck under the tail of the bubble.
    private static func behindF80(_ c: inout CockpitBuilder, _ green: Finish, _ box: Finish) {
        let plate = Place.behind(0, -0.36, 0.330, tilt: 11)
        let armour = [Float2(-0.140, -0.24), Float2(0.140, -0.24), Float2(0.140, 0.25)] + (1..<16).map { i -> Float2 in
            let a = Float.pi * Float(i) / 16
            return Float2(cos(a) * 0.140, 0.25 + sin(a) * 0.140)
        } + [Float2(-0.140, 0.25)]
        c.slab(plate, armour, height: 0.012, round: 0.003, green.dyed(0x7C8344))
        c.slab(plate.moved(0, 0, 0.012), armour.map { $0 * Float2(0.86, 0.93) }, height: 0.003, round: 0.002, green.dyed(0x747B40))
        for side: Float in [-1, 1] {
            for y: Float in [-0.10, 0.06, 0.22] { c.screw(plate.moved(0, 0, 0.0125), side * 0.130, y, size: 0.009, .steel) }
            c.screw(plate.moved(0, 0, 0.0125), side * 0.092, 0.345, size: 0.009, .steel)
        }
        c.placard(plate.moved(0, 0, 0.015), 0.062, 0.300, 0.050, 0.024) { p in
            p.fill(0xB3241B)
            p.text("ARMOR PLATE", Float2(0, 0.0045), size: 0.0040, 0xF2EEE0)
            p.text("DO NOT DRILL", Float2(0, -0.0050), size: 0.0034, 0xF2EEE0)
        }
        let deck = Place.flat(0, -0.208, 0.88)
        c.slab(deck, CockpitBuilder.softened([Float2(-0.338, 0.44), Float2(-0.330, 0.20), Float2(-0.262, -0.02), Float2(-0.165, -0.30), Float2(-0.06, -0.49), Float2(0.06, -0.49), Float2(0.165, -0.30), Float2(0.262, -0.02), Float2(0.330, 0.20), Float2(0.338, 0.44)], radius: 0.03), height: 0.008, green.dyed(0x596337))
        c.box(deck.moved(0, 0.16, 0.008), 0.250, 0.230, 0.075, corner: 0.010, round: 0.004, box)
        c.label("AN/ARC-3", deck.moved(0, 0.16, 0.083), 0, 0.06, size: 0.0100)
        for x: Float in [-0.085, 0.085] { c.strap([deck.point(x, 0.29, 0.008), deck.point(x, 0.275, 0.086), deck.point(x, 0.045, 0.086), deck.point(x, 0.030, 0.008)], normal: Float3(0, 1, 0), width: 0.018, .steel) }
        c.box(deck.moved(0, -0.13, 0.008), 0.120, 0.200, 0.045, corner: 0.040, round: 0.012, Finish(.paint, 0x202122, gloss: 0.4, wear: 0.2))
        for side: Float in [-1, 1] {
            c.tube([deck.point(side * 0.262, 0.42, -0.010), deck.point(side * 0.26, 0.39, 0.012), deck.point(side * 0.24, 0.10, 0.014), deck.point(side * 0.10, -0.26, 0.014)], radius: 0.006, bends: true, .rubber)
            // Struts that hold the plate.
            c.tube([plate.point(side * 0.10, 0.20, -0.004), deck.point(-side * 0.18, 0.20, 0.004)], radius: 0.010, green.dyed(0x5B6637))
        }
        c.slab(.behind(0, -0.46, 0.440, tilt: 4), CockpitBuilder.rectangle(0.62, 0.50, corner: 0.05), height: 0.006, green)
    }
}
