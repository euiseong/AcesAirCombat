import simd

/// Republic P-47D-40, the last ones with the bubble canopy, 1944-45. Places on the panel, in mm from its middle, were
/// measured on a museum aircraft.
extension Cockpits {
    static func p47d(_ c: inout CockpitBuilder) {
        let zinc = Finish(.paint, 0x858F48, gloss: 0.26, wear: 0.40)        // yellow-green, as at the Evansville works
        let black = Finish(.crackle, 0x1E1F21, gloss: 0.24, wear: 0.45)
        let box = Finish(.paint, 0x1C1C1E, gloss: 0.32, wear: 0.50)
        let olive = Finish(.paint, 0x4B4A33, gloss: 0.12, wear: 0.35)
        c.lamps = [Float3(-0.36, -0.20, -0.52), Float3(0.36, -0.20, -0.52)]

        // MARK: The room, nearly a metre wide at the elbows
        c.walls([
            (-1.10, [(0.300, -0.265), (0.360, -0.40), (0.375, -0.62), (0.34, -0.88), (0.27, -1.08)]),
            (-0.76, [(0.372, -0.226), (0.425, -0.40), (0.445, -0.62), (0.41, -0.90), (0.33, -1.08)]),
            (-0.44, [(0.392, -0.195), (0.450, -0.39), (0.475, -0.62), (0.435, -0.90), (0.35, -1.08)]),
            (-0.12, [(0.396, -0.185), (0.455, -0.39), (0.480, -0.62), (0.44, -0.90), (0.35, -1.08)]),
            (0.20, [(0.390, -0.185), (0.450, -0.39), (0.475, -0.62), (0.435, -0.90), (0.35, -1.08)]),
            (0.48, [(0.370, -0.185), (0.430, -0.39), (0.455, -0.62), (0.42, -0.90), (0.33, -1.08)]),
        ], zinc, frames: zinc.dyed(0x7C8644), stringers: [1], rivetedTo: -0.60)
        c.floor(-1.07, [(-1.09, 0.36), (0.47, 0.40)], zinc.dyed(0x6E7740))
        for side: Float in [-1, 1] { // the troughs for the feet
            c.box(.flat(side * 0.150, -1.070, -0.62, slope: 0), 0.150, 0.70, 0.004, corner: 0, Finish(.metal, 0x86887E, gloss: 0.35))
        }
        windscreenP47(&c, zinc, black, olive)
        c.coaming(
            edge: [Float3(0, -0.148, -0.685), Float3(0.13, -0.146, -0.690), Float3(0.265, -0.150, -0.695), Float3(0.335, -0.190, -0.695), Float3(0.383, -0.262, -0.680)],
            front: [Float3(0, -0.200, -1.06), Float3(0.13, -0.201, -1.05), Float3(0.228, -0.203, -1.00), Float3(0.274, -0.207, -0.84), Float3(0.327, -0.212, -0.66)],
            roll: 0.008, drop: (0.035, 0.07), Finish(.crackle, 0x181918, gloss: 0.10, wear: 0.15), lip: Finish(.rubber, 0x1C1C1C, gloss: 0.2, wear: 0))
        c.mark8(ahead: 0.500, top: -0.066, glass: .round(0.104), tail: 0.125, fork: Finish(.paint, 0x7E8280, gloss: 0.35, wear: 0.4))

        panelP47(&c, black, box)
        leftSideP47(&c, zinc, black, box)
        rightSideP47(&c, zinc, black, box)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -1.05, -0.36), hand: Float3(0, -0.485, -0.425), .american, tube: zinc)
        c.pedals(y: -0.88, z: -0.99, apart: 0.16)
        c.handle(.facing(0, -0.600, -0.745), 0, 0, width: 0.075, length: 0.030, box, caption: "PARKING BRAKE")
        c.seat(y: -0.85, z: 0.14, width: 0.44, zinc.dyed(0x7A8444), cushion: Finish(.cloth, 0x6A6244, gloss: 0.05, wear: 0))
        behindP47(&c, zinc, box, olive)
    }

    /// Armoured glass between two heavy black posts, a tall pane at each side, a thick bow with holes in it, and the bubble.
    private static func windscreenP47(_ c: inout CockpitBuilder, _ zinc: Finish, _ black: Finish, _ olive: Finish) {
        let rubber = Finish(.rubber, 0x1A1B1A, gloss: 0.2, wear: 0), frame = Finish(.paint, 0x232421, gloss: 0.28, wear: 0.45)
        let bow = CockpitBuilder.arch(z: -0.520, half: 0.386, sill: -0.205, top: 0.176, square: 2.35, lean: 0.075)
        let strut: Float = 0.212, base = Float3(0.236, -0.190, -1.020), top = CockpitBuilder.crossing(bow, x: strut)
        func at(_ side: Float, _ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
        c.pane([at(-1, base), base, top] + bow.filter { abs($0.x) < strut }.reversed() + [at(-1, top)], tint: 0xEDF4EF)
        for side: Float in [-1, 1] {
            c.pane([at(side, base)] + bow.filter { $0.x > strut }.reversed().map { at(side, $0) } + [at(side, top)])
            c.bar([at(side, base) + Float3(0, -0.012, -0.018), at(side, top)], width: 0.050, depth: 0.050, screws: 0.050, black)
            c.bar([at(side, base) - Float3(side * 0.028, 0, 0.010), at(side, top) - Float3(side * 0.027, 0.003, 0.010)], width: 0.007, depth: 0.040, isPlain: true, rubber)
            c.bar([at(side, base), at(side, Float3(0.306, -0.199, -0.80)), at(side, bow[bow.count - 1])], width: 0.026, depth: 0.03, bends: true, screws: 0.05, frame)
        }
        c.bar([at(-1, base), base], width: 0.022, depth: 0.03, frame)
        c.bar(bow, width: 0.040, depth: 0.030, frame)
        c.lighteningHoles(bow, every: 0.062, radius: 0.0105, depth: 0.030, frame)

        let hood = [(Float(-0.500), Float(0.399), Float(0.194)), (-0.30, 0.394, 0.250), (-0.08, 0.396, 0.278), (0.15, 0.392, 0.272), (0.42, 0.372, 0.240), (0.72, 0.330, 0.172), (1.02, 0.262, 0.080), (1.32, 0.170, -0.035), (1.56, 0.060, -0.140)].map { z, half, top in
            z < -0.4 ? CockpitBuilder.arch(z: z, half: half, sill: -0.205, top: top, square: 2.35, lean: 0.075)
                : CockpitBuilder.arch(z: z, half: half, sill: -0.185, top: top, square: 2.2, lean: z < -0.2 ? 0.03 : 0)
        }
        c.bar(hood[0], width: 0.017, depth: 0.018, screws: 0.06, zinc)
        c.dome(hood)
        for side: Float in [-1, 1] {
            c.bar(hood.map { Float3($0[0].x * -side, -0.190, $0[0].z) }, width: 0.034, depth: 0.028, screws: 0.12, olive)
            c.bar(hood.prefix(6).map { Float3($0[0].x * -side * 0.945, -0.202, $0[0].z) }, width: 0.010, depth: 0.012, isPlain: true, .steel)     // the track
        }
    }

    // MARK: The panel

    private static func panelP47(_ c: inout CockpitBuilder, _ black: Finish, _ box: Finish) {
        // The dark behind the notch, and the arm that carries the sight.
        c.slab(.facing(0, -0.31, -0.775), CockpitBuilder.softened([Float2(-0.39, -0.19), Float2(0.39, -0.19), Float2(0.38, 0.060), Float2(0.29, 0.150), Float2(-0.29, 0.150), Float2(-0.38, 0.060)], radius: 0.03), height: 0.004, black.dyed(0x101011))
        c.box(.facing(0, -0.212, -0.765), 0.120, 0.072, 0.110, corner: 0.012, round: 0.004, box)
        c.box(.facing(0, -0.196, -0.665), 0.060, 0.034, 0.120, corner: 0.010, round: 0.003, box)

        let outline: [Float2] = [Float2(-0.345, -0.1775), Float2(-0.105, -0.1775), Float2(-0.090, -0.166), Float2(0.090, -0.166), Float2(0.105, -0.1775), Float2(0.345, -0.1775), Float2(0.355, -0.150), Float2(0.355, 0.100),
                                 Float2(0.280, 0.1775), Float2(0.082, 0.1775), Float2(0.082, 0.048), Float2(-0.082, 0.048), Float2(-0.082, 0.1775), Float2(-0.280, 0.1775), Float2(-0.355, 0.100), Float2(-0.355, -0.150)]
        let panel = c.plate(.facing(0, -0.335, -0.750, tilt: 4), CockpitBuilder.softened(outline, radius: 0.010), black)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000) }
        func flanged(_ dial: Dial, _ x: Float, _ y: Float) { c.flanged(dial, on: panel, x / 1_000, y / 1_000) }
        mount(.clockUS(), -277, 131)
        mount(.airspeedUS(), -292, 42)
        flanged(.directionalGyroUS(), -172, 80)
        c.setter(panel, -0.172, 0.029)
        flanged(.gyroHorizonUS(inches: 3.5), 147, 84)
        c.setter(panel, 0.192, 0.028)
        flanged(.altimeterUS(), -224, -50)
        c.setter(panel, -0.268, -0.092, radius: 0.0058)
        flanged(.turnAndBankUS(), -136, -50)
        flanged(.climbUS(), -48, -50)
        flanged(.magneticCompassUS(), 42, -50)
        flanged(.radialManifoldUS(good: 30...40, redline: 64), 132, -50)
        flanged(.radialTachometerUS(good: 15...25, redline: 27.5), 221, -50)
        flanged(.engineUnitUS(), 309, -50)
        mount(.turboUS(), 293, 42)
        mount(.temperatureUS("CARB AIR", good: 15...30, redline: 40) { $0.outsideAir + 28 }, 277, 124)
        var load = Dial.accelerometerUS()
        load.radius = 0.0349
        mount(load, -136, -135)
        c.setter(panel, -0.177, -0.166, radius: 0.0055)
        mount(.gaugeUS("SUCTION", unit: "IN. HG.", [(0, 210), (10, 510)], every: 1, numbers: [0, 2, 4, 6, 8, 10], good: 3.75...4.25) { $0.rpm > 400 ? 4.0 : 0 }, -32, -126)
        mount(.gaugeUS("WATER", unit: "P.S.I.", [(0, -165), (50, 105)], every: 5, numbers: [0, 10, 20, 30, 40, 50]) { $0.boost > 0.05 ? 26 : 0 }, 34, -126)
        flanged(.fuelTwoTanksUS(auxiliary: 100, main: 270), 130, -135)
        flanged(.cylinderHeadUS([(0, -68), (100, -31), (200, 0), (300, 38), (350, 62)]), 309, -135)
        mount(.gaugeUS("VOLTS", unit: "D.C.", [(0, -105), (30, 105)], every: 2.5, numbers: [0, 10, 20, 30]) { $0.rpm > 900 ? 28 : 24 }, -318, -38)

        // Lamps, switches and cards between the dials.
        c.lamp(panel, -0.200, 0.144, radius: 0.0055, 0xE02A18) { $0.gear > 0.02 && $0.gear < 0.98 || $0.gear < 0.02 && $0.throttleLever < 0.15 }
        c.lamp(panel, -0.158, 0.144, radius: 0.0055, 0x37C84A) { $0.gear > 0.98 }
        c.notice(panel, -0.179, 0.144, 0.022, 0.012, ["LDG GEAR", "WARNING"], size: 0.0026)
        c.lamp(panel, 0.340, 0.062, radius: 0.0060, 0xE8A020) { Dial.turboSpeed($0) > 22 }
        c.notice(panel, 0.334, 0.086, 0.030, 0.014, ["TURBINE", "OVERSPEED"], size: 0.0030)
        c.lamp(panel, 0.078, -0.150, radius: 0.0060, 0xE02A18) { $0.fuel < 40 / 370 }
        c.notice(panel, 0.078, -0.128, 0.018, 0.020, ["FUEL", "LEVEL", "WARN"], size: 0.0030)
        c.notice(panel, -0.041, 0.022, 0.076, 0.030, ["FLAP WARNING", "DO NOT LOWER FLAPS", "ABOVE 195 M.P.H."], size: 0.0040)
        c.notice(panel, 0.041, 0.022, 0.076, 0.030, ["SERVICE THE AIRPLANE", "WITH 100 OCTANE", "FUEL ONLY"], size: 0.0040)
        c.notice(panel, -0.232, -0.128, 0.050, 0.021, ["DO NOT OPEN COWL", "FLAPS ABOVE", "225 I.A.S."], size: 0.0034)
        c.toggles(panel, 0.206, -0.122, apart: 0.032, ["PRIMER", "STARTER"], capSize: 0.0030)
        // The magneto switch: a red lever over a round plate.
        let magnetos = panel.moved(-0.302, -0.130)
        c.turned(magnetos, [(0.027, 0), (0.027, 0.003), (0.024, 0.005), (0.0001, 0.005)], sides: 32, box)
        for (i, name) in ["OFF", "R", "L", "BOTH"].enumerated() {
            let spot = Painter.onDial(0.0195, Float(i) * 45 - 67)
            c.label(name, magnetos.moved(0, 0, 0.005), spot.x, spot.y, size: 0.0034)
        }
        c.slab(magnetos.moved(0, 0, 0.005).turned(68), CockpitBuilder.softened([Float2(-0.0065, -0.010), Float2(0.0065, -0.010), Float2(0.0048, 0.034), Float2(-0.0048, 0.034)], radius: 0.004), height: 0.009, round: 0.002, .red)

        // Two boxes under it: guns on the left, hydraulics and oxygen on the right.
        let guns = c.box(.facing(-0.222, -0.572, -0.742, tilt: 12), 0.290, 0.072, 0.026, corner: 0.006, black)
        c.guarded(guns, -0.125, 0.006, "MASTER", capSize: 0.0028)
        c.toggles(guns, -0.090, 0.008, apart: 0.0335, ["GUNS", "CAMERA", "SIGHT", "L BOMB", "BELLY", "R BOMB", "ARMING"], capSize: 0.0028)
        c.label("GUNS   SIGHT   BOMBS", guns, 0, 0.028, size: 0.0034)
        let air = c.box(.facing(0.236, -0.572, -0.742, tilt: 12), 0.215, 0.074, 0.026, corner: 0.006, black)
        c.mount(.gaugeUS("HYDRAULIC", unit: "P.S.I.", [(0, -90), (2_000, 90)], every: 200, numbers: [0, 1_000, 2_000], good: 800...1_100) { $0.rpm > 400 ? 980 : 0 }, on: air, -0.072, 0)
        c.mount(.gaugeUS("OXYGEN", unit: "P.S.I.", [(0, -90), (500, 90)], every: 50, numbers: [0, 100, 200, 300, 400, 500], redline: 100) { _ in 410 }, on: air, -0.008, 0)
        c.mount(.oxygenBlinkerUS(), on: air, 0.072, 0)
        c.panelLamp(Float3(-0.392, -0.285, -0.660), toward: Float3(0.6, -0.12, -0.30))
        c.panelLamp(Float3(0.392, -0.285, -0.660), toward: Float3(-0.6, -0.12, -0.30))
    }

    // MARK: The sides

    private static func leftSideP47(_ c: inout CockpitBuilder, _ zinc: Finish, _ black: Finish, _ box: Finish) {
        let knob = Finish(.paint, 0x131313, gloss: 0.5, wear: 0.2), brown = Finish(.paint, 0x4A2414, gloss: 0.5, wear: 0.2)
        // Boost, throttle, propeller and mixture side by side, so that one hand pushes them all.
        let quadrant = c.wall(-1, -0.455, -0.375, off: 0.012)
        c.quadrant(quadrant, width: 0.200, height: 0.140, box, sweep: 60, [
            (.ball, 0.012, 0.110, .red, "", { _ in 0.72 }),
            (.ball, 0.013, 0.118, brown, "", { $0.throttleLever * 0.35 + 0.55 }),
            (.barrel, 0.017, 0.135, knob, "", { $0.throttleLever }),
            (.ball, 0.014, 0.122, knob, "", { $0.throttleLever * 0.75 + $0.boost * 0.2 }),
        ])
        c.label("MIXTURE   PROP   THROTTLE   BOOST", quadrant.moved(0, 0, 0.1095), 0, 0.018, size: 0.0044)
        c.label("PUSH TO INCREASE", quadrant.moved(0, 0, 0.1095), 0, 0.004, size: 0.0036)

        let top = c.console(-1, inner: 0.300, outer: 0.465, top: -0.640, bottom: -1.03, from: -0.52, to: 0.32, zinc)
        // The main electrical panel slopes down in front of the quadrant.
        let electric = c.plate(.facing(-0.352, -0.640, -0.640, tilt: 34, turn: 22), CockpitBuilder.rectangle(0.170, 0.150, corner: 0.008), thick: 0.016, black)
        c.toggles(electric, -0.062, 0.048, apart: 0.0310, ["BATTERY", "GENERATOR", "PITOT HT", "GUN HT", "SIGHT"], capSize: 0.0028)
        c.toggles(electric, -0.062, 0.010, apart: 0.0310, ["RUNNING", "FORMATION", "LANDING", "COCKPIT", "COMPASS"], capSize: 0.0028)
        for i in 0..<9 { c.button(electric, -0.066 + Float(i) * 0.0165, -0.028, radius: 0.0048, collar: false, .phenolic) }
        c.label("CIRCUIT BREAKERS", electric, 0, -0.041, size: 0.0030)
        c.knob(electric, -0.045, -0.058, radius: 0.0095, at: 60, box)
        c.knob(electric, 0.045, -0.058, radius: 0.0095, at: -30, box)
        // Gear and flaps side by side, low and forward.
        let levers = c.box(.wall(-1, -0.292, -0.735, -0.440), 0.150, 0.150, 0.012, corner: 0.008, black)
        c.lever(levers, -0.030, -0.030, length: 0.085, along: 0, knob: .ball, size: 0.020, .red) { 28 - $0.gearLever * 62 }
        c.lever(levers, 0.036, -0.030, length: 0.080, along: 0, knob: .bar, size: 0.015, .yellow) { 30 - $0.flapLever * 62 }
        c.label("LANDING\nGEAR", levers, -0.030, -0.052, size: 0.0044)
        c.label("FLAPS", levers, 0.036, -0.052, size: 0.0044, ink: Ink.yellow)
        for (name, y) in [("UP", Float(0.060)), ("NEUTRAL", 0.028), ("DOWN", -0.010)] { c.label(name, levers, 0.004, y, size: 0.0032) }
        // Trim: a wheel for the elevator, knobs for rudder and ailerons.
        let trim = c.box(top.moved(0.020, -0.060), 0.110, 0.230, 0.034, corner: 0.01, box)
        c.wheel(.wall(-1, -0.296, -0.640, -0.060), 0, 0, radius: 0.066, box, degrees: { $0.stick.y * 20 })
        c.knob(trim, -0.008, 0.070, radius: 0.026, caption: "RUDDER", capSize: 0.0036, marks: 9, box)
        c.knob(trim, -0.008, -0.030, radius: 0.026, caption: "AILERON", capSize: 0.0036, marks: 9, box)
        c.label("TAB CONTROL", trim, -0.008, -0.090, size: 0.0038)
        let selector = top.moved(0.008, 0.180)
        c.turned(selector, [(0.044, 0), (0.044, 0.008), (0.040, 0.011), (0.0001, 0.011)], sides: 36, box)
        for (i, name) in ["OFF", "MAIN", "AUX", "EXT"].enumerated() {
            let spot = Painter.onDial(0.032, Float(i) * 90)
            c.label(name, selector.moved(0, 0, 0.011), spot.x, spot.y, size: 0.0042)
        }
        c.slab(selector.moved(0, 0, 0.011).turned(90), CockpitBuilder.softened([Float2(-0.009, -0.016), Float2(0.009, -0.016), Float2(0.005, 0.034), Float2(-0.005, 0.034)], radius: 0.004), height: 0.016, round: 0.003, .red)
        c.label("FUEL SELECTOR", top, 0.008, 0.126, size: 0.0038)
        // The switch that drives the hood, and what hangs on the wall behind.
        let hood = c.box(c.wall(-1, -0.262, -0.250, off: 0.006), 0.070, 0.050, 0.022, box)
        c.toggle(hood, 0, 0.002, "CLOSE", above: "OPEN", size: 1.3, capSize: 0.0032)
        c.label("CANOPY", hood, 0, -0.0215, size: 0.0034)
        c.notice(c.wall(-1, -0.300, -0.060, off: 0.004), 0, 0, 0.120, 0.082, ["AIRSPEED LIMITS  I.A.S.", "FLAPS DOWN       195", "GEAR DOWN        200", "LANDING LIGHT    170", "DIVE  10,000 FT  500", "DIVE  20,000 FT  400"], size: 0.0052)
        c.pocket(c.wall(-1, -0.480, 0.060), 0.220, 0.160)
        c.pipes(-1, [-0.345, -0.362], from: -1.0, to: 0.45, radius: 0.0055, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.545, -0.562, -0.580], from: -1.0, to: 0.45, radius: 0.0045, .aluminium)
        c.box(c.wall(-1, -0.265, 0.330), 0.100, 0.080, 0.045, box)
    }

    private static func rightSideP47(_ c: inout CockpitBuilder, _ zinc: Finish, _ black: Finish, _ box: Finish) {
        // Beside the main panel: primer pump and the levers of the cowl flaps and coolers.
        let side = c.plate(.facing(0.412, -0.420, -0.690, tilt: 4, turn: -34), CockpitBuilder.rectangle(0.095, 0.200, corner: 0.010), thick: 0.006, black)
        c.turned(side.moved(-0.004, 0.060), [(0.013, 0), (0.013, 0.004), (0.006, 0.006), (0.006, 0.020), (0.0185, 0.022), (0.0195, 0.036), (0.016, 0.040), (0.0001, 0.040)], sides: 26, Finish(.paint, 0xB9B4A4, gloss: 0.4, wear: 0.3))
        c.label("ENGINE PRIMER", side, -0.004, 0.034, size: 0.0034)
        for (i, name) in ["COWL FLAPS", "OIL COOLER", "INTERCOOLER"].enumerated() {
            let y = 0.012 - Float(i) * 0.036
            c.box(side.moved(-0.004, y), 0.070, 0.006, 0.002, corner: 0.001, .gunMetal)
            c.lever(side, -0.004, y, length: 0.034, along: 90, knob: .ball, size: 0.0085, Finish(.paint, 0x141414, gloss: 0.5)) { _ in [-18, 6, -4][i] }
            c.label(name, side, -0.004, y - 0.011, size: 0.0030)
        }
        let regulator = c.box(c.wall(1, -0.475, -0.500), 0.125, 0.130, 0.062, corner: 0.02, round: 0.006, box)
        c.turned(regulator.moved(0, 0.014), [(0.043, 0), (0.043, 0.012), (0.034, 0.018), (0.0001, 0.020)], sides: 32, box)
        c.knob(regulator, 0.034, -0.046, radius: 0.013, at: 30, .red)
        c.label("AUTO-MIX  ON  OFF", regulator, -0.014, -0.046, size: 0.0030)
        c.label("OXYGEN REGULATOR A-12", regulator, 0, 0.060, size: 0.0030)
        c.hose([Float3(0.405, -0.525, -0.49), Float3(0.360, -0.625, -0.46), Float3(0.318, -0.632, -0.33), Float3(0.292, -0.615, -0.12), Float3(0.240, -0.54, 0.02), Float3(0.215, -0.44, 0.07)], radius: 0.0145)

        let top = c.console(1, inner: 0.300, outer: 0.465, top: -0.640, bottom: -1.03, from: -0.52, to: 0.32, zinc)
        // Signal lights with their white key.
        let signal = c.box(c.wall(1, -0.420, -0.345, off: 0.004), 0.100, 0.075, 0.032, box)
        c.toggles(signal, -0.033, -0.004, apart: 0.022, ["RED", "GREEN", "AMBER"], capSize: 0.0026)
        for (i, ink) in [UInt32(0xC82018), 0x2F9A48, 0xD89018].enumerated() { c.painted(signal, CockpitBuilder.rectangle(0.010, 0.004, corner: 0.0005).map { $0 + Float2(-0.033 + Float(i) * 0.022, 0.018) }, ink) }
        c.button(signal, 0.034, 0.006, radius: 0.0090, caption: "KEY", Finish(.paint, 0xE4E0D2, gloss: 0.5, wear: 0.1))
        c.label("RECOGNITION LIGHTS", signal, 0, 0.030, size: 0.0030)
        // Radio boxes.
        let radio = c.box(top.moved(-0.004, 0.090, 0).leaned(-10), 0.130, 0.140, 0.045, black)
        for (i, name) in ["OFF", "A", "B", "C", "D"].enumerated() {
            let y = 0.048 - Float(i) * 0.024
            c.button(radio, -0.020, y, radius: 0.0075, i == 0 ? .red : .phenolic)
            c.label(name, radio, -0.043, y, size: 0.0050)
            c.lamp(radio, 0.016, y, radius: 0.0042, 0xE8E2C8) { _ in i == 1 }
        }
        c.label("VHF\nSCR-522", radio, 0.046, 0.044, size: 0.0040)
        c.guarded(radio, 0.046, -0.022, "T/R", cover: box, capSize: 0.0034)
        let codes = c.box(top.moved(-0.004, -0.075), 0.135, 0.150, 0.036, black)
        c.knob(codes, -0.030, 0.030, radius: 0.018, at: 30, caption: "IFF CODE", capSize: 0.0034, marks: 6)
        c.guarded(codes, 0.034, 0.030, "DESTROY", capSize: 0.0034)
        c.lamp(codes, -0.032, -0.036, 0xE8A020, caption: "TAIL WARNING", capSize: 0.0032) { $0.isHunted }
        c.toggles(codes, 0.014, -0.034, apart: 0.026, ["ON", "TEST"], capSize: 0.0032)
        // The lock of the tail wheel: forward to hold it straight.
        let lock = c.box(.wall(1, 0.292, -0.720, -0.260), 0.110, 0.050, 0.010, corner: 0.006, box)
        c.lever(lock, 0, -0.004, length: 0.078, along: -90, knob: .ball, size: 0.018, .yellow) { $0.gear > 0.5 ? 24 : -24 }
        c.label("TAIL WHEEL  LOCK        UNLOCK", lock, 0, -0.018, size: 0.0036)
        // Red T-handle for the hood.
        c.handle(c.wall(1, -0.270, -0.415, off: 0.004), 0, 0, width: 0.060, length: 0.030, .red)
        c.notice(c.wall(1, -0.276, -0.315, off: 0.004), 0, 0, 0.125, 0.018, ["EMERGENCY CANOPY RELEASE"], size: 0.0050, face: 0xA8231A)
        c.placard(c.wall(1, -0.285, 0.040, off: 0.004), 0, 0, 0.100, 0.070) { p in
            p.fill(0xD9D3BE)
            p.text("RADIO CALL", Float2(0, 0.022), size: 0.0052, 0x181818)
            p.text("303-114", Float2(0, -0.007), size: 0.015, 0x181818)
        }
        c.pipes(1, [-0.345, -0.362], from: -1.0, to: 0.45, radius: 0.0055, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(1, [-0.545], from: -0.25, to: 0.45, radius: 0.0070, .aluminium)
        let relay = c.box(c.wall(1, -0.480, 0.090), 0.150, 0.100, 0.045, black)
        c.label("INVERTER", relay, 0, 0.036, size: 0.0048)
        for i in 0..<4 { c.button(relay, -0.045 + Float(i) * 0.030, 0.004, radius: 0.0060, .phenolic) }
    }

    /// A tall plate of armour with a long pad, and the low deck under the back of the bubble.
    private static func behindP47(_ c: inout CockpitBuilder, _ zinc: Finish, _ box: Finish, _ olive: Finish) {
        let armour = Finish(.paint, 0x6B7440, gloss: 0.22, wear: 0.12)
        let plate = Place.behind(0, -0.36, 0.285, tilt: 11)
        c.slab(plate, CockpitBuilder.softened([Float2(-0.25, -0.44), Float2(0.25, -0.44), Float2(0.25, 0.10), Float2(0.145, 0.24), Float2(0.115, 0.42), Float2(0.080, 0.49), Float2(-0.080, 0.49), Float2(-0.115, 0.42), Float2(-0.145, 0.24), Float2(-0.25, 0.10)], radius: 0.06), height: 0.010, armour)
        for side: Float in [-1, 1] { // the bolts that hold it, and the straps that come over it
            for (x, y) in [(Float(0.222), Float(0.075)), (0.222, -0.080), (0.127, 0.245), (0.104, 0.385)] { c.screw(plate.moved(side * x, y, 0.010), 0, 0, size: 0.010) }
            c.notice(plate.moved(0, 0, 0.0105), side * 0.165, 0.110, 0.062, 0.020, ["HOMOGENEOUS", "ARMOR  3/8 IN."], size: 0.0046, face: 0x5E6638, ink: 0x1A1A18)
        }
        c.headrest(.behind(0, -0.010, 0.262, tilt: 9), 0.175, 0.200, plate: armour, pad: .brownLeather)
        for side: Float in [-1, 1] { c.tube([Float3(side * 0.10, -0.06, 0.350), Float3(side * 0.15, -0.200, 0.66)], radius: 0.014, zinc) }
        let deck = Place.flat(0, -0.215, 0.96)
        c.slab(deck, CockpitBuilder.softened([Float2(-0.365, 0.50), Float2(-0.365, 0.20), Float2(-0.27, -0.10), Float2(-0.06, -0.62), Float2(0.06, -0.62), Float2(0.27, -0.10), Float2(0.365, 0.20), Float2(0.365, 0.50)], radius: 0.02), height: 0.008, olive)
        for y: Float in [0.30, 0.02] { c.bar([deck.point(-0.26, y, 0.014), deck.point(0.26, y, 0.014)], width: 0.030, depth: 0.012, isPlain: true, screws: 0.05, olive) }
        c.box(deck.moved(0.02, 0.17, 0.008), 0.20, 0.18, 0.060, corner: 0.01, round: 0.004, box)
        c.tube([deck.point(-0.12, 0.40, 0.02), deck.point(-0.13, 0.10, 0.02), deck.point(-0.05, -0.30, 0.02)], radius: 0.008, bends: true, clamps: .aluminium, .rubber)
    }
}
