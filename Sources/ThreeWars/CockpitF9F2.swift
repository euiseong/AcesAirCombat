import Foundation
import simd

/// Grumman F9F-2 Panther, 1951. Everything black that the pilot looks at, everything behind it green; a horseshoe of
/// armoured glass, a broad hoop, a low hood. `x` and `y` in millimetres are from the middle of the panel, as its
/// instruments were measured.
extension Cockpits {
    static func f9f2(_ c: inout CockpitBuilder) {
        let green = Finish(.paint, 0x6C7E48, gloss: 0.24, wear: 0.55)
        let black = Finish(.crackle, 0x19191B, gloss: 0.20, wear: 0.45)
        let box = Finish(.paint, 0x1A1B1D, gloss: 0.34, wear: 0.60)
        c.night = .red
        c.lamps = [Float3(-0.29, -0.20, -0.36), Float3(0.29, -0.20, -0.36), Float3(0, -0.26, -0.40)]

        // MARK: The room
        c.walls([
            (-1.02, [(0.210, -0.345), (0.270, -0.44), (0.285, -0.62), (0.27, -0.84), (0.22, -0.98)]),
            (-0.76, [(0.305, -0.290), (0.365, -0.41), (0.392, -0.60), (0.37, -0.84), (0.30, -0.98)]),
            (-0.48, [(0.352, -0.212), (0.396, -0.38), (0.412, -0.59), (0.38, -0.84), (0.31, -0.98)]),
            (-0.18, [(0.360, -0.198), (0.402, -0.37), (0.416, -0.59), (0.38, -0.84), (0.31, -0.98)]),
            (0.12, [(0.358, -0.196), (0.400, -0.37), (0.414, -0.59), (0.38, -0.84), (0.31, -0.98)]),
            (0.44, [(0.342, -0.196), (0.382, -0.37), (0.394, -0.59), (0.36, -0.84), (0.30, -0.98)]),
        ], box.dyed(0x202224), frames: box.dyed(0x26282A), stringers: [1], rivetedTo: -0.50, ends: green)
        c.floor(-0.97, [(-1.00, 0.30), (0.43, 0.36)], Finish(.paint, 0x66783F, gloss: 0.24, wear: 0.95))
        windscreenF9F(&c, black, green)
        c.k14Jet(ahead: 0.50, foot: 0.100, drum: true)
        besideSightF9F(&c, box)

        panelF9F(&c, black, green, box)
        leftSideF9F(&c, black, box)
        rightSideF9F(&c, black, green, box)

        // MARK: Hands, feet, seat
        c.navyStick(foot: Float3(0, -0.96, -0.30), hand: Float3(0, -0.455, -0.36))
        c.pedals(y: -0.82, z: -0.86)
        c.ejectionSeat(y: -0.82, z: 0.14, width: 0.42, back: 0.60, lean: 13, head: Float2(0.24, 0.19), green.dyed(0x70834A), cushion: Finish(.cloth, 0x5F6148, gloss: 0.05, wear: 0),
                       headrest: Finish(.leather, 0x2C2620, gloss: 0.28, wear: 0.3), handles: [.faceCurtain])
        behindF9F(&c, green, box)
    }

