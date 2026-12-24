import simd

/// North American F-86F Sabre with the 6-3 wing, 1952. `mm` is from the middle of the panel; the grid of six columns was
/// measured on an F-86A, and the instruments of the F are listed in its manual in the order round the panel.
extension Cockpits {
    static func f86f(_ c: inout CockpitBuilder) {
        let wall = Finish(.paint, 0x26282B, gloss: 0.24, wear: 0.50)
        let black = Finish(.crackle, 0x1E1F21, gloss: 0.20, wear: 0.45)
        let box = Finish(.paint, 0x1A1B1D, gloss: 0.32, wear: 0.55)
        // Red floods, and marks that still glow a little by themselves.
        c.night = NightLight(flood: SIMD3(0.070, 0.012, 0.006), glow: SIMD3(0.36, 0.44, 0.15))
        c.lamps = [Float3(-0.29, -0.27, -0.50), Float3(0.29, -0.27, -0.50), Float3(0, -0.28, -0.46)]

        // MARK: The room
        c.walls([
            (-1.08, [(0.275, -0.30), (0.325, -0.44), (0.335, -0.63), (0.31, -0.87), (0.25, -1.03)]),
            (-0.78, [(0.330, -0.264), (0.375, -0.40), (0.390, -0.63), (0.36, -0.87), (0.30, -1.03)]),
            (-0.48, [(0.365, -0.210), (0.405, -0.39), (0.415, -0.62), (0.38, -0.87), (0.31, -1.03)]),
            (-0.18, [(0.372, -0.200), (0.410, -0.38), (0.420, -0.62), (0.38, -0.87), (0.31, -1.03)]),
            (0.12, [(0.370, -0.195), (0.408, -0.38), (0.418, -0.62), (0.38, -0.87), (0.31, -1.03)]),
            (0.46, [(0.355, -0.190), (0.390, -0.38), (0.400, -0.62), (0.37, -0.87), (0.30, -1.03)]),
        ], wall, frames: wall.dyed(0x2C2F32), stringers: [1], rivetedTo: -0.50)
        c.floor(-1.02, [(-1.06, 0.34), (0.45, 0.37)], Finish(.paint, 0x2A2C2F, gloss: 0.22, wear: 0.9))
        windscreenF86(&c, wall)
        c.coaming(
            edge: [Float3(0, -0.211, -0.660), Float3(0.12, -0.212, -0.660), Float3(0.215, -0.219, -0.655), Float3(0.285, -0.246, -0.645), Float3(0.330, -0.300, -0.630), Float3(0.356, -0.380, -0.615)],
            front: [Float3(0, -0.300, -1.07), Float3(0.12, -0.301, -1.065), Float3(0.23, -0.303, -1.04), Float3(0.31, -0.268, -0.88), Float3(0.345, -0.246, -0.76), Float3(0.362, -0.238, -0.66)],
            roll: 0.010, drop: (0.028, 0.075), Finish(.crackle, 0x191A1B, gloss: 0.08, wear: 0.1), lip: Finish(.leather, 0x1E1E1E, gloss: 0.18, wear: 0.1))
        c.a4(top: -0.088, front: -0.625, glass: .facing(0, 0, -0.690, tilt: -51))

        panelF86(&c, black, box)
        leftSideF86(&c, wall, black, box)
        rightSideF86(&c, wall, black, box)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -1.01, -0.36), hand: Float3(0, -0.425, -0.42), .american, tube: box)
        c.pedals(y: -0.85, z: -0.95)
        let steel = Finish(.paint, 0x3B3E41, gloss: 0.30, wear: 0.7)
        c.ejectionSeat(y: -0.85, z: 0.14, width: 0.42, back: 0.60, lean: 13, head: Float2(0.23, 0.19), steel, cushion: Finish(.cloth, 0x4C513C, gloss: 0.05, wear: 0),
                       headrest: Finish(.leather, 0x2A2522, gloss: 0.28, wear: 0.2), handles: [.arms])
        behindF86(&c, wall, box)
    }

    /// The flat armoured pane in its thick posts, blown side panes out to a round hoop, and a bubble in one piece.
    private static func windscreenF86(_ c: inout CockpitBuilder, _ wall: Finish) {
        let rubber = Finish(.rubber, 0x141516, gloss: 0.2, wear: 0), frame = Finish(.paint, 0x2E3134, gloss: 0.32, wear: 0.65)
        let sill = Finish(.paint, 0x3A3D41, gloss: 0.34, wear: 0.85)
        func at(_ side: Float, _ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
        let base = Float3(0.255, -0.300, -1.065), top = Float3(0.118, 0.104, -0.560)
        c.pane([at(-1, base), base, top, at(-1, top)], tint: 0xE6F0EA)
        let hoop = CockpitBuilder.arch(z: -0.505, half: 0.366, sill: -0.225, top: 0.132, square: 2.0, lean: 0.045)
        let corner = Float3(0.350, -0.232, -0.60)
        for side: Float in [-1, 1] {
            let half = Array(side < 0 ? hoop[0...20] : ArraySlice(hoop[20...40].reversed()))      // sill to top
            c.dome(CockpitBuilder.blown(CockpitBuilder.steps(at(side, base), at(side, top), 21), half, bulge: 0.030))
            c.bar(CockpitBuilder.steps(at(side, base) + Float3(0, -0.012, -0.015), at(side, top) + Float3(0, 0.006, 0.006), 5), width: 0.034, depth: 0.050, screws: 0.10, frame)
            c.bar([at(side, base) - Float3(side * 0.021, 0, 0), at(side, top) - Float3(side * 0.021, 0, 0)], width: 0.007, depth: 0.052, rubber)
            c.bar([at(side, base), at(side, Float3(0.318, -0.258, -0.82)), at(side, corner), at(side, Float3(0.366, -0.225, -0.505))], width: 0.024, depth: 0.03, bends: true, screws: 0.10, sill)
        }
        c.bar([at(-1, base), base], width: 0.018, depth: 0.03, frame)
        c.skin([CockpitBuilder.steps(at(-1, top) - Float3(0.015, 0, 0), top + Float3(0.015, 0, 0), 9), Array(hoop[16...24])], frame, side: .pilot)
        c.bar([at(-1, top) + Float3(-0.008, 0.012, 0.014), top + Float3(0.008, 0.012, 0.014)], width: 0.042, depth: 0.040, screws: 0.07, frame)
        c.bar(hoop, width: 0.040, depth: 0.036, frame)
        c.bolts(hoop, every: 0.048, stand: 0.0185)
        // The bubble, with a bow and a rail as its only frame.
        let hood = [(Float(-0.455), Float(0.370), Float(0.152), Float(0.045)), (-0.32, 0.374, 0.192, 0.03), (-0.14, 0.376, 0.220, 0.01), (0.08, 0.375, 0.224, 0), (0.32, 0.365, 0.204, 0), (0.60, 0.335, 0.156, 0), (0.90, 0.285, 0.088, 0), (1.20, 0.205, 0.004, 0), (1.46, 0.090, -0.100, 0), (1.53, 0.010, -0.190, 0)].map { z, half, top, lean in
            CockpitBuilder.arch(z: z, half: half, sill: -0.196, top: top, square: 2.15, lean: lean)
        }
        c.dome(hood)
        c.skin([hoop, hood[0]], rubber, side: .pilot)       // the seal between the two
        c.bar(hood[0], width: 0.020, depth: 0.018, wall)
        for side: Float in [-1, 1] {
            c.bar(hood.map { Float3($0[0].x * -side, -0.202, $0[0].z) }, width: 0.030, depth: 0.030, isPlain: true, screws: 0.16, sill)
            c.tube([Float3(side * 0.350, -0.228, -0.38), Float3(side * 0.350, -0.226, 0.38)], radius: 0.006, sides: 7, rubber)
        }
        // The standby compass sits low on the right of the hoop.
        c.compassCase(.facing(0.304, -0.108, -0.505, tilt: -8, turn: -26), case: Finish(.paint, 0x1B1C1E, gloss: 0.32, wear: 0.5))
    }

    // MARK: The panel, and what stands under it

    private static func panelF86(_ c: inout CockpitBuilder, _ black: Finish, _ box: Finish) {
        c.slab(.facing(0, -0.60, -0.765), CockpitBuilder.softened([Float2(-0.385, -0.37), Float2(0.385, -0.37), Float2(0.375, 0.24), Float2(0.28, 0.37), Float2(-0.28, 0.37), Float2(-0.375, 0.24)], radius: 0.04), height: 0.004, black.dyed(0x101112))
        let outline = [Float2(-0.280, -0.175), Float2(0.280, -0.175), Float2(0.280, 0.120), Float2(0.255, 0.172), Float2(-0.255, 0.172), Float2(-0.280, 0.120)]
        let panel = c.plate(.facing(0, -0.413, -0.735, tilt: 5), CockpitBuilder.softened(outline, radius: 0.028), black)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000, Bezel(shape: .square, width: 0.006, height: 0.006, sides: 30)) }
        func lamp(_ x: Float, _ y: Float, _ ink: UInt32, _ name: String = "", _ isOn: @escaping (PanelReadings) -> Bool) { c.lamp(panel, x / 1_000, y / 1_000, ink, caption: name, capSize: 0.0022, isOn: isOn) }
        // First the row above, then four rows of the grid.
        mount(.gaugeUS("HYD", unit: "PSI × 1000", [(0, 210), (4, 510)], every: 0.2, numbers: [0, 1, 2, 3, 4], good: 2.55...3.2) { $0.rpmShare > 0.25 ? 3.0 : 0 }, -185, 120)
        mount(.accelerometerKorea([(-5, -110), (0, -8), (10, 214)], numbers: [-4, -2, 0, 2, 4, 6, 8, 10], limits: (-3, 7)), 35, 115)
        mount(.gaugeUS("OIL", unit: "PSI", [(0, 210), (100, 510)], every: 5, numbers: [0, 20, 40, 60, 80, 100], good: 8...18, redline: 22) { $0.oilPressure / 5.4e5 * 16 }, 190, 125)
        mount(.radioCompassKorea(beacon: 162), -225, 45)
        mount(.airspeedKorea([(50, 8), (100, 30), (200, 90), (300, 150), (400, 210), (500, 256), (600, 300), (650, 324)], numbers: [100, 200, 300, 400, 500, 600], caution: 185, redline: 600), -135, 45)
        mount(.slavedCompassKorea(), -45, 45)
        mount(.attitudeKorea(inches: 2.75), 45, 45)
        mount(.tachometerKorea(), 132, 45)
        mount(.exhaustKorea([(0, 153), (10, 453)], numbers: [0, 2, 4, 6, 8, 10], good: 2...6.9, redline: 6.9), 225, 45)
        mount(.machmeterKorea(), -225, -45)
        mount(.altimeterKorea(), -135, -45)
        mount(.turnAndSlipKorea(), -45, -45)
        mount(.climbUS(), 45, -45)
        mount(.fuelFlowKorea(full: 6_100), 132, -45)
        mount(.fuelQuantityKorea([(0, 240), (32, 480)], every: 1, numbers: [0, 8, 16, 24, 32], unit: "LBS × 100", low: 3) { $0.fuelMass.pounds / 100 }, 225, -45)
        mount(.gaugeUS("VOLTS", unit: "D.C.", [(0, -60), (30, 240)], every: 1, numbers: [0, 10, 20, 30], good: 26...29) { $0.rpmShare > 0.25 ? 28 : 23.5 }, -195, -122)
        c.mount(.loadmeterKorea(), on: panel, -0.138, -0.122, Bezel(shape: .square, width: 0.004, height: 0.006, sides: 30))
        mount(.clockUS(), -65, -122)
        mount(.cabinAltimeterKorea(), 155, -122)
        c.knob(panel, 0.045, 0.0075, radius: 0.0050, at: 30)       // trims the bar of the horizon
        c.knob(panel, -0.074, 0.0175, radius: 0.0045, at: -30)
        c.knob(panel, -0.164, -0.0725, radius: 0.0045, at: 10)

        c.placard(panel, -0.243, 0.132, 0.046, 0.066) { p in
            p.fill(0xE6E2D4)
            p.text("LIMITS", Float2(0, 0.0265), size: 0.0040, 0xA8231A)
            for (i, row) in ["GEAR DN  185 KT", "FLAPS     185 KT", "CLEAN    600 KT", "MACH  NO LIMIT", "RPM         100 %", "EGT        690 °C", "G        +7.0  −3.0"].enumerated() { p.text(row, Float2(0, 0.0185 - Float(i) * 0.0074), size: 0.0031, 0x161616) }
        }
        c.placard(panel, -0.108, 0.140, 0.062, 0.030) { p in
            p.fill(0x151617)
            p.text("COMPASS CORRECTION", Float2(0, 0.0105), size: 0.0026, Ink.cream)
            for (i, row) in ["FOR   N    45    E   135", "STEER 1   46   89  134"].enumerated() { p.text(row, Float2(0, 0.003 - Float(i) * 0.0072), size: 0.0030, Ink.cream) }
        }
        lamp(90, 130, 0xE8A020, "TRIM\nFOR T.O.") { $0.isOnWheels && $0.throttle < 0.5 }
        c.label("FIRE WARNING", panel, 0.236, 0.1625, size: 0.0024)
        lamp(232, 149, 0xE02A18) { $0.onFire }
        lamp(232, 127, 0xE02A18) { $0.onFire }
        c.label("FWD", panel, 0.248, 0.149, size: 0.0022)
        c.label("AFT", panel, 0.248, 0.127, size: 0.0022)
        c.button(panel, 0.232, 0.106, radius: 0.0045, .bakelite)
        c.label("TEST", panel, 0.247, 0.106, size: 0.0022)
        c.label("INVERTERS", panel, -0.247, -0.094, size: 0.0022)
        lamp(-247, -108, 0xE8A020, "MAIN") { $0.rpmShare < 0.2 || $0.isDamaged }
        lamp(-247, -136, 0xE02A18, "BOTH") { $0.rpmShare < 0.05 }
        lamp(-101, -104, 0xE02A18, "GEN") { $0.rpmShare < 0.25 }
        // Switches between the clock and the cabin altimeter.
        c.guarded(panel, -0.014, -0.118, "EMERG\nFUEL")
        c.toggles(panel, 0.016, -0.114, apart: 0.026, ["ENGINE\nMASTER", "BATTERY\nSTARTER", "AIR\nSTART"], capSize: 0.0021)
        c.toggle(panel, 0.100, -0.114, "INSTR\nPOWER", capSize: 0.0021)
        c.handle(panel, 0.232, -0.122, width: 0.040, length: 0.020, box, caption: "RADAR\nREJECT")

        gearF86(&c, black, box)

        // The dark box of the weapons under the panel, the lock for the stick, three pulls, and the pedestal to the floor.
        let arms = c.box(.facing(0, -0.655, -0.735, tilt: 14), 0.250, 0.110, 0.042, corner: 0.010, round: 0.004, box)
        c.label("ARMAMENT", arms, -0.070, 0.045, size: 0.0040)
        c.guarded(arms, -0.106, 0.012, "GUNS")
        c.knob(arms, -0.070, 0.014, radius: 0.013, at: -45, caption: "SAFE  SIGHT  GUNS", capSize: 0.0021, marks: 4)
        c.toggles(arms, -0.030, 0.014, apart: 0.024, ["ROCKETS", "SINGLE", "DELAY"], capSize: 0.0021)
        c.knob(arms, 0.050, 0.014, radius: 0.011, at: 60, caption: "BOMB SEL", capSize: 0.0021, marks: 5)
        c.guarded(arms, 0.084, 0.012, "ARM\nNOSE & TAIL")
        c.toggle(arms, 0.110, 0.014, "FRAG", capSize: 0.0021)
        for (i, name) in ["EMERG GEAR", "RAM AIR", "GUN PURGE"].enumerated() { c.handle(arms, -0.082 + Float(i) * 0.082, -0.036, width: 0.040, length: 0.026, i == 0 ? .red : .yellow, caption: name) }
        c.tube([arms.point(-0.020, -0.046, -0.01), arms.point(-0.020, -0.052, 0.03), arms.point(0.0, -0.056, 0.05), arms.point(0.020, -0.052, 0.03), arms.point(0.020, -0.046, -0.01)], radius: 0.004, bends: true, .steel)
        let pedestal = c.box(.facing(0, -0.880, -0.760, tilt: 8), 0.160, 0.330, 0.050, corner: 0.012, black)
        c.radioBox(pedestal.moved(0, 0.070), 0.140, 0.115, 0.012, "RADIO COMPASS", channels: 5, at: -20, switches: ["LOOP L-R", "CW", "BAND"], box)
        c.box(pedestal.moved(0, -0.050), 0.120, 0.090, 0.008, box)
        c.label("GUN SIGHT AMPLIFIER", pedestal.moved(0, -0.050, 0.008), 0, 0.030, size: 0.0036)
        // The pump that turns the controls when the engine has stopped, striped like all that is for emergencies.
        let pump = Float3(0.128, -0.640, -0.665)
        c.tube([pump + Float3(0, -0.30, -0.06), pump], radius: 0.007, box)
        for i in 0..<7 { c.turned(Place(origin: pump + Float3(0, Float(i) * 0.015, 0), right: Float3(0, 0, 1), up: Float3(1, 0, 0)), [(0.001, 0), (0.0115, 0), (0.0115, 0.015), (0.001, 0.015)], sides: 18, i % 2 == 0 ? .red : Finish(.paint, 0xE8E4DA, gloss: 0.4, wear: 0.2), wornEdges: false) }
    }

    /// On the left edge of the panel, turned toward the pilot. The knob is a wheel, and glows until all legs have followed it.
    private static func gearF86(_ c: inout CockpitBuilder, _ black: Finish, _ box: Finish) {
        let side = c.plate(.facing(-0.316, -0.448, -0.712, tilt: 4, turn: 30), CockpitBuilder.rectangle(0.072, 0.220, corner: 0.012), thick: 0.006, black)
        let slot = c.box(side.moved(0.002, 0.020), 0.030, 0.100, 0.004, box)
        c.label("LANDING GEAR", side, 0, 0.082, size: 0.0036)
        c.label("UP", slot, 0.0, 0.043, size: 0.0040)
        c.label("DOWN", slot, 0.0, -0.043, size: 0.0040)
        func throwing(_ r: PanelReadings) -> Double { 32 - r.gearLever * 64 }
        c.lever(slot, 0, 0, length: 0.050, knob: .bar, size: 0.004, .steel, throwing)
        let hinge = slot.moved(0, 0), turn = Motion.turn(hinge.origin, -hinge.right, degrees: throwing)
        c.driven(by: { r, _ in CockpitPart(turn.matrix(r), glow: abs(r.gear - r.gearLever) > 0.02 ? 1 : 0) }) { c in
            let wheel = Place(origin: hinge.point(-0.007, 0, 0.056), right: hinge.up, up: hinge.out)
            c.turned(wheel, [(0.010, 0), (0.0175, 0), (0.0195, 0.003), (0.0195, 0.011), (0.0175, 0.014), (0.010, 0.014), (0.001, 0.012)], sides: 26, Finish(.lamp, 0xC03A2C, gloss: 0.5, wear: 0))
        }
        c.button(side, 0.018, -0.052, radius: 0.0055, caption: "HORN", .bakelite)
        c.button(side, -0.014, -0.052, radius: 0.0055, caption: "EMERG UP", .red)
        c.placard(side, 0, -0.088, 0.058, 0.022) { p in
            p.fill(0xB3241B)
            p.text("DO NOT LOWER GEAR", Float2(0, 0.0045), size: 0.0034, 0xF2EEE0)
            p.text("ABOVE 185 KNOTS", Float2(0, -0.0045), size: 0.0034, 0xF2EEE0)
        }
    }

    // MARK: The sides

    private static func leftSideF86(_ c: inout CockpitBuilder, _ wall: Finish, _ black: Finish, _ box: Finish) {
        let cable = Finish(.rubber, 0x18191A, gloss: 0.2, wear: 0)
        let top = c.console(-1, inner: 0.230, outer: 0.410, top: -0.590, bottom: -1.00, from: -0.52, to: 0.34, wall)
        // Throttle and flaps in one quadrant; the grip stands inboard of it.
        let quadrant = c.wall(-1, -0.500, -0.255, off: 0.012)
        c.quadrant(quadrant, width: 0.230, height: 0.150, box, sweep: 54, [
            (.bar, 0.004, 0.105, box, "", { $0.throttleLever }),
            (.flap, 0.012, 0.082, black.dyed(0x8E9094), "FLAPS   UP    HOLD    DOWN", { 1 - $0.flapLever }),
        ])
        c.label("OFF     IDLE                    OPEN", quadrant.moved(0, 0, 0.0635), 0, 0.050, size: 0.0036)
        c.twistGrip(quadrant.moved(0, -0.045, 0.0203), reach: 0.128, inboard: 0.066, sweep: 54, Finish(.rubber, 0x141414, gloss: 0.3, wear: 0)) { $0.throttleLever }
        // Forward: hood, brakes, wheels, lights, oxygen.
        let slope = c.plate(.facing(-0.322, -0.582, -0.592, tilt: 42, turn: 12), CockpitBuilder.rectangle(0.160, 0.150, corner: 0.012), black)
        for (x, y, name) in [(Float(-0.036), Float(0.040), "L"), (-0.018, 0.052, "NOSE"), (0.0, 0.040, "R")] { c.lamp(slope, x, y, radius: 0.0050, 0x37C84A, caption: name, capSize: 0.0020) { $0.gear > 0.98 } }
        c.guarded(slope, 0.034, 0.042, "CANOPY", cover: box)
        c.toggle(slope, 0.062, 0.044, "LAND LT")
        c.mount(.oxygenBlinkerUS(), on: slope, -0.044, -0.022, Bezel(width: 0.004, height: 0.006, screws: 0))
        c.mount(.gaugeUS("OXYGEN", unit: "PSI", [(0, -135), (500, 135)], every: 50, numbers: [0, 100, 300, 500], redline: 60) { _ in 405 }, on: slope, 0.012, -0.022, Bezel(width: 0.004, height: 0.006, screws: 0))
        c.handle(slope, 0.058, -0.030, width: 0.032, length: 0.030, box, caption: "PARK BRAKE")
        c.button(slope, -0.070, 0.046, radius: 0.009, .red)
        c.label("JETT\nSTORES", slope, -0.070, 0.028, size: 0.0024)
        // The controls' second pump and the speed brakes by hand; then trim, cabin air and the valve of the suit.
        let flight = c.box(top.moved(0.040, 0.240), 0.082, 0.150, 0.014, black)
        c.label("FLIGHT CONTROL", flight, 0, 0.066, size: 0.0030)
        c.guarded(flight, -0.018, 0.040, "ALTERNATE", cover: box)
        c.toggle(flight, 0.018, 0.042, "NORMAL", capSize: 0.0022)
        c.lamp(flight, 0.018, 0.012, radius: 0.0048, 0xE8A020, caption: "ALT ON", capSize: 0.0022) { $0.isDamaged }
        c.lever(flight, -0.006, -0.036, length: 0.066, along: 0, knob: .flap, size: 0.010, .red) { _ in -28 }
        c.label("EMERG SPEED BRAKE", flight, 0, -0.064, size: 0.0026)
        let trim = c.box(top.moved(0.012, 0.090), 0.138, 0.120, 0.022, black)
        c.wheel(trim, -0.030, 0.014, radius: 0.030, box, caption: "RUDDER TRIM")
        c.toggle(trim, 0.028, 0.030, "ALT LONG", capSize: 0.0022)
        c.toggle(trim, 0.052, 0.030, "ALT LAT", capSize: 0.0022)
        c.guarded(trim, 0.040, -0.022, "YAW\nDAMP", cover: box)
        let cabin = c.box(top.moved(0.012, -0.050), 0.138, 0.125, 0.020, black)
        c.label("COCKPIT AIR", cabin, 0, 0.054, size: 0.0036)
        c.knob(cabin, -0.036, 0.020, radius: 0.015, at: 30, caption: "TEMP", marks: 6)
        c.knob(cabin, 0.032, 0.020, radius: 0.015, at: -70, caption: "PRESSURE", marks: 4)
        c.toggles(cabin, -0.040, -0.034, apart: 0.026, ["PITOT HT", "DEFROST", "ANTI-ICE", "RAM"], capSize: 0.0021)
        let suit = c.box(top.moved(0.012, -0.205), 0.138, 0.140, 0.034, box)
        c.turned(suit.moved(-0.028, 0.026), [(0.032, 0), (0.032, 0.008), (0.026, 0.013), (0.001, 0.014)], sides: 32, box)
        c.label("ANTI-G\nSUIT VALVE", suit, 0.034, 0.034, size: 0.0030)
        c.tube([suit.point(0.030, -0.030, -0.005), suit.point(0.060, -0.020, 0.040), Float3(-0.205, -0.530, 0.05), Float3(-0.185, -0.560, -0.02)], radius: 0.0110, sides: 14, bends: true, Finish(.rubber, 0x3A3C3A, gloss: 0.18, wear: 0))
        // The wall: ducts and cables, a table of limits, fuses of the lights.
        c.pipes(-1, [-0.270], from: -0.64, to: 0.42, radius: 0.0105, clamps: .gunMetal, Finish(.paint, 0x2B2D30, gloss: 0.3, wear: 0.5))
        c.pipes(-1, [-0.300, -0.313], from: -0.95, to: 0.42, radius: 0.0045, cable)
        c.placard(c.wall(-1, -0.350, -0.330, off: 0.004), 0, 0, 0.128, 0.060) { p in
            p.fill(0x17181A)
            p.text("TAKE-OFF CHECK", Float2(0, 0.022), size: 0.0042, Ink.yellow)
            for (i, row) in ["TRIM  LIGHT ON      FLAPS  FULL DOWN", "CANOPY  LOCKED    SPEED BRAKES  IN", "SAFETY BELT           GYROS  SET", "OXYGEN  NORMAL    EMERG FUEL  OFF"].enumerated() { p.text(row, Float2(0, 0.012 - Float(i) * 0.0092), size: 0.0034, Ink.cream) }
        }
        c.breakers(c.wall(-1, -0.380, -0.060, off: 0.004), -0.080, 0.024, columns: 8, rows: 2)
        c.pocket(c.wall(-1, -0.460, 0.180), 0.200, 0.130, Finish(.cloth, 0x3C3F36, gloss: 0.05, wear: 0))
        c.panelLamp(Float3(-0.356, -0.300, -0.560), toward: Float3(0.42, -0.30, -0.35))
    }

    private static func rightSideF86(_ c: inout CockpitBuilder, _ wall: Finish, _ black: Finish, _ box: Finish) {
        let cable = Finish(.rubber, 0x18191A, gloss: 0.2, wear: 0)
        let top = c.console(1, inner: 0.230, outer: 0.410, top: -0.590, bottom: -1.00, from: -0.52, to: 0.34, wall)
        // Electric switches on the slope beside the panel.
        let electric = c.plate(.facing(0.322, -0.566, -0.592, tilt: 38, turn: -14), CockpitBuilder.rectangle(0.160, 0.170, corner: 0.012), black)
        c.label("ELECTRICAL", electric, 0, 0.074, size: 0.0036)
        c.toggles(electric, -0.056, 0.048, apart: 0.028, ["BATT", "GEN", "INVERT", "PITOT", "FUEL P"], capSize: 0.0022)
        c.toggles(electric, -0.056, 0.004, apart: 0.028, ["NAV", "TAIL", "FUSEL", "TAXI", "LAND"], capSize: 0.0022)
        c.knob(electric, -0.044, -0.044, radius: 0.012, at: 60, caption: "INSTRUMENTS", capSize: 0.0021, marks: 5)
        c.knob(electric, 0.0, -0.044, radius: 0.012, at: 20, caption: "CONSOLE", capSize: 0.0021, marks: 5)
        c.knob(electric, 0.044, -0.044, radius: 0.012, at: -50, caption: "PANEL", capSize: 0.0021, marks: 5)
        // Radio, identification, compass.
        c.radioBox(top.moved(-0.010, 0.190).leaned(-10), 0.145, 0.165, 0.040, "COMMAND  AN/ARC-27", channels: 12, at: 85, switches: ["T/R", "G REC", "ADF", "TONE"], box)
        let iff = c.box(top.moved(-0.010, 0.022), 0.145, 0.140, 0.034, black)
        c.label("IFF  AN/APX-6", iff, 0, 0.060, size: 0.0038)
        c.knob(iff, -0.036, 0.022, radius: 0.016, at: -70, caption: "MASTER", marks: 5)
        c.toggles(iff, 0.014, 0.028, apart: 0.024, ["MODE 2", "MODE 3"], capSize: 0.0022)
        c.guarded(iff, 0.050, -0.030, "DESTRUCT")
        c.lamp(iff, 0.012, -0.034, 0xE8A020, caption: "REPLY") { $0.isHunted }
        c.toggle(iff, -0.036, -0.036, "MIC", capSize: 0.0022)
        let gyro = c.box(top.moved(-0.010, -0.130), 0.145, 0.120, 0.026, black)
        c.label("SLAVED COMPASS", gyro, 0, 0.052, size: 0.0034)
        c.button(gyro, -0.040, 0.016, radius: 0.0085, caption: "FAST SLAVE", box)
        c.knob(gyro, 0.030, 0.016, radius: 0.014, at: 10, caption: "LATITUDE", marks: 7)
        c.toggles(gyro, -0.040, -0.034, apart: 0.030, ["GYRO", "FREE", "N", "S"], capSize: 0.0022)
        // The wall: breakers behind their rail, cables, a map case and the lamp to read it by.
        let fuses = c.plate(c.wall(1, -0.440, -0.230, off: 0.014).leaned(8), CockpitBuilder.rectangle(0.330, 0.150, corner: 0.010), thick: 0.012, black)
        c.label("CIRCUIT BREAKERS", fuses, 0, 0.066, size: 0.0040)
        c.breakers(fuses, -0.145, 0.045, columns: 13, rows: 4, apart: Float2(0.024, 0.030), names: ["RADIO", "IFF", "ADF", "TRIM", "GEAR", "FLAP", "SIGHT", "GUNS", "BOMB", "RKT", "HEAT", "LTS", "INV"])
        c.pipes(1, [-0.270], from: -0.64, to: 0.42, radius: 0.0105, clamps: .gunMetal, Finish(.paint, 0x2B2D30, gloss: 0.3, wear: 0.5))
        c.pipes(1, [-0.300, -0.314, -0.328], from: -0.95, to: 0.42, radius: 0.0045, cable)
        // Emergency release of the hood.
        let release = c.box(c.wall(1, -0.300, -0.420, off: 0.026), 0.090, 0.020, 0.010, .red)
        c.stripes(release, 0.084, 0.016, 0xE8E4DA, 0xB32020)
        c.label("CANOPY EXTERNAL\nRELEASE", c.wall(1, -0.345, -0.470, off: 0.001), 0, 0, size: 0.0034)
        c.pocket(c.wall(1, -0.460, 0.190), 0.200, 0.130, Finish(.cloth, 0x3C3F36, gloss: 0.05, wear: 0))
        c.panelLamp(Float3(0.356, -0.300, -0.560), toward: Float3(-0.42, -0.30, -0.35))
        c.hose([Float3(0.300, -0.565, 0.24), Float3(0.262, -0.530, 0.16), Float3(0.236, -0.550, 0.04), Float3(0.215, -0.50, 0.00), Float3(0.200, -0.40, 0.05)], rings: 120, Finish(.rubber, 0x6E7F6C, gloss: 0.16, wear: 0))
    }

    /// The shelf under the rear of the bubble, with the motor of the hood and the loop of the radio compass.
    private static func behindF86(_ c: inout CockpitBuilder, _ wall: Finish, _ box: Finish) {
        let deck = Place.flat(0, -0.215, 0.92)
        c.slab(deck, CockpitBuilder.softened([Float2(-0.355, 0.47), Float2(-0.350, 0.20), Float2(-0.290, -0.06), Float2(-0.150, -0.42), Float2(-0.04, -0.58), Float2(0.04, -0.58), Float2(0.150, -0.42), Float2(0.290, -0.06), Float2(0.350, 0.20), Float2(0.355, 0.47)], radius: 0.03), height: 0.008, wall.dyed(0x3A3D40))
        c.bar([deck.point(0, 0.46, 0.012), deck.point(0, -0.50, 0.012)], width: 0.030, depth: 0.020, isPlain: true, screws: 0.12, .aluminium)
        // The loop turns under a flat black cover.
        let loop = deck.moved(0, -0.02, 0.018)
        c.slab(loop, (0..<36).map { i in
            let a = 2 * Float.pi * Float(i) / 36
            return Float2(cos(a) * 0.085, sin(a) * 0.165)
        }, height: 0.075, round: 0.030, Finish(.paint, 0x121314, gloss: 0.45, wear: 0.1))
        c.box(deck.moved(-0.175, 0.24, 0.008), 0.130, 0.200, 0.070, corner: 0.008, round: 0.004, box)
        c.box(deck.moved(0.185, 0.27, 0.008), 0.110, 0.150, 0.055, corner: 0.008, round: 0.004, Finish(.crackle, 0x202122, gloss: 0.2, wear: 0.5))
        c.turned(Place(origin: deck.point(0.10, 0.13, 0.035), right: Float3(0, 0, 1), up: Float3(0, 1, 0)), [(0.001, 0), (0.026, 0), (0.026, 0.085), (0.020, 0.092), (0.001, 0.092)], sides: 24, .gunMetal)
        c.tube([deck.point(-0.12, 0.14, 0.05), deck.point(-0.08, 0.05, 0.02), deck.point(-0.085, -0.05, 0.03)], radius: 0.006, bends: true, .rubber)
        // Bulkhead with the rails of the seat on it.
        c.slab(.behind(0, -0.46, 0.420, tilt: 6), CockpitBuilder.rectangle(0.62, 0.48, corner: 0.05), height: 0.008, wall)
    }
}
