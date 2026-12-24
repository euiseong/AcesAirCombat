import simd

/// Republic F-105D Thunderchief, 1967. The panel follows the drawing in the flight manual of 1970; `mm` is from a point just
/// above the middle of the compass. Speed and height stand on two tall strips beside the attitude ball.
extension Cockpits {
    static func f105d(_ c: inout CockpitBuilder) {
        let gray = Finish(.paint, 0x8F9496, gloss: 0.26, wear: 0.36)
        let light = Finish(.paint, 0x969B9D, gloss: 0.24, wear: 0.30)
        let black = Finish(.paint, 0x17181A, gloss: 0.26, wear: 0.45)
        let frame = Finish(.paint, 0x26282A, gloss: 0.20, wear: 0.38)
        c.night = .red
        c.lamps = [Float3(-0.31, -0.22, -0.44), Float3(0.31, -0.22, -0.44), Float3(0, -0.42, -0.46)]

        // MARK: The room
        c.walls([
            (-1.12, [(0.255, -0.26), (0.320, -0.42), (0.345, -0.64), (0.31, -0.88), (0.25, -1.06)]),
            (-0.80, [(0.352, -0.23), (0.402, -0.42), (0.416, -0.64), (0.37, -0.90), (0.30, -1.06)]),
            (-0.48, [(0.378, -0.21), (0.420, -0.42), (0.432, -0.64), (0.39, -0.90), (0.31, -1.06)]),
            (0.02, [(0.386, -0.20), (0.426, -0.42), (0.436, -0.64), (0.39, -0.90), (0.31, -1.06)]),
            (0.54, [(0.370, -0.20), (0.404, -0.42), (0.412, -0.64), (0.38, -0.90), (0.30, -1.06)]),
        ], gray, frames: gray.dyed(0x80858A), stringers: [1])
        c.floor(-1.05, [(-1.11, 0.34), (0.53, 0.37)], gray.dyed(0x5C6062))
        canopyF105D(&c, gray, frame)
        c.coaming(
            edge: [Float3(0, -0.132, -0.664), Float3(0.095, -0.136, -0.662), Float3(0.180, -0.154, -0.655), Float3(0.258, -0.198, -0.645), Float3(0.312, -0.268, -0.636), Float3(0.335, -0.330, -0.632)],
            front: [Float3(0, -0.204, -1.09), Float3(0.08, -0.205, -1.09), Float3(0.170, -0.206, -1.02), Float3(0.250, -0.212, -0.88), Float3(0.320, -0.222, -0.76), Float3(0.360, -0.236, -0.66)],
            roll: 0.007, drop: (0.026, 0.060), crown: 0.004, Finish(.crackle, 0x151617, gloss: 0.08, wear: 0.10), lip: Finish(.leather, 0x1B1B1B, gloss: 0.16, wear: 0.1))
        sightF105D(&c, black)

        // MARK: The panel
        let rear: [Float2] = [Float2(0.345, -0.56), Float2(0.345, -0.30), Float2(0.29, -0.215), Float2(0.19, -0.170), Float2(0.09, -0.155)]
        c.slab(.facing(0, 0, -0.752), rear + rear.reversed().map { Float2(-$0.x, $0.y) }, height: 0.004, black.dyed(0x101010))
        let half: [Float2] = [Float2(0.297, -0.262), Float2(0.297, 0.084), Float2(0.262, 0.150), Float2(0.190, 0.200), Float2(0.090, 0.228)]
        let panel = c.plate(.facing(0, -0.375, -0.720, tilt: 4), CockpitBuilder.softened(half + half.reversed().map { Float2(-$0.x, $0.y) }, radius: 0.016), light)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000, Bezel(screws: dial.radius > 0.028 ? 4 : 0, sides: dial.radius > 0.028 ? 44 : 30)) }
        func boxed(_ dial: Dial, _ x: Float, _ y: Float, _ width: Float, _ height: Float, thick: Float = 0.010) {
            c.mount(dial, boxed: Float2(width / 1_000, height / 1_000), on: panel, x / 1_000, y / 1_000, height: thick)
        }
        boxed(.airspeedStripUS(), -113, 108, 92, 208, thick: 0.016)
        boxed(.altitudeStripUS(), 113, 108, 92, 208, thick: 0.016)
        boxed(.attitudeDirectorUS(130, ball: 100), 0, 128, 130, 138, thick: 0.016)
        boxed(.horizontalSituationUS(116), 0, -9, 116, 126)
        mount(.pointerAltimeterUS(58), -192, 80)
        mount(.attitudeDirectorUS(50, ball: 36, showsHeading: false, showsTurn: false), -192, 14)
        mount(.jetGaugeUS(50, "KNOTS", "", [(50, 20), (100, 60), (200, 150), (300, 212), (400, 252), (600, 300), (850, 340)], every: 10, numbers: [100, 200, 300, 400, 600, 850]) { max($0.airspeed.knots, 50) }, -255, 15)
        mount(channelF105D(), -255, 78)
        mount(groundSpeedF105D(), 203, 80)
        mount(.tachometerJetUS(50), 256, 14)
        mount(.jetGaugeUS(60, "PRESS", "RATIO", [(1.2, 90), (2.0, 225), (3.0, 360), (3.4, 405)], every: 0.1, numbers: [1.2, 1.6, 2.0, 2.4, 3.0, 3.4], digits: 1, figure: 0.14) { 1.2 + 1.15 * $0.blow }, 193, 4)
        mount(.jetGaugeUS(50, "OIL", "PSI", [(0, 215), (100, 505)], every: 10, numbers: [0, 20, 40, 60, 80, 100], good: 40...50) { $0.oilPressure.psi * 0.6 }, 256, -42)
        mount(.jetGaugeUS(50, "EXH TEMP", "°C × 100", [(0, 30), (10, 330)], every: 0.2, numbers: [0, 2, 4, 6, 8, 10], redline: 6.1) { $0.exhaust / 100 }, 193, -61)
        mount(.fuelFlowUS(50, [(0, 0), (4, 110), (8, 190), (12, 240), (16, 280), (24, 335)], numbers: [0, 4, 8, 12, 16, 24], most: 13.6), 193, -119)
        for (y, name) in [(Float(-95), "PRI 1"), (-131, "PRI 2"), (-167, "UTIL")] {
            mount(.jetGaugeUS(35, name, "", [(0, 215), (4, 505)], every: 0.5, numbers: [0, 1, 2, 3, 4], figure: 0.24) { $0.rpmShare > 0.3 ? 3 * ($0.isDamaged && name == "PRI 2" ? 0.4 : 1) : 0 }, 264, y)
        }
        mount(.jetGaugeUS(84, "FUEL QUANTITY", "LBS × 1000", [(0, 215), (12, 505)], every: 0.2, numbers: (0...12).map(Double.init), figure: 0.13, redline: 1.5) { $0.fuelMass.pounds / 1_000 }, 145, -187)
        c.knob(panel, 0.212, -0.182, radius: 0.0145, at: -30, caption: "FUEL SEL", marks: 7)
        mount(.clockUS().sized(54), 126, -32)
        mount(.jetGaugeUS(36, "TILT", "DEG", [(-30, 215), (15, 505)], every: 5, numbers: [-30, -15, 0, 15], figure: 0.20) { _ in -2 }, 137, -113)
        lampsF105D(&c, panel)
        radarF105D(&c, panel, black)
        leftOfScopeF105D(&c, panel, black)

        // Handles under the lower edge.
        for (x, y, name, isStriped) in [(Float(-0.080), Float(-0.276), "AIR REFUEL", false), (0.095, -0.276, "SPECIAL WPN", true), (0.250, -0.284, "EMERG BRAKE", true)] {
            let at = panel.moved(x, y)
            c.box(at, 0.058, 0.026, 0.008, black)
            c.tube([at.point(0, 0, 0.006), at.point(0, 0, 0.034)], radius: 0.0045, .steel)
            let grip = [at.point(-0.026, 0, 0.034), at.point(0, 0, 0.037), at.point(0.026, 0, 0.034)]
            if isStriped { c.stripedTube(grip, radius: 0.0070) } else { c.tube(grip, radius: 0.0070, black) }
            c.label(name, at.moved(0, 0, 0.008), 0, -0.0100, size: 0.0028)
        }
        kneesF105D(&c, light, black)
        leftSideF105D(&c, gray, black)
        rightSideF105D(&c, gray, black)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -1.03, -0.36), hand: Float3(0, -0.505, -0.395), .american, tube: Finish(.paint, 0x55585A, gloss: 0.3, wear: 0.35))
        c.pedals(y: -0.88, z: -1.00, apart: 0.185)
        let shell = Finish(.paint, 0x6E7375, gloss: 0.26, wear: 0.45)
        c.ejectionSeat(y: -0.83, z: 0.14, width: 0.42, lean: 16, head: Float2(0.30, 0.26), shell, cushion: Finish(.cloth, 0x565B45, gloss: 0.05, wear: 0), headrest: .blackLeather, handles: [.arms])
    }

    private static func channelF105D() -> Dial {
        var d = Dial(radius: 0.020, .american, face: 0x0E0F10)
        d.paint { p in
            p.rect(0, 0.04, 1.10, 0.76, 0x040404)
            p.text("08", Float2(0, 0.04), size: 0.58, Ink.white)
        }
        d.word("UHF CHAN", 0, -0.66, size: 0.17)
        return d
    }

    /// What the Doppler radar measures: speed over the ground in the window, drift on the scale above.
    private static func groundSpeedF105D() -> Dial {
        var d = Dial(radius: 0.035, .american, face: 0x0E0F10)
        d.scale([(-30, -75), (30, 75)])
        d.ticks(every: 2, length: 0.09)
        d.ticks(every: 10, length: 0.16, width: 0.028)
        d.names([(-30, "30"), (-20, "20"), (-10, "10"), (0, "0"), (10, "10"), (20, "20"), (30, "30")], inset: 0.28, size: 0.13)
        d.word("DRIFT", 0, 0.24, size: 0.10)
        d.word("GROUND SPEED KT", 0, -0.66, size: 0.09)
        d.counter(0, -0.38, digits: 4, cell: Float2(0.19, 0.30)) { r in max(r.trueAirspeed * r.trueAirspeed - r.climb * r.climb, 0).squareRoot().knots }
        d.hand(.needle, length: 0.78, width: 0.05) { _ in 0 }
        return d
    }

    /// Two heavy bars rise from the nose to a thick round hoop. The canopy is one piece without a bar, hinged behind the
    /// pilot, where the back of the fuselage begins.
    private static func canopyF105D(_ c: inout CockpitBuilder, _ gray: Finish, _ dark: Finish) {
        let rubber = Finish(.rubber, 0x1C1D1D, gloss: 0.2, wear: 0)
        func at(_ side: Float, _ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
        let base = Float3(0.098, -0.200, -1.100), top = Float3(0.176, 0.150, -0.462), sill = Float3(0.372, -0.212, -0.560), low = Float3(0.300, -0.214, -0.82)
        // The flat pane ends under the hoop.
        let end = top + (top - base) * 0.02
        c.pane([at(-1, base), base, end, Float3(0, 0.176, -0.440), at(-1, end)], tint: 0xE4EEE8)
        for side: Float in [-1, 1] {
            let high = Float3(0.300, 0.040, -0.500)
            c.pane([at(side, base), at(side, low), at(side, high), at(side, top)])
            c.pane([at(side, low), at(side, sill), at(side, Float3(0.360, -0.080, -0.530)), at(side, high)])
            c.bar([at(side, base) + Float3(0, -0.012, -0.02), at(side, top)], width: 0.040, depth: 0.050, screws: 0.09, dark)
            c.bar([at(side, base) - Float3(side * 0.022, 0, 0), at(side, top) - Float3(side * 0.022, 0, 0)], width: 0.007, depth: 0.054, rubber)
            c.bar([at(side, base), at(side, low), at(side, sill)], width: 0.030, depth: 0.032, bends: true, screws: 0.11, dark)
        }
        c.bar([at(-1, base), base], width: 0.026, depth: 0.03, dark)
        let hoop = CockpitBuilder.arch(z: -0.545, half: 0.374, sill: -0.212, top: 0.190, square: 2.05, lean: 0.090, points: 30)
        let bow = CockpitBuilder.arch(z: -0.486, half: 0.376, sill: -0.208, top: 0.192, square: 2.05, lean: 0.092, points: 30)
        c.bar(hoop, width: 0.056, depth: 0.055, screws: 0.09, dark)
        c.bar(bow, width: 0.034, depth: 0.040, screws: 0.11, gray)
        c.bar(zip(hoop, bow).map { $0 * 0.4 + $1 * 0.6 + Float3(0, 0.005, 0) }, width: 0.014, depth: 0.03, rubber)
        let rows = [(Float(-0.466), Float(0.376), Float(0.196), Float(0.092)), (-0.25, 0.386, 0.232, 0.04), (-0.04, 0.390, 0.246, 0.01), (0.22, 0.386, 0.240, 0), (0.50, 0.372, 0.212, 0)]
            .map { z, half, top, lean in CockpitBuilder.arch(z: z, half: half, sill: -0.192, top: top, square: 2.1, lean: lean, points: 30) }
        c.dome(rows)
        c.bar(rows[4], width: 0.055, depth: 0.045, screws: 0.09, gray)
        for side: Float in [-1, 1] {
            let rail = rows.map { Float3(-$0[0].x * side, -0.194, $0[0].z) }
            c.bar(rail, width: 0.050, depth: 0.034, screws: 0.13, gray)
            c.tube(rail.map { $0 + Float3(-side * 0.026, 0.012, 0) }, radius: 0.006, rubber)
            for z: Float in [-0.32, 0.02, 0.30] { c.box(.wall(side, 0.370, -0.222, z), 0.034, 0.026, 0.014, corner: 0.005, round: 0.003, .steel) }
        }
        // A bulkhead closes the view to the back: ribs, a black box and the two jacks of the canopy.
        c.ribbedBulkhead(z: 0.536, half: 0.380, sill: -0.250, top: 0.220, square: 2.1, ribs: [-0.22, -0.075, 0.075, 0.22], gray, rib: gray.dyed(0x80858A))
        c.box(.behind(0, -0.100, 0.526), 0.26, 0.12, 0.040, dark)
        for side: Float in [-1, 1] {
            c.tube([Float3(side * 0.290, -0.250, 0.36), Float3(side * 0.300, -0.04, 0.47)], radius: 0.015, .steel)
            c.tube([Float3(side * 0.300, -0.04, 0.47), Float3(side * 0.304, 0.060, 0.495)], radius: 0.008, .aluminium)
        }
        let eye = Float3(Posture.of("f105d").shift)    // the mirrors are measured from there
        for mirror in CockpitMirror.hung(in: "f105d") {
            // Two short posts stand behind each long plate, toward the hoop.
            for part: Float in [-0.6, 0.6] {
                let back = eye + mirror.point(Float2(0, part)) - mirror.normal * 0.016
                c.tube([back, back - mirror.normal * 0.030 + Float3(mirror.center.x > 0 ? 0.012 : -0.012, 0.010, -0.018)], radius: 0.0070, dark)
            }
        }
        c.standbyCompass(.facing(0.205, -0.128, -0.700, tilt: 6, turn: -16), dark)
        c.box(.flat(0.205, -0.172, -0.708), 0.022, 0.022, 0.020, dark)
    }

    /// The glass leans back over a round lens let into the shelf, a little left of the middle. The scope of the radar warning
    /// set and its box of lamps stand on the right.
    private static func sightF105D(_ c: inout CockpitBuilder, _ black: Finish) {
        let x: Float = -0.020, z: Float = -0.640
        let body = c.box(.facing(x, -0.114, z - 0.070), 0.128, 0.034, 0.100, corner: 0.008, round: 0.004, black)
        c.placard(body, 0, 0, 0.044, 0.012) { p in
            p.fill(0x101010)
            p.text("G   LIMIT   40 MI", .zero, size: 0.0034, Ink.white)
        }
        c.knob(body, -0.044, 0, radius: 0.0095, at: -40, black)
        c.lamp(body, 0.044, 0, radius: 0.0040, 0xE8A020) { ($0.targetRange ?? 0) > 1 && ($0.targetRange ?? 0) < 7_400 }
        let deck = Place.flat(x, -0.097, z - 0.022)
        c.turned(deck, [(0.048, 0), (0.048, 0.007), (0.045, 0.010), (0.040, 0.010), (0.040, 0.002)], sides: 40, black)
        c.turned(deck, [(0.040, 0.002), (0.026, 0.007), (0.0001, 0.009)], sides: 40, Finish(.paint, 0x20181A, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        let plate = Place.facing(x, -0.006, z, tilt: -40)
        var sight = Gunsight(glass: plate, size: Float2(0.112, 0.124)) { r in
            let ring: Float = 25
            var marks = [SightMark.dot(0, 0, radius: 1), .ring(radius: ring, width: 0.9)]
            for a: Float in [0, 90, 180, 270] {
                let from = Painter.onDial(ring - 4, a), to = Painter.onDial(ring + 4, a)
                marks.append(.line(from.x, from.y, to.x, to.y, width: 0.9))
            }
            if let feet = r.targetRange?.feet, feet < 7_000 { marks.append(.ring(radius: ring - 3, width: 2.2, from: 20, to: 20 + Float(max(feet, 200)) * 0.03)) }
            // The small flag at six o'clock warns of too much load.
            if r.loadFactor > 6.5 { marks.append(.diamond(0, -ring - 8, width: 6, height: 6)) }
            return marks
        }
        sight.color = 0xFF6A30
        c.reflector(sight, frame: nil)
        for side: Float in [-1, 1] {
            let low = plate.point(side * 0.0585, -0.052, -0.002), high = plate.point(side * 0.0585, 0.016, -0.002)
            c.tube([Float3(x + side * 0.054, -0.108, z - 0.058), Float3(x + side * 0.0585, -0.096, z - 0.050), low], radius: 0.0048, bends: true, black)
            c.strap([low, high], normal: plate.right, width: 0.012, thick: 0.004, bends: false, black)
        }
        let box = c.box(.facing(0.108, -0.106, -0.715, tilt: 3, turn: -9), 0.074, 0.074, 0.060, corner: 0.010, round: 0.003, black)
        c.mount(.warningScopeUS(62), on: box, 0, 0, Bezel(width: 0.005, height: 0.007, screws: 0))
        let lamps = c.box(.facing(-0.150, -0.124, -0.715, tilt: 3, turn: 12), 0.086, 0.038, 0.050, corner: 0.006, round: 0.003, black)
        for (i, name) in ["AAA", "SAM", "AI", "LAUNCH"].enumerated() {
            c.signal(lamps, -0.030 + Float(i) * 0.020, 0, 0.0175, 0.020, name, i == 3 ? 0xD8281A : 0xE8A020, capSize: 0.0030) { $0.isHunted && (i == 1 && $0.threatIsGround || i == 2 && !$0.threatIsGround || i == 3 && sin($0.flightTime * 16) > 0) }
        }
    }

    private static func lampsF105D(_ c: inout CockpitBuilder, _ panel: Place) {
        for (x, name) in [(Float(-0.052), "FIRE"), (-0.026, "OVER\nHEAT")] { c.signal(panel, x, 0.209, 0.024, 0.018, name, 0xD02018, capSize: 0.0036) { $0.onFire || name != "FIRE" && $0.isDamaged } }
        c.signal(panel, 0.006, 0.209, 0.032, 0.018, "STAB AUG", 0xD02018, capSize: 0.0036) { $0.isDamaged }
        c.signal(panel, 0.044, 0.209, 0.032, 0.018, "STALL", 0xD02018, capSize: 0.0040) { $0.isStalling }
        c.signal(panel, 0.186, 0.142, 0.036, 0.018, "MASTER\nCAUTION", 0xE8A020, capSize: 0.0036) { $0.isDamaged || $0.fuel < 0.17 || $0.onFire }
        c.signal(panel, -0.186, 0.142, 0.036, 0.018, "WHEELS", 0xD02018, capSize: 0.0040) { $0.gear < 0.98 && ($0.airspeed.knots < 230 && $0.height < 400 || $0.gearLever > 0.5) }
        for (i, name) in ["AIR", "SRCH", "GND", "CONT", "T/A"].enumerated() {
            let y = -0.088 - Float(i) * 0.0140
            c.lamp(panel, 0.100, y, radius: 0.0036, 0x3FBF50) { $0.rpmShare > 0.3 && i == 0 }
            c.label(name, panel, 0.1105, y, size: 0.0024, ink: 0x141414)
        }
    }

    /// The tube lies at the bottom of a deep rubber hood.
    private static func radarF105D(_ c: inout CockpitBuilder, _ panel: Place, _ black: Finish) {
        let at = panel.moved(0, -0.166)
        let base = c.slab(at, CockpitBuilder.rectangle(0.168, 0.168, corner: 0.030), height: 0.006, round: 0.002, black)
        c.mount(Scope(radius: 0.0625, halfAngle: 45, range: 18_520, color: 0xE8A840), on: base, 0, 0, Bezel(width: 0.006, height: 0.006, finish: black, screws: 0))
        c.turned(base, [(0.0800, 0), (0.0800, 0.004), (0.0765, 0.010), (0.0765, 0.034), (0.0790, 0.038), (0.0790, 0.044), (0.0755, 0.046), (0.0725, 0.044), (0.0690, 0.004)], sides: 48, Finish(.rubber, 0x161717, gloss: 0.16, wear: 0.05))
        for (x, y, angle) in [(Float(-1), Float(-1), Float(-60)), (1, -1, 30), (1, 1, 70), (-1, 1, 10)] { c.knob(base, x * 0.0705, y * 0.0705, radius: 0.0070, at: angle, black) }
    }

    /// The column of knobs and, outside it, the black plate for bombs, guns and missiles.
    private static func leftOfScopeF105D(_ c: inout CockpitBuilder, _ panel: Place, _ black: Finish) {
        let white = Finish(.paint, 0xCFCBBE, gloss: 0.5, wear: 0.1)
        c.knob(panel, -0.125, -0.034, radius: 0.0190, at: -60)
        for (i, name) in ["NAV", "TACAN", "ILS", "DOPPLER"].enumerated() {
            let way = Painter.onDial(0.0290, Float(i) * 60 - 90) * Float2(1.12, 1)
            c.label(name, panel, -0.125 + way.x, -0.034 + way.y, size: 0.0028, ink: 0x101010)
        }
        c.label("INSTRUMENT SELECTOR", panel, -0.125, -0.063, size: 0.0026, ink: 0x101010)
        c.knob(panel, -0.132, -0.095, radius: 0.0170, at: 40, marks: 9)
        c.placard(panel, -0.100, -0.095, 0.018, 0.012) { p in
            p.fill(0x060606)
            p.text("035", .zero, size: 0.0075, Ink.white)
        }
        c.label("RETICLE DEPR  MIL", panel, -0.125, -0.123, size: 0.0026, ink: 0x101010)
        let clearance = c.box(panel.moved(-0.126, -0.182), 0.062, 0.088, 0.005, black)
        c.placard(clearance, 0, 0.018, 0.045, 0.022) { p in
            p.fill(0x040404)
            for i in 0..<4 { p.text("\([0, 5, 0, 0][i])", Float2(Float(i) * 0.0105 - 0.0158, 0), size: 0.0130, Ink.white) }
        }
        c.label("CLEARANCE PLANE FT", clearance, 0, 0.037, size: 0.0028)
        c.knob(clearance, 0, -0.018, radius: 0.0120, at: -20, caption: "SET")

        let arms = c.box(panel.moved(-0.229, -0.148), 0.130, 0.216, 0.006, black)
        c.label("WEAPONS CONTROL", arms, 0, 0.1015, size: 0.0034)
        for (x, y, name, angle, places) in [
            (Float(-0.033), Float(0.066), "WEAPON", Float(-70), ["OFF", "GUN", "AIM-9", "BOMB", "RKT"]), (0.033, 0.066, "STATIONS", 30, ["OUTB", "INB", "CTR", "ALL", "BAY"]),
            (-0.033, 0.002, "DELIVERY", -30, ["MAN", "DIVE", "LOFT", "T/O", "BLIND"]), (0.033, 0.002, "RELEASE", 60, ["SGL", "PRS", "RPL", "SALVO", "JETT"]),
        ] {
            c.knob(arms, x, y, radius: 0.0140, at: angle, white)
            for (i, place) in places.enumerated() {
                let way = Painter.onDial(0.0240, Float(i) * 60 - 120)
                c.label(place, arms, x + way.x, y + way.y, size: 0.0025)
            }
            c.label(name, arms, x, y - 0.0230, size: 0.0028)
        }
        for i in 0..<2 {
            c.lamp(arms, -0.046 + Float(i) * 0.024, -0.042, radius: 0.0050, 0x3FBF50, caption: ["AIM-9 L", "AIM-9 R"][i], capSize: 0.0024) { ($0.missiles.first ?? 0) > i && ($0.missileIsReady || sin($0.flightTime * 5) > 0.9) }
        }
        c.mount(roundsF105D(), boxed: Float2(0.050, 0.031), on: arms, 0.031, -0.042, height: 0.005, screws: false)
        c.guarded(arms, -0.044, -0.076, "MASTER ARM")
        c.toggles(arms, -0.016, -0.074, apart: 0.024, ["NOSE", "TAIL", "CAMERA"], capSize: 0.0026)
        for (x, y) in [(Float(-0.060), Float(0.101)), (0.060, 0.101), (-0.060, -0.101), (0.060, -0.101)] { c.screw(arms, x, y, size: 0.005) }
    }

    private static func roundsF105D() -> Dial {
        var d = Dial(radius: 0.0200, .american, face: 0x101112)
        d.counter(0, 0.08, digits: 4, cell: Float2(0.30, 0.42)) { Double($0.rounds ?? 0) }
        d.word("ROUNDS", 0, -0.38, size: 0.14)
        return d
    }

    /// Beside the panel: drag chute, wheels and hook on the left, a tall block of caution lights on the right.
    private static func kneesF105D(_ c: inout CockpitBuilder, _ light: Finish, _ black: Finish) {
        let left = c.plate(.facing(-0.358, -0.470, -0.640, tilt: 6, turn: 26), CockpitBuilder.rectangle(0.112, 0.270, corner: 0.012), light)
        c.lever(left, -0.026, 0.092, length: 0.066, along: 90, knob: .bar, size: 0.0165, Finish(.paint, 0xD9D5C9, gloss: 0.4, wear: 0.2)) { _ in -34 }
        c.label("DRAG CHUTE", left, 0.022, 0.116, size: 0.0040, ink: 0x101010)
        let slot = c.box(left.moved(0.022, 0.024), 0.040, 0.116, 0.006, black)
        c.lever(slot, 0, 0.004, length: 0.050, knob: .wheel, size: 0.0180, Finish(.paint, 0xE3DCCB, gloss: 0.9, wear: 0)) { 34 - $0.gearLever * 68 }
        c.label("UP", slot, -0.013, 0.050, size: 0.0040)
        c.label("DOWN", slot, 0, -0.052, size: 0.0040)
        c.label("LDG GEAR", left, -0.028, 0.062, size: 0.0038, ink: 0x101010)
        for (x, y, name) in [(Float(-0.028), Float(0.046), "NOSE"), (-0.040, 0.022, "LEFT"), (-0.016, 0.022, "RIGHT")] { c.lamp(left, x, y, radius: 0.0055, 0x3FBF50, caption: name, capSize: 0.0026) { $0.gear > 0.98 } }
        c.lamp(left, -0.028, -0.006, radius: 0.0055, 0xD02018, caption: "UNSAFE", capSize: 0.0026) { $0.gear > 0.02 && $0.gear < 0.98 }
        let hook = c.box(left.moved(0, -0.092), 0.090, 0.056, 0.005, black)
        c.stripes(hook.moved(-0.022, 0.003), 0.034, 0.044)
        c.guarded(hook, -0.022, 0.004, "", cover: .yellow)
        c.label("ARRESTING\nHOOK", hook, 0.022, 0.010, size: 0.0036)
        c.lamp(hook, 0.022, -0.014, radius: 0.0040, 0xE8A020) { _ in false }

        let right = c.plate(.facing(0.358, -0.470, -0.640, tilt: 6, turn: -26), CockpitBuilder.rectangle(0.112, 0.270, corner: 0.012), light)
        let lights = c.box(right, 0.102, 0.256, 0.005, black)
        c.label("CAUTION", lights, 0, 0.121, size: 0.0036)
        c.cautionLights(lights, top: 0.104, [
            ("FUEL LOW", 0xE8A020, { $0.fuel < 0.17 }), ("BOOST\nPUMPS", 0xE8A020, { $0.rpmShare < 0.3 }),
            ("AC GEN\nOUT", 0xE8A020, { $0.rpmShare < 0.4 }), ("DC GEN\nOUT", 0xE8A020, { $0.rpmShare < 0.4 }),
            ("PRI 1\nHYD LOW", 0xE8A020, { $0.rpmShare < 0.3 }), ("PRI 2\nHYD LOW", 0xE8A020, { $0.rpmShare < 0.3 || $0.isDamaged }),
            ("UTILITY\nHYD LOW", 0xE8A020, { $0.rpmShare < 0.3 }), ("OIL PRESS\nLOW", 0xE8A020, { $0.oilPressure.psi < 30 }),
            ("SPEED\nBRAKE", 0xE8A020, { $0.airbrake > 0.05 }), ("AIR INLET", 0xE8A020, { _ in false }),
            ("STAB AUG\nOFF", 0xE8A020, { $0.isDamaged }), ("PITOT\nHEAT", 0xE8A020, { _ in false }),
            ("CANOPY\nUNLOCKED", 0xE8A020, { _ in false }), ("OXYGEN\nLOW", 0xE8A020, { _ in false }),
            ("ANTI-SKID\nOFF", 0xE8A020, { _ in false }), ("CABIN\nPRESS", 0xE8A020, { _ in false }),
            ("REFUEL\nREADY", 0x3FBF50, { _ in false }), ("WHEELS\nSAFE", 0x3FBF50, { $0.gear > 0.98 }),
        ])
    }

    private static func leftSideF105D(_ c: inout CockpitBuilder, _ gray: Finish, _ black: Finish) {
        let grip = Finish(.paint, 0x1A1A1A, gloss: 0.42, wear: 0.15)
        let top = c.plainConsole(-1, inner: 0.230, outer: 0.428, top: -0.605, bottom: -1.03, from: -0.560, to: 0.42, gray, deck: black)
        func at(_ z: Float, _ x: Float = 0) -> Place { top.moved(x, -0.07 - z) }
        // Half a drum on the wall, one lever with a thick grip across it.
        c.quadrant(c.wall(-1, -0.560, -0.300, off: 0.040), width: 0.270, height: 0.170, black, sweep: 62, [(.barrel, 0.0260, 0.140, grip, "OFF    IDLE    MIL    A/B", { $0.throttleLever * 0.82 + $0.boost * 0.18 })])
        let flaps = c.controlPanel(at(-0.495, 0.020), 0.146, 0.104, "")
        c.lever(flaps, -0.044, -0.002, length: 0.044, knob: .flap, size: 0.0120, grip) { 28 - $0.flapLever * 56 }
        for (y, name) in [(Float(0.028), "CRUISE"), (0.004, "MANEUV"), (-0.028, "T/O & LDG")] { c.label(name, flaps, -0.018, y, size: 0.0030) }
        c.mount(flapDialF105D(), on: flaps, 0.038, 0.004, Bezel(screws: 0))
        let trim = c.controlPanel(at(-0.120, 0.022), 0.144, 0.090, "TRIM   STAB AUG")
        c.toggles(trim, -0.046, 0.004, apart: 0.030, ["PITCH", "ROLL", "YAW", "RESET"], capSize: 0.0028)
        // The radar is worked from here, with a small stick for the cursor.
        let radar = c.controlPanel(at(0.010, 0.022), 0.144, 0.156, "RADAR   R-14A")
        c.knob(radar, -0.042, 0.036, radius: 0.0150, at: -60, caption: "FUNCTION", capSize: 0.0028, marks: 6, black)
        c.knob(radar, 0.042, 0.036, radius: 0.0150, at: 20, caption: "RANGE NM", capSize: 0.0028, marks: 5, black)
        c.knob(radar, -0.050, -0.024, radius: 0.0085, at: 10, caption: "GAIN", capSize: 0.0026, black)
        c.knob(radar, -0.024, -0.024, radius: 0.0085, at: 70, caption: "BRT", capSize: 0.0026, black)
        c.turned(radar.moved(0.036, -0.030), [(0.022, 0), (0.020, 0.006), (0.012, 0.012), (0.0065, 0.018), (0.0065, 0.030), (0.0110, 0.036), (0.0125, 0.052), (0.0105, 0.060), (0.0001, 0.062)], sides: 22, grip)
        c.toggles(radar, -0.050, -0.058, apart: 0.026, ["ANT", "STAB"], capSize: 0.0026)
        let fuel = c.controlPanel(at(0.160, 0.022), 0.144, 0.120, "FUEL   AIR REFUEL")
        c.knob(fuel, -0.036, 0.010, radius: 0.0150, at: 30, caption: "TANKS", capSize: 0.0028, marks: 5, black)
        c.guarded(fuel, 0.018, 0.012, "PROBE")
        c.guarded(fuel, 0.048, 0.012, "DUMP")
        c.toggles(fuel, 0.004, -0.032, apart: 0.026, ["BAY", "WING", "BOOST"], capSize: 0.0026)
        let suit = c.controlPanel(at(0.290, 0.022), 0.144, 0.120, "ANTI-G   VENT SUIT")
        c.button(suit, -0.034, 0.004, radius: 0.012, caption: "PRESS TO TEST", capSize: 0.0028, .gunMetal)
        c.knob(suit, 0.034, 0.004, radius: 0.016, at: 30, caption: "VENT AIR", capSize: 0.0028, marks: 5, black)

        c.breakerPanel(c.wall(-1, -0.345, -0.080, off: 0.004), columns: 7, rows: 3)
        c.limitsCard(c.wall(-1, -0.330, -0.385, off: 0.004), "AIRSPEED LIMITS  KIAS", ["GEAR   275", "FLAPS   275", "DRAG CHUTE   200", "CANOPY OPEN   50", "MAX   810 OR M 2.1"])
        let canopy = c.box(c.wall(-1, -0.258, -0.220, off: 0.004), 0.080, 0.034, 0.012, black)
        c.toggle(canopy, 0.022, 0.002, "", capSize: 0.0028)
        c.label("CANOPY\nOPEN  CLOSE", canopy, -0.016, 0.002, size: 0.0034)
        c.pocket(c.wall(-1, -0.430, 0.220), 0.230, 0.150)
        c.pipes(-1, [-0.236], from: -0.66, to: 0.50, radius: 0.0048, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.456, -0.470, -0.484], from: -1.00, to: 0.50, radius: 0.0042, .aluminium)
        c.panelLamp(Float3(-0.398, -0.300, 0.05), toward: Float3(0.35, -0.7, -0.3))
    }

    private static func flapDialF105D() -> Dial {
        var d = Dial.jetGaugeUS(44, "FLAPS", "%", [(0, -120), (100, 120)], every: 10, numbers: [0, 50, 100], figure: 0.18) { $0.flaps * 100 }
        d.word("LE  TE", 0, 0.16, size: 0.10)
        return d
    }

    private static func rightSideF105D(_ c: inout CockpitBuilder, _ gray: Finish, _ black: Finish) {
        let top = c.plainConsole(1, inner: 0.230, outer: 0.428, top: -0.605, bottom: -1.03, from: -0.560, to: 0.42, gray, deck: black)
        func at(_ z: Float, _ x: Float = 0) -> Place { top.moved(x, -0.07 - z) }
        // The regulator of the oxygen, green as they all were.
        let oxygen = c.controlPanel(at(-0.488), 0.178, 0.124, "OXYGEN REGULATOR   D-2A", Finish(.paint, 0x3E5A48, gloss: 0.3, wear: 0.35))
        c.mount(.jetGaugeUS(46, "OXYGEN", "PSI × 100", [(0, -120), (5, 120)], every: 0.5, numbers: [0, 1, 2, 3, 4, 5], redline: 0.5) { _ in 4.0 }, on: oxygen, -0.052, 0.012, Bezel(screws: 0))
        c.mount(.oxygenBlinkerUS(), on: oxygen, 0.052, 0.012, Bezel(screws: 0))
        c.toggles(oxygen, -0.030, -0.038, apart: 0.030, ["EMERG", "100 %", "SUPPLY"], capSize: 0.0028)
        c.transponderPanel(at(-0.364), 0.178, 0.112)
        let beacon = c.controlPanel(at(-0.246), 0.178, 0.112, "TACAN   ILS")
        for (x, value) in [(Float(-0.044), "1 0 4"), (0.044, "1 0 9 . 5")] {
            c.placard(beacon, x, 0.027, 0.058, 0.019) { p in
                p.fill(0x060606)
                p.text(value, .zero, size: 0.0098, Ink.white)
            }
        }
        for i in 0..<4 { c.knob(beacon, -0.063 + Float(i) * 0.042, -0.014, radius: 0.0115, at: Float(i) * 50 - 60, caption: ["CHANNEL", "T/R", "ILS", "VOL"][i], capSize: 0.0028, marks: 5, black) }
        c.radioPanel(at(-0.114), 0.178, 0.132, "UHF   AN/ARC-70", "291.8", knobs: ["CHAN", "MODE", "VOL"])
        c.lightsPanel(at(0.018), 0.178, 0.118)
        let doppler = c.controlPanel(at(0.150), 0.178, 0.130, "DOPPLER   AN/APN-131")
        for (x, name, value) in [(Float(-0.045), "LAT", "N 21 13"), (0.045, "LONG", "E 105 48")] {
            c.placard(doppler, x, 0.028, 0.074, 0.018) { p in
                p.fill(0x060606)
                p.text(value, .zero, size: 0.0085, Ink.white)
            }
            c.label(name, doppler, x, 0.0435, size: 0.0028)
        }
        for i in 0..<3 { c.knob(doppler, -0.054 + Float(i) * 0.054, -0.018, radius: 0.0125, at: Float(i) * 70 - 80, caption: ["LAND / SEA", "FIX", "MAG VAR"][i], capSize: 0.0028, marks: 5, black) }
        c.tube([Float3(0.272, -0.600, 0.310), Float3(0.232, -0.560, 0.23), Float3(0.210, -0.505, 0.13), Float3(0.175, -0.42, 0.11)], radius: 0.0130, bends: true, clamps: .gunMetal, Finish(.rubber, 0x3E4642, gloss: 0.2, wear: 0))

        c.breakerPanel(c.wall(1, -0.345, -0.130, off: 0.004), columns: 9, rows: 3, red: 11)
        c.limitsCard(c.wall(1, -0.330, -0.385, off: 0.004), "LANDING CHECK", ["GEAR   DOWN", "FLAPS   T/O & LDG", "FINAL   188 KT", "TOUCHDOWN   161 KT", "DRAG CHUTE"])
        c.pocket(c.wall(1, -0.430, 0.200), 0.260, 0.160)
        c.pipes(1, [-0.236], from: -0.66, to: 0.50, radius: 0.0048, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(1, [-0.456, -0.472], from: -1.00, to: 0.50, radius: 0.0050, .aluminium)
        c.panelLamp(Float3(0.398, -0.300, 0.05), toward: Float3(-0.35, -0.7, -0.3))
    }
}
