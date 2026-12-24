import simd

/// Mikoyan-Gurevich MiG-15bis, 1951. Places on the panel were measured on the drawing in an American manual of 1955 on a
/// captured one; `mm` is from the middle of the panel.
extension Cockpits {
    static func mig15bis(_ c: inout CockpitBuilder) {
        let grey = Finish(.paint, 0x7E9499, gloss: 0.28, wear: 0.36)        // steel grey with much blue
        let black = Finish(.paint, 0x17181A, gloss: 0.30, wear: 0.50)
        c.lamps = [Float3(-0.29, -0.19, -0.44), Float3(0.29, -0.19, -0.44)]
        roomMiG15(&c, grey, floor: 0x5F7276)
        windscreenMiG15(&c, grey)
        hoodMiG15(&c, grey, crossFrames: [0.24])
        coamingMiG15(&c)
        c.aspBall { CockpitBuilder.brokenRing(58) + CockpitBuilder.eightDiamonds($0, atRest: 34, widest: 52) }
        panelMiG15(&c, black)

        // MARK: Left side: guns, throttle and flaps, taps, radio
        let guns = c.box(c.wall(-1, -0.262, -0.455, off: 0.006), 0.112, 0.046, 0.022, black)
        for (i, name) in ["Н-37", "НР-23 ВЕРХ", "НР-23 НИЖ"].enumerated() { c.button(guns, -0.036 + Float(i) * 0.036, 0.004, radius: 0.0080, caption: name, capSize: 0.0022, .red) }
        c.label("ПЕРЕЗАРЯДКА", guns, 0, 0.0185, size: 0.0026)
        c.throttleMiG(-0.470, -0.335, black, grip: Finish(.paint, 0xD9A93A, gloss: 0.35, wear: 0.15), caption: "СТОП   МАЛЫЙ ГАЗ   ПОЛНЫЙ ГАЗ", flaps: ("ЩИТКИ", ["УБР", "НЕЙТР", "20°", "55°"]))
        c.lever(c.wall(-1, -0.395, -0.500, off: 0.004), 0, 0, length: 0.060, knob: .ball, size: 0.012, .red) { _ in 24 }
        c.label("СТОП-КРАН", c.wall(-1, -0.425, -0.490, off: 0.001), 0, 0, size: 0.0036)
        c.lever(c.wall(-1, -0.330, -0.010, off: 0.004), 0, 0, length: 0.055, knob: .bar, size: 0.012, black) { _ in 30 }
        c.label("БУСТЕР", c.wall(-1, -0.352, -0.010, off: 0.001), 0, 0, size: 0.0040)
        let row = c.plate(c.wall(-1, -0.265, -0.225, off: 0.010).leaned(8), CockpitBuilder.rectangle(0.290, 0.052, corner: 0.006), thick: 0.012, black)
        c.toggles(row, -0.126, 0.004, apart: 0.0280, ["АККУМ", "ГЕНЕР", "НАСОС", "ПУСК", "ТРИМ РВ", "ТРИМ ЭЛ", "ПВД", "ФАРА", "АНО", "СТЕКЛО"], capSize: 0.0024)
        shelvesMiG15(&c, grey, black)
        c.placard(c.wall(-1, -0.268, 0.010, off: 0.004), 0, 0, 0.098, 0.052) { p in
            p.fill(0x141414)
            p.text("ОГРАНИЧЕНИЯ", Float2(0, 0.019), size: 0.0042, Ink.red)
            for (i, line) in ["М   0,92", "V ПР   1070 КМ/ЧАС", "ЩИТКИ 55°   450", "ШАССИ   500"].enumerated() { p.text(line, Float2(0, 0.0095 - Float(i) * 0.0082), size: 0.0040, Ink.white) }
        }

        // MARK: Right side: three rows of switches, taps, radio compass
        let bank = c.plate(c.wall(1, -0.300, -0.290, off: 0.012).leaned(16), CockpitBuilder.rectangle(0.340, 0.128, corner: 0.008), thick: 0.016, black)
        for (i, names) in [["АГК", "ДГМК", "ЭМИ", "ТГЗ", "АРК", "РВ", "МРП", "РСИУ", "СРО", "ФКП"], ["НАСОС 1", "НАСОС 2", "ПОЖАР", "ЗАЖИГ", "ЗАПУСК", "ПРИЦЕЛ", "ПУШКИ", "НАКАЛ", "ГИРО", "БОМБЫ"], ["ОБОГР", "УФО Л", "УФО П", "КРАСН", "АНО", "ХВОСТ", "ФАРА", "ШАССИ", "ЩИТКИ", "ТОРМ"]].enumerated() {
            c.toggles(bank, -0.148, 0.044 - Float(i) * 0.040, apart: 0.0328, names, capSize: 0.0024)
        }
        c.airTaps(c.wall(1, -0.440, -0.290, off: 0.012).leaned(14), black, taps: ["АВАР ШАССИ", "АВАР ЩИТКИ"], gauges: ["ШАССИ", "ЩИТКИ", "ВОЗДУХ", "ТОРМОЗ"])
        c.radioCompassBox(c.wall(1, -0.345, 0.010, off: 0.008).leaned(10), black)
        ringMiG15(&c)
        feetAndSeatMiG15(&c, grey, headrest: Finish(.leather, 0x3A2A1E, gloss: 0.30, wear: 0.3))
    }