    /// Flat armoured glass like a horseshoe on its feet, with the pipe that keeps it clear of ice inside; curved glass to a
    /// broad flat hoop; a hood that slides on a deep frame.
    private static func windscreenF9F(_ c: inout CockpitBuilder, _ black: Finish, _ green: Finish) {
        let dark = Finish(.paint, 0x2B2D30, gloss: 0.34, wear: 0.70), grey = Finish(.paint, 0x4B4E52, gloss: 0.36, wear: 0.85), rubber = Finish(.rubber, 0x141516, gloss: 0.2, wear: 0)
        let blue = Finish(.paint, 0x1F2A3C, gloss: 0.62, wear: 0.35)
        let length: Float = 0.572, shoulder: Float = 0.375
        let pane = Place(origin: Float3(0, -0.290, -0.960), right: Float3(1, 0, 0), up: simd_normalize(Float3(0, 0.392, 0.415)))
        /// Left foot, up and round, right foot.
        func shoe(_ off: Float, lift: Float = 0) -> [Float3] {
            (0...48).map { i in
                let u = Float(i) / 24 - 1, side: Float = u < 0 ? -1 : 1, climb = 1 - abs(u), foot: Float = 0.42
                if climb < foot {
                    let t = climb / foot
                    return pane.point(side * (0.192 - 0.014 * t * t + off), shoulder * t, lift)
                }
                let a = Float.pi / 2 * (climb - foot) / (1 - foot)
                return pane.point(side * cos(a) * (0.178 + off), shoulder + sin(a) * (length - shoulder + off), lift)
            }
        }
        let rim = shoe(0)
        c.pane(rim.reversed(), tint: 0xE2EEE6)
        c.bar(shoe(0.020), width: 0.046, depth: 0.044, dark)
        c.bolts(shoe(0.024), every: 0.040, stand: 0.0225)
        c.tube(shoe(-0.011, lift: 0.026), radius: 0.0085, sides: 12, Finish(.metal, 0x5B5E61, gloss: 0.42, wear: 0.4))
        for i in [5, 13, 20, 28, 35, 43] {       // clips of the pipe
            let a = shoe(-0.011, lift: 0.026)[i], b = shoe(0.014, lift: 0.026)[i]
            c.strap([a + pane.out * 0.010, b], normal: pane.out, width: 0.013, thick: 0.002, bends: false, .aluminium)
        }
        c.bar([rim[48] + Float3(0.03, 0, 0), rim[0] - Float3(0.03, 0, 0)], width: 0.026, depth: 0.044, dark)

        let hoop = CockpitBuilder.arch(z: -0.455, half: 0.350, sill: -0.210, top: 0.158, square: 2.2, lean: 0.018, points: 48)
        var side = CockpitBuilder.blown(shoe(0.034), hoop, bulge: 0.026, rows: 8)
        for i in side.indices {
            let out = 0.022 * sin(.pi * Float(i) / 8)
            side[i][0].x -= out
            side[i][48].x += out
        }
        c.dome(side)
        let foot = side.map { $0[48] }
        for turn: Float in [-1, 1] { c.bar(foot.map { Float3($0.x * turn, $0.y - 0.004, $0.z) }, width: 0.026, depth: 0.028, screws: 0.05, blue) }
        c.bar(hoop, width: 0.058, depth: 0.022, grey)
        for shift: Float in [-0.021, 0.021] { c.bolts(CockpitBuilder.steppedOut(hoop, shift), every: 0.040, stand: 0.0115, size: 0.0032) }
        c.coaming(
            edge: [Float3(0, -0.186, -0.560), Float3(0.10, -0.188, -0.559), Float3(0.20, -0.199, -0.553), Float3(0.285, -0.230, -0.542), Float3(0.352, -0.290, -0.530), Float3(0.394, -0.370, -0.520)],
            front: [Float3(0, -0.293, -0.955), Float3(0.190, -0.293, -0.955)] + [2, 4, 5, 6].map { foot[$0] - Float3(0, 0.006, 0) },
            roll: 0.008, drop: (0.020, 0.075), Finish(.crackle, 0x17181A, gloss: 0.08, wear: 0.1), lip: green.dyed(0x5F7143))

        let hood = [(Float(-0.418), Float(0.352), Float(0.164), Float(0.018)), (-0.28, 0.356, 0.186, 0.01), (-0.12, 0.358, 0.200, 0), (0.08, 0.356, 0.200, 0), (0.30, 0.344, 0.178, 0), (0.54, 0.314, 0.128, 0), (0.78, 0.266, 0.056, 0), (1.00, 0.196, -0.030, 0), (1.16, 0.110, -0.106, 0), (1.22, 0.012, -0.175, 0)].map { z, half, top, lean in
            CockpitBuilder.arch(z: z, half: half, sill: -0.198, top: top, square: 2.3, lean: lean, points: 48)
        }
        c.dome(hood)
        c.skin([hoop, hood[0]], rubber, side: .pilot)
        c.bar(hood[0], width: 0.030, depth: 0.020, screws: 0.12, grey)
        for side: Float in [-1, 1] {
            // The frame of the hood is as deep as a hand is broad.
            func along(_ k: Int, _ inset: Float) -> [Float3] { hood[0...8].map { Float3(($0[48 - k].x - inset) * side, $0[48 - k].y, $0[48 - k].z) } }
            let top = along(3, 0.006), low = hood[0...8].map { Float3(($0[48].x - 0.002) * side, -0.206, $0[48].z) }
            c.skin([low, zip(low, top).map { simd_mix($0, $1, Float3(repeating: 0.5)) + Float3(side * 0.003, 0, 0) }, top], grey, side: .pilot, edges: [2])
            c.tube(top, radius: 0.0065, sides: 10, grey)
            c.tube(low, radius: 0.0080, sides: 10, rubber)
            c.bolts(low.map { $0 + Float3(0, 0.020, 0) }, every: 0.070, stand: 0.0035, size: 0.0030)
            c.bar([Float3(side * 0.352, -0.222, -0.46), Float3(side * 0.360, -0.216, -0.10), Float3(side * 0.346, -0.214, 0.42)], width: 0.044, depth: 0.018, bends: true, isPlain: true, Finish(.paint, 0x5B5E61, gloss: 0.36, wear: 0.95))
            // A bent tube in the front corner, to pull the hood by.
            let bow = hood[0][side > 0 ? 41 : 7], sill = Float3(side * 0.336, -0.150, -0.290)
            c.tube([bow + Float3(-side * 0.006, 0, 0.004), bow + Float3(-side * 0.026, -0.006, 0.040), sill + Float3(-side * 0.014, 0.060, -0.004), sill], radius: 0.0075, sides: 14, bends: true, Finish(.metal, 0x6A6D70, gloss: 0.45, wear: 0.4))
        }
        // The loop aerial of the radio compass lies in the glass behind the head.
        c.tube((0...28).map { i in
            let a = 2 * Float.pi * Float(i) / 28
            return Float3(cos(a) * 0.075, 0.118 - 0.028 * (1 + sin(a)), 0.44 + sin(a) * 0.12)
        }, radius: 0.0030, sides: 8, Finish(.metal, 0x8A6A3A, gloss: 0.4, wear: 0))
    }

