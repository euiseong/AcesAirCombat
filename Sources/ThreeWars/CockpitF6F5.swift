import simd

/// Grumman F6F-5 Hellcat, 1944-45. The panel follows the figure in the handbook, places in mm from its middle.
extension Cockpits {
    static func f6f5(_ c: inout CockpitBuilder) {
        let green = Finish(.paint, 0x5F6B3A, gloss: 0.24, wear: 0.40)
        let black = Finish(.paint, 0x2B2C2E, gloss: 0.20, wear: 0.45)
        let panel = Finish(.crackle, 0x1B1C1D, gloss: 0.20, wear: 0.40)
        let box = Finish(.paint, 0x1A1A1C, gloss: 0.32, wear: 0.50)
        c.lamps = [Float3(-0.38, -0.33, -0.52), Float3(0.38, -0.33, -0.52)]

        // MARK: The room: black above the consoles, green below
        c.walls([
            (-1.06, [(0.300, -0.205), (0.380, -0.38), (0.420, -0.60), (0.39, -0.90), (0.30, -1.10)]),
            (-0.74, [(0.366, -0.195), (0.425, -0.38), (0.468, -0.60), (0.44, -0.90), (0.35, -1.10)]),
            (-0.42, [(0.386, -0.190), (0.440, -0.38), (0.480, -0.60), (0.45, -0.90), (0.36, -1.10)]),
            (-0.10, [(0.392, -0.185), (0.442, -0.38), (0.482, -0.60), (0.45, -0.90), (0.36, -1.10)]),
            (0.20, [(0.390, -0.185), (0.440, -0.38), (0.480, -0.60), (0.45, -0.90), (0.36, -1.10)]),
            (0.46, [(0.378, -0.185), (0.425, -0.38), (0.460, -0.60), (0.43, -0.90), (0.34, -1.10)]),
        ], black, frames: black.dyed(0x333436), stringers: [1], rivetedTo: -0.60, ends: green)
        c.lining([-0.600, -0.70, -0.80, -0.90, -1.00, -1.08], from: -1.05, to: 0.45, green)
        c.floor(-1.09, [(-1.05, 0.36), (0.45, 0.42)], green.dyed(0x545F34))
        for side: Float in [-1, 1] { c.box(.flat(side * 0.165, -1.090, -0.60), 0.130, 0.72, 0.012, corner: 0, Finish(.metal, 0x86887E, gloss: 0.35)) }

        canopyF6F(&c, black)
        c.coaming(
            edge: [Float3(0, -0.124, -0.655), Float3(0.10, -0.128, -0.655), Float3(0.20, -0.153, -0.660), Float3(0.285, -0.208, -0.665), Float3(0.345, -0.288, -0.670), Float3(0.385, -0.400, -0.670)],
            front: [Float3(0, -0.170, -0.985), Float3(0.10, -0.170, -0.970), Float3(0.185, -0.172, -0.920), Float3(0.27, -0.182, -0.80), Float3(0.335, -0.192, -0.67), Float3(0.400, -0.250, -0.60)],
            roll: 0.007, drop: (0.012, 0.075), Finish(.crackle, 0x191A1B, gloss: 0.10, wear: 0.15), lip: Finish(.rubber, 0x1A1A1A, gloss: 0.2, wear: 0))
        c.mark8(ahead: 0.520, top: -0.066, glass: .plate(0.092, 0.120), elbow: Float3(0, -0.5, -1), tail: 0.130)

        panelF6F(&c, panel, black)
        lowerF6F(&c, box)
        leftSideF6F(&c, green, black, box)
        rightSideF6F(&c, green, black, box)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -1.07, -0.32), hand: Float3(0, -0.475, -0.405), .american, tube: .aluminium)
        c.pedals(y: -0.90, z: -0.96, apart: 0.185)
        c.seat(y: -0.84, z: 0.14, width: 0.44, green, cushion: Finish(.cloth, 0x6B664C, gloss: 0.05, wear: 0))
        behindF6F(&c, green, black)
    }

    /// Flat armoured glass in the shape of a keyhole, a curved pane at each side, a strong bow; then the framed hood.
    private static func canopyF6F(_ c: inout CockpitBuilder, _ black: Finish) {
        let frame = Finish(.paint, 0x1F2123, gloss: 0.26, wear: 0.45), rubber = Finish(.rubber, 0x151515, gloss: 0.2, wear: 0)
        // The plane of the glass, from the sill (0) to its rounded top (1).
        func glass(_ x: Float, _ rise: Float) -> Float3 { Float3(x, -0.165 + 0.312 * rise, -0.930 + 0.470 * rise) }
        let right = (0...22).map { i -> Float3 in
            let rise = i < 8 ? Float(i) * 0.08 : 0.64 + 0.36 * sin(Float(i - 8) / 14 * .pi / 2), bend = max(0, (rise - 0.60) / 0.40)
            return glass((0.205 - 0.108 * rise) * pow(max(0, 1 - pow(bend, 2.6)), 1 / 2.6), rise)
        }
        let whole = right + right.dropLast().reversed().map { Float3(-$0.x, $0.y, $0.z) }
        c.pane(whole, tint: 0xE9F1EB)
        let bow = CockpitBuilder.arch(z: -0.445, half: 0.378, sill: -0.190, top: 0.164, square: 2.3, lean: 0.022)
        c.bar(whole, width: 0.036, depth: 0.040, screws: 0.040, frame)
        c.bar(whole.map { Float3($0.x * 0.905, $0.y - 0.002, $0.z + 0.012) }, width: 0.006, depth: 0.030, rubber)
        c.bar([glass(-0.205, 0), glass(0.205, 0)], width: 0.024, depth: 0.03, screws: 0.05, frame)
        for side: Float in [-1, 1] {
            let post = right.map { Float3($0.x * side, $0.y, $0.z) }, hoop = bow.filter { $0.x >= -0.001 }.reversed().map { Float3($0.x * side, $0.y, $0.z) }
            c.sidePane(from: post, to: hoop, bulge: 0.018)
            c.bar([post[0], Float3(side * 0.300, -0.178, -0.74), hoop[0]], width: 0.028, depth: 0.03, bends: true, screws: 0.045, frame)
        }
        c.bar(bow, width: 0.029, depth: 0.034, screws: 0.055, frame)

        let hood = [(Float(-0.428), Float(0.385), Float(0.175)), (-0.16, 0.394, 0.192), (0.10, 0.394, 0.200), (0.42, 0.378, 0.188)].map { CockpitBuilder.arch(z: $0, half: $1, sill: -0.185, top: $2, square: 2.35, lean: $0 < -0.3 ? 0.022 : 0) }
        c.dome(hood)
        c.bar(hood[0], width: 0.027, depth: 0.022, screws: 0.07, frame)
        c.bar(hood[3], width: 0.034, depth: 0.024, screws: 0.07, frame)
        for side: Float in [-1, 1] {
            func at(_ p: Float3) -> Float3 { Float3(p.x * side, p.y, p.z) }
            let shoulder = hood.map { at(CockpitBuilder.crossing($0, x: 0.318)) }
            c.bar(shoulder, width: 0.018, depth: 0.014, screws: 0.09, frame)
            // The upright half-way along, and the plates in the front corners.
            let middle = CockpitBuilder.arch(z: 0.0, half: 0.394, sill: -0.185, top: 0.197, square: 2.35)
            c.bar(middle.filter { $0.x >= 0.318 }.map(at), width: 0.024, depth: 0.016, screws: 0.07, frame)
            let corner = shoulder[0], low = at(hood[0].last { $0.y > corner.y - 0.075 } ?? hood[0][30])
            c.solid.flat([corner, simd_mix(shoulder[0], shoulder[1], Float3(repeating: 0.34)), low], normal: Float3(-side, 0, 0), frame, part: 0)
            c.bar(hood.map { at(Float3($0[$0.count - 1].x, -0.188, $0[0].z)) }, width: 0.036, depth: 0.028, screws: 0.08, black)
            c.bar(hood.map { at(Float3($0[$0.count - 1].x * 0.945, -0.201, $0[0].z)) }, width: 0.010, depth: 0.012, isPlain: true, .steel)
        }
    }

    // MARK: The panel

    private static func panelF6F(_ c: inout CockpitBuilder, _ finish: Finish, _ black: Finish) {
        let rear = Place.facing(0, -0.3575, -0.735, tilt: 2)
        c.slab(rear, CockpitBuilder.softened([Float2(-0.43, -0.170), Float2(0.43, -0.170), Float2(0.42, 0.02), Float2(0.355, 0.125), Float2(0.24, 0.195), Float2(0.10, 0.225), Float2(-0.10, 0.225), Float2(-0.24, 0.195), Float2(-0.355, 0.125), Float2(-0.42, 0.02)], radius: 0.05), height: 0.004, black)
        let outline: [Float2] = [Float2(-0.320, -0.1575), Float2(0.320, -0.1575), Float2(0.324, 0.020), Float2(0.292, 0.092), Float2(0.215, 0.150), Float2(0.085, 0.1575), Float2(0.060, 0.1575), Float2(0.052, 0.090),
                                 Float2(-0.052, 0.090), Float2(-0.060, 0.1575), Float2(-0.085, 0.1575), Float2(-0.215, 0.150), Float2(-0.292, 0.092), Float2(-0.324, 0.020)]
        let panel = c.plate(rear.moved(0, 0, 0.010), CockpitBuilder.softened(outline, radius: 0.018), thick: 0.005, finish)
        func mount(_ dial: Dial, _ x: Float, _ y: Float, knob: (Float, Float)? = nil) {
            c.mount(dial, on: panel, x / 1_000, y / 1_000)
            if let knob { c.setter(panel, knob.0 / 1_000, knob.1 / 1_000) }
        }
        mount(.clockNavy(hours: 12), -252, 4, knob: (-290, -38))
        mount(.directionalGyroUS(), -134, 38, knob: (-134, -14))
        mount(.remoteCompassNavy(course: 0), 0, -4, knob: (-46, -42))
        mount(.gyroHorizonNavy(inches: 3.6, isMarkedCaged: false), 121, 34, knob: (176, -26))
        mount(.radialTachometerUS(good: 20...25, redline: 27), 252, 4)
        mount(.altimeterUS(), -200, -100, knob: (-240, -138))
        mount(.airspeedNavy(), -100, -100)
        mount(.turnAndBankUS(), 0, -100)
        mount(.climbUS(), 100, -100)
        mount(.radialManifoldUS(good: 30...40, redline: 60), 200, -100)
        // White cards for the corrections of compass and airspeed.
        let cards = [
            (Float(-0.145), "COMPASS CORRECTION", ["N", "45", "E", "135", "S", "225", "W", "315"], ["1", "44", "91", "136", "179", "224", "271", "315"]),
            (0.145, "AIRSPEED CORRECTION", ["80", "100", "140", "180", "220", "260", "300", "340"], ["+4", "+3", "+1", "0", "-1", "-2", "-4", "-5"]),
        ]
        for (x, title, reads, means) in cards {
            let holder = c.box(panel.moved(x, 0.119), 0.098, 0.036, 0.003, corner: 0.003, black)
            c.placard(holder, 0, 0, 0.086, 0.026) { p in
                p.fill(0xDAD5C2)
                p.text(title, Float2(0, 0.0088), size: 0.0040, 0x222222)
                for row in 0..<2 { p.line(Float2(-0.040, 0.0045 - Float(row) * 0.0072), Float2(0.040, 0.0045 - Float(row) * 0.0072), width: 0.0004, 0x55534A) }
                for i in 0..<8 {
                    p.text(reads[i], Float2(-0.035 + Float(i) * 0.010, 0.0010), size: 0.0034, 0x222222)
                    p.text(means[i], Float2(-0.035 + Float(i) * 0.010, -0.0068), size: 0.0034, 0x2A3A78)
                }
            }
        }
        c.notice(panel, 0.060, -0.1505, 0.105, 0.009, ["NAVY MODEL F6F-5"], size: 0.0046)

        // On the black wings beside it: magnetos and the water for the engine.
        let magnetos = rear.moved(-0.352, -0.048, 0.004)
        c.turned(magnetos, [(0.030, 0), (0.030, 0.004), (0.026, 0.008), (0.0001, 0.008)], sides: 36, finish)
        for (i, name) in ["OFF", "L", "R", "BOTH"].enumerated() {
            let spot = Painter.onDial(0.0215, Float(i) * 50 - 75)
            c.label(name, magnetos.moved(0, 0, 0.008), spot.x, spot.y, size: 0.0036)
        }
        c.slab(magnetos.moved(0, 0, 0.008).turned(75), CockpitBuilder.softened([Float2(-0.007, -0.016), Float2(0.007, -0.016), Float2(0.0045, 0.032), Float2(-0.0045, 0.032)], radius: 0.004), height: 0.011, round: 0.002, Finish(.paint, 0xC9C6B8, gloss: 0.4, wear: 0.3))
        c.mount(.gaugeUS("WATER", unit: "GAL.", [(0, -70), (16, 70)], every: 2, numbers: [0, 4, 8, 12, 16]) { 16 * min(1, 0.55 + $0.fuel * 0.5) }, on: rear.moved(0, 0, 0.004), 0.352, -0.046)
        // The arms that hold the sight, bolted to the top of the panel.
        for side: Float in [-1, 1] {
            c.strap([rear.point(side * 0.072, 0.176, 0.006), Float3(side * 0.052, -0.152, -0.655), Float3(side * 0.030, -0.140, -0.560)], normal: Float3(side, 0.3, 0), width: 0.030, thick: 0.006, bends: false, black)
            c.turned(rear.moved(side * 0.070, 0.166, 0.004), [(0.012, 0), (0.012, 0.006), (0.007, 0.008), (0.007, 0.014), (0.0001, 0.015)], sides: 18, .steel)
        }
        // The two lamps for the panel stand on arms at its sides.
        c.panelLamp(Float3(-0.434, -0.415, -0.640), toward: Float3(0.6, 0.02, -0.34))
        c.panelLamp(Float3(0.434, -0.415, -0.640), toward: Float3(-0.6, 0.02, -0.34))
    }

    /// The bar of the chart board, and the pedestal between the feet.
    private static func lowerF6F(_ c: inout CockpitBuilder, _ box: Finish) {
        let light = Finish(.paint, 0xCFCFC4, gloss: 0.4, wear: 0.3)
        c.box(.facing(0, -0.541, -0.700), 0.430, 0.017, 0.014, corner: 0.006, round: 0.004, light)
        for side: Float in [-1, 1] { c.box(.facing(side * 0.222, -0.541, -0.705), 0.016, 0.026, 0.022, corner: 0.004, .gunMetal) }

        let pedestal = c.box(.facing(-0.010, -0.720, -0.775, tilt: 10), 0.160, 0.330, 0.055, corner: 0.008, box)
        c.mount(.roundsUS(guns: 6, full: 400), on: pedestal, 0, 0.110)
        c.guarded(pedestal, -0.062, 0.110, "MASTER", capSize: 0.0028)
        c.toggle(pedestal, 0.062, 0.106, "GUNS", above: "SAFE", size: 1.1, capSize: 0.0028)
        for side: Float in [-1, 1] { // light knobs that charge the guns
            c.turned(pedestal.moved(side * 0.046, 0.036), [(0.012, 0), (0.012, 0.004), (0.007, 0.006), (0.007, 0.020), (0.0165, 0.022), (0.0180, 0.026), (0.0180, 0.040), (0.0150, 0.044), (0.0001, 0.045)], sides: 28, light)
            c.label(side < 0 ? "L H GUNS" : "R H GUNS", pedestal, side * 0.046, 0.066, size: 0.0034)
        }
        c.notice(pedestal, 0, 0.036, 0.034, 0.016, ["PUSH TO", "CHARGE"], size: 0.0036)
        c.notice(pedestal, 0, -0.004, 0.120, 0.014, ["CHARGE GUNS ONLY WHEN READY TO FIRE"], size: 0.0036)
        c.toggles(pedestal, -0.054, -0.036, apart: 0.036, ["ROCKETS", "BOMB L", "BOMB R", "DROP TANK"], capSize: 0.0028)
        c.toggles(pedestal, -0.054, -0.078, apart: 0.036, ["HEATER", "PITOT", "CAMERA", "SIGHT"], capSize: 0.0028)
        for side: Float in [-1, 1] { c.knob(pedestal, side * 0.040, -0.122, radius: 0.013, at: side * 40, caption: side < 0 ? "PANEL LT" : "CONSOLE LT", capSize: 0.0030, marks: 5) }
        c.handle(.facing(0.118, -0.612, -0.745), 0, 0, width: 0.050, length: 0.036, .red, caption: "WING LOCK")
        c.lever(.facing(-0.118, -0.600, -0.745), 0, 0, length: 0.050, along: 0, knob: .ball, size: 0.010, .red) { _ in 8 }
        c.label("EMERG GEAR", .facing(-0.118, -0.625, -0.745), 0, 0, size: 0.0030)
    }

    // MARK: The sides

    private static func leftSideF6F(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish, _ box: Finish) {
        let light = Finish(.paint, 0xD8D8D0, gloss: 0.4, wear: 0.2), knob = Finish(.paint, 0x141414, gloss: 0.5, wear: 0.2)
        // The black panel ahead of the console, with wheels and flaps.
        let slope = c.plate(.facing(-0.345, -0.655, -0.645, tilt: 32, turn: 16), CockpitBuilder.softened([Float2(-0.105, -0.125), Float2(0.095, -0.125), Float2(0.105, 0.060), Float2(0.060, 0.125), Float2(-0.105, 0.125)], radius: 0.012), thick: 0.014, black)
        c.mount(.wheelsAndFlapsNavy(), on: slope, -0.056, -0.018)
        let gear = slope.moved(0.054, -0.030)
        c.box(gear.moved(0, 0.010), 0.014, 0.100, 0.002, corner: 0.005, .gunMetal)
        c.lever(gear, 0, 0.010, length: 0.070, along: 0, knob: .wheel, size: 0.022, light) { 26 - $0.gearLever * 60 }
        c.label("UP", gear, 0.018, 0.050, size: 0.0044)
        c.label("DOWN", gear, 0.018, -0.042, size: 0.0044)
        c.notice(slope, 0.050, 0.050, 0.062, 0.026, ["LANDING GEAR", "CONTROL"], size: 0.0050)
        c.placard(slope, -0.050, 0.088, 0.076, 0.036) { p in
            p.fill(0xDAD5C2)
            for (i, line) in ["GEAR DOWN BELOW 135 KTS", "FLAPS DOWN BELOW 170 KTS", "LOCK TAIL WHEEL"].enumerated() { p.text(line, Float2(0, 0.0105 - Float(i) * 0.0105), size: 0.0039, 0x232323) }
        }
        c.notice(slope, -0.050, 0.044, 0.076, 0.020, ["CARBURETOR AIR", "PULL FOR ALTERNATE"], size: 0.0040)
        c.lever(slope, 0.030, 0.092, length: 0.040, along: -90, knob: .ball, size: 0.010, knob) { _ in -14 }

        let quadrant = c.wall(-1, -0.430, -0.330, off: 0.014)
        c.quadrant(quadrant, width: 0.215, height: 0.150, box, sweep: 60, [
            (.ball, 0.011, 0.110, .red, "", { _ in 0.72 }),
            (.disc, 0.015, 0.118, knob, "", { $0.boost > 0.1 ? 0.95 : 0.5 }),
            (.ball, 0.014, 0.120, knob, "", { $0.throttleLever * 0.35 + 0.55 }),
            (.barrel, 0.020, 0.138, knob, "", { $0.throttleLever }),
        ])
        c.label("MIXTURE  BLOWER  PROP  THROTTLE", quadrant.moved(0, 0, 0.1095), 0, 0.022, size: 0.0046)
        let top = consoleF6F(&c, -1, green, black)
        // Trim tabs: two wheels and a knob.
        let tabs = c.box(top.moved(0, -0.085), 0.150, 0.240, 0.030, corner: 0.010, box)
        c.wheel(.wall(-1, -0.268, -0.625, 0.020), 0, 0, radius: 0.070, box, degrees: { $0.stick.y * 20 })
        c.knob(tabs, -0.020, 0.074, radius: 0.028, caption: "RUDDER TAB", capSize: 0.0040, marks: 9, box)
        c.knob(tabs, -0.020, -0.034, radius: 0.028, caption: "AILERON TAB", capSize: 0.0040, marks: 9, box)
        c.label("ELEVATOR TAB", tabs.turned(90), -0.02, 0.056, size: 0.0040)
        let selector = top.moved(0.006, 0.120)
        c.turned(selector, [(0.044, 0), (0.044, 0.008), (0.040, 0.011), (0.0001, 0.011)], sides: 36, box)
        for (i, name) in ["LEFT", "RES", "RIGHT", "OFF"].enumerated() {
            let spot = Painter.onDial(0.031, Float(i) * 90 - 90)
            c.label(name, selector.moved(0, 0, 0.011), spot.x, spot.y, size: 0.0044)
        }
        c.slab(selector.moved(0, 0, 0.011), CockpitBuilder.softened([Float2(-0.009, -0.016), Float2(0.009, -0.016), Float2(0.005, 0.034), Float2(-0.005, 0.034)], radius: 0.004), height: 0.016, round: 0.003, light)
        c.label("FUEL TANK SELECTOR", top, 0.006, 0.068, size: 0.0038)
        let flaps = c.box(top.moved(0.050, 0.190), 0.062, 0.070, 0.026, box)
        c.toggle(flaps, 0, 0.002, "DOWN", above: "UP", size: 1.5, capSize: 0.0040)
        c.label("FLAPS", flaps, 0, -0.029, size: 0.0044)
        // Tail wheel lock and the levers of the cowl flaps, on the wall.
        let lock = c.box(c.wall(-1, -0.300, -0.200, off: 0.006), 0.110, 0.052, 0.012, corner: 0.006, box)
        c.lever(lock, 0, -0.004, length: 0.052, along: 90, knob: .ball, size: 0.012, knob) { $0.gear > 0.5 ? 26 : -26 }
        c.label("TAIL WHEEL   LOCK     FREE", lock, 0, -0.019, size: 0.0040)
        c.notice(c.wall(-1, -0.300, 0.010, off: 0.004), 0, 0, 0.130, 0.076, ["RESTRICTIONS     KNOTS", "DIVE BELOW 10,000 FT  415", "DIVE AT 20,000 FT     320", "HOOD OPEN             300", "NO SPINS WITH DROP TANK"], size: 0.0056)
        c.pocket(c.wall(-1, -0.410, 0.150), 0.200, 0.130)
        c.pipes(-1, [-0.345, -0.360], from: -0.95, to: 0.42, radius: 0.0050, .rubber)
        c.pipes(-1, [-0.505, -0.520, -0.535], from: -0.95, to: 0.42, radius: 0.0040, .aluminium)
    }

    /// Black on top, green below.
    private static func consoleF6F(_ c: inout CockpitBuilder, _ side: Float, _ green: Finish, _ black: Finish) -> Place {
        c.console(side, inner: 0.285, outer: 0.470, top: -0.660, bottom: -1.05, from: -0.46, to: 0.34, green)
        return c.console(side, inner: 0.278, outer: 0.474, top: -0.600, bottom: -0.670, from: -0.47, to: 0.35, black)
    }

    private static func rightSideF6F(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish, _ box: Finish) {
        // Engine and fuel, on a panel that narrows downward.
        let engine = c.plate(.facing(0.340, -0.655, -0.645, tilt: 32, turn: -16), CockpitBuilder.softened([Float2(-0.085, -0.128), Float2(0.095, -0.128), Float2(0.108, 0.060), Float2(0.070, 0.128), Float2(-0.100, 0.128), Float2(-0.108, 0.060)], radius: 0.014), thick: 0.014, black)
        c.mount(.cylinderHeadUS([(0, -62), (100, -35), (200, 0), (300, 40), (350, 58)]), on: engine, -0.050, 0.076)
        c.mount(.gaugeUS("OIL", unit: "P.S.I.", [(0, -150), (200, 150)], every: 10, numbers: [0, 50, 100, 150, 200], good: 75...100, redline: 110) { $0.oilPressure.psi }, on: engine, 0.036, 0.034)
        c.mount(.gaugeUS("OIL IN", unit: "°C", [(0, -75), (100, 75)], every: 10, numbers: [0, 50, 100], good: 60...85, redline: 95) { $0.oilHeat }, on: engine, -0.056, 0.004)
        c.mount(.gaugeUS("FUEL", unit: "P.S.I.", [(0, -125), (25, 125)], every: 1, numbers: [0, 5, 10, 15, 20, 25], good: 16...18) { $0.rpm > 400 ? 17 : 0 }, on: engine, -0.050, -0.060)
        c.mount(.fuelThreeTanksUS(wing: 87.5, reserve: 75), on: engine, 0.044, -0.056)
        c.lamp(engine, 0.080, 0.070, radius: 0.0055, 0xE02A18) { $0.fuel < 50 / 250 }
        c.notice(engine, 0.050, 0.092, 0.050, 0.022, ["RESERVE TANK", "75 GAL."], size: 0.0040)

        let top = consoleF6F(&c, 1, green, black)
        let power = c.box(top.moved(0, 0.235, 0).leaned(-16), 0.170, 0.150, 0.045, corner: 0.006, box)
        c.mount(.gaugeUS("VOLTS", unit: "D.C.", [(0, -100), (30, 100)], every: 2, numbers: [0, 10, 20, 30]) { $0.rpm > 900 ? 28 : 24 }, on: power, -0.048, 0.034)
        c.mount(.gaugeUS("AMPS", unit: "D.C.", [(0, -100), (200, 100)], every: 20, numbers: [0, 50, 100, 150, 200]) { $0.rpm > 900 ? 62 : 0 }, on: power, 0.022, 0.034)
        c.toggle(power, 0.068, 0.036, "BATTERY", above: "ON", size: 1.2, capSize: 0.0030)
        c.toggles(power, -0.066, -0.016, apart: 0.0265, ["GEN", "PITOT", "FUEL PUMP", "OIL DIL", "STARTER", "PRIMER"], capSize: 0.0030)
        c.toggles(power, -0.066, -0.052, apart: 0.0265, ["RUNNING", "FORM", "SECTION", "APPROACH", "COCKPIT", "CHART"], capSize: 0.0030)
        let radio = c.box(top.moved(0, 0.060), 0.165, 0.170, 0.040, box)
        for (i, name) in ["VOLUME", "CHANNEL", "MHF TUNE", "RANGE"].enumerated() {
            c.knob(radio, i % 2 == 0 ? -0.040 : 0.040, i < 2 ? 0.044 : -0.036, radius: i < 2 ? 0.019 : 0.015, at: Float(i) * 50 - 60, caption: name, capSize: 0.0036, marks: 8)
        }
        c.toggle(radio, 0, 0.050, "VHF", above: "MHF", size: 1.2, capSize: 0.0034)
        c.lamp(radio, 0, 0.004, radius: 0.006, 0xE8A020, caption: "ON", capSize: 0.0034) { $0.rpm > 0 }
        let codes = c.box(top.moved(0, -0.120), 0.165, 0.150, 0.036, box)
        c.knob(codes, -0.040, 0.030, radius: 0.020, at: 60, caption: "IFF CODE", capSize: 0.0036, marks: 6)
        c.guarded(codes, 0.030, 0.034, "EMERGENCY", capSize: 0.0036)
        c.guarded(codes, 0.030, -0.026, "DESTROY", capSize: 0.0036)
        c.toggles(codes, -0.052, -0.040, apart: 0.030, ["IFF", "ZB"], capSize: 0.0034)

        // On the wall: the crank of the hood, oxygen, the hand pump.
        let crank = c.wall(1, -0.300, -0.180, off: 0.014)
        c.turned(crank, [(0.030, 0), (0.030, 0.006), (0.012, 0.010), (0.012, 0.020), (0.0001, 0.021)], sides: 26, box)
        c.strap([crank.point(0, 0, 0.018), crank.point(-0.085, 0.030, 0.022)], normal: crank.out, width: 0.018, thick: 0.007, bends: false, .steel)
        c.turned(crank.moved(-0.085, 0.030, 0.024), [(0.006, 0), (0.006, 0.006), (0.0115, 0.008), (0.0125, 0.040), (0.0100, 0.046), (0.0001, 0.047)], sides: 18, .phenolic)
        c.label("COCKPIT HOOD", c.wall(1, -0.345, -0.180, off: 0.004), 0, 0, size: 0.0052)
        let oxygen = c.box(c.wall(1, -0.455, -0.500, off: 0.004), 0.120, 0.120, 0.055, corner: 0.02, round: 0.006, box)
        c.mount(.gaugeUS("OXYGEN", unit: "P.S.I.", [(0, -130), (2_000, 130)], every: 200, numbers: [0, 1_000, 2_000], redline: 300) { _ in 1_620 }, on: oxygen, 0, 0.010)
        c.knob(oxygen, -0.030, -0.044, radius: 0.011, at: 30, Finish(.paint, 0x2E6E3A, gloss: 0.4, wear: 0.2))
        c.hose([Float3(0.405, -0.500, -0.49), Float3(0.350, -0.575, -0.44), Float3(0.292, -0.585, -0.30), Float3(0.270, -0.570, -0.10), Float3(0.225, -0.50, 0.03), Float3(0.205, -0.42, 0.08)], radius: 0.0140)
        c.lever(.wall(1, 0.274, -0.700, 0.030), 0, 0, length: 0.036, along: 90, knob: .bar, size: 0.012, .red) { _ in 20 }
        c.label("HYDRAULIC HAND PUMP", .wall(1, 0.276, -0.640, 0.030), 0, 0, size: 0.0042)
        c.placard(c.wall(1, -0.285, 0.060, off: 0.004), 0, 0, 0.140, 0.072) { p in
            p.fill(0xDAD5C2)
            p.text("CHECK OFF BEFORE LANDING", Float2(0, 0.027), size: 0.0060, 0x1C1C1C)
            for (i, line) in ["WHEELS - DOWN", "FLAPS - DOWN", "PROP - 2400", "MIXTURE - AUTO RICH", "HOOK - DOWN (CARRIER)"].enumerated() { p.text(line, Float2(0, 0.0145 - Float(i) * 0.0105), size: 0.0054, 0x1C1C1C) }
        }
        c.pipes(1, [-0.375, -0.390], from: -0.95, to: 0.42, radius: 0.0050, .rubber)
        c.pipes(1, [-0.520], from: -0.40, to: 0.42, radius: 0.0070, .aluminium)
    }

    /// Armour over the whole height with a black pad, and the solid back of the fuselage: nobody looks past it.
    private static func behindF6F(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish) {
        let wall: Float = 0.462, back = CockpitBuilder.arch(z: wall, half: 0.392, sill: -0.200, top: 0.200, square: 2.35)
        c.solid.flat(Array(back.reversed()), normal: Float3(0, 0, -1), black, part: 0)
        for (x, top) in [(Float(-0.24), Float(0.13)), (0.24, 0.13)] { c.bar([Float3(x, -0.24, wall - 0.006), Float3(x, top, wall - 0.006)], width: 0.030, depth: 0.018, screws: 0.05, black) }
        c.bar([Float3(-0.37, -0.115, wall - 0.006), Float3(0.37, -0.115, wall - 0.006)], width: 0.030, depth: 0.018, screws: 0.05, black)

        let armour = Finish(.paint, 0x59643A, gloss: 0.22, wear: 0.15), plate = Place.behind(0, -0.34, 0.300, tilt: 9)
        c.slab(plate, CockpitBuilder.softened([Float2(-0.245, -0.50), Float2(0.245, -0.50), Float2(0.245, 0.16), Float2(0.205, 0.30), Float2(0.150, 0.43), Float2(0.100, 0.490), Float2(-0.100, 0.490), Float2(-0.150, 0.43), Float2(-0.205, 0.30), Float2(-0.245, 0.16)], radius: 0.05), height: 0.011, armour)
        for side: Float in [-1, 1] {
            for (x, y) in [(Float(0.222), Float(0.130)), (0.222, -0.040), (0.186, 0.300), (0.128, 0.430)] { c.screw(plate.moved(side * x, y, 0.011), 0, 0, size: 0.010) }
        }
        c.headrest(.behind(0, 0.005, 0.274, tilt: 7), 0.235, 0.160, plate: black, pad: .blackLeather)
        c.tube([Float3(-0.30, -0.18, 0.44), Float3(-0.315, -0.05, 0.44), Float3(-0.27, 0.09, 0.44)], radius: 0.010, bends: true, clamps: .aluminium, .rubber)
    }
}