    // MARK: What the MiG-17 took over

    static func roomMiG15(_ c: inout CockpitBuilder, _ grey: Finish, floor: UInt32) {
        c.walls([
            (-1.00, [(0.240, -0.235), (0.300, -0.37), (0.315, -0.57), (0.29, -0.79), (0.21, -0.97)]),
            (-0.66, [(0.304, -0.200), (0.346, -0.36), (0.359, -0.57), (0.33, -0.81), (0.24, -0.98)]),
            (-0.24, [(0.314, -0.173), (0.362, -0.35), (0.375, -0.57), (0.34, -0.81), (0.25, -0.98)]),
            (0.14, [(0.310, -0.170), (0.360, -0.35), (0.372, -0.57), (0.33, -0.81), (0.25, -0.98)]),
            (0.45, [(0.296, -0.170), (0.345, -0.35), (0.355, -0.57), (0.32, -0.81), (0.25, -0.98)]),
        ], grey, frames: grey.dyed(grey.rgb &- 0x080808), stringers: [1], rivets: false)
        c.wallRivets(ribs: [-0.66, -0.24, 0.14], grey)
        c.floor(-0.97, [(-0.98, 0.29), (0.44, 0.33)], grey.dyed(floor))
    }

    /// Flat armoured glass seen as an oval in very broad smooth metal, a rounded triangle on each side, and the arch.
    private static func windscreenMiG15(_ c: inout CockpitBuilder, _ grey: Finish) {
        let front = Place.facing(0, 0.012, -0.725, tilt: -52)
        c.window(front, pane: CockpitBuilder.egg(0.330, 0.500, top: 2.2, foot: 2.9, narrow: 0.17), frame: CockpitBuilder.egg(0.490, 0.680, top: 2.4, foot: 3.6, narrow: 0.06).map { $0 + Float2(0, 0.036) },
                 swell: 0.018, depth: 0.030, tint: 0xE2EDE6, grey)
        let arch = CockpitBuilder.arch(z: -0.500, half: 0.304, sill: -0.190, top: 0.232, square: 2.25, lean: 0.065)
        c.bar(arch, width: 0.062, depth: 0.030, screws: 0.060, grey)
        // Sheet metal closes the room between the two at the top, and that beside the triangles.
        let edge = CockpitBuilder.egg(0.470, 0.660, top: 2.4, foot: 3.6, narrow: 0.06).map { front.point($0.x, $0.y + 0.036, 0.002) }
        let rim = Array(edge[2...22])
        let bow = rim.indices.map { arch[29 - Int((Float($0) * 0.9).rounded())] }
        c.skin([rim, zip(rim, bow).map { simd_mix($0, $1, Float3(repeating: 0.5)) + Float3(0, 0.004, 0.010) }, bow], grey, side: .pilot)
        let foot = Array(edge[28...44])
        c.skin([foot, foot.map { Float3($0.x * 1.03, min($0.y, -0.235), $0.z - 0.005) }], grey, side: .pilot)
        for side: Float in [-1, 1] {
            func at(_ x: Float, _ y: Float, _ z: Float) -> Float3 { Float3(side * x, y, z) }
            c.sideWindow([at(0.196, -0.200, -0.905), at(0.312, -0.200, -0.500), at(0.292, -0.010, -0.470), at(0.215, 0.150, -0.455)], width: 0.028, round: 0.060, grey)
            let strip = (0...13).map { edge[(40 + $0) % 48] }
            c.skin([strip.map { at($0.x, $0.y, $0.z) }, strip.indices.map { let t = Float($0) / 13; return at(0.218 + 0.012 * t, -0.215 + 0.360 * t, -0.900 + 0.440 * t) }], grey, side: .pilot)
            c.bar([at(0.190, -0.200, -0.96), at(0.268, -0.202, -0.74), at(0.312, -0.190, -0.50)], width: 0.030, depth: 0.030, bends: true, screws: 0.05, grey)
            // Lugs where the arch is bolted to the sill.
            let lug = c.box(Place.facing(side * 0.286, -0.128, -0.468, turn: side * -25), 0.030, 0.052, 0.012, corner: 0.006, grey)
            c.screws(lug, [(0, 0.014), (0, -0.014)], size: 0.009)
        }
    }