    /// Weapons to the left of the sight; a red lamp and the magnetic compass to the right.
    private static func besideSightF9F(_ c: inout CockpitBuilder, _ box: Finish) {
        let arms = c.box(.facing(-0.182, -0.178, -0.625, tilt: 16, turn: 10), 0.128, 0.062, 0.050, corner: 0.008, round: 0.003, box)
        c.label("ARMAMENT", arms, 0.014, 0.024, size: 0.0034)
        c.box(arms.moved(-0.046, 0.000), 0.026, 0.042, 0.002, corner: 0.003, .red)
        c.guarded(arms.moved(0, 0, 0.002), -0.046, 0.004, "", cover: box)
        c.label("MASTER", arms, -0.046, -0.026, size: 0.0026)
        c.toggles(arms, -0.018, 0.004, apart: 0.023, ["OUTBD\nGUNS", "INBD\nGUNS", "ROCKETS", "RKT\nARM"], capSize: 0.0022)
        c.tube([Float3(-0.182, -0.195, -0.645), Float3(-0.182, -0.222, -0.655)], radius: 0.012, box)

        let hood = Place.facing(0.138, -0.160, -0.600, tilt: 8, turn: -8)
        c.turned(hood.moved(0, 0, -0.030), [(0.020, 0), (0.020, 0.044), (0.0185, 0.046), (0.0165, 0.044), (0.0165, 0.030)], sides: 28, box)
        c.lamp(hood, 0, 0, radius: 0.0125, 0xE02A18) { $0.onFire || $0.isDamaged || $0.isHunted }
        c.tube([hood.point(0, -0.018, -0.020), Float3(0.140, -0.212, -0.645)], radius: 0.008, box)
        c.compassCase(.facing(0.212, -0.162, -0.592, tilt: 6, turn: -14), case: Finish(.paint, 0x5B5E61, gloss: 0.34, wear: 0.7), card: false)
        c.tube([Float3(0.216, -0.186, -0.615), Float3(0.220, -0.218, -0.635)], radius: 0.010, box)
    }

    // MARK: The panel

