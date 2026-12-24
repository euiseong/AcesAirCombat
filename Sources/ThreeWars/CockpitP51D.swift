import simd

/// North American P-51D-25, 1945. Positions on the panel were measured on a museum aircraft; `mm` is from the middle of
/// the panel. This file is one of the two examples for the others: see `CockpitBuilder`.
extension Cockpits {
    static func p51d(_ c: inout CockpitBuilder) {
        let green = Finish(.paint, 0x67714A, gloss: 0.26, wear: 0.42)       // interior green
        let black = Finish(.crackle, 0x202021, gloss: 0.22, wear: 0.45)
        let box = Finish(.paint, 0x1D1D1F, gloss: 0.32, wear: 0.55)
        c.lamps = [Float3(-0.27, -0.21, -0.52), Float3(0.33, -0.27, -0.45)]

        // MARK: The room, 0.8 m wide at the elbows
        c.walls([
            (-1.05, [(0.290, -0.20), (0.335, -0.38), (0.345, -0.60), (0.32, -0.84), (0.26, -1.04)]),
            (-0.75, [(0.335, -0.19), (0.375, -0.38), (0.390, -0.60), (0.36, -0.86), (0.30, -1.04)]),
            (-0.45, [(0.355, -0.18), (0.400, -0.38), (0.415, -0.60), (0.38, -0.86), (0.31, -1.04)]),
            (-0.15, [(0.360, -0.17), (0.405, -0.38), (0.420, -0.60), (0.38, -0.86), (0.31, -1.04)]),
            (0.15, [(0.355, -0.17), (0.400, -0.38), (0.415, -0.60), (0.38, -0.86), (0.31, -1.04)]),
            (0.45, [(0.340, -0.17), (0.385, -0.38), (0.395, -0.60), (0.36, -0.86), (0.29, -1.04)]),
        ], green, frames: green.dyed(0x5F6945), stringers: [1, 2])
        c.floor(-1.03, [(-1.04, 0.36), (0.44, 0.37)], Finish(.wood, 0x1F1D1B, gloss: 0.22))
        windscreenP51(&c, green)
        c.coaming(
            edge: [Float3(0, -0.092, -0.585), Float3(0.11, -0.096, -0.585), Float3(0.19, -0.125, -0.585), Float3(0.265, -0.185, -0.580), Float3(0.325, -0.255, -0.570)],
            front: [Float3(0, -0.105, -0.99), Float3(0.12, -0.108, -0.98), Float3(0.22, -0.125, -0.94), Float3(0.29, -0.155, -0.80), Float3(0.340, -0.182, -0.66)],
            roll: 0.013, drop: (0.05, 0.10), Finish(.crackle, 0x191919, gloss: 0.10, wear: 0.15), lip: Finish(.leather, 0x33322F, gloss: 0.24, wear: 0.15))
        c.k14(ahead: 0.49)

        // MARK: The panel, and the dark behind it
        c.slab(.facing(0, -0.30, -0.735), CockpitBuilder.softened([Float2(-0.35, -0.16), Float2(0.35, -0.16), Float2(0.31, 0.085), Float2(0.15, 0.185), Float2(-0.15, 0.185), Float2(-0.31, 0.085)], radius: 0.03), height: 0.004, black.dyed(0x141414))
        let outline: [Float2] = [Float2(-0.268, -0.185), Float2(0.268, -0.185), Float2(0.272, 0.055), Float2(0.235, 0.125), Float2(0.17, 0.165), Float2(-0.17, 0.165), Float2(-0.235, 0.125), Float2(-0.272, 0.055)]
        let panel = c.plate(.facing(0, -0.385, -0.70, tilt: 3), CockpitBuilder.softened(outline, radius: 0.03), black)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000) }
        mount(.remoteCompassUS(), -172, 106)
        mount(.clockUS(), -92, 112)
        mount(.gaugeUS("SUCTION", unit: "IN. HG.", [(0, 210), (10, 510)], every: 1, numbers: [0, 2, 4, 6, 8, 10], good: 3.75...4.25) { $0.rpm > 400 ? 4.0 : 0 }, 84, 112)
        mount(.manifoldUS(), 164, 106)
        mount(.airspeedUS(), -222, 14)
        mount(.directionalGyroUS(), -116, 14)
        mount(.gyroHorizonUS(), 0, 8)
        mount(.temperatureUS("COOLANT", good: 100...110, redline: 121) { $0.coolant }, 132, 30)
        mount(.temperatureUS("CARB AIR", good: 15...30, redline: 40) { $0.outsideAir + 24 }, 132, -42)
        mount(.tachometerUS(), 220, 8)
        mount(.altimeterUS(), -222, -82)
        mount(.turnAndBankUS(), -110, -88)
        mount(.climbUS(), 0, -98)
        mount(.engineUnitUS(), 218, -90)
        c.placard(panel, 0, 0.113, 0.098, 0.044) { p in
            p.fill(0xE8E4D8)
            for (i, line) in ["WARNING", "DO NOT OPEN CANOPY", "IN FLIGHT ABOVE", "SAFE SPEED"].enumerated() { p.text(line, Float2(0, 0.0135 - Float(i) * 0.0092), size: i == 0 ? 0.0062 : 0.0046, 0xA8231A) }
        }
        let gearPlate = c.box(panel.moved(-0.080, -0.160), 0.076, 0.030, 0.002, .red)
        c.lamp(gearPlate, -0.020, 0.004, 0x37C84A, caption: "SAFE") { $0.gear > 0.98 }
        c.lamp(gearPlate, 0.020, 0.004, 0xE02A18, caption: "UNSAFE") { $0.gear > 0.02 && $0.gear < 0.98 || $0.gear < 0.02 && $0.throttleLever < 0.15 }
        c.handle(panel, 0.045, -0.163, width: 0.05, length: 0.018, box, caption: "PARKING BRAKE")

        // The switches under it, and the pedestal between the knees.
        let strip = c.plate(.facing(-0.185, -0.602, -0.695, tilt: 14), CockpitBuilder.rectangle(0.170, 0.062), black)
        c.guarded(strip, -0.066, 0.006, "BLOWER")
        c.guarded(strip, -0.036, 0.004, "FUEL BOOST")
        c.toggles(strip, -0.006, 0.006, apart: 0.030, ["OIL DIL", "STARTER", "PRIMER"])
        let oxygen = c.plate(.facing(0.190, -0.610, -0.695, tilt: 14), CockpitBuilder.rectangle(0.160, 0.074), black)
        c.mount(.oxygenBlinkerUS(), on: oxygen, -0.036, 0.002)
        c.mount(.gaugeUS("OXYGEN", unit: "P.S.I.", [(0, -135), (500, 135)], every: 50, numbers: [0, 100, 200, 300, 400, 500], redline: 100) { _ in 415 }, on: oxygen, 0.036, 0.002)
        let pedestal = c.box(.facing(0, -0.725, -0.715, tilt: 10), 0.215, 0.290, 0.030, corner: 0.012, black)
        c.knob(pedestal, -0.070, 0.095, radius: 0.017, at: 45, caption: "IGNITION", marks: 4)
        c.knob(pedestal, 0.070, 0.095, radius: 0.012, at: -60, caption: "COCKPIT LIGHTS")
        c.toggles(pedestal, -0.022, 0.098, apart: 0.022, ["L BOMB", "CHEM", "R BOMB"], capSize: 0.0020)
        c.guarded(pedestal, -0.070, 0.030, "GUNS\nCAMERA & SIGHT")
        c.toggles(pedestal, -0.020, 0.034, apart: 0.026, ["ROCKETS", "DELAY", "ARM"], capSize: 0.0020)
        c.mount(.gaugeUS("HYDRAULIC", unit: "P.S.I.", [(0, -120), (2_000, 120)], every: 200, numbers: [0, 500, 1_500, 2_000], good: 800...1_100) { $0.rpm > 400 ? 1_020 : 0 }, on: pedestal, 0.055, -0.052)
        c.lever(pedestal, -0.045, -0.075, length: 0.045, along: 90, knob: .bar, size: 0.013, .red) { _ in -30 }
        c.label("FUEL SELECTOR", pedestal, -0.045, -0.125, size: 0.0032)

        leftSideP51(&c, green, black, box)
        rightSideP51(&c, green, black, box)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -1.01, -0.36), hand: Float3(0, -0.475, -0.43), .american, tube: green)
        c.pedals(y: -0.86, z: -0.97)
        c.seat(y: -0.83, z: 0.13, Finish(.paint, 0x3E4A30, gloss: 0.25, wear: 0.6), cushion: Finish(.leather, 0x4A4232, gloss: 0.18, wear: 0.3))
        // On the consoles, because the floor beside the seat is out of sight.
        c.mount(.fuelUS(92, 0.35...1), on: .flat(-0.290, -0.600, -0.335, slope: 0), 0, 0, turned: 25, Bezel(width: 0.012, height: 0.010))
        c.mount(.fuelUS(92, 0.35...1), on: .flat(0.345, -0.620, -0.385, slope: 0), 0, 0, turned: -25, Bezel(width: 0.012, height: 0.010))
        behindP51(&c, green, box)
    }

    /// Armoured glass between two slim struts, a flat pane at each side, the bow, and the bubble that slides back.
    private static func windscreenP51(_ c: inout CockpitBuilder, _ green: Finish) {
        let rubber = Finish(.rubber, 0x1D1E1D, gloss: 0.2, wear: 0), frame = Finish(.paint, 0x33382B, gloss: 0.3, wear: 0.5)
        // The bow, and right behind it the front edge of the hood. Both are low enough to show the mirror that stands on top.
        let bow = CockpitBuilder.arch(z: -0.570, half: 0.350, sill: -0.180, top: 0.168, square: 2.5, lean: 0.020)
        let hood = [(Float(-0.545), Float(0.353), Float(0.170)), (-0.36, 0.357, 0.222), (-0.15, 0.360, 0.255), (0.05, 0.360, 0.262), (0.30, 0.352, 0.240), (0.60, 0.325, 0.180), (0.90, 0.270, 0.085), (1.20, 0.180, -0.030), (1.45, 0.060, -0.140)].map { z, half, top in
            CockpitBuilder.arch(z: z, half: half, sill: -0.168, top: top, square: 2.35, lean: z < -0.5 ? 0.020 : 0)
        }
        let base = Float3(0.232, -0.128, -0.945), strut: Float = 0.200
        func left(_ p: Float3) -> Float3 { Float3(-p.x, p.y, p.z) }
        let crown = bow.filter { abs($0.x) < strut }, top = CockpitBuilder.crossing(bow, x: strut)
        c.pane([left(base), base, top] + crown.reversed() + [left(top)], tint: 0xE8F1EA)
        let sill = Float3(0.350, -0.180, -0.570)
        for side: Float in [-1, 1] {
            func at(_ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
            c.pane([at(base)] + bow.filter { $0.x > strut }.reversed().map(at) + [at(top)])
            c.bar([at(base) + Float3(0, -0.01, -0.02), at(top)], width: 0.021, depth: 0.040, screws: 0.055, frame)
            c.bar([at(base) - Float3(side * 0.012, 0, 0), at(top) - Float3(side * 0.012, 0, 0)], width: 0.006, depth: 0.030, rubber)
            c.bar([at(base), at(Float3(0.300, -0.160, -0.76)), at(sill)], width: 0.022, depth: 0.03, bends: true, screws: 0.06, frame)
        }
        c.bar([left(base), base], width: 0.018, depth: 0.03, frame)
        c.bar(bow, width: 0.022, depth: 0.030, screws: 0.05, frame)
        c.bar(hood[0], width: 0.018, depth: 0.020, screws: 0.07, green)
        c.dome(hood)
        for side: Float in [-1, 1] {    // rails
            let rail = hood.map { Float3($0[0].x * side, -0.172, $0[0].z) }
            c.bar(rail.map { $0 * Float3(-1, 1, 1) }, width: 0.030, depth: 0.026, screws: 0.09, green)
        }
        c.lamps.append(Float3(0, -0.20, -0.45))
    }

    private static func leftSideP51(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish, _ box: Finish) {
        let knob = Finish(.paint, 0x131313, gloss: 0.5, wear: 0.2), cable = Finish(.rubber, 0x222322, gloss: 0.2, wear: 0)
        c.quadrant(c.wall(-1, -0.44, -0.36, off: 0.012), width: 0.190, height: 0.150, box, sweep: 62, [
            (.ball, 0.011, 0.105, knob, "MIXTURE", { _ in 0.72 }),
            (.disc, 0.017, 0.125, knob, "PROPELLER", { $0.throttleLever * 0.35 + 0.55 }),
            (.barrel, 0.019, 0.150, knob, "THROTTLE", { $0.throttleLever }),
        ])
        // The console: trim wheels, flaps, switches of the radiator doors.
        let top = c.console(-1, inner: 0.245, outer: 0.405, top: -0.600, bottom: -0.99, from: -0.52, to: 0.30, green)
        let doors = c.box(.flat(-0.325, -0.600, -0.440, slope: 18), 0.130, 0.100, 0.018, black)
        c.guarded(doors, -0.034, 0.010, "COOLANT", cover: box)
        c.guarded(doors, 0.004, 0.010, "OIL", cover: box)
        c.toggle(doors, 0.042, 0.010, "LAND LT")
        c.label("RADIATOR AIR", doors, -0.014, 0.040, size: 0.0030)
        c.wheel(.wall(-1, -0.300, -0.655, -0.215), 0, 0.060, radius: 0.062, box, degrees: { $0.stick.y * 20 })
        c.label("ELEVATOR TRIM", top, 0.020, 0.035, size: 0.0032)
        c.knob(top, 0.030, -0.075, radius: 0.024, caption: "RUDDER TRIM", marks: 7, box)
        c.knob(top, 0.030, -0.165, radius: 0.024, caption: "AILERON TRIM", marks: 7, box)
        c.lever(top, -0.045, -0.090, length: 0.105, knob: .flap, size: 0.013, .yellow) { 35 - $0.flapLever * 70 }
        c.placard(top, -0.068, -0.090, 0.012, 0.120) { p in
            p.fill(0x151515)
            p.text("FLAPS", Float2(0, 0.054), size: 0.0030, Ink.white)
            for i in 0...5 { p.text("\(i * 10)", Float2(0, 0.040 - Float(i) * 0.018), size: 0.0036, Ink.white) }
        }
        c.lever(.wall(-1, -0.330, -0.760, -0.470), 0, 0, length: 0.090, along: 0, knob: .wheel, size: 0.024, .red) { 25 - $0.gearLever * 60 }
        c.label("LANDING\nGEAR", c.wall(-1, -0.70, -0.57), 0, 0, size: 0.0060)
        for (i, x) in [Float(-0.012), 0.022].enumerated() { c.handle(c.wall(-1, -0.565, -0.46 - Float(i) * 0.03), x, 0, width: 0.032, length: 0.035, Finish(.paint, 0x5A2018, gloss: 0.4)) }
        c.label("BOMB SALVO", c.wall(-1, -0.595, -0.48), 0, 0, size: 0.0040)
        // Selector and dimmer of the sight, on the coaming; an ultraviolet lamp on its arm.
        let sight = c.box(.facing(-0.225, -0.205, -0.555, tilt: -4, turn: 22), 0.062, 0.050, 0.030, box)
        c.knob(sight, -0.013, 0.004, radius: 0.0085, at: 0, caption: "FIXED  GYRO", capSize: 0.0021, marks: 3)
        c.knob(sight, 0.017, 0.004, radius: 0.0075, at: 70, caption: "DIM", capSize: 0.0021)
        c.panelLamp(Float3(-0.322, -0.300, -0.560), toward: Float3(0.55, -0.25, -0.35))
        c.pipes(-1, [-0.240, -0.256], from: -0.95, to: 0.42, radius: 0.005, cable)
        c.pipes(-1, [-0.500, -0.516, -0.534], from: -0.95, to: 0.42, radius: 0.0045, .aluminium)
        c.pocket(c.wall(-1, -0.450, 0.02), 0.210, 0.150)
        let relay = c.box(c.wall(-1, -0.320, 0.10), 0.090, 0.065, 0.035, box)
        c.label("RANGE\nRECEIVER", relay, 0, 0.018, size: 0.0040)
        c.knob(relay, -0.022, -0.014, radius: 0.010, at: 50, box)
        c.knob(relay, 0.022, -0.014, radius: 0.010, at: -20, box)
        c.placard(c.wall(-1, -0.320, -0.075, off: 0.004), 0, 0, 0.110, 0.065) { p in
            p.fill(0x171717)
            p.text("AIRSPEED LIMITATIONS", Float2(0, 0.024), size: 0.0040, Ink.cream)
            for (i, row) in ["FLAPS 10°   400", "FLAPS 20°   275", "FLAPS 30°   225", "FLAPS 50°   165", "GEAR DOWN   170"].enumerated() { p.text(row, Float2(0, 0.014 - Float(i) * 0.0092), size: 0.0042, Ink.cream) }
        }
    }

    private static func rightSideP51(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish, _ box: Finish) {
        // Oxygen regulator with its corrugated hose.
        let regulator = c.box(c.wall(1, -0.440, -0.500), 0.115, 0.120, 0.060, corner: 0.02, round: 0.006, box)
        c.turned(regulator.moved(0, 0.012), [(0.040, 0), (0.040, 0.012), (0.032, 0.018), (0.0001, 0.020)], sides: 32, box)
        c.knob(regulator, 0.030, -0.042, radius: 0.013, at: 30, .red)
        c.label("OXYGEN REGULATOR", regulator, -0.006, 0.052, size: 0.0034)
        c.label("AUTO-MIX\nON  OFF", regulator, -0.030, -0.036, size: 0.0028)
        c.hose([Float3(0.340, -0.49, -0.49), Float3(0.305, -0.585, -0.46), Float3(0.262, -0.605, -0.33), Float3(0.240, -0.592, -0.12), Float3(0.215, -0.52, 0.02), Float3(0.205, -0.42, 0.06)], radius: 0.0145)
        // The red handle that throws the canopy off.
        c.tube([Float3(0.372, -0.262, -0.50), Float3(0.345, -0.265, -0.48), Float3(0.345, -0.270, -0.31), Float3(0.375, -0.272, -0.29)], radius: 0.0075, bends: true, .red)
        c.label("CANOPY EMERGENCY RELEASE", c.wall(1, -0.300, -0.40, off: 0.001), 0, 0, size: 0.0040, ink: 0xD8B8A8)

        let top = c.console(1, inner: 0.245, outer: 0.405, top: -0.620, bottom: -0.99, from: -0.52, to: 0.30, green)
        // Lights to signal with; the electrical panel; the radio's buttons.
        let signal = c.box(c.wall(1, -0.470, -0.360), 0.070, 0.060, 0.030, box)
        c.toggles(signal, -0.022, 0.000, apart: 0.022, ["RED", "GREEN", "AMBER"], capSize: 0.0022)
        c.label("RECOGNITION LIGHTS", signal, 0, 0.023, size: 0.0024)
        let electric = c.plate(.wall(1, 0.372, -0.545, -0.225, lean: 32), CockpitBuilder.rectangle(0.200, 0.135, corner: 0.008), thick: 0.020, black)
        c.mount(.gaugeUS("AMPERES", unit: "D.C.", [(0, -120), (100, 120)], every: 10, numbers: [0, 50, 100]) { $0.rpm > 900 ? 32 : 0 }, on: electric, -0.066, 0.030)
        c.toggles(electric, -0.022, 0.036, apart: 0.027, ["BATTERY", "GENERATOR", "PITOT HT", "GUN HT"], capSize: 0.0021)
        c.toggles(electric, -0.076, -0.030, apart: 0.030, ["L WING", "R WING", "TAIL LT", "FLUOR", "LAND LT", "CIRCUIT"], capSize: 0.0021)
        for i in 0..<6 { c.button(electric, -0.076 + Float(i) * 0.030, -0.054, radius: 0.0045, collar: false, .bakelite) }
        let radio = c.box(top.moved(0.0, 0.085, 0).leaned(-12), 0.120, 0.130, 0.040, black)
        for (i, name) in ["OFF", "A", "B", "C", "D"].enumerated() {
            let y = 0.045 - Float(i) * 0.022
            c.button(radio, -0.018, y, radius: 0.0070, i == 0 ? .red : .bakelite)
            c.label(name, radio, -0.040, y, size: 0.0046)
            c.lamp(radio, 0.016, y, radius: 0.0040, 0xE8E2C8) { _ in i == 2 }
        }
        c.label("VHF", radio, 0.044, 0.045, size: 0.0050)
        let codes = c.box(top.moved(0, -0.075), 0.130, 0.150, 0.032, black)
        c.knob(codes, -0.028, 0.030, radius: 0.016, at: -80, caption: "IFF CODE", marks: 6)
        c.toggles(codes, 0.020, 0.036, apart: 0.024, ["ON", "TIME"])
        c.guarded(codes, 0.030, -0.030, "DESTROY")
        c.lamp(codes, -0.030, -0.036, 0xE8A020, caption: "TAIL WARNING") { $0.isHunted }
        // Hand crank of the hood.
        c.wheel(c.wall(1, -0.350, -0.120), 0, 0, radius: 0.050, box, spokes: 3, caption: "CANOPY")
        c.knob(c.wall(1, -0.313, -0.120, off: 0.026), 0, 0, radius: 0.012, box)
        c.panelLamp(Float3(0.352, -0.330, -0.580), toward: Float3(-0.6, -0.1, -0.30))
        c.pipes(1, [-0.232, -0.248], from: -0.95, to: 0.42, radius: 0.0055, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(1, [-0.400], from: -0.30, to: 0.42, radius: 0.0065, .aluminium)
        let relay = c.box(c.wall(1, -0.460, 0.130), 0.120, 0.090, 0.040, black)
        c.label("GUN HEAT RELAY", relay, 0, 0.034, size: 0.0040)
        for i in 0..<4 { c.button(relay, -0.036 + Float(i) * 0.024, 0.004, radius: 0.0055, .bakelite) }
        c.placard(c.wall(1, -0.320, 0.060, off: 0.004), 0, 0, 0.090, 0.070) { p in
            p.fill(0xD9D3BE)
            p.text("RADIO CALL", Float2(0, 0.022), size: 0.0050, 0x181818)
            p.text("472", Float2(0, -0.008), size: 0.022, 0x181818)
        }
    }

    /// Armour, headrest, and the shelf with the radio under the rear of the bubble.
    private static func behindP51(_ c: inout CockpitBuilder, _ green: Finish, _ box: Finish) {
        let armour = Finish(.paint, 0x46512E, gloss: 0.28, wear: 0.5)
        c.slab(.behind(0, -0.36, 0.265, tilt: 10), CockpitBuilder.softened([Float2(-0.21, -0.42), Float2(0.21, -0.42), Float2(0.21, 0.02), Float2(0.10, 0.22), Float2(0.075, 0.42), Float2(-0.075, 0.42), Float2(-0.10, 0.22), Float2(-0.21, 0.02)], radius: 0.05), height: 0.009, armour)
        c.headrest(.behind(0, -0.010, 0.245, tilt: 8), 0.150, 0.110, plate: armour, pad: .brownLeather)
        for side: Float in [-1, 1] { c.tube([Float3(side * 0.07, -0.10, 0.312), Float3(side * 0.12, -0.19, 0.58)], radius: 0.012, green) }
        let deck = Place.flat(0, -0.195, 0.88)
        c.slab(deck, CockpitBuilder.softened([Float2(-0.335, 0.43), Float2(-0.335, 0.20), Float2(-0.26, -0.10), Float2(-0.05, -0.60), Float2(0.05, -0.60), Float2(0.26, -0.10), Float2(0.335, 0.20), Float2(0.335, 0.43)], radius: 0.02), height: 0.008, green)
        c.box(deck.moved(-0.055, 0.12, 0.008), 0.22, 0.30, 0.090, corner: 0.01, round: 0.004, box)
        c.box(deck.moved(0.135, 0.16, 0.008), 0.11, 0.22, 0.065, corner: 0.01, round: 0.004, Finish(.crackle, 0x232323, gloss: 0.2, wear: 0.5))
        for y: Float in [0.03, 0.21] { c.strap([deck.point(-0.175, y, 0.01), deck.point(-0.170, y, 0.101), deck.point(0.060, y, 0.101), deck.point(0.065, y, 0.01)], normal: Float3(0, 1, 0), width: 0.022, bends: false, .webbing) }
        c.tube([deck.point(0.02, 0.27, 0.05), deck.point(0.06, 0.32, 0.04), deck.point(0.13, 0.27, 0.05)], radius: 0.006, bends: true, .rubber)
        c.mount(.fuelUS(85, 0...0.35), on: .wall(-1, -0.300, -0.255, 0.42, lean: 20), 0, 0, Bezel(width: 0.012, height: 0.010))
    }
}