    /// The hood that slides back on rails. `crossFrames` tells where bars run over it, metres behind the eye.
    static func hoodMiG15(_ c: inout CockpitBuilder, _ grey: Finish, crossFrames: [Float]) {
        let rubber = Finish(.rubber, 0x1D1E1E, gloss: 0.2, wear: 0)
        func arch(_ z: Float, _ half: Float, _ top: Float, _ lean: Float = 0) -> [Float3] { CockpitBuilder.arch(z: z, half: half, sill: -0.165, top: top, square: 2.25, lean: lean, points: 30) }
        let rows = [arch(-0.448, 0.305, 0.240, 0.060), arch(-0.26, 0.309, 0.256, 0.02), arch(-0.05, 0.310, 0.258), arch(0.24, 0.304, 0.240), arch(0.55, 0.286, 0.192), arch(0.85, 0.250, 0.118), arch(1.14, 0.190, 0.010), arch(1.36, 0.095, -0.100)]
        c.bar(rows[0], width: 0.034, depth: 0.024, screws: 0.075, grey)
        c.bar(rows[0].map { $0 + Float3(0, -0.004, -0.026) }, width: 0.010, depth: 0.022, rubber)
        c.dome(rows)
        for z in crossFrames {
            let i = rows.lastIndex { $0[0].z <= z + 0.001 } ?? 0, next = min(i + 1, rows.count - 1)
            let share = next == i ? 0 : (z - rows[i][0].z) / (rows[next][0].z - rows[i][0].z)
            c.bar(zip(rows[i], rows[next]).map { simd_mix($0, $1, Float3(repeating: share)) }, width: 0.030, depth: 0.018, screws: 0.06, grey)
        }
        for side: Float in [-1, 1] {
            c.bar(rows.map { Float3($0[0].x * -side, -0.170, $0[0].z) }, width: 0.036, depth: 0.030, screws: 0.12, grey)
            c.tube(rows.dropLast(3).map { Float3($0[0].x * -side * 0.945, -0.150, $0[0].z) }, radius: 0.006, rubber)     // blown up, it seals the hood
        }
        // The deck behind the seat with the loop aerial of the radio compass.
        let deck = Place.flat(0, -0.186, 0.90)
        c.shelf([(0.44, 0.288), (0.70, 0.272), (0.94, 0.236), (1.22, 0.152), (1.39, 0.062)], y: -0.176, grey)
        c.turned(deck.moved(0, 0.02, 0.010), [(0.085, 0), (0.085, 0.008), (0.070, 0.010), (0.070, 0.036), (0.062, 0.046), (0.0001, 0.050)], sides: 32, Finish(.paint, 0x2A2C2D, gloss: 0.4, wear: 0.3))
        c.tube([Float3(-0.232, -0.158, 0.70), Float3(0, -0.140, 0.74), Float3(0.232, -0.158, 0.70)], radius: 0.007, bends: true, .steel)
        c.rivets(deck.point(-0.20, 0.28, 0.010), deck.point(0.20, 0.28, 0.010), normal: Float3(0, 1, 0), every: 0.032, grey)
        c.rivets(deck.point(-0.12, -0.24, 0.010), deck.point(0.12, -0.24, 0.010), normal: Float3(0, 1, 0), every: 0.032, grey)
    }