    private static func panelF9F(_ c: inout CockpitBuilder, _ black: Finish, _ green: Finish, _ box: Finish) {
        // The green sheet across the cockpit, the black plate with the instruments, and another in front with holes for them.
        c.slab(.facing(0, -0.560, -0.690), CockpitBuilder.softened([Float2(-0.385, -0.40), Float2(0.385, -0.40), Float2(0.392, 0.16), Float2(0.33, 0.29), Float2(0.20, 0.325), Float2(-0.20, 0.325), Float2(-0.33, 0.29), Float2(-0.392, 0.16)], radius: 0.05), height: 0.004, green.dyed(0x5F7143))
        let middle = Place.facing(0, -0.374, -0.630, tilt: 11)
        let outline = CockpitBuilder.rectangle(0.640, 0.204, corner: 0.099).map { $0 + Float2(0, -0.0135) }
        let panel = c.slab(middle, outline, height: 0.004, black.dyed(0x0F0F10))
        var holes: [(at: Float2, radius: Float)] = []
        func mount(_ dial: Dial, _ x: Float, _ y: Float) {
            c.mount(dial, on: panel, x / 1_000, y / 1_000, Bezel(width: 0.0028, height: 0.007, screws: 0))
            holes.append((Float2(x / 1_000, y / 1_000 + 0.0030), dial.radius + 0.0026))
        }
        mount(.twinGaugeKorea(("OIL", 100, 50, { $0.oilPressure / 5.4e5 * 45 }), ("FUEL", 1_000, 500, { 40 + 700 * pow($0.rpmShare, 2.4) }), unit: "PSI", inches: 1.85), -230, 38)
        mount(.tachometerUnitsKorea(), -150, 40)
        mount(.airspeedKorea([(50, 10), (100, 30), (200, 90), (300, 150), (400, 195), (500, 240), (600, 300), (650, 330)], numbers: [100, 200, 300, 400, 500, 600], caution: 220, redline: 500), -65, 40)
        mount(.attitudeKorea(inches: 2.75, seen: 17), 20, 41)
        mount(.climbUS(), 108, 38)
        // Only the tanks in the fuselage: the hand comes off its stop once those at the tips are empty.
        mount(.fuelQuantityKorea([(0, 210), (40, 510)], every: 1, numbers: [0, 5, 10, 15, 20, 25, 30, 35, 40], unit: "LBS × 100", low: 8) { min($0.fuelMass.pounds / 100, 40.98) }, 190, 36)
        mount(.clockUS(), 263, 28)
        mount(.exhaustKorea([(0, -100), (10, 100)], numbers: [0, 2, 4, 6, 8, 10], good: 3...6.8, redline: 7.2), -253, -36)
        mount(.radioAltimeterKorea(), -153, -48)
        mount(.altimeterKorea(ink: Ink.lume), -65, -52)
        mount(.ringCompassKorea(), 23, -50)
        mount(.turnAndSlipKorea(), 109, -50)
        mount(.radioCompassKorea(beacon: 244), 189, -56)
        mount(.accelerometerKorea([(-4, -118), (0, -8), (2, 55), (4, 90), (6, 135), (8, 172)], numbers: [-4, -2, 0, 2, 4, 6, 8], limits: (-3, 7.5), inches: 2.75), 268, -49)
        let front = c.pierced(panel.moved(0, 0, 0.010), outline, holes: holes, thick: 0.004, black)

        // Little lamps under domes stand between the holes and light what is behind.
        for (x, y) in [(-194, 72), (-108, 78), (-22, 80), (64, 80), (149, 77), (229, 66), (-293, 14), (-196, -6), (-108, -6), (-21, -6), (66, -6), (149, -10), (229, -8), (303, 4), (-203, -88), (-109, -96), (-20, -96), (66, -96), (149, -98), (229, -94)] {
            let at = front.moved(Float(x) / 1_000, Float(y) / 1_000 - 0.001)
            c.turned(at, [(0.0062, 0), (0.0060, 0.0020), (0.0047, 0.0046), (0.0028, 0.0064), (0.0001, 0.0070)], sides: 12, .bakelite)
        }
        c.knob(front, 0.0445, -0.0005, radius: 0.0048, at: 20)
        c.knob(front, -0.128, -0.0895, radius: 0.0052, at: -40)
        c.placard(front, -0.062, -0.1040, 0.062, 0.0125) { p in
            p.fill(0xB3241B)
            p.text("CHECK WINGS LOCKED", Float2(0, 0), size: 0.0033, 0xF2EEE0)
        }

        // The arched strip above, with lamps and cards.
        let half = [Float2(0.296, 0.088), Float2(0.296, 0.104), Float2(0.200, 0.131), Float2(0.090, 0.141)]
        let strip = c.plate(middle.moved(0, 0, 0.004), CockpitBuilder.softened(half + half.reversed().map { Float2(-$0.x, $0.y) }, radius: 0.008), screws: 0.16, green.dyed(0x5F7143))
        func lamp(_ x: Float, _ y: Float, _ ink: UInt32, _ name: String, _ isOn: @escaping (PanelReadings) -> Bool) { c.lamp(strip, x / 1_000, y / 1_000, ink, caption: name, capSize: 0.0022, isOn: isOn) }
        lamp(-224, 113, 0xE02A18, "CABIN PRESS") { $0.isDamaged && $0.altitude > 3_000 }
        lamp(-185, 114, 0xE8A020, "ALT. LOW LIM.") { $0.height < 150 && $0.gear < 0.5 }
        for (x, name) in [(Float(-132), "FIRE"), (-104, "WARNING")] { lamp(x, 120, 0xE02A18, name) { $0.onFire } }
        c.toggle(strip, -0.158, 0.118, "TEST", capSize: 0.0022)
        c.toggle(strip, -0.080, 0.121, "TEST", capSize: 0.0022)
        c.placard(strip, 0.104, 0.116, 0.074, 0.032) { p in
            p.fill(0xDCD8C4)
            p.text("COMPASS CORRECTION", Float2(0, 0.0105), size: 0.0028, 0x181818)
            for (i, row) in ["FOR     0   45   90  135  180", "STEER  1   46   89  134  181"].enumerated() { p.text(row, Float2(0, 0.0025 - Float(i) * 0.0076), size: 0.0029, 0x181818) }
        }
        c.button(strip, 0.170, 0.115, radius: 0.0060, caption: "FUEL GAUGE TEST", capSize: 0.0020, .red)
        c.turned(strip.moved(0.212, 0.110), [(0.0135, 0), (0.0135, 0.0012), (0.0001, 0.0012)], sides: 30, .red)
        c.lamp(strip.moved(0, 0, 0.0012), 0.212, 0.110, 0xE02A18) { $0.fuelMass.pounds < 900 }
        c.label("LOW FUEL\nLEVEL", strip, 0.241, 0.109, size: 0.0024)

        // The left end: wheels, and what to do before landing.
        let left = c.plate(.facing(-0.350, -0.405, -0.560, tilt: 6, turn: 34), CockpitBuilder.rectangle(0.086, 0.240, corner: 0.016), black)
        c.label("LANDING GEAR", left, 0, 0.104, size: 0.0038)
        c.placard(left, 0, 0.062, 0.068, 0.062) { p in
            p.fill(0x111213)
            p.text("BEFORE LANDING", Float2(0, 0.0245), size: 0.0040, Ink.yellow)
            for (i, row) in ["HOOK     AS NEEDED", "WHEELS    DOWN", "FLAPS     LAND", "SPEED BRAKE    OUT", "HARNESS     LOCKED", "ARMAMENT    SAFE"].enumerated() { p.row(row, -0.031, 0.0165 - Float(i) * 0.0078, size: 0.0032, Ink.cream) }
        }
        let slot = c.box(left.moved(0.002, -0.040), 0.026, 0.100, 0.004, box)
        c.label("UP", left, -0.026, 0.000, size: 0.0042)
        c.label("DOWN", left, -0.028, -0.082, size: 0.0042)
        c.lever(slot, 0, 0, length: 0.062, knob: .wheel, size: 0.019, box) { 32 - $0.gearLever * 64 }
        c.box(left.moved(0.030, -0.040, 0), 0.008, 0.070, 0.022, corner: 0.002, .red)       // the guard

        // The right end: take-off, the hook, the height in the cabin.
        let right = c.plate(.facing(0.350, -0.405, -0.560, tilt: 6, turn: -34), CockpitBuilder.rectangle(0.086, 0.240, corner: 0.016), black)
        c.placard(right, 0, 0.066, 0.068, 0.076) { p in
            p.fill(0x111213)
            p.text("BEFORE TAKE-OFF", Float2(0, 0.0315), size: 0.0040, Ink.yellow)
            for (i, row) in ["WINGS     LOCKED", "CONTROLS     FREE", "FLAPS     TAKE-OFF", "TRIM TABS     SET", "FUEL MASTER     ON", "CANOPY     AS NEEDED", "HARNESS     LOCKED", "TIP TANKS     CHECK"].enumerated() { p.row(row, -0.031, 0.0230 - Float(i) * 0.0078, size: 0.0032, Ink.cream) }
        }
        c.mount(.cabinAltimeterKorea(), on: right, 0, -0.006, Bezel(width: 0.004, height: 0.006))
        c.tube([right.point(0, -0.070, 0), right.point(0, -0.070, 0.052)], radius: 0.006, .steel)
        c.box(right.moved(0, -0.070, 0.050), 0.052, 0.018, 0.012, corner: 0.006, round: 0.003, Finish(.paint, 0xD9D4C4, gloss: 0.4, wear: 0.4))
        c.label("ARRESTING HOOK", right, 0, -0.096, size: 0.0034)

        // Under the panel, the box of the radio altimeter and the pedestal.
        let radar = c.box(.facing(0, -0.560, -0.660, tilt: 18), 0.250, 0.090, 0.030, corner: 0.010, box)
        c.toggles(radar, -0.098, 0.018, apart: 0.028, ["RAD ALT", "ENGINE\nMASTER", "FUEL\nMASTER", "GEN"])
        c.guarded(radar, 0.026, 0.018, "JETTISON\nTIPS")
        c.toggles(radar, 0.062, 0.018, apart: 0.028, ["START", "PITOT", "HOOK LT"])
        c.box(.facing(0, -0.800, -0.690, tilt: 8), 0.150, 0.360, 0.050, corner: 0.012, green)
    }

