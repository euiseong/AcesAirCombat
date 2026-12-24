import simd

/// Vought F-8E Crusader, 1966. The panel follows the drawing of the F-8B, the nearest one known, with the larger radar
/// scope of the E; `mm` is from the middle of the attitude indicator.
extension Cockpits {
    static func f8e(_ c: inout CockpitBuilder) {
        let gray = Finish(.paint, 0x8A8D8F, gloss: 0.26, wear: 0.38)        // dark gull gray
        let black = Finish(.paint, 0x1C1D1E, gloss: 0.26, wear: 0.42)
        let frame = Finish(.paint, 0x1A1A1A, gloss: 0.20, wear: 0.38)
        c.night = .red
        c.lamps = [Float3(-0.30, -0.22, -0.42), Float3(0.30, -0.22, -0.42), Float3(0, -0.46, -0.42)]

        // MARK: The room, at the very front of the aircraft
        c.walls([
            (-1.05, [(0.235, -0.24), (0.290, -0.40), (0.310, -0.60), (0.29, -0.82), (0.23, -1.00)]),
            (-0.75, [(0.325, -0.22), (0.372, -0.40), (0.385, -0.60), (0.35, -0.84), (0.28, -1.00)]),
            (-0.45, [(0.362, -0.21), (0.402, -0.40), (0.412, -0.60), (0.37, -0.84), (0.29, -1.00)]),
            (0.02, [(0.370, -0.20), (0.408, -0.40), (0.416, -0.60), (0.37, -0.84), (0.29, -1.00)]),
            (0.50, [(0.355, -0.20), (0.390, -0.40), (0.396, -0.60), (0.36, -0.84), (0.28, -1.00)]),
        ], gray, frames: gray.dyed(0x7C7F81), stringers: [1])
        c.floor(-0.99, [(-1.04, 0.32), (0.49, 0.35)], gray.dyed(0x585B5D))
        canopyF8E(&c, gray, frame)
        // The padded roll follows the arch of the panel.
        c.coaming(
            edge: [Float3(0, -0.094, -0.628), Float3(0.066, -0.095, -0.628), Float3(0.094, -0.134, -0.618), Float3(0.180, -0.176, -0.606), Float3(0.268, -0.222, -0.596), Float3(0.338, -0.300, -0.588)],
            front: [Float3(0, -0.146, -1.02), Float3(0.08, -0.147, -1.02), Float3(0.150, -0.150, -1.00), Float3(0.215, -0.166, -0.86), Float3(0.285, -0.190, -0.70), Float3(0.345, -0.215, -0.60)],
            roll: 0.0115, drop: (0.035, 0.060), crown: 0.002, Finish(.crackle, 0x151515, gloss: 0.08, wear: 0.10), lip: Finish(.leather, 0x1E1D1C, gloss: 0.20, wear: 0.15))
        sightF8E(&c, black)

        // MARK: The panel
        let rear: [Float2] = [Float2(0.335, -0.50), Float2(0.335, -0.262), Float2(0.268, -0.212), Float2(0.185, -0.186), Float2(0.110, -0.158), Float2(0.076, -0.124)]
        c.slab(.facing(0, 0, -0.728), rear + rear.reversed().map { Float2(-$0.x, $0.y) }, height: 0.004, black.dyed(0x101010))
        let half: [Float2] = [Float2(0.318, -0.112), Float2(0.320, 0.058), Float2(0.268, 0.128), Float2(0.180, 0.172), Float2(0.105, 0.206), Float2(0.066, 0.222)]
        let panel = c.plate(.facing(0, -0.360, -0.680, tilt: 5), CockpitBuilder.softened(half + half.reversed().map { Float2(-$0.x, $0.y) }, radius: 0.012), black)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000, Bezel(screws: dial.radius > 0.028 ? 4 : 0)) }
        c.mount(.attitudeDirectorUS(130, ball: 102, showsHeading: false, showsTurn: false), boxed: Float2(0.130, 0.130), on: panel, 0, 0)
        mount(.airspeedMachUS(74, [(0, -52), (80, -30), (100, 0), (150, 90), (200, 138), (250, 172), (300, 200), (400, 238), (500, 263), (600, 283), (700, 299), (850, 318)],
                              numbers: [100, 150, 200, 250, 300, 400, 500, 600, 800], mach: 0.4...1.8, redline: 725), -106, 21)
        mount(.pointerAltimeterUS(74), -106, -62)
        mount(.radarAltimeterUS(72), -106, 108)
        mount(.angleOfAttackUS(50, [(0, 210), (10, 120), (13.25, 90), (30, -45)], marks: [(13.25, Ink.yellow), (18, Ink.orange), (22, Ink.red)], units: attackF8E), -180, 56)
        mount(.tachometerJetUS(50), -240, 56)
        mount(.jetGaugeUS(50, "PRESS", "RATIO", [(1.2, 90), (2.0, 225), (3.0, 360), (3.4, 405)], every: 0.1, numbers: [1.2, 1.6, 2.0, 2.4, 3.0, 3.4], digits: 1, figure: 0.14) { 1.2 + 1.25 * $0.blow }, -240, -10)
        mount(.jetGaugeUS(50, "EXH TEMP", "°C × 100", [(0, 30), (10, 330)], every: 0.5, numbers: [0, 2, 4, 6, 8, 10], redline: 6.5) { $0.exhaust / 100 }, -240, -76)
        mount(.climbJetUS(50), -180, -10)
        mount(.accelerometerJetUS(50, limits: (-3, 6.4)), -180, -78)
        mount(.jetGaugeUS(38, "OIL", "PSI × 10", [(0, 215), (100, 505)], every: 10, numbers: [0, 50, 100], factor: 0.1, figure: 0.20, redline: 34) { $0.oilPressure.psi }, -172, 118)
        mount(.courseIndicatorUS(62), 110, 106)
        mount(.radioMagneticUS(74), 107, 22)
        mount(.turnAndBankUS().sized(58), 118, -56)
        mount(.clockUS().sized(50), 180, 56)
        mount(.jetGaugeUS(50, "MAIN FUEL", "LBS × 100", [(0, 210), (35, 495)], every: 1, numbers: [0, 10, 20, 30], redline: 5) { $0.tank(0...0.40) * 35 }, 180, -10)
        mount(.jetGaugeUS(50, "TRANSFER", "LBS × 100", [(0, 210), (60, 495)], every: 2, numbers: [0, 20, 40, 60]) { $0.tank(0.40...1) * 52.6 }, 240, -10)
        mount(.fuelFlowUS(50, [(0, 0), (2, 180), (4, 232), (6, 266), (8, 292), (10, 313), (12, 330)], numbers: [0, 1, 2, 4, 8, 12], most: 8.4), 180, -76)
        mount(.jetGaugeUS(50, "OXYGEN", "LITERS", [(0, -90), (5, 90)], every: 0.5, numbers: [0, 1, 2, 3, 4, 5], redline: 0.8) { _ in 3.8 }, 240, -76)
        for (y, name) in [(Float(-6), "PC 1"), (-38, "PC 2"), (-70, "UTIL")] {
            c.mount(.jetGaugeUS(32, name, "", [(0, 215), (4, 505)], every: 0.5, numbers: [0, 2, 4], figure: 0.26) { $0.rpmShare > 0.3 ? 3 * ($0.isDamaged && name == "PC 2" ? 0.4 : 1) : 0 },
                    on: panel, 0.290, y / 1_000, Bezel(width: 0.0032, height: 0.006, screws: 0))
        }
        lampsF8E(&c, panel)
        radarF8E(&c, panel, black)

        // Between the knees: the weapons.
        let pedestal = c.plate(.facing(0, -0.582, -0.672, tilt: 10), CockpitBuilder.rectangle(0.192, 0.212, corner: 0.012), thick: 0.028, black)
        c.knob(pedestal, -0.052, 0.054, radius: 0.0175, at: -45, marks: 9)
        for (i, name) in ["OFF", "GUNS", "RKTS", "HEAT", "BOMBS"].enumerated() {
            let way = Painter.onDial(0.0325, Float(i) * 67.5 - 135)
            c.label(name, pedestal, -0.052 + way.x, 0.054 + way.y, size: 0.0028)
        }
        c.label("ARMAMENT SELECTOR", pedestal, -0.048, 0.094, size: 0.0028)
        c.mount(rangeF8E(), boxed: Float2(0.050, 0.030), on: pedestal, 0.040, 0.066, height: 0.006, screws: false)
        c.lamp(pedestal, 0.022, 0.032, radius: 0.0055, 0x3FBF50, caption: "L READY") { ($0.missiles.first ?? 0) > 0 && $0.missileIsReady }
        c.lamp(pedestal, 0.062, 0.032, radius: 0.0055, 0x3FBF50, caption: "R READY") { ($0.missiles.first ?? 0) > 1 && $0.missileIsReady }
        c.guarded(pedestal, -0.066, -0.020, "MASTER ARM")
        c.toggles(pedestal, -0.030, -0.016, apart: 0.031, ["UPPER", "LOWER", "CHARGE", "WING STA"], capSize: 0.0026)
        c.guarded(pedestal, -0.066, -0.070, "SALVO", cover: .yellow)
        c.knob(pedestal, -0.018, -0.064, radius: 0.012, at: 60, caption: "MISSILE VOL", marks: 6)
        c.toggles(pedestal, 0.022, -0.062, apart: 0.030, ["NOSE CAM", "TAIL ARM"], capSize: 0.0026)
        for x: Float in [-0.078, 0.078] { c.lamp(pedestal, x, -0.096, radius: 0.0035, 0xE8A020) { _ in false } }

        leftSideF8E(&c, gray, black)
        rightSideF8E(&c, gray, black)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -0.98, -0.34), hand: Float3(0, -0.480, -0.385), .american, tube: black)
        c.pedals(y: -0.84, z: -0.94, apart: 0.155)
        let shell = Finish(.paint, 0x2A2C2D, gloss: 0.26, wear: 0.5), head = Float2(0.27, 0.25)
        c.ejectionSeat(y: -0.80, z: 0.13, width: 0.40, lean: 16, head: head, shell, cushion: Finish(.cloth, 0x5A5B45, gloss: 0.05, wear: 0), headrest: .blackLeather, handles: [])
        c.curtainLoops(y: -0.80, z: 0.13, lean: 16, head: head)
    }

    /// Set so that an approach at the right speed, with the wing tilted up, reads 13.25 and the stall about 22.
    private static func attackF8E(_ r: PanelReadings) -> Double { 1.0 + 1.1 * (r.alpha * 180 / .pi - 6.9 * r.gear * r.flaps) }

    private static func rangeF8E() -> Dial {
        var d = Dial(radius: 0.020, .american, face: 0x101112)
        d.counter(0, 0.08, digits: 3, cell: Float2(0.36, 0.44)) { ($0.targetRange ?? 0) / 185.2 }
        d.cover([Float2(0.170, -0.155), Float2(0.200, -0.155), Float2(0.200, -0.125), Float2(0.170, -0.125)], Ink.white)
        d.word("RANGE NM", 0, -0.42, size: 0.14)
        return d
    }

    /// A flat pane in the shape of a church window lying back, one bent bar all round it, and curved glass from there to the
    /// hoop. The canopy's own frame carries the mirrors. The fuselage begins where the canopy ends.
    private static func canopyF8E(_ c: inout CockpitBuilder, _ gray: Finish, _ black: Finish) {
        let rubber = Finish(.rubber, 0x222323, gloss: 0.2, wear: 0)
        // Half its width at places along the slope, 0 at the nose and 1 on top.
        let sides: [(Float, Float)] = [(0, 0.150), (0.18, 0.164), (0.36, 0.170), (0.52, 0.166), (0.66, 0.152), (0.78, 0.130), (0.88, 0.100), (0.96, 0.056)]
        func on(_ along: Float, _ x: Float) -> Float3 { Float3(x, -0.142 + 0.314 * along, -1.010 + 0.560 * along) }
        let window = CockpitBuilder.rounded(sides.map { on($0.0, -$0.1) } + [on(0.985, 0)] + sides.reversed().map { on($0.0, $0.1) }, steps: 3)
        c.pane(window, tint: 0xE4EEE8)
        c.bar(window, width: 0.024, depth: 0.045, screws: 0.09, black)
        c.bar(window.map { $0 * Float3(0.90, 1, 1) + Float3(0, 0.004, 0) }, width: 0.006, depth: 0.050, rubber)
        c.bar([on(0, -0.150), on(0, 0.150)], width: 0.020, depth: 0.03, black)
        let hoop = CockpitBuilder.arch(z: -0.515, half: 0.358, sill: -0.205, top: 0.192, square: 2.1, lean: 0.090, points: window.count - 1)
        c.dome([window, zip(window, hoop).map { ($0 + $1) / 2 + Float3($0.x * 0.10, 0.012, 0) }, hoop])
        c.bar(hoop, width: 0.022, depth: 0.040, screws: 0.09, black)
        for side: Float in [-1, 1] {
            c.bar([Float3(side * 0.150, -0.142, -1.010), Float3(side * 0.250, -0.172, -0.78), Float3(side * 0.330, -0.196, -0.60), Float3(side * 0.362, -0.205, -0.50)], width: 0.028, depth: 0.034, bends: true, screws: 0.11, black)
        }
        let bow = CockpitBuilder.arch(z: -0.470, half: 0.362, sill: -0.200, top: 0.194, square: 2.1, lean: 0.090, points: 30)
        c.bar(zip(CockpitBuilder.arch(z: -0.515, half: 0.360, sill: -0.205, top: 0.200, square: 2.1, lean: 0.090, points: 30), bow).map { ($0 + $1) / 2 }, width: 0.012, depth: 0.03, rubber)
        c.bar(bow, width: 0.030, depth: 0.036, screws: 0.11, black)
        let rows = [(Float(-0.450), Float(0.362), Float(0.198), Float(0.090)), (-0.24, 0.372, 0.235, 0.04), (-0.04, 0.376, 0.252, 0.01), (0.20, 0.372, 0.250, 0), (0.46, 0.358, 0.225, 0)]
            .map { z, half, top, lean in CockpitBuilder.arch(z: z, half: half, sill: -0.188, top: top, square: 2.15, lean: lean, points: 30) }
        c.dome(rows)
        // Inside the glass, which would dye it green.
        c.bar(rows[4].map { Float3($0.x * 0.955, $0.y - 0.045 * max($0.y, 0), $0.z) }, width: 0.055, depth: 0.045, screws: 0.09, black)
        for side: Float in [-1, 1] {
            let rail = rows.map { Float3(-$0[0].x * side, -0.190, $0[0].z) }
            c.bar(rail, width: 0.044, depth: 0.032, screws: 0.13, black)
            c.tube(rail.map { $0 + Float3(-side * 0.024, 0.011, 0) }, radius: 0.006, rubber)
            for z: Float in [-0.30, 0.04, 0.32] { c.box(.wall(side, 0.355, -0.218, z), 0.030, 0.026, 0.013, corner: 0.005, round: 0.003, .steel) }
        }
        // Behind it a bulkhead closes the view, with the strut that balances the canopy.
        c.ribbedBulkhead(z: 0.496, half: 0.366, sill: -0.240, top: 0.232, square: 2.15, ribs: [-0.20, 0, 0.20], gray, rib: gray.dyed(0x7C7F81))
        c.box(.behind(0, -0.080, 0.486), 0.24, 0.10, 0.030, black)
        for side: Float in [-1, 1] {
            c.tube([Float3(side * 0.290, -0.240, 0.18), Float3(side * 0.290, -0.05, 0.37)], radius: 0.012, .steel)
            c.tube([Float3(side * 0.290, -0.05, 0.37), Float3(side * 0.290, 0.055, 0.447)], radius: 0.007, .aluminium)
        }
        let eye = Float3(Posture.of("f8e").shift)      // the mirrors are measured from there
        for mirror in CockpitMirror.hung(in: "f8e") {
            // The one in the middle hangs from the top of the pane's bar, those at the sides from the hoop.
            let foot = CockpitBuilder.foot(of: mirror, from: eye, on: window + hoop), back = eye + mirror.center - mirror.normal * 0.016
            c.tube([foot, simd_mix(foot, back, Float3(repeating: 0.5)) + Float3(0, 0.004, 0), back], radius: 0.006, bends: true, black)
            c.box(Place(origin: foot, right: Float3(1, 0, 0), up: Float3(0, 1, 0)), 0.030, 0.016, 0.008, black)
        }
        c.standbyCompass(.facing(0.142, -0.084, -0.690, tilt: 4, turn: -11), black)
        c.tube([Float3(0.150, -0.100, -0.705), Float3(0.162, -0.128, -0.92)], radius: 0.005, black)
    }

    /// A square-cut black head with a round lens under a clear plate. The marks are those of the tactical manual.
    private static func sightF8E(_ c: inout CockpitBuilder, _ black: Finish) {
        let z: Float = -0.590
        let body = c.box(.facing(0, -0.0755, z - 0.082), 0.092, 0.035, 0.098, corner: 0.004, round: 0.002, black)
        c.knob(body, -0.030, 0.002, radius: 0.0085, at: -30, black)
        c.knob(body, 0.030, 0.002, radius: 0.0085, at: 50, black)
        c.label("FIXED  GYRO", body, 0, 0.010, size: 0.0022)
        c.label("SIGHT UNIT", body, 0, -0.010, size: 0.0024)
        let deck = Place.flat(0, -0.058, z - 0.020)
        c.turned(deck, [(0.040, 0), (0.040, 0.006), (0.037, 0.009), (0.033, 0.009), (0.033, 0.002)], sides: 36, black)
        c.turned(deck, [(0.033, 0.002), (0.021, 0.006), (0.0001, 0.008)], sides: 36, Finish(.paint, 0x1B2430, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        let plate = Place.facing(0, 0.000, z, tilt: -42)
        c.reflector(Gunsight(glass: plate, size: Float2(0.100, 0.100)) { _ in
            let low = [Float(135), 225].map { (Painter.onDial(10, $0), Painter.onDial(50, $0)) }
            return [.dot(0, 0, radius: 1.1), .ring(radius: 10, width: 0.9, from: -35, to: 35), .ring(radius: 10, width: 0.9, from: 145, to: 215), .ring(radius: 50, width: 0.9, from: 122.5, to: 237.5)]
                + low.map { SightMark.line($0.0.x, $0.0.y, $0.1.x, $0.1.y, width: 0.9) } + [Float(-20), -30, -40].map { SightMark.line(-6, $0, 6, $0, width: 0.9) }
        }, frame: nil)
        for side: Float in [-1, 1] {
            // Cheeks cut square, which carry the plate.
            let cheek = Place(origin: Float3(side * 0.0525, -0.058, z - 0.022), right: Float3(0, 0, -side), up: Float3(0, 1, 0))
            c.slab(cheek, [Float2(-side * 0.040, -0.030), Float2(side * 0.040, -0.030), Float2(side * 0.034, 0.020), Float2(side * 0.012, 0.048), Float2(-side * 0.018, 0.076), Float2(-side * 0.028, 0.070), Float2(-side * 0.040, 0.010)], height: 0.003, round: 0.0008, black)
        }
        c.approachIndexer(.facing(-0.128, -0.093, -0.622, tilt: 2, turn: 10), black) { attackF8E($0) - 13.25 }
        c.box(.flat(-0.128, -0.152, -0.634), 0.018, 0.018, 0.030, black)
    }

    private static func radarF8E(_ c: inout CockpitBuilder, _ panel: Place, _ black: Finish) {
        let bezel = Finish(.paint, 0x54585B, gloss: 0.30, wear: 0.35)
        let hood = c.box(panel.moved(0, 0.195), 0.137, 0.137, 0.040, corner: 0.010, round: 0.003, black)
        c.mount(Scope(radius: 0.0530, halfAngle: 45, range: 18_520, color: 0x7BE08A), on: hood, 0, 0, Bezel(width: 0.0085, height: 0.013, finish: bezel, screws: 0))
        for (x, y) in [(Float(-1), Float(-1)), (1, -1), (1, 1), (-1, 1)] { c.knob(hood, x * 0.0565, y * 0.0565, radius: 0.0075, at: x * 40 + y * 20, black) }
        for (i, name) in ["BRT", "GAIN", "ANT", "RNG"].enumerated() { c.label(name, hood, i % 2 == 0 ? -0.0430 : 0.0430, i < 2 ? 0.0640 : -0.0645, size: 0.0024) }
        // The strip of lamps under the scope.
        let strip = c.box(panel.moved(0, 0.097), 0.128, 0.040, 0.004, black)
        for (i, name) in ["LOCK", "IN RANGE", "BREAK", "HOME"].enumerated() {
            c.signal(strip, -0.045 + Float(i) * 0.030, 0.008, 0.028, 0.015, name, [0x3FBF50, 0x3FBF50, 0xD02018, 0xE8A020][i], capSize: 0.0030) { r in
                i == 0 ? r.tracks(within: 18_520, 45) : i == 1 ? r.missileIsReady : i == 2 ? (r.targetRange ?? 9_999) < 350 : false
            }
        }
        c.label("RADAR   AN/APQ-94", strip, 0, -0.0105, size: 0.0036)
    }

    /// Lamps, windows and guarded switches along the edge of the panel.
    private static func lampsF8E(_ c: inout CockpitBuilder, _ panel: Place) {
        c.mount(.gearWindowsUS(46), boxed: Float2(0.046, 0.030), on: panel, -0.291, -0.010, height: 0.005, screws: false)
        for (y, name, ink, isOn) in [
            (Float(-0.043), "WHEELS\nWING DROOP", 0xD02018 as UInt32, { r in r.gear < 0.98 && r.height < 300 && r.airspeed.knots < 210 && sin(r.flightTime * 9) > 0 } as (PanelReadings) -> Bool),
            (-0.067, "SPEED\nBRAKE", 0xE8A020, { $0.airbrake > 0.05 }), (-0.091, "BOOST\nPUMPS", 0xE8A020, { $0.rpmShare < 0.3 }),
        ] { c.signal(panel, -0.290, y, 0.042, 0.021, name, ink, capSize: 0.0034, isOn: isOn) }
        c.signal(panel, -0.112, 0.166, 0.042, 0.016, "FIRE", 0xD02018, capSize: 0.0050) { $0.onFire }
        c.signal(panel, 0.092, 0.177, 0.038, 0.012, "FUEL PUMP", 0xE8A020, capSize: 0.0032) { $0.rpmShare < 0.3 }
        c.signal(panel, 0.092, 0.163, 0.038, 0.012, "LOW FUEL", 0xE8A020, capSize: 0.0032) { $0.fuel < 0.17 }
        c.signal(panel, 0.290, 0.024, 0.040, 0.018, "OXYGEN\nLOW", 0xE8A020, capSize: 0.0034) { _ in false }
        c.signal(panel, 0.290, 0.050, 0.040, 0.018, "HYDRAULIC", 0xE8A020, capSize: 0.0034) { $0.isDamaged }
        c.guarded(panel, 0.172, 0.114, "FUEL DUMP")
        c.guarded(panel, 0.206, 0.114, "TRANSFER")
        c.toggle(panel, 0.240, 0.110, "PITOT HT", capSize: 0.0024)
        c.mount(.flapWindowsUS(40, names: ["WING"], down: "UP 7°"), boxed: Float2(0.040, 0.026), on: panel, -0.044, -0.091, height: 0.005, screws: false)
        c.placard(panel, 0.040, -0.090, 0.014, 0.034) { p in
            p.fill(0x101112)
            for i in 0...6 { p.line(Float2(-0.005, Float(i) * 0.0046 - 0.0138), Float2(i % 3 == 0 ? 0.001 : -0.002, Float(i) * 0.0046 - 0.0138), width: 0.0006, Ink.white) }
            p.shape([Float2(0.005, -0.0040), Float2(0.005, 0.0004), Float2(0.0015, -0.0018)], Ink.white)
        }
        c.label("NOSE TRIM", panel, 0.040, -0.1095, size: 0.0022)
        // The strip that throws the canopy off lies along the rim.
        let strip = c.box(panel.moved(-0.286, 0.083).turned(-51), 0.072, 0.017, 0.008, corner: 0.006, .yellow)
        c.stripes(strip, 0.064, 0.0145)
        c.label("CANOPY\nEMERG", panel, -0.252, 0.102, size: 0.0026)
    }

    private static func leftSideF8E(_ c: inout CockpitBuilder, _ gray: Finish, _ black: Finish) {
        let grip = Finish(.paint, 0x1A1A1A, gloss: 0.42, wear: 0.15)
        // Wheels: a round knob that lights up while they move.
        let gear = c.plate(.facing(-0.352, -0.470, -0.620, tilt: 10, turn: 26), CockpitBuilder.rectangle(0.084, 0.170, corner: 0.010), black)
        c.lever(c.box(gear.moved(0.006, 0.020), 0.030, 0.096, 0.004, black), 0, 0, length: 0.046, knob: .wheel, size: 0.0165, Finish(.paint, 0xD8D4C8, gloss: 0.6, wear: 0.1)) { 32 - $0.gearLever * 64 }
        c.label("WHEELS UP", gear, 0.006, 0.075, size: 0.0032)
        c.label("DOWN", gear, 0.006, -0.036, size: 0.0032)
        c.lamp(gear, -0.026, 0.030, radius: 0.0055, 0xD02018, caption: "UNSAFE") { $0.gear > 0.02 && $0.gear < 0.98 }
        let brake = gear.moved(0, -0.060)
        c.tube([brake.origin, brake.point(0, 0, 0.026)], radius: 0.0048, .steel)
        c.stripedTube([brake.point(-0.028, 0, 0.028), brake.point(0, 0, 0.030), brake.point(0.028, 0, 0.028)], radius: 0.0080)
        c.label("EMERGENCY BRAKE", gear, 0, -0.078, size: 0.0028)

        let top = c.plainConsole(-1, inner: 0.215, outer: 0.408, top: -0.585, bottom: -0.97, from: -0.560, to: 0.40, gray, deck: black)
        func at(_ z: Float, _ x: Float = 0) -> Place { top.moved(x, -0.08 - z) }
        c.quadrant(c.wall(-1, -0.560, -0.335, off: 0.030), width: 0.220, height: 0.130, black, sweep: 60, [(.barrel, 0.0225, 0.120, grip, "OFF   IDLE   MIL   A/B", { $0.throttleLever * 0.82 + $0.boost * 0.18 })])
        let droop = c.controlPanel(at(-0.500, 0.036), 0.108, 0.090, "CRUISE DROOP")
        c.toggles(droop, -0.030, 0.004, apart: 0.030, ["DROOP", "BRAKE", "TAXI LT"], capSize: 0.0028)
        let trim = c.controlPanel(at(-0.170, 0.030), 0.120, 0.090, "RUDDER TRIM")
        c.knob(trim, -0.026, -0.006, radius: 0.020, at: 0, marks: 9, black)
        c.toggles(trim, 0.022, 0.004, apart: 0.026, ["YAW", "ROLL"], capSize: 0.0028)
        // The front of the whole wing goes up for take-off and landing, by a handle like the hand brake of a car.
        let wing = c.controlPanel(at(-0.045, 0.038), 0.104, 0.150, "")
        c.box(wing.moved(-0.012, -0.010), 0.020, 0.110, 0.012, black.dyed(0x101010))
        let hinge = wing.moved(-0.012, -0.058, 0.010)
        c.moving(.turn(hinge.origin, -hinge.right) { 78 - $0.flapLever * 62 }) { c in
            c.tube([hinge.origin, hinge.point(0, 0, 0.080)], radius: 0.0065, .steel)
            c.turned(hinge.moved(0, 0, 0.074), [(0.0001, 0), (0.0100, 0), (0.0125, 0.006), (0.0115, 0.030), (0.0130, 0.056), (0.0110, 0.066), (0.0001, 0.067)], sides: 18, grip)
            c.turned(hinge.moved(0, 0, 0.139), [(0.0050, 0), (0.0050, 0.008), (0.0001, 0.009)], sides: 14, .red)
        }
        c.label("WING\nINCIDENCE", wing, 0.030, 0.020, size: 0.0036)
        c.label("UP 7°\n\nDOWN", wing, 0.030, -0.022, size: 0.0036)
        let arms = c.controlPanel(at(0.100, 0.018), 0.144, 0.120, "ARMAMENT")
        for i in 0..<4 { c.guarded(arms, -0.050 + Float(i) * 0.033, 0.014, "GUN \(i + 1)", cover: i == 0 ? .red : black) }
        c.toggles(arms, -0.050, -0.034, apart: 0.033, ["COOL", "FUZE", "INTVL", "TEST"], capSize: 0.0028)
        let fuel = c.controlPanel(at(0.245, 0.018), 0.144, 0.150, "FUEL")
        c.knob(fuel, -0.034, 0.022, radius: 0.017, at: 40, caption: "TRANSFER", marks: 5, black)
        c.guarded(fuel, 0.030, 0.026, "MASTER")
        c.toggles(fuel, -0.044, -0.036, apart: 0.029, ["PROBE", "WING", "AFT", "MAIN"], capSize: 0.0028)

        c.breakerPanel(c.wall(-1, -0.345, -0.110, off: 0.004), columns: 7, rows: 3)
        c.limitsCard(c.wall(-1, -0.312, -0.375, off: 0.004), "AIRSPEED LIMITS  KIAS", ["WHEELS   220", "WING UP   220", "PROBE   300", "HOOK   300", "MAX   725"])
        c.pocket(c.wall(-1, -0.420, 0.200), 0.230, 0.150)
        c.pipes(-1, [-0.240, -0.254], from: -0.62, to: 0.46, radius: 0.0048, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.436, -0.452], from: -0.95, to: 0.46, radius: 0.0050, .aluminium)
        c.panelLamp(Float3(-0.382, -0.290, 0.03), toward: Float3(0.35, -0.7, -0.3))
        // The big handle that locks the canopy.
        c.tube([Float3(-0.372, -0.262, -0.300), Float3(-0.345, -0.266, -0.292), Float3(-0.342, -0.270, -0.180), Float3(-0.372, -0.272, -0.172)], radius: 0.0080, bends: true, black)
        c.label("CANOPY LOCK", c.wall(-1, -0.292, -0.236, off: 0.002), 0, 0, size: 0.0036, ink: 0x101010)
    }

    private static func rightSideF8E(_ c: inout CockpitBuilder, _ gray: Finish, _ black: Finish) {
        let hook = c.plate(.facing(0.352, -0.470, -0.620, tilt: 10, turn: -26), CockpitBuilder.rectangle(0.084, 0.170, corner: 0.010), black)
        c.lever(c.box(hook.moved(0, 0.024), 0.030, 0.096, 0.004, black), 0, 0, length: 0.046, knob: .bar, size: 0.0150, Finish(.paint, 0xC79A1A, gloss: 0.4, wear: 0.3)) { _ in 30 }
        c.label("ARRESTING HOOK", hook, 0, 0.079, size: 0.0028)
        c.toggles(hook, -0.018, -0.052, apart: 0.036, ["RAIN", "DEFROST"], capSize: 0.0028)

        let top = c.plainConsole(1, inner: 0.215, outer: 0.408, top: -0.585, bottom: -0.97, from: -0.560, to: 0.40, gray, deck: black)
        func at(_ z: Float, _ x: Float = 0) -> Place { top.moved(x, -0.08 - z) }
        c.transponderPanel(at(-0.495), 0.176, 0.110)
        let tacan = c.controlPanel(at(-0.375), 0.176, 0.112, "TACAN")
        c.placard(tacan, 0, 0.026, 0.050, 0.020) { p in
            p.fill(0x060606)
            p.text("0 7 7", .zero, size: 0.0110, Ink.white)
        }
        c.knob(tacan, -0.050, -0.012, radius: 0.016, at: -40, caption: "CHANNEL", marks: 10, black)
        c.knob(tacan, 0.050, -0.012, radius: 0.016, at: 40, caption: "REC  T/R", marks: 4, black)
        c.knob(tacan, 0, -0.016, radius: 0.010, at: 10, caption: "VOL", black)
        c.radioPanel(at(-0.245), 0.176, 0.132, "UHF   AN/ARC-27", "341.6", knobs: ["CHAN", "MODE", "VOL"])
        c.lightsPanel(at(-0.112), 0.176, 0.120)
        let generator = c.controlPanel(at(0.018), 0.176, 0.124, "ELECTRICAL")
        c.mount(.jetGaugeUS(46, "AMPS", "DC", [(0, -120), (100, 120)], every: 10, numbers: [0, 50, 100]) { $0.rpmShare > 0.4 ? 42 : 0 }, on: generator, -0.054, 0.004, Bezel(screws: 0))
        c.toggles(generator, -0.008, 0.012, apart: 0.030, ["MASTER", "EMERG", "INVTR"], capSize: 0.0028)
        c.lamp(generator, 0.020, -0.034, radius: 0.0050, 0xE8A020, caption: "GEN OUT") { $0.rpmShare < 0.4 }
        let climate = c.controlPanel(at(0.150), 0.176, 0.120, "CABIN AIR")
        c.knob(climate, -0.048, 0.004, radius: 0.017, at: 10, caption: "TEMP", marks: 9, black)
        c.mount(.jetGaugeUS(46, "CABIN", "FT × 1000", [(0, 0), (50, 330)], every: 5, numbers: [0, 10, 20, 30, 40]) { min($0.altitude.feet / 1_000, 8 + max($0.altitude.feet / 1_000 - 23, 0) * 0.45) }, on: climate, 0.042, -0.002, Bezel(screws: 0))
        c.hose([Float3(0.262, -0.580, 0.300), Float3(0.225, -0.545, 0.22), Float3(0.205, -0.490, 0.12), Float3(0.170, -0.41, 0.10)], Finish(.rubber, 0x3E4642, gloss: 0.2, wear: 0))

        c.breakerPanel(c.wall(1, -0.335, -0.155, off: 0.004), columns: 9, rows: 3, red: 4)
        c.limitsCard(c.wall(1, -0.312, -0.375, off: 0.004), "LANDING CHECK", ["WHEELS   DOWN", "WING   UP AND LOCKED", "HOOK   AS NEEDED", "ANGLE   13 1/4 UNITS"])
        c.pocket(c.wall(1, -0.420, 0.180), 0.240, 0.150)
        c.pipes(1, [-0.240, -0.254], from: -0.62, to: 0.46, radius: 0.0048, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(1, [-0.436, -0.450, -0.464], from: -0.95, to: 0.46, radius: 0.0042, .aluminium)
        c.panelLamp(Float3(0.382, -0.290, 0.03), toward: Float3(-0.35, -0.7, -0.3))
    }
}
