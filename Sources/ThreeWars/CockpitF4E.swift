import simd

/// McDonnell Douglas F-4E Phantom II, front seat, 1972. Positions on the panel were measured on drawings in the flight
/// manual; `mm` is from the point between the attitude indicator and the compass.
extension Cockpits {
    static func f4e(_ c: inout CockpitBuilder) {
        let gray = Finish(.paint, 0x8A8D8F, gloss: 0.26, wear: 0.35)        // dark gull gray
        let light = Finish(.paint, 0x8F9294, gloss: 0.24, wear: 0.30)
        let black = Finish(.paint, 0x1E1F20, gloss: 0.26, wear: 0.45)
        let shield = Finish(.crackle, 0x151515, gloss: 0.08, wear: 0.10)
        c.night = .red
        c.lamps = [Float3(-0.31, -0.20, -0.42), Float3(0.31, -0.20, -0.42), Float3(0, -0.44, -0.44)]

        // MARK: The room
        c.walls([
            (-1.05, [(0.300, -0.23), (0.355, -0.40), (0.365, -0.62), (0.33, -0.86), (0.27, -1.05)]),
            (-0.75, [(0.355, -0.21), (0.400, -0.40), (0.412, -0.62), (0.37, -0.88), (0.30, -1.05)]),
            (-0.45, [(0.378, -0.20), (0.418, -0.40), (0.430, -0.62), (0.39, -0.88), (0.31, -1.05)]),
            (0.02, [(0.385, -0.19), (0.424, -0.40), (0.434, -0.62), (0.39, -0.88), (0.31, -1.05)]),
            (0.56, [(0.378, -0.19), (0.414, -0.40), (0.420, -0.62), (0.38, -0.88), (0.30, -1.05)]),
        ], gray, frames: gray.dyed(0x7E8183), rivets: false)
        c.floor(-1.04, [(-1.04, 0.36), (0.55, 0.38)], gray.dyed(0x5C5F61))
        canopyF4E(&c, gray)
        c.coaming(
            edge: [Float3(0, -0.086, -0.640), Float3(0.118, -0.087, -0.640), Float3(0.150, -0.118, -0.625), Float3(0.190, -0.146, -0.612), Float3(0.290, -0.158, -0.602), Float3(0.372, -0.190, -0.590)],
            front: [Float3(0, -0.118, -0.98), Float3(0.10, -0.120, -0.97), Float3(0.16, -0.126, -0.95), Float3(0.22, -0.136, -0.91), Float3(0.29, -0.156, -0.80), Float3(0.366, -0.196, -0.66)],
            roll: 0.008, drop: (0.030, 0.070), crown: 0.003, shield, lip: Finish(.leather, 0x1C1C1C, gloss: 0.16, wear: 0.1))
        sightF4E(&c, black)

        // MARK: The panel
        // Behind the panel and under the shelf it is dark.
        let rear: [Float2] = [Float2(0.345, -0.66), Float2(0.345, -0.205), Float2(0.29, -0.172), Float2(0.20, -0.156), Float2(0.158, -0.134), Float2(0.126, -0.110)]
        c.slab(.facing(0, 0, -0.745), rear + rear.reversed().map { Float2(-$0.x, $0.y) }, height: 0.004, black.dyed(0x101010))
        let outline: [Float2] = [Float2(-0.302, -0.168), Float2(0.302, -0.168), Float2(0.302, 0.150), Float2(0.268, 0.200), Float2(-0.268, 0.200), Float2(-0.302, 0.160)]
        let panel = c.plate(.facing(0, -0.370, -0.700, tilt: 4), CockpitBuilder.softened(outline, radius: 0.02), light)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000, Bezel(screws: dial.radius > 0.03 ? 4 : 0, sides: dial.radius > 0.03 ? 44 : 30)) }
        func boxed(_ dial: Dial, _ x: Float, _ y: Float, _ size: Float2) { c.mount(dial, boxed: size, on: panel, x / 1_000, y / 1_000) }
        boxed(.attitudeDirectorUS(130, ball: 92), 0, 61, Float2(0.130, 0.130))
        boxed(.horizontalSituationUS(130), 0, -73, Float2(0.130, 0.130))
        mount(.airspeedMachUS(85, [(0, 6), (80, 30), (150, 90), (200, 130), (250, 163), (300, 190), (400, 230), (500, 262), (600, 288), (700, 312), (850, 340)],
                              numbers: [80, 100, 150, 200, 250, 300, 400, 500, 600, 700, 800], mach: 0.4...2.5, redline: 750), -123, 91)
        mount(.radarAltimeterUS(80), -209, 93)
        mount(.angleOfAttackUS(62, [(0, 270), (10, 165), (19.2, 90), (30, 0)], marks: [(7.9, Ink.green), (19.2, Ink.yellow), (22, Ink.orange), (30, Ink.red)], units: attackF4E), -120, 15)
        mount(.accelerometerJetUS(62, limits: (-3, 8)), -120, -50)
        mount(.counterAltimeterUS(85), 118, 94)
        mount(.climbJetUS(62), 115, 20)
        mount(.clockUS().sized(62), 115, -48)
        mount(.fuelTapeUS(56, 13), 270, 118)
        for x: Float in [200, 262] {
            mount(.fuelFlowUS(50, most: 9), x, 60)
            mount(.tachometerJetUS(50), x, 9)
            mount(.jetGaugeUS(50, "EXH TEMP", "°C × 100", [(0, 120), (12, 405)], every: 1, numbers: [0, 2, 4, 6, 8, 10], redline: 6.75) { $0.exhaust / 100 }, x, -50)
            mount(nozzleF4E(), x, -110)
            c.label(x < 230 ? "L" : "R", panel, x / 1_000, 0.089, size: 0.0040, ink: 0x101010)
        }
        c.mount(trueAirspeedF4E(), boxed: Float2(0.052, 0.030), on: panel, -0.268, 0.160, height: 0.006, screws: false)
        c.mount(channelF4E(), boxed: Float2(0.045, 0.032), on: panel, -0.212, 0.160, height: 0.006, screws: false)
        c.signal(panel, -0.163, 0.162, 0.034, 0.022, "WHEELS", 0xD02018, capSize: 0.0040) { $0.gear < 0.98 && ($0.airspeed.knots < 220 && $0.height < 400 || $0.gearLever > 0.5) }
        c.signal(panel, 0.200, 0.141, 0.050, 0.017, "MASTER CAUTION", 0xE8A020, capSize: 0.0034) { $0.isDamaged || $0.fuel < 0.17 || $0.onFire }
        for (i, name) in ["FIRE", "OVERHT"].enumerated() {
            for (k, x) in [Float(0.181), 0.219].enumerated() { c.signal(panel, x, 0.121 - Float(i) * 0.017, 0.036, 0.015, name, 0xD02018, capSize: 0.0036) { i == 0 ? $0.onFire && k == 0 : $0.onFire || $0.isDamaged && k == 0 } }
        }
        weaponsF4E(&c, panel, black)
        c.knob(panel, 0.098, -0.110, radius: 0.012, at: -45, caption: "BRG/DIST", marks: 4)
        c.knob(panel, 0.142, -0.110, radius: 0.012, at: 40, caption: "MODE", marks: 4)
        c.label("NAVIGATION FUNCTION", panel, 0.120, -0.145, size: 0.0030, ink: 0x141414)
        for x: Float in [-0.054, 0.054] { c.knob(panel.moved(0, 0, 0.009), x, -0.127, radius: 0.0062, .bakelite) }
        radarF4E(&c, panel, black)

        // Between the knees.
        let pedestal = c.plate(.facing(0, -0.646, -0.690, tilt: 9), CockpitBuilder.rectangle(0.252, 0.200, corner: 0.014), thick: 0.030, light)
        let stations = c.box(pedestal.moved(0, 0.048), 0.240, 0.086, 0.004, black)
        for (i, name) in ["LO", "LI", "CTR", "RI", "RO"].enumerated() {
            let x = -0.092 + Float(i) * 0.046
            c.signal(stations, x, 0.022, 0.036, 0.018, name, 0x3FBF50, capSize: 0.0050) { _ in i == 2 }
            c.signal(stations, x, -0.003, 0.036, 0.018, "ARM", 0xE8A020, capSize: 0.0040) { _ in false }
        }
        c.toggles(stations, -0.092, -0.026, apart: 0.0368, ["NOSE", "TAIL", "SAFE", "GUN CLR", "HI RATE", "CAGE"], capSize: 0.0026)
        for (i, name) in ["HYD 1", "HYD 2", "UTIL"].enumerated() {
            c.mount(.jetGaugeUS(42, name, "PSI × 1000", [(0, 215), (5, 505)], every: 0.5, numbers: [0, 1, 2, 3, 4, 5], good: 2.75...3.25) { $0.rpmShare > 0.3 ? 3 * ($0.isDamaged && i == 1 ? 0.4 : 1) : 0 },
                    on: pedestal, -0.090 + Float(i) * 0.046, -0.036, Bezel(screws: 0))
        }
        c.mount(.jetGaugeUS(42, "OIL", "PSI", [(0, 215), (100, 505)], every: 10, numbers: [0, 50, 100], good: 30...60) { $0.oilPressure.psi * 0.68 }, on: pedestal, 0.048, -0.036, Bezel(screws: 0))
        c.mount(.jetGaugeUS(42, "PNEU", "PSI × 1000", [(0, 215), (5, 505)], every: 0.5, numbers: [0, 1, 2, 3, 4, 5]) { _ in 3 }, on: pedestal, 0.094, -0.036, Bezel(screws: 0))
        c.handle(pedestal, 0, -0.080, width: 0.070, length: 0.022, .bakelite, caption: "RUDDER PEDAL ADJUST")

        kneesF4E(&c, light, black)
        leftSideF4E(&c, gray, black)
        rightSideF4E(&c, gray, black)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -1.02, -0.36), hand: Float3(0, -0.510, -0.405), .american, tube: gray)
        c.pedals(y: -0.87, z: -0.96, apart: 0.185)
        let seat = Finish(.paint, 0x26282A, gloss: 0.26, wear: 0.45), head = Float2(0.31, 0.24)
        c.ejectionSeat(y: -0.83, z: 0.13, width: 0.42, lean: 17, head: head, seat, cushion: Finish(.cloth, 0x4C5140, gloss: 0.05, wear: 0), headrest: .blackLeather, handles: [])
        c.curtainLoops(y: -0.83, z: 0.13, lean: 17, head: head)
        behindF4E(&c, gray, black)
    }

    /// Set so that cruising reads about 8, an approach at the right speed 19.2 and the stall about 30. `alpha` is that of the
    /// wing; flaps turn it against the fuselage, where the probe sits.
    private static func attackF4E(_ r: PanelReadings) -> Double { 4.3 + 1.21 * (r.alpha * 180 / .pi - 8.4 * r.gear * r.flaps) }

    private static func trueAirspeedF4E() -> Dial {
        var d = Dial(radius: 0.021, .american, face: 0x111213)
        d.counter(0, 0.08, digits: 4, cell: Float2(0.30, 0.42)) { $0.trueAirspeed.knots }
        d.word("TRUE AIRSPEED KT", 0, -0.32, size: 0.12)
        return d
    }

    private static func channelF4E() -> Dial {
        var d = Dial(radius: 0.0175, .american, face: 0x111213)
        d.paint { p in
            p.rect(0, 0.10, 0.84, 0.62, 0x040404)
            p.text("14", Float2(0, 0.10), size: 0.44, Ink.white)
        }
        d.word("UHF CHAN", 0, -0.38, size: 0.14)
        return d
    }

    private static func nozzleF4E() -> Dial {
        var d = Dial.jetGaugeUS(50, "", "", [(0, -120), (4, 120)], every: 0.5, numbers: []) { r in
            r.boost > 0.02 ? 1.0 + 2.6 * r.boost : 3.4 - 2.7 * r.blow
        }
        d.ticks(every: 1, length: 0.18, width: 0.04)
        d.word("NOZZLE", 0, 0.34, size: 0.12)
        d.word("POSITION", 0, 0.18, size: 0.09)
        d.names([(0, "CLOSE"), (4, "OPEN")], inset: 0.36, size: 0.12)
        return d
    }

    /// Two bars that rise on each side of the sight and lean together, a thick double hoop, a clamshell with its own bow.
    private static func canopyF4E(_ c: inout CockpitBuilder, _ gray: Finish) {
        let dark = Finish(.paint, 0x2A2C2D, gloss: 0.18, wear: 0.35), rubber = Finish(.rubber, 0x1A1B1B, gloss: 0.2, wear: 0)
        func at(_ side: Float, _ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
        let base = Float3(0.250, -0.140, -0.970), top = Float3(0.104, 0.150, -0.430), sill = Float3(0.374, -0.200, -0.560)
        c.pane([at(-1, base), base, top, at(-1, top)], tint: 0xE6F0EA)
        for side: Float in [-1, 1] {
            // The large side window is curved: three panes that follow the hoop.
            c.pane([at(side, base), at(side, Float3(0.330, -0.165, -0.76)), at(side, Float3(0.262, 0.075, -0.465)), at(side, top)])
            c.pane([at(side, Float3(0.330, -0.165, -0.76)), at(side, sill), at(side, Float3(0.350, -0.050, -0.530)), at(side, Float3(0.262, 0.075, -0.465))])
            c.bar([at(side, base) + Float3(0, -0.01, -0.02), at(side, top)], width: 0.040, depth: 0.045, screws: 0.09, dark)
            c.bar([at(side, base) - Float3(side * 0.022, 0, 0), at(side, top) - Float3(side * 0.022, 0, 0)], width: 0.007, depth: 0.05, rubber)
            c.bar([at(side, base), at(side, Float3(0.330, -0.168, -0.76)), at(side, sill)], width: 0.030, depth: 0.030, bends: true, screws: 0.11, dark)
        }
        c.bar([at(-1, base), base], width: 0.022, depth: 0.03, dark)
        // The hoop of the windscreen, and close behind it the bow of the canopy with the mirrors.
        let hoop = CockpitBuilder.arch(z: -0.535, half: 0.372, sill: -0.200, top: 0.158, square: 2.15, lean: 0.105, points: 30)
        let bow = CockpitBuilder.arch(z: -0.482, half: 0.374, sill: -0.198, top: 0.152, square: 2.15, lean: 0.112, points: 30)
        c.bar(hoop, width: 0.038, depth: 0.045, screws: 0.09, dark)
        c.bar(bow, width: 0.036, depth: 0.040, screws: 0.11, gray)
        c.bar(zip(hoop, bow).map { ($0 + $1) / 2 + Float3(0, 0.004, 0) }, width: 0.014, depth: 0.03, rubber)
        let rows = [(Float(-0.455), Float(0.375), Float(0.158), Float(0.110)), (-0.25, 0.388, 0.215, 0.05), (-0.05, 0.394, 0.240, 0.02), (0.18, 0.394, 0.240, 0), (0.40, 0.388, 0.225, 0), (0.60, 0.380, 0.200, 0)]
            .map { z, half, top, lean in CockpitBuilder.arch(z: z, half: half, sill: -0.185, top: top, square: 2.2, lean: lean, points: 30) }
        c.dome(rows)
        c.bar(rows[5], width: 0.050, depth: 0.045, screws: 0.09, gray)
        for side: Float in [-1, 1] {
            let rail = rows.map { Float3(-$0[0].x * side, -0.186, $0[0].z) }
            c.bar(rail, width: 0.050, depth: 0.034, screws: 0.13, gray)
            c.tube(rail.map { $0 + Float3(-side * 0.026, 0.012, 0) }, radius: 0.006, rubber)
            // Hooks that lock the canopy.
            for z: Float in [-0.36, -0.02, 0.30] { c.box(.wall(side, 0.372, -0.212, z), 0.034, 0.026, 0.014, corner: 0.005, round: 0.003, .steel) }
        }
        let eye = Float3(Posture.of("f4e").shift)      // the mirrors are measured from there
        for (mirror, side) in zip(CockpitMirror.hung(in: "f4e"), [Float(0), -1, 1]) {
            // Short arms from the bow; the middle one tips by hand.
            let foot = side == 0 ? Float3(0, 0.128, -0.372) : Float3(side * 0.268, 0.034, -0.408), back = eye + mirror.center - mirror.normal * 0.016
            c.tube([foot, simd_mix(foot, back, Float3(repeating: 0.5)) + Float3(0, 0.004, 0), back], radius: 0.0065, bends: true, dark)
            c.box(Place(origin: foot, right: Float3(1, 0, 0), up: Float3(0, 1, 0)), 0.030, 0.018, 0.008, dark)
        }
        c.standbyCompass(.facing(0.176, 0.076, -0.470, tilt: -12, turn: -20), dark)
    }

    /// The glass plate of the lead computing sight on two thin arms over a dark round lens.
    private static func sightF4E(_ c: inout CockpitBuilder, _ black: Finish) {
        let z: Float = -0.600
        let body = c.box(.facing(0, -0.079, z - 0.070), 0.150, 0.026, 0.092, corner: 0.009, round: 0.004, black)
        c.placard(body, 0, 0, 0.046, 0.011) { p in
            p.fill(0x101010)
            p.text("RETICLE DEPR  035", .zero, size: 0.0034, Ink.white)
        }
        for side: Float in [-1, 1] { c.knob(body, side * 0.052, 0, radius: 0.0095, at: side * 40, black) }
        let deck = Place.flat(0, -0.067, z - 0.022)
        c.turned(deck, [(0.050, 0), (0.050, 0.006), (0.047, 0.009), (0.042, 0.009), (0.042, 0.002)], sides: 40, black)
        c.turned(deck, [(0.042, 0.002), (0.027, 0.007), (0.0001, 0.009)], sides: 40, Finish(.paint, 0x1A1216, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        let plate = Place.facing(0, 0.004, z, tilt: -45)
        var sight = Gunsight(glass: plate, size: Float2(0.190, 0.115)) { r in
            let ring: Float = 25, broken = (0..<8).map { SightMark.ring(radius: 12.5, width: 0.9, from: Float($0) * 45 + 9, to: Float($0) * 45 + 36) }
            var marks = [SightMark.dot(0, 0, radius: 1.1), .ring(radius: ring, width: 0.9)] + broken
            // Level and upright, to judge the bank by.
            marks += [.line(ring + 2, 0, ring + 8, 0), .line(-ring - 8, 0, -ring - 2, 0), .line(0, ring + 2, 0, ring + 6)]
            // From one o'clock on: an hour for each thousand feet up to the target.
            if let feet = r.targetRange?.feet, feet < 7_000 { marks.append(.ring(radius: ring - 3, width: 2.2, from: 30, to: 30 + Float(max(feet, 200)) * 0.03)) }
            return marks
        }
        sight.color = 0xFF3A20
        c.reflector(sight, frame: nil)
        for side: Float in [-1, 1] {
            let low = plate.point(side * 0.098, -0.050, -0.002), high = plate.point(side * 0.098, 0.010, -0.002)
            c.tube([Float3(side * 0.070, -0.082, z - 0.062), Float3(side * 0.096, -0.076, z - 0.056), low], radius: 0.0045, bends: true, black)
            c.strap([low, high], normal: plate.right, width: 0.010, thick: 0.004, bends: false, black)
            for y: Float in [-0.036, 0.002] { c.screw(Place(origin: plate.point(side * 0.0965, y, 0.003), right: plate.right, up: plate.up), 0, 0, size: 0.006) }
            c.approachIndexer(.facing(side * 0.176, -0.092, -0.622, tilt: 2, turn: -side * 14), black) { attackF4E($0) - 19.2 }
            c.box(.flat(side * 0.176, -0.142, -0.634), 0.020, 0.020, 0.022, black)
        }
        // The scope of the radar warning set stands beside it.
        let box = c.box(.facing(0.262, -0.096, -0.690, tilt: 2, turn: -20), 0.088, 0.088, 0.068, corner: 0.010, round: 0.003, black)
        c.mount(.warningScopeUS(76), on: box, 0, 0, Bezel(width: 0.005, height: 0.008, screws: 4))
    }

    /// The scope under the sight, with its knobs and the lamps of the range chosen.
    private static func radarF4E(_ c: inout CockpitBuilder, _ panel: Place, _ black: Finish) {
        let hood = c.box(panel.moved(0, 0.2045), 0.250, 0.136, 0.028, corner: 0.012, round: 0.003, black)
        c.mount(Scope(radius: 0.0605, halfAngle: 60, range: 18_520, color: 0xE8A840), on: hood, 0, 0, Bezel(width: 0.007, height: 0.014, finish: black, screws: 4))
        for (i, miles) in [5, 10, 25, 50, 100].enumerated() { c.lamp(hood, 0.086, 0.050 - Float(i) * 0.0135, radius: 0.0032, 0xE8A020) { $0.rpmShare > 0.3 && i == 1 }; c.label("\(miles)", hood, 0.104, 0.050 - Float(i) * 0.0135, size: 0.0040) }
        for (i, name) in ["HOLD", "SKIN", "TRACK"].enumerated() { c.signal(hood, -0.097, 0.050 - Float(i) * 0.018, 0.032, 0.014, name, 0x3FBF50, capSize: 0.0036) { i == 2 && $0.tracks(within: 18_520, 60) } }
        c.knob(hood, -0.097, -0.012, radius: 0.0095, at: 40, caption: "BRT", black)
        c.knob(hood, -0.097, -0.041, radius: 0.0095, at: -20, caption: "GAIN", black)
        c.knob(hood, 0.096, -0.024, radius: 0.0095, at: 80, caption: "SCALE", black)
        c.button(hood, 0.096, -0.052, radius: 0.005, caption: "", .red)
        // The push lights of the radar warning set.
        let warner = c.box(panel.moved(0.234, 0.1755), 0.112, 0.042, 0.005, black)
        for (i, name) in ["MODE", "SEARCH", "HAND\nOFF", "LAUNCH", "ALT"].enumerated() {
            c.signal(warner, -0.044 + Float(i) * 0.022, 0.009, 0.019, 0.016, name, i == 3 ? 0xD8281A : 0x3FBF50, capSize: 0.0026) { i == 3 ? $0.isHunted && sin($0.flightTime * 16) > 0 : i == 0 && $0.rpmShare > 0.3 }
            c.signal(warner, -0.044 + Float(i) * 0.022, -0.010, 0.019, 0.016, ["SYS\nTEST", "T", "LOW", "AI", "POWER"][i], i == 3 ? 0xD8281A : 0x3FBF50, capSize: 0.0026) { i == 3 ? $0.isHunted && !$0.threatIsGround : i == 4 && $0.rpmShare > 0.3 }
        }
    }

    /// The missiles that are left, the switches that arm them, and the big knob for the way bombs are dropped.
    private static func weaponsF4E(_ c: inout CockpitBuilder, _ panel: Place, _ black: Finish) {
        let status = c.box(panel.moved(-0.230, -0.013), 0.134, 0.112, 0.006, black)
        for (kind, name) in ["RDR", "HEAT"].enumerated() {
            for i in 0..<4 {
                c.signal(status, -0.0495 + Float(i) * 0.033, 0.040 - Float(kind) * 0.018, 0.031, 0.015, "\(name) \(i + 1)", 0x3FBF50, capSize: 0.0034) { ($0.missiles.dropFirst(kind).first ?? 0) > i }
            }
        }
        c.signal(status, -0.036, 0.002, 0.056, 0.015, "SELECT LIGHT", 0xE8A020, capSize: 0.0034) { $0.missileIsReady }
        c.signal(status, 0.033, 0.002, 0.062, 0.015, "CL TK ON", 0xE8A020, capSize: 0.0034) { _ in false }
        c.turned(status.moved(-0.036, -0.030), [(0.018, 0), (0.018, 0.003), (0.015, 0.004), (0.015, 0.011), (0.012, 0.014), (0.0001, 0.015)], sides: 26, .red)
        c.label("PUSH TO JETT", status, -0.036, -0.052, size: 0.0030)
        c.knob(status, 0.030, -0.026, radius: 0.015, at: -50, caption: "MISSILE JETT", marks: 7, .bakelite)
        let control = c.box(panel.moved(-0.246, -0.119), 0.104, 0.084, 0.006, black)
        c.guarded(control, -0.036, 0.014, "MASTER ARM")
        c.toggles(control, -0.008, 0.018, apart: 0.021, ["RADAR", "HEAT", "GUN"], capSize: 0.0028)
        c.toggles(control, -0.036, -0.022, apart: 0.024, ["CW PWR", "INTLK", "NOSE", "ARM"], capSize: 0.0026)
        c.label("MISSILE CONTROL", control, 0, 0.0365, size: 0.0030)
        let delivery = panel.moved(-0.140, -0.118)
        c.box(delivery, 0.084, 0.084, 0.004, black)
        c.knob(delivery.moved(0, 0.002, 0.004), 0, 0, radius: 0.019, at: 20, marks: 10, .bakelite)
        for (i, name) in ["OFF", "DIRECT", "DIVE", "LOFT", "O/S", "TGT", "LAYDN", "OFFSET"].enumerated() {
            let way = Painter.onDial(0.0345, Float(i) * 38.6 - 135)
            c.label(name, delivery.moved(0, 0.002, 0.004), way.x, way.y, size: 0.0026)
        }
        c.label("DELIVERY MODE", delivery.moved(0, 0, 0.004), 0, -0.0385, size: 0.0028)
    }

    /// The narrow panels beside the knees: wheels and flaps on the left, hook and caution lights on the right.
    private static func kneesF4E(_ c: inout CockpitBuilder, _ light: Finish, _ black: Finish) {
        let left = c.plate(.facing(-0.352, -0.428, -0.655, tilt: 6, turn: 24), CockpitBuilder.rectangle(0.106, 0.300, corner: 0.012), light)
        let slot = c.box(left.moved(-0.022, 0.088), 0.040, 0.100, 0.006, black)
        c.lever(slot, 0.004, 0, length: 0.044, knob: .wheel, size: 0.0165, .red) { 32 - $0.gearLever * 64 }
        c.label("UP", slot, -0.012, 0.040, size: 0.0038)
        c.label("DN", slot, -0.012, -0.040, size: 0.0038)
        c.label("LDG GEAR", left, -0.022, 0.143, size: 0.0036, ink: 0x101010)
        c.mount(.flapWindowsUS(50, names: ["LE", "TE"]), boxed: Float2(0.050, 0.032), on: left, 0.026, 0.124, height: 0.006, screws: false)
        c.mount(.gearWindowsUS(50), boxed: Float2(0.050, 0.032), on: left, 0.026, 0.086, height: 0.006, screws: false)
        c.lamp(left, 0.026, 0.056, radius: 0.0060, 0xD02018, caption: "GEAR UNSAFE", capSize: 0.0024) { $0.gear > 0.02 && $0.gear < 0.98 }
        for (i, name) in ["L", "R"].enumerated() {
            c.mount(.jetGaugeUS(42, "BOOST \(name)", "PSI × 10", [(0, 215), (5, 505)], every: 0.5, numbers: [0, 1, 2, 3, 4, 5]) { $0.rpmShare > 0.3 ? 3 : 0 }, on: left, -0.025 + Float(i) * 0.049, 0.010, Bezel(screws: 0))
        }
        c.toggles(left, -0.032, -0.036, apart: 0.032, ["LDG LT", "ANTI-SKID", "TAXI"], capSize: 0.0026)
        let brake = left.moved(0, -0.090)
        c.box(brake, 0.090, 0.050, 0.004, black)
        c.tube([brake.point(0, 0, 0.004), brake.point(0, 0, 0.032)], radius: 0.005, .steel)
        c.stripedTube([brake.point(-0.036, 0, 0.034), brake.point(0, 0, 0.036), brake.point(0.036, 0, 0.034)], radius: 0.0085)
        c.label("EMERG BRAKE", brake.moved(0, 0, 0.004), 0, -0.018, size: 0.0034)

        let right = c.plate(.facing(0.352, -0.428, -0.655, tilt: 6, turn: -24), CockpitBuilder.rectangle(0.106, 0.300, corner: 0.012), light)
        let hook = c.box(right.moved(0.022, 0.096), 0.036, 0.086, 0.006, black)
        c.lever(hook, -0.003, 0.004, length: 0.044, knob: .bar, size: 0.015, .red) { _ in 30 }
        c.label("ARREST HOOK", right, 0.022, 0.143, size: 0.0032, ink: 0x101010)
        c.mount(.jetGaugeUS(46, "CABIN ALT", "FT × 1000", [(0, 0), (50, 330)], every: 5, numbers: [0, 10, 20, 30, 40]) { min($0.altitude.feet / 1_000, 8 + max($0.altitude.feet / 1_000 - 23, 0) * 0.45) }, on: right, -0.026, 0.110, Bezel(screws: 0))
        let lights = c.box(right.moved(0, -0.046), 0.100, 0.186, 0.005, black)
        c.label("CAUTION", lights, 0, 0.087, size: 0.0034)
        c.cautionLights(lights, top: 0.071, [
            ("CANOPY\nUNLOCKED", 0xE8A020, { _ in false }), ("FUEL LEVEL\nLOW", 0xE8A020, { $0.fuel < 0.17 }),
            ("LH GEN\nOUT", 0xE8A020, { $0.rpmShare < 0.4 }), ("RH GEN\nOUT", 0xE8A020, { $0.rpmShare < 0.4 }),
            ("CHECK HYD\nGAUGES", 0xE8A020, { $0.isDamaged }), ("SPEED\nBRAKE OUT", 0xE8A020, { $0.airbrake > 0.05 }),
            ("L FUEL\nPRESS", 0xE8A020, { $0.rpmShare < 0.3 }), ("R FUEL\nPRESS", 0xE8A020, { $0.rpmShare < 0.3 }),
            ("PITCH AUG\nOFF", 0xE8A020, { $0.isDamaged }), ("STALL\nWARNING", 0xD02018, { $0.isStalling }),
            ("L AUX\nAIR DOOR", 0xE8A020, { $0.gear > 0.02 && $0.gear < 0.98 }), ("R AUX\nAIR DOOR", 0xE8A020, { $0.gear > 0.02 && $0.gear < 0.98 }),
            ("REFUEL\nREADY", 0x3FBF50, { _ in false }), ("WHEELS\nSAFE", 0x3FBF50, { $0.gear > 0.98 }),
        ])
    }

    private static func leftSideF4E(_ c: inout CockpitBuilder, _ gray: Finish, _ black: Finish) {
        let grip = Finish(.paint, 0x1A1A1A, gloss: 0.42, wear: 0.15)
        let top = c.plainConsole(-1, inner: 0.225, outer: 0.425, top: -0.600, bottom: -1.02, from: -0.560, to: 0.42, gray, deck: black)
        func at(_ z: Float, _ x: Float = 0) -> Place { top.moved(x, -0.07 - z) }
        // Two fat grips side by side; the inner one carries the switches for microphone, speed brakes and missiles.
        c.quadrant(c.wall(-1, -0.590, -0.300, off: 0.034), width: 0.230, height: 0.110, black, sweep: 58, [
            (.flap, 0.026, 0.110, grip, "", { $0.throttleLever * 0.85 + $0.boost * 0.15 }), (.flap, 0.026, 0.110, grip, "OFF    IDLE    MIL    A/B", { $0.throttleLever * 0.85 + $0.boost * 0.15 }),
        ])
        let flaps = c.controlPanel(at(-0.490, -0.012), 0.150, 0.100, "")
        c.lever(flaps, -0.040, -0.004, length: 0.040, knob: .flap, size: 0.0115, grip) { 28 - $0.flapLever * 56 }
        for (y, name) in [(Float(0.026), "UP"), (0, "1/2"), (-0.028, "DN")] { c.label(name, flaps, -0.058, y, size: 0.0036) }
        c.label("FLAPS", flaps, -0.040, 0.040, size: 0.0034)
        c.toggles(flaps, 0.000, 0.012, apart: 0.026, ["EXT LT", "APU", "RAT"], capSize: 0.0028)
        c.toggles(flaps, 0.000, -0.026, apart: 0.026, ["L MSTR", "R MSTR", "START"], capSize: 0.0028)
        let fuel = c.controlPanel(at(-0.150, 0.026), 0.140, 0.110, "FUEL CONTROL")
        c.toggles(fuel, -0.050, 0.016, apart: 0.025, ["REFUEL", "INT WING", "EXT", "DUMP", "BOOST"], capSize: 0.0026)
        c.toggles(fuel, -0.050, -0.026, apart: 0.025, ["PROBE", "PRESS", "AAR", "XFER"], capSize: 0.0026)
        c.knob(fuel, 0.050, -0.026, radius: 0.010, at: 40, black)
        let pilot = c.controlPanel(at(-0.035, 0.026), 0.140, 0.100, "AFCS")
        c.toggles(pilot, -0.048, 0.010, apart: 0.024, ["PITCH", "ROLL", "YAW"], capSize: 0.0028)
        c.signal(pilot, 0.040, 0.012, 0.040, 0.018, "ENGAGE", 0x3FBF50) { _ in false }
        c.toggle(pilot, -0.036, -0.026, "ALT HOLD", capSize: 0.0028, isOn: false)
        c.knob(pilot, 0.036, -0.022, radius: 0.012, caption: "PITCH", marks: 7, black)
        let voice = c.controlPanel(at(0.085, 0.026), 0.140, 0.110, "INTERCOM")
        c.knob(voice, -0.036, 0.008, radius: 0.015, at: -70, caption: "FUNCTION", marks: 5, black)
        c.knob(voice, 0.036, 0.008, radius: 0.015, at: 60, caption: "VOLUME", marks: 7, black)
        let suit = c.controlPanel(at(0.215, 0.026), 0.140, 0.120, "ANTI-G   VENT SUIT")
        c.button(suit, -0.034, 0.004, radius: 0.012, caption: "PRESS TO TEST", capSize: 0.0028, .gunMetal)
        c.knob(suit, 0.034, 0.004, radius: 0.016, at: 30, caption: "VENT AIR", marks: 5, black)
        // The lever of the drag chute beside the seat, and the switch of the canopy on the sill.
        c.lever(top, 0.080, -0.150, length: 0.115, knob: .bar, size: 0.017, Finish(.paint, 0xB9B6AC, gloss: 0.4)) { _ in -28 }
        c.label("DRAG CHUTE", top, 0.062, -0.195, size: 0.0040)
        let canopy = c.box(c.wall(-1, -0.255, -0.330, off: 0.004), 0.110, 0.040, 0.012, black)
        c.lever(canopy, 0.020, 0, length: 0.030, along: 90, knob: .bar, size: 0.010, Finish(.paint, 0xD8D4C8, gloss: 0.4)) { _ in 24 }
        c.label("CANOPY\nCLOSE  OPEN", canopy, -0.028, 0.004, size: 0.0036)
        let jettison = c.box(c.wall(-1, -0.300, -0.480, off: 0.004), 0.070, 0.046, 0.010, black)
        c.stripes(jettison, 0.064, 0.040)
        c.tube([jettison.point(-0.024, 0, 0.002), jettison.point(-0.020, 0, 0.022), jettison.point(0.020, 0, 0.022), jettison.point(0.024, 0, 0.002)], radius: 0.0055, bends: true, .yellow)
        c.label("MANUAL CANOPY\nUNLOCK", c.wall(-1, -0.335, -0.480, off: 0.002), 0, 0, size: 0.0036, ink: 0x101010)
        c.breakerPanel(c.wall(-1, -0.330, -0.130, off: 0.004), columns: 6, rows: 3)
        c.pocket(c.wall(-1, -0.400, 0.210), 0.230, 0.160)
        c.pipes(-1, [-0.232], from: -0.60, to: 0.52, radius: 0.0048, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.440, -0.456, -0.470], from: -0.95, to: 0.52, radius: 0.0042, .aluminium)
        c.limitsCard(c.wall(-1, -0.385, -0.420, off: 0.003), "AIRSPEED LIMITS  KIAS", ["GEAR   250", "FLAPS   250", "DRAG CHUTE   200", "SPEED BRAKES   NONE", "MAX   750 OR M 2.4"])
        c.panelLamp(Float3(-0.395, -0.290, 0.02), toward: Float3(0.35, -0.7, -0.3))
    }

    private static func rightSideF4E(_ c: inout CockpitBuilder, _ gray: Finish, _ black: Finish) {
        let top = c.plainConsole(1, inner: 0.225, outer: 0.425, top: -0.600, bottom: -1.02, from: -0.560, to: 0.42, gray, deck: black)
        func at(_ z: Float, _ x: Float = 0) -> Place { top.moved(x, -0.07 - z) }
        let electric = c.controlPanel(at(-0.500), 0.180, 0.090, "GENERATOR CONTROL")
        c.toggles(electric, -0.064, 0.004, apart: 0.032, ["L GEN", "R GEN", "BUS TIE", "INST", "CNI"], capSize: 0.0028)
        for i in 0..<4 { c.lamp(electric, -0.048 + Float(i) * 0.032, -0.030, radius: 0.0040, 0xE8A020) { $0.rpmShare < 0.4 } }
        c.radioPanel(at(-0.385), 0.180, 0.130, "COMM · NAV · AN/ASQ-19", "278.4", knobs: ["COMM", "TACAN", "VOL"])
        let computer = c.controlPanel(at(-0.250), 0.180, 0.120, "NAVIGATION COMPUTER")
        for (x, name, value) in [(Float(-0.045), "LAT", "N 20 57"), (0.045, "LONG", "E 105 32")] {
            c.placard(computer, x, 0.024, 0.074, 0.018) { p in
                p.fill(0x060606)
                p.text(value, .zero, size: 0.0085, Ink.white)
            }
            c.label(name, computer, x, 0.040, size: 0.0028)
        }
        for i in 0..<4 { c.knob(computer, -0.063 + Float(i) * 0.042, -0.018, radius: 0.011, at: Float(i) * 50 - 60, caption: ["WIND", "MAG VAR", "TGT 1", "TGT 2"][i], marks: 5, black) }
        c.transponderPanel(at(-0.125), 0.180, 0.110)
        c.lightsPanel(at(0.000), 0.180, 0.120)
        let climate = c.controlPanel(at(0.130), 0.180, 0.120, "TEMP CONTROL")
        c.knob(climate, -0.044, 0.004, radius: 0.017, at: 10, caption: "COCKPIT", marks: 9, black)
        c.toggles(climate, 0.018, 0.010, apart: 0.030, ["AUTO", "DEFOG"], capSize: 0.0028)
        c.guarded(climate, 0.034, -0.026, "RAM AIR")
        let relay = c.controlPanel(at(0.290), 0.180, 0.150, "OXYGEN")
        c.mount(.jetGaugeUS(56, "OXYGEN", "LITERS", [(0, -120), (10, 120)], every: 1, numbers: [0, 2, 4, 6, 8, 10], redline: 1) { _ in 7.4 }, on: relay, -0.040, 0.010)
        c.toggle(relay, 0.040, 0.020, "SUPPLY", capSize: 0.0030)
        c.tube([Float3(0.262, -0.590, 0.300), Float3(0.225, -0.555, 0.22), Float3(0.205, -0.500, 0.12), Float3(0.170, -0.42, 0.10)], radius: 0.0130, bends: true, clamps: .gunMetal, Finish(.rubber, 0x3E4642, gloss: 0.2, wear: 0))
        // On the wall: breakers, emergency handles, cables, a map case and the box of the utility lamp.
        c.breakerPanel(c.wall(1, -0.330, -0.250, off: 0.004), columns: 8, rows: 3, red: 5)
        let vent = c.wall(1, -0.300, -0.480, off: 0.004)
        c.box(vent, 0.060, 0.050, 0.008, black)
        c.handle(vent.moved(0, 0.004, 0.008), 0, 0, width: 0.044, length: 0.022, .yellow, caption: "EMERG VENT")
        c.pipes(1, [-0.232], from: -0.60, to: 0.52, radius: 0.0048, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(1, [-0.440, -0.456], from: -0.95, to: 0.52, radius: 0.0050, .aluminium)
        c.pocket(c.wall(1, -0.420, 0.160), 0.250, 0.150)
        c.panelLamp(Float3(0.395, -0.290, -0.02), toward: Float3(-0.35, -0.7, -0.3))
    }

    /// The sill between the seats, the small windscreen of the man behind, and his own canopy. He himself belongs to the outside model.
    private static func behindF4E(_ c: inout CockpitBuilder, _ gray: Finish, _ black: Finish) {
        let deck = Place.flat(0, -0.205, 0.80)
        c.slab(deck, [Float2(-0.385, -0.22), Float2(0.385, -0.22), Float2(0.385, 0.27), Float2(-0.385, 0.27)], height: 0.010, gray)
        c.box(deck.moved(0, 0.05, 0.010), 0.46, 0.22, 0.070, corner: 0.02, round: 0.006, black)
        c.tube([deck.point(-0.16, 0.26, 0.03), deck.point(-0.16, 0.12, 0.085), deck.point(-0.13, -0.06, 0.085), deck.point(-0.13, -0.18, 0.02)], radius: 0.009, bends: true, clamps: .aluminium, .rubber)
        let hoop = CockpitBuilder.arch(z: 0.72, half: 0.380, sill: -0.200, top: 0.215, square: 2.2, lean: 0.03, points: 18)
        c.bar(hoop, width: 0.045, depth: 0.05, gray)
        c.pane([Float3(-0.24, -0.13, 0.69), Float3(0.24, -0.13, 0.69), Float3(0.20, 0.17, 0.735), Float3(-0.20, 0.17, 0.735)])
        for x: Float in [-1, 1] { c.bar([Float3(x * 0.25, -0.14, 0.69), Float3(x * 0.21, 0.18, 0.735)], width: 0.016, depth: 0.018, black) }
        let rows = [(Float(0.77), Float(0.382), Float(0.225)), (1.02, 0.386, 0.262), (1.28, 0.384, 0.278), (1.55, 0.376, 0.275)].map { z, half, top in CockpitBuilder.arch(z: z, half: half, sill: -0.200, top: top, square: 2.2, points: 14) }
        c.dome(rows)
                c.bar(rows[3], width: 0.040, depth: 0.03, gray)
        for side: Float in [-1, 1] { c.bar(rows.map { Float3(-$0[0].x * side, -0.202, $0[0].z) }, width: 0.050, depth: 0.034, gray) }
    }
}