    // MARK: The sides

    private static func leftSideF9F(_ c: inout CockpitBuilder, _ black: Finish, _ box: Finish) {
        let cable = Finish(.rubber, 0x18191A, gloss: 0.2, wear: 0), orange = Finish(.paint, 0xE89A1C, gloss: 0.5, wear: 0.1), pale = Finish(.paint, 0xC9C6B6, gloss: 0.4, wear: 0.3)
        let top = c.console(-1, inner: 0.232, outer: 0.408, top: -0.585, bottom: -0.96, from: -0.50, to: 0.34, black)
        // Wheels, flaps and wings on one round dial, right behind the lever of the wheels.
        let slope = c.plate(.facing(-0.318, -0.552, -0.515, tilt: 40, turn: 14), CockpitBuilder.rectangle(0.168, 0.110, corner: 0.014), black)
        c.mount(.wheelsAndFlapsKorea(), on: slope, 0.036, 0.002)
        c.toggle(slope, -0.054, 0.022, "LDG LT", above: "ON")
        c.toggle(slope, -0.024, 0.022, "TAXI LT", above: "ON")
        c.button(slope, -0.040, -0.022, radius: 0.0070, caption: "HORN SILENCE", .bakelite)

        // A half-moon with the tall ribbed grip of the throttle beside it.
        let moon = c.wall(-1, -0.520, -0.345, off: 0.012)
        c.quadrant(moon, width: 0.190, height: 0.140, box, sweep: 58, [
            (.ball, 0.000, 0.066, box, "", { _ in 0.30 }),
        ])
        c.label("OFF    IDLE            FULL", moon.moved(0, 0, 0.0635), 0, 0.046, size: 0.0034)
        c.label("FRICTION", moon.moved(0, 0, 0.0635), 0, 0.026, size: 0.0028)
        c.twistGrip(moon.moved(0, -0.045, 0.0205), reach: 0.128, inboard: 0.052, radius: 0.0200, height: 0.112, ribs: 13, sweep: 58, Finish(.rubber, 0x1E2630, gloss: 0.34, wear: 0)) { $0.throttleLever }
        c.guarded(c.box(top.moved(-0.046, -0.010), 0.050, 0.070, 0.016, box), 0, 0.012, "EMERG\nFUEL")

        // Flaps: a flat black paddle, and the ball of the speed brakes at the inner edge.
        let flaps = c.box(top.moved(0.036, 0.030), 0.092, 0.120, 0.014, box)
        c.label("FLAPS", flaps, -0.018, 0.052, size: 0.0036)
        for (y, name) in [(Float(0.034), "UP"), (0.000, "T.O."), (-0.034, "LAND")] { c.label(name, flaps, -0.036, y, size: 0.0030) }
        c.lever(flaps, -0.012, 0, length: 0.058, along: 0, knob: .flap, size: 0.014, box) { 34 - $0.flapLever * 68 }
        c.lever(flaps, 0.030, 0.004, length: 0.050, along: 0, knob: .ball, size: 0.0130, orange) { _ in 14 }
        c.label("SPEED\nBRAKE", flaps, 0.030, -0.040, size: 0.0028)

        // Trim: two knobs, and half of a big pale wheel that stands out of the console.
        let trim = c.box(top.moved(0.000, -0.096), 0.160, 0.112, 0.014, black)
        c.knob(trim, -0.048, 0.022, radius: 0.0165, at: 15, caption: "AILERON", marks: 7)
        c.knob(trim, -0.048, -0.028, radius: 0.0165, at: -10, caption: "RUDDER", marks: 7)
        let wheel = Place.wall(-1, -0.306, trim.origin.y - 0.004, trim.origin.z)
        c.turned(wheel, [(0.001, 0), (0.049, 0), (0.053, 0.003)] + (0..<5).flatMap { i -> [(Float, Float)] in [(0.0555, 0.004 + Float(i) * 0.004), (0.0540, 0.006 + Float(i) * 0.004)] } + [(0.053, 0.025), (0.049, 0.028), (0.001, 0.028)], sides: 48, pale)
        c.label("NOSE DN", trim, 0.052, 0.040, size: 0.0030)
        c.label("ELEVATOR", trim, 0.052, 0.0, size: 0.0030)
        c.label("NOSE UP", trim, 0.052, -0.040, size: 0.0030)

        c.radioBox(top.moved(0, -0.212), 0.160, 0.105, 0.030, "VHF  AN/ARC-1", channels: 9, at: -35, switches: ["GUARD", "BOTH", "MAIN"], box)
        let oxygen = c.box(top.moved(0, -0.335), 0.160, 0.130, 0.028, box)
        c.label("OXYGEN", oxygen, 0, 0.054, size: 0.0038)
        c.mount(.oxygenBlinkerUS(), on: oxygen, -0.042, 0.010, Bezel(width: 0.004, height: 0.006, screws: 0))
        c.mount(.gaugeUS("OXYGEN", unit: "PSI", [(0, -135), (2_000, 135)], every: 200, numbers: [0, 500, 1_000, 1_500, 2_000], redline: 300) { _ in 1_620 }, on: oxygen, 0.018, 0.010, Bezel(width: 0.004, height: 0.006, screws: 0))
        c.lever(oxygen, 0.060, 0.010, length: 0.032, along: 0, knob: .bar, size: 0.006, .red) { _ in 24 }
        // A yellow T, the brakes without hydraulics.
        let brake = Place.facing(-0.222, -0.560, -0.080, tilt: 40)
        c.tube([brake.point(0, 0, -0.050), brake.point(0, 0, 0.018)], radius: 0.006, .steel)
        c.tube([brake.point(-0.036, 0, 0.022), brake.point(0.036, 0, 0.022)], radius: 0.0090, sides: 16, Finish(.paint, 0xE3A21A, gloss: 0.4, wear: 0.3))
        c.label("EMERG BRAKE", Place.wall(-1, -0.2315, -0.612, -0.080), 0, 0, size: 0.0040)

        // Two forked handles for the hood on the wall: red blows it off, white slides it.
        for (z, name, shaft, knob) in [(Float(-0.405), "CANOPY\nEMERG", Finish.red, Finish.red), (-0.320, "CANOPY\nNORMAL", Finish.steel, Finish(.paint, 0xD9D9D6, gloss: 0.5, wear: 0.1))] {
            let foot = c.wall(-1, -0.375, z, off: 0.008)
            c.box(foot.moved(0, 0, -0.004), 0.044, 0.060, 0.010, corner: 0.010, black)
            c.tube([foot.point(0, -0.016, 0.004), foot.point(0, 0.006, 0.030), foot.point(0, 0.030, 0.040)], radius: 0.0065, bends: true, shaft)
            c.tube([foot.point(-0.017, 0.072, 0.046), foot.point(-0.017, 0.044, 0.042), foot.point(0, 0.028, 0.040), foot.point(0.017, 0.044, 0.042), foot.point(0.017, 0.072, 0.046)], radius: 0.0058, bends: true, shaft)
            for x: Float in [-0.017, 0.017] { c.turned(Place(origin: foot.point(x, 0.068, 0.046), right: foot.out, up: foot.right), [(0.001, 0), (0.0075, 0.001), (0.0098, 0.007), (0.0085, 0.014), (0.0045, 0.018), (0.0001, 0.0185)], sides: 18, knob) }
            c.label(name, foot, 0, -0.042, size: 0.0034)
        }

        c.pipes(-1, [-0.262, -0.276], from: -0.60, to: 0.42, radius: 0.0050, cable)
        c.pipes(-1, [-0.300], from: -0.28, to: 0.42, radius: 0.0080, Finish(.paint, 0x2B2D30, gloss: 0.3, wear: 0.5))
        c.placard(c.wall(-1, -0.428, -0.120, off: 0.003), 0, 0, 0.120, 0.056) { p in
            p.fill(0x111213)
            p.text("AIRSPEED LIMITS  KNOTS", Float2(0, 0.020), size: 0.0040, Ink.yellow)
            for (i, row) in ["FLAPS OR WHEELS DOWN            220", "CANOPY OPEN                            220", "TIP TANKS FULL                         450", "MACH                                        0.83"].enumerated() { p.row(row, -0.052, 0.0095 - Float(i) * 0.0086, size: 0.0034, Ink.cream) }
        }
        c.pocket(c.wall(-1, -0.430, 0.200), 0.190, 0.120, Finish(.cloth, 0x55583F, gloss: 0.05, wear: 0))
        c.panelLamp(Float3(-0.338, -0.232, -0.430), toward: Float3(0.30, -0.40, -0.45))
    }