    static func coamingMiG15(_ c: inout CockpitBuilder) {
        c.coaming(
            edge: [Float3(0, -0.208, -0.610), Float3(0.12, -0.209, -0.610), Float3(0.22, -0.213, -0.602), Float3(0.304, -0.222, -0.585)],
            front: [Float3(0, -0.214, -0.985), Float3(0.10, -0.214, -0.975), Float3(0.19, -0.214, -0.90), Float3(0.300, -0.214, -0.65)],
            roll: 0.007, drop: (0.012, 0.06), Finish(.paint, 0x1C1D1E, gloss: 0.10, wear: 0.15))
    }

    /// Consoles low at both sides with the radio on the left and oxygen on the right.
    static func shelvesMiG15(_ c: inout CockpitBuilder, _ grey: Finish, _ black: Finish) {
        let left = c.console(-1, inner: 0.205, outer: 0.360, top: -0.600, bottom: -0.94, from: -0.55, to: 0.30, grey)
        let radio = c.box(left.moved(0.006, 0.230).leaned(-10), 0.112, 0.135, 0.040, black)
        c.knob(radio, -0.024, 0.030, radius: 0.017, at: 70, caption: "КАНАЛ", marks: 6, .bakelite)
        c.knob(radio, 0.030, 0.034, radius: 0.010, at: -30, caption: "ГРОМК", .bakelite)
        c.lamp(radio, 0.032, -0.010, radius: 0.0048, 0x38B048, caption: "ПРИЕМ") { _ in true }
        c.toggles(radio, -0.030, -0.036, apart: 0.026, ["ВКЛ", "ШУМ", "РСИУ"], capSize: 0.0026)
        let spare = c.box(left.moved(0.006, 0.070), 0.112, 0.130, 0.026, black)
        for i in 0..<8 { c.button(spare, -0.036 + Float(i % 4) * 0.024, 0.026 - Float(i / 4) * 0.044, radius: 0.0068, collar: false, caption: ["10 А", "5 А", "20 А", "5 А", "10 А", "15 А", "5 А", "30 А"][i], capSize: 0.0026, .bakelite) }
        c.wheel(c.wall(-1, -0.485, 0.080), 0, 0, radius: 0.034, Finish(.paint, 0x2C62A0, gloss: 0.4, wear: 0.3), spokes: 4, caption: "КИСЛОРОД")
        c.pipes(-1, [-0.410, -0.428], from: -0.70, to: 0.32, radius: 0.0065, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.446, -0.460], from: -0.70, to: 0.32, radius: 0.0042, .aluminium)