    private static func rightSideF9F(_ c: inout CockpitBuilder, _ black: Finish, _ green: Finish, _ box: Finish) {
        let cable = Finish(.rubber, 0x18191A, gloss: 0.2, wear: 0)
        let top = c.console(1, inner: 0.232, outer: 0.408, top: -0.585, bottom: -0.96, from: -0.50, to: 0.34, black)
        // Breakers close together on the front of the wall, and a second lot under them.
        let fuses = c.plate(c.wall(1, -0.390, -0.300, off: 0.010), CockpitBuilder.rectangle(0.290, 0.140, corner: 0.010), thick: 0.010, black)
        c.label("CIRCUIT BREAKERS", fuses, 0, 0.062, size: 0.0040)
        c.breakers(fuses, -0.130, 0.044, columns: 14, rows: 5, apart: Float2(0.020, 0.0225), names: ["RAD", "IFF", "ADF", "ALT", "TRIM", "GEAR", "FLAP", "HOOK", "SIGHT", "GUNS", "RKT", "BOMB", "LTS", "HEAT"])
        // At the front of the console the switches of the lights and the current.
        let electric = c.plate(.facing(0.318, -0.552, -0.515, tilt: 40, turn: -14), CockpitBuilder.rectangle(0.168, 0.110, corner: 0.014), black)
        c.label("ELECTRICAL", electric, 0, 0.044, size: 0.0036)
        c.toggles(electric, -0.060, 0.018, apart: 0.030, ["BATT", "GEN 1", "GEN 2", "INVERT", "WING LT"])
        for (i, name) in ["PANEL", "CONSOLE", "SIGHT"].enumerated() { c.knob(electric, -0.045 + Float(i) * 0.045, -0.026, radius: 0.0125, at: [50, -30, 10][i], caption: name, marks: 6) }

        let compass = c.box(top.moved(0, 0.150), 0.160, 0.140, 0.034, corner: 0.006, box)
        c.label("RADIO COMPASS  AN/ARN-6", compass, 0, 0.061, size: 0.0036)
        c.mount(.tuningKorea(), on: compass, -0.036, 0.018, Bezel(width: 0.004, height: 0.005, screws: 0))
        c.wheel(compass, 0.040, 0.022, radius: 0.020, box, caption: "TUNE")
        for (i, name) in ["BAND", "FUNCTION", "AUDIO"].enumerated() { c.knob(compass, -0.048 + Float(i) * 0.048, -0.042, radius: 0.0105, at: [-30, 40, 0][i], caption: name, marks: 4) }
        let iff = c.box(top.moved(0, 0.016), 0.160, 0.110, 0.030, black)
        c.label("IFF  AN/APX-6", iff, 0, 0.046, size: 0.0038)
        c.knob(iff, -0.044, 0.010, radius: 0.0165, at: -70, caption: "MASTER", marks: 5)
        c.guarded(iff, 0.006, 0.010, "DESTRUCT")
        c.toggles(iff, 0.036, 0.012, apart: 0.026, ["MODE 2", "MODE 3"])
        c.lamp(iff, 0.030, -0.034, 0xE8A020, caption: "") { $0.isHunted }
        // Pressure of the wheels' and of the controls' hydraulics on two little dials.
        let gauges = c.box(top.moved(0, -0.092), 0.160, 0.084, 0.026, black)
        let rim = Bezel(width: 0.004, height: 0.006)
        c.mount(.gaugeUS("HYD", unit: "PSI", [(0, 210), (3_000, 510)], every: 250, numbers: [0, 1_000, 2_000, 3_000], good: 1_350...1_650) { $0.rpmShare > 0.2 ? 1_500 : 0 }, on: gauges, -0.038, 0, rim)
        c.mount(.gaugeUS("BRAKE", unit: "PSI", [(0, 210), (2_000, 510)], every: 100, numbers: [0, 500, 1_000, 1_500, 2_000], good: 900...1_100) { _ in 1_000 }, on: gauges, 0.038, 0, rim)
        // Behind: how the wings are folded and locked.
        let wings = c.box(top.moved(0, -0.215), 0.160, 0.145, 0.024, box)
        c.label("WING FOLD", wings, 0, 0.062, size: 0.0044)
        c.lever(wings, -0.036, 0.004, length: 0.070, along: 0, knob: .bar, size: 0.012, .red) { _ in 30 }
        c.lever(wings, 0.036, 0.004, length: 0.070, along: 0, knob: .bar, size: 0.012, Finish(.paint, 0xD9D4C4, gloss: 0.4, wear: 0.3)) { _ in 30 }
        c.label("FOLD\nSPREAD", wings, -0.036, -0.050, size: 0.0032)
        c.label("LOCK\nUNLOCK", wings, 0.036, -0.050, size: 0.0032)

        c.pipes(1, [-0.262, -0.276, -0.290], from: -0.60, to: 0.42, radius: 0.0050, cable)
        c.pocket(c.wall(1, -0.430, 0.170), 0.200, 0.130, Finish(.cloth, 0x55583F, gloss: 0.05, wear: 0))
        c.panelLamp(Float3(0.338, -0.232, -0.430), toward: Float3(-0.30, -0.40, -0.45))
        c.hose([Float3(0.300, -0.560, 0.26), Float3(0.262, -0.520, 0.17), Float3(0.236, -0.545, 0.06), Float3(0.215, -0.505, 0.01), Float3(0.195, -0.415, 0.06)], rings: 120, Finish(.rubber, 0x6E7F5C, gloss: 0.16, wear: 0))
    }

    /// The spine closes in right behind the seat, so there is only a short deck under the rear of the hood.
    private static func behindF9F(_ c: inout CockpitBuilder, _ green: Finish, _ box: Finish) {
        let deck = Place.flat(0, -0.214, 0.78)
        c.slab(deck, CockpitBuilder.softened([Float2(-0.336, 0.34), Float2(-0.312, 0.20), Float2(-0.258, 0.00), Float2(-0.184, -0.22), Float2(-0.09, -0.40), Float2(0.09, -0.40), Float2(0.184, -0.22), Float2(0.258, 0.00), Float2(0.312, 0.20), Float2(0.336, 0.34)], radius: 0.03), height: 0.008, green.dyed(0x5F7143))
        // Ram that slides the hood, a box of the radio, and the hoop that the seat runs up.
        c.tube([deck.point(-0.14, 0.30, 0.026), deck.point(-0.05, -0.30, 0.026)], radius: 0.013, sides: 16, .aluminium)
        c.tube([deck.point(-0.146, 0.33, 0.026), deck.point(-0.12, 0.17, 0.026)], radius: 0.018, sides: 16, box)
        let radio = c.box(deck.moved(0.085, 0.10, 0.008), 0.190, 0.220, 0.082, corner: 0.010, round: 0.004, box)
        c.label("AN/ARN-6", radio, 0, 0.07, size: 0.0090)
        c.turned(radio.moved(0, -0.03), [(0.040, 0), (0.040, 0.010), (0.034, 0.014), (0.0001, 0.014)], sides: 32, Finish(.crackle, 0x202122, gloss: 0.2, wear: 0.5))
        c.bar(CockpitBuilder.arch(z: 0.350, half: 0.205, sill: -0.90, top: -0.040, square: 3.4, lean: 0.064, points: 28), width: 0.034, depth: 0.026, green)
        c.slab(.behind(0, -0.46, 0.436, tilt: 4), CockpitBuilder.rectangle(0.62, 0.50, corner: 0.05), height: 0.006, green)
    }
}