        let right = c.console(1, inner: 0.205, outer: 0.360, top: -0.600, bottom: -0.94, from: -0.55, to: 0.30, grey)
        let oxygen = c.turnedBox(right.moved(-0.004, 0.225), black)
        c.mount(.gaugeRussian("КП-14", unit: "АТМ", [(0, -120), (20, 120)], every: 1, numbers: [0, 10, 20], radius: 0.021) { _ in 11 }, on: oxygen, 0, 0.004, Bezel(shape: .round, width: 0.005, height: 0.007, screws: 0))
        c.knob(right.moved(0, 0, 0), 0.046, 0.150, radius: 0.013, at: 20, .red)
        c.hose([Float3(0.262, -0.592, -0.29), Float3(0.225, -0.575, -0.20), Float3(0.205, -0.555, -0.06), Float3(0.190, -0.48, 0.02), Float3(0.170, -0.40, 0.06)], Finish(.rubber, 0x4A5048, gloss: 0.2, wear: 0))
        let codes = c.box(right.moved(0.010, 0.030), 0.100, 0.120, 0.030, black)
        c.knob(codes, 0, 0.022, radius: 0.018, at: 120, caption: "КОД СРО", marks: 6, .bakelite)
        c.toggles(codes, -0.024, -0.036, apart: 0.024, ["ВКЛ", "БЕДСТ", "ЗАП"], capSize: 0.0026)
        c.guarded(right, 0.0, -0.110, "ВЗРЫВ СРО", capSize: 0.0030)
        c.pipes(1, [-0.556, -0.571], from: -0.49, to: 0.32, radius: 0.0055, .aluminium)
        c.pipes(1, [-0.204], from: -0.70, to: 0.32, radius: 0.0065, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.204], from: -0.70, to: 0.32, radius: 0.0065, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        // The handle that throws the hood off.
        c.tube([c.wall(1, -0.215, -0.120).origin, c.wall(1, -0.217, -0.115, off: 0.030).origin, c.wall(1, -0.217, 0.010, off: 0.030).origin, c.wall(1, -0.215, 0.015).origin], radius: 0.0065, bends: true, .red)
        c.label("СБРОС ФОНАРЯ", c.wall(1, -0.250, -0.050, off: 0.001), 0, 0, size: 0.0040)
    }

    /// A ring to pull on each side of the panel, for the locks of the gear.
    static func ringMiG15(_ c: inout CockpitBuilder) {
        for side: Float in [-1, 1] {
            let at = Place.facing(side * 0.215, -0.735, -0.590, tilt: 10)
            c.tube([at.point(0, 0.028, -0.05), at.point(0, 0.028, 0.004)], radius: 0.004, sides: 8, .steel)
            c.tube((0...20).map { at.moved(0, 0, 0.004).point(sin(Float($0) * .pi / 10) * 0.026, cos(Float($0) * .pi / 10) * 0.026) }, radius: 0.0042, sides: 8, .red)
        }
    }

    static func feetAndSeatMiG15(_ c: inout CockpitBuilder, _ grey: Finish, headrest: Finish) {
        c.stick(foot: Float3(0, -0.96, -0.32), hand: Float3(0, -0.485, -0.360), .soviet(.bakelite), tube: grey)
        c.pedals(y: -0.82, z: -0.88, apart: 0.130)
        c.ejectionSeat(y: -0.80, z: 0.10, width: 0.38, lean: 15, head: Float2(0.28, 0.20), Finish(.paint, 0x59676B, gloss: 0.3, wear: 0.5), cushion: Finish(.leather, 0x3B2C20, gloss: 0.2, wear: 0.3), headrest: headrest, handles: [.arms])
        // The armour behind the head.
        let armour = c.plate(.behind(0, 0.005, 0.335, tilt: 8), CockpitBuilder.softened([Float2(-0.165, -0.21), Float2(0.165, -0.21), Float2(0.165, 0.02), Float2(0.105, 0.115), Float2(-0.105, 0.115), Float2(-0.165, 0.02)], radius: 0.05), thick: 0.010, screws: 0.070, grey)
        for side: Float in [-1, 1] { c.bar([armour.point(side * 0.10, -0.20, -0.02), armour.point(side * 0.10, 0.02, -0.02), Float3(side * -0.13, -0.17, 0.56)], width: 0.022, depth: 0.018, grey) }
    }

    // MARK: The panel

    private static func panelMiG15(_ c: inout CockpitBuilder, _ black: Finish) {
        let outline: [Float2] = [Float2(-0.315, -0.200), Float2(-0.190, -0.212), Float2(-0.105, -0.235), Float2(0.105, -0.235), Float2(0.190, -0.212), Float2(0.315, -0.200), Float2(0.315, 0.198), Float2(0.160, 0.212), Float2(-0.160, 0.212), Float2(-0.315, 0.198)]
        let panel = c.plate(.facing(0, -0.452, -0.680, tilt: 8), CockpitBuilder.softened(outline, radius: 0.020), black)
        let wing = CockpitBuilder.softened([Float2(-0.066, -0.195), Float2(0.066, -0.195), Float2(0.066, 0.190), Float2(-0.066, 0.190)], radius: 0.015)
        let left = c.plate(panel.moved(-0.314, 0, -0.004).swung(66).moved(-0.067, 0), wing, black), right = c.plate(panel.moved(0.314, 0, -0.004).swung(-66).moved(0.067, 0), wing, black)
        /// The side pieces are part of the same drawing, turned toward the pilot.
        func spot(_ x: Float, _ y: Float) -> (Place, Float, Float) {
            x < -315 ? (left, (x + 381) / 1_000, y / 1_000) : x > 315 ? (right, (x - 381) / 1_000, y / 1_000) : (panel, x / 1_000, y / 1_000)
        }
        func mount(_ dial: Dial, _ x: Float, _ y: Float, _ bezel: Bezel = .russian) { let (at, u, v) = spot(x, y); c.mount(dial, on: at, u, v, bezel) }
        func lamp(_ x: Float, _ y: Float, _ ink: UInt32, _ caption: String = "", isOn: @escaping (PanelReadings) -> Bool) { let (at, u, v) = spot(x, y); c.lamp(at, u, v, radius: 0.0060, ink, caption: caption, isOn: isOn) }

        mount(.airspeedKUS1200(), -245, 115)
        mount(.altimeterSoviet(beyond: 17), -245, 10)
        mount(.radioAltimeterSoviet(name: "ПРВ-46"), -240, -125)
        mount(.horizonAGK(), -125, 100)
        mount(.clockRussian(), -140, -45)
        mount(.machSoviet([(0.3, -120), (0.5, -30), (0.6, 30), (0.7, 60), (0.95, 138)], numbers: [0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9], redline: 0.92), -115, -160)
        mount(.climbSoviet(75, every: 15, fine: 5), 25, 90)
        mount(.gaugeSoviet("ТОПЛИВО", unit: "ЛИТРЫ", [(0, -120), (1_050, 120)], ticks: (50, 150), numbers: [0, 150, 300, 450, 600, 750, 900, 1_050], redline: 300) { $0.fuelMass / 0.83 }, 25, -65)
        mount(.radioCompassSoviet(), 170, 105)
        mount(.roseCompassSoviet(), 170, -20)
        mount(.engineUnitSoviet(top: .fuelOfJet, left: .oil, right: .heat), 170, -145)
        mount(.tachometerSoviet(), 270, 80)
        mount(.exhaustSoviet([(0, -90), (400, -60), (600, 0), (900, 90)], numbers: [0, 400, 500, 600, 700, 800, 900], arcs: (680, 700)), 270, -25)
        mount(.gaugeRussian("ТОПЛ НД", unit: "КГ/СМ²", [(0, -150), (10, 150)], every: 1, numbers: [0, 2, 4, 6, 8, 10], radius: 0.0245) { $0.rpm > 1_000 ? 1.4 + 1.2 * $0.rpmShare : 0 }, 270, -125)
        mount(.gaugeRussian("ВА-340", unit: "А", [(-40, -110), (120, 110)], every: 10, numbers: [-40, 0, 40, 80, 120], radius: 0.0245) { $0.rpm > 4_000 ? 46 : -12 }, 378, -30)
        mount(.cabinSoviet(name: "УВПД-3"), 371, -130)
        mount(.breathSoviet(radius: 0.0245), -358, 90)
        mount(.gaugeRussian("О₂", unit: "КГ/СМ²", [(0, -120), (200, 120)], every: 10, numbers: [0, 50, 100, 150, 200], radius: 0.0205) { _ in 135 }, -412, -100, Bezel(shape: .eared, width: 0.006, height: 0.008, finish: Finish(.paint, 0x27578E, gloss: 0.4, wear: 0.3)))

        c.gearSlot(left.moved(0.040, -0.012), black.dyed(0x232527), title: "ШАССИ", stops: ["УБР", "НЕЙТР", "ВЫП"])
        c.gearLamps(left.moved(0.016, -0.155), black.dyed(0x101112))
        lamp(-300, 168, 0x38B048, "ЩИТКИ") { $0.flaps > 0.05 }
        c.toggle(left, -0.030, 0.085, "ФАРА", isOn: false) { $0.gear > 0.98 }
        lamp(-180, 183, 0xD8281A, "ВЫП ШАССИ") { $0.gear < 0.5 && $0.throttleLever < 0.15 }
        lamp(-172, 26, 0xD8281A) { $0.mach > 0.92 }
        lamp(-65, -20, 0xD8281A, "ГЕНЕР") { $0.rpm < 4_000 }
        lamp(66, 15, 0xD8281A, "300 Л") { $0.fuelMass / 0.83 < 300 }
        lamp(100, 172, 0xE4E0D2, "ФКП") { $0.fires }
        lamp(150, 186, 0xE4E0D2, "МАРКЕР") { _ in false }
        lamp(215, 180, 0xD8281A, "ПОЖАР") { $0.onFire }
        lamp(66, -135, 0x38B048, "ЗАДН БАК") { $0.fuelMass / 0.83 < 1_250 }
        lamp(66, -185, 0xD8281A, "ДАВЛ ТОПЛ") { $0.rpm < 1_000 || $0.isDamaged }
        lamp(-65, 26, 0xE8A020, "СРЫВ") { $0.isStalling }

        // On the shelf: a small compass left of the sight, the nozzle of the hot air right of it.
        let compass = Float3(-0.155, -0.190, -0.640)
        c.turned(.facing(compass.x, compass.y + 0.012, compass.z, tilt: -6), [(0.020, -0.03), (0.026, -0.02), (0.026, 0), (0.024, 0.003)], sides: 28, black)
        c.mount(.gyroDrumSoviet(name: "КИ-11", letters: ["С", "В", "Ю", "З"], radius: 0.0215), on: .facing(compass.x, compass.y + 0.012, compass.z, tilt: -6), 0, 0, Bezel(shape: .round, width: 0.0035, height: 0.005, screws: 0))
        c.tube([Float3(0.150, -0.235, -0.66), Float3(0.152, -0.196, -0.665), Float3(0.156, -0.180, -0.695), Float3(0.158, -0.176, -0.72)], radius: 0.012, sides: 16, bends: true, black)
        c.turned(Place.facing(0.158, -0.176, -0.735, tilt: 0), [(0.020, 0), (0.017, 0.022)], sides: 20, black)

        // Under the panel: bombs and tanks.
        let bombs = c.plate(.facing(0, -0.735, -0.632, tilt: 14), CockpitBuilder.rectangle(0.150, 0.088, corner: 0.010), black)
        c.guarded(bombs, -0.048, 0.010, "СБРОС БАКОВ", capSize: 0.0026)
        c.guarded(bombs, 0.048, 0.010, "АВАР СБРОС", capSize: 0.0026)
        c.lamp(bombs, -0.014, 0.018, radius: 0.0050, 0x38B048, caption: "БАК Л") { _ in false }
        c.lamp(bombs, 0.014, 0.018, radius: 0.0050, 0x38B048, caption: "БАК П") { _ in false }
        c.button(bombs, 0, -0.018, radius: 0.0070, caption: "БОМБЫ", .red)
    }
}
