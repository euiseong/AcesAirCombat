import simd

/// Mikoyan-Gurevich MiG-17F, about 1967. Places on the panel were taken from a photograph of a Polish-built one; `mm` is
/// from the white stripe, toward which a pilot pushes the stick in a spin. Walls, hood, consoles and seat are those of the
/// MiG-15, in another grey.
extension Cockpits {
    static func mig17f(_ c: inout CockpitBuilder) {
        let grey = Finish(.paint, 0x9AA3A6, gloss: 0.28, wear: 0.36)
        let black = Finish(.paint, 0x1C1E20, gloss: 0.30, wear: 0.50)
        c.lamps = [Float3(-0.29, -0.19, -0.44), Float3(0.29, -0.19, -0.44)]
        roomMiG15(&c, grey, floor: 0x72797B)
        windscreenMiG17(&c, grey)
        hoodMiG15(&c, grey, crossFrames: [0.40])
        c.coaming(
            edge: [Float3(0, -0.176, -0.560), Float3(0.12, -0.178, -0.560), Float3(0.22, -0.186, -0.555), Float3(0.304, -0.204, -0.545)],
            front: [Float3(0, -0.196, -0.985), Float3(0.10, -0.197, -0.975), Float3(0.19, -0.200, -0.90), Float3(0.300, -0.208, -0.62)],
            roll: 0.008, drop: (0.012, 0.045), Finish(.paint, 0x202223, gloss: 0.10, wear: 0.15), lip: .rubber)
        c.aspBall(ahead: 0.49, width: 0.146, drop: 0.112, glass: Float2(0.112, 0.090), pad: 0.040, color: 0xFFB347) { CockpitBuilder.eightDiamonds($0, atRest: 38, widest: 56) }
        c.lamp(.facing(0.093, -0.150, -0.480), 0, 0, radius: 0.0055, 0x38B048) { ($0.targetRange ?? .infinity) < 2_000 }     // the radar has a range
        c.box(.facing(0.093, -0.153, -0.500), 0.030, 0.044, 0.020, corner: 0.005, black)
        c.label("ЗАХВАТ", .facing(0.093, -0.153, -0.4798), 0, -0.012, size: 0.0030)
        panelMiG17(&c, grey, black)

        // MARK: Left side
        let guns = c.box(c.wall(-1, -0.262, -0.440, off: 0.006), 0.112, 0.046, 0.022, black)
        for (i, name) in ["Н-37", "НР-23 ВЕРХ", "НР-23 НИЖ"].enumerated() { c.button(guns, -0.036 + Float(i) * 0.036, 0.004, radius: 0.0080, caption: name, capSize: 0.0022, .red) }
        c.label("ПЕРЕЗАРЯДКА", guns, 0, 0.0185, size: 0.0026)
        c.throttleMiG(-0.470, -0.330, black, grip: .bakelite, knob: .ball, caption: "СТОП   МАЛЫЙ ГАЗ   МАКС   ФОРСАЖ", flaps: ("ЩИТКИ", ["0°", "20°", "60°"]))
        c.lamp(c.wall(-1, -0.318, -0.475, off: 0.010), 0, 0, radius: 0.0075, 0xE8A020, caption: "ФОРСАЖ", capSize: 0.0034) { $0.boost > 0.1 }
        c.mount(.gaugeRussian("ТОРМОЗ", unit: "КГ/СМ²", [(0, -120), (12, 120)], every: 1, numbers: [0, 4, 8, 12], radius: 0.0185) { $0.brakes * 9 }, on: c.wall(-1, -0.385, -0.505, off: 0.016), 0, 0, .russian)
        let row = c.plate(c.wall(-1, -0.258, -0.215, off: 0.010).leaned(8), CockpitBuilder.rectangle(0.270, 0.052, corner: 0.006), thick: 0.012, grey)
        c.toggles(row, -0.115, 0.004, apart: 0.0288, ["АККУМ", "ГЕНЕР", "НАСОС", "ПУСК", "ФОРСАЖ", "ТРИМ РВ", "ТРИМ ЭЛ", "ПВД", "АНО"], capSize: 0.0024)
        c.panelLamp(Float3(-0.325, -0.272, -0.545), toward: Float3(0.62, -0.22, -0.30))
        c.panelLamp(Float3(0.325, -0.272, -0.545), toward: Float3(-0.62, -0.22, -0.30))
        shelvesMiG15(&c, grey, black)
        c.placard(c.wall(-1, -0.268, 0.010, off: 0.004), 0, 0, 0.098, 0.052) { p in
            p.fill(0xC9A648)
            p.text("ОГРАНИЧЕНИЯ", Float2(0, 0.019), size: 0.0042, 0x7A130C)
            for (i, line) in ["М   1,14", "V ПР   1145 КМ/ЧАС", "ЩИТКИ 60°   450", "ШАССИ   500"].enumerated() { p.text(line, Float2(0, 0.0095 - Float(i) * 0.0082), size: 0.0040, 0x161410) }
        }

        // MARK: Right side
        let bank = c.plate(c.wall(1, -0.285, -0.290, off: 0.012).leaned(16), CockpitBuilder.rectangle(0.340, 0.096, corner: 0.008), thick: 0.016, grey)
        for (i, names) in [["АГИ", "ГИК", "ЭМИ", "ТВГ", "АРК", "РВ", "МРП", "РСИУ", "СРО", "ФКП"], ["НАСОС 1", "НАСОС 2", "ПОЖАР", "ЗАЖИГ", "РАДАР", "ПРИЦЕЛ", "ПУШКИ", "ПЕРИСК", "УФО", "ФАРА"]].enumerated() {
            for (k, name) in names.enumerated() {
                let x = -0.148 + Float(k) * 0.0328, y = 0.024 - Float(i) * 0.044
                if i == 1, k == 2 || k == 6 { c.guarded(bank, x, y, name) } else { c.toggle(bank, x, y, name, capSize: 0.0024, isOn: c.chance() < 0.75) }
            }
        }
        c.airTaps(c.wall(1, -0.420, -0.290, off: 0.012).leaned(14), grey, taps: ["АВАР ШАССИ", "АВАР ЩИТКИ"], gauges: ["ШАССИ", "ЩИТКИ", "ВОЗДУХ", "ТОРМОЗ"])
        c.radioCompassBox(c.wall(1, -0.345, 0.010, off: 0.008).leaned(10), black)
        ringMiG15(&c)
        feetAndSeatMiG15(&c, grey, headrest: Finish(.leather, 0x1C1B1A, gloss: 0.30, wear: 0.2))
        // Three upright ribs on the headrest, a plate of steel on each side of it.
        let head = Place.behind(0, -0.105, 0.206, tilt: 15)
        for i in -1...1 { c.cushion(head.moved(Float(i) * 0.078, 0), 0.066, 0.170, 0.050, Finish(.rubber, 0x1C1B1A, gloss: 0.30, wear: 0)) }
        for side: Float in [-1, 1] { c.slab(Place.wall(side, side * 0.150, -0.120, 0.245), CockpitBuilder.softened([Float2(-0.055, -0.10), Float2(0.055, -0.10), Float2(0.055, 0.08), Float2(-0.055, 0.08)], radius: 0.03), height: 0.006, Finish(.paint, 0x6E7577, gloss: 0.35, wear: 0.6)) }
    }

    /// A tall flat pane, a little narrower at the top, between two bars that run up to a round hoop.
    private static func windscreenMiG17(_ c: inout CockpitBuilder, _ grey: Finish) {
        let front = Place.facing(0, 0.008, -0.735, tilt: -54)
        let pane = [Float2(-0.158, -0.245), Float2(0.158, -0.245), Float2(0.132, 0.245), Float2(-0.132, 0.245)]
        c.window(front, pane: CockpitBuilder.softened(pane, radius: 0.045), frame: CockpitBuilder.softened([Float2(-0.196, -0.285), Float2(0.196, -0.285), Float2(0.172, 0.330), Float2(-0.172, 0.330)], radius: 0.020),
                 swell: 0.012, depth: 0.026, rivets: 0.035, tint: 0xE2EDE6, grey)
        let hoop = CockpitBuilder.arch(z: -0.500, half: 0.304, sill: -0.190, top: 0.232, square: 2.1, lean: 0.060)
        c.bar(hoop, width: 0.040, depth: 0.032, screws: 0.070, grey)
        for side: Float in [-1, 1] {
            func at(_ x: Float, _ y: Float, _ z: Float) -> Float3 { Float3(side * x, y, z) }
            c.sideWindow([at(0.178, -0.196, -0.930), at(0.312, -0.196, -0.495), at(0.290, -0.010, -0.470), at(0.236, 0.110, -0.458), at(0.165, 0.175, -0.500)], width: 0.022, round: 0.055, rivets: 0.035, grey)
            c.bar([at(0.180, -0.200, -0.97), at(0.262, -0.200, -0.74), at(0.312, -0.188, -0.50)], width: 0.028, depth: 0.030, bends: true, screws: 0.05, grey)
        }
        // Between the pane and the hoop.
        let top = [Float2(-0.176, 0.24), Float2(-0.168, 0.330), Float2(-0.08, 0.334), Float2(0, 0.336), Float2(0.08, 0.334), Float2(0.168, 0.330), Float2(0.176, 0.24)].map { front.point($0.x, $0.y, 0.001) }
        c.skin([top, [8, 11, 15, 20, 25, 29, 32].map { hoop[$0] }], grey, side: .pilot)
    }

    private static func panelMiG17(_ c: inout CockpitBuilder, _ grey: Finish, _ black: Finish) {
        // The dark behind the panel, and grey side pieces up to the walls.
        c.slab(.facing(0, -0.375, -0.675, tilt: 6), CockpitBuilder.softened([Float2(-0.345, -0.21), Float2(0.345, -0.21), Float2(0.330, 0.18), Float2(-0.330, 0.18)], radius: 0.03), height: 0.004, grey.dyed(0x4A4F52))
        let outline: [Float2] = [Float2(-0.200, -0.172), Float2(0.200, -0.172), Float2(0.262, -0.110), Float2(0.262, 0.112), Float2(0.180, 0.142), Float2(0, 0.158), Float2(-0.060, 0.160), Float2(-0.180, 0.148), Float2(-0.262, 0.118), Float2(-0.262, -0.110)]
        let panel = c.plate(.facing(-0.008, -0.360, -0.622, tilt: 6), CockpitBuilder.softened(outline, radius: 0.020), black)
        c.painted(panel, [Float2(-0.0055, -0.171), Float2(0.0055, -0.171), Float2(0.0055, 0.156), Float2(-0.0055, 0.156)], 0xF2F2EC)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000, .russian) }

        mount(.airspeedKUS1200(), -182, 75)
        mount(.attitudeRussian(radius: 0.0465, sky: 0x3E8E92, ground: 0x1D1A17, name: "АГИ-1", hasBall: true), -63, 70)
        mount(.climbSoviet(75, every: 15, fine: 5, radius: 0.0315), 50, 55)
        mount(.altimeterSoviet(beyond: 17), -182, -28)
        mount(.turnSlipSoviet(radius: 0.0315), -62, -38)
        mount(.radioAltimeterSoviet([(0, -150), (60, 0), (120, 150)], isDouble: false, name: "РВ-2", radius: 0.0325), -178, -122)
        mount(.clockRussian(), -60, -128)
        mount(.gaugeSoviet("ТОПЛИВО", unit: "ЛИТРЫ", [(0, -120), (1_050, 120)], ticks: (50, 150), numbers: [0, 300, 600, 900, 1_050], redline: 300, radius: 0.0275) { $0.fuelMass / 0.83 }, 45, -47)
        mount(.radioCompassSoviet(radius: 0.0270), 143, 85)
        mount(.tachometerSoviet(hasArcs: false, radius: 0.0265), 216, 78)
        mount(.roseCompassSoviet(name: "ГИК", radius: 0.0265), 126, 2)
        mount(.exhaustSoviet([(300, -120), (600, 0), (900, 120)], numbers: [300, 400, 500, 600, 700, 800, 900], radius: 0.0255), 204, 0)
        mount(.engineUnitSoviet(top: .fuelOfJet, left: .oil, right: .heat, radius: 0.0250), 118, -82)
        mount(.gaugeRussian("ВОЗД", unit: "КГ/СМ²", [(20, -120), (100, 120)], every: 10, numbers: [20, 60, 100], radius: 0.0125) { _ in 74 }, 178, -64)
        mount(.cabinSoviet(colours: (0x2C8C86, 0xB3261E), radius: 0.0190), 226, -62)
        // Two holes where another version had instruments.
        for x: Float in [0.040, 0.096] {
            let lid = c.box(panel.moved(x, 0.119), 0.040, 0.040, 0.002, corner: 0.019, black)
            c.screws(lid, [(-0.013, 0), (0.013, 0)], size: 0.006)
        }
        // Beside the stripe.
        c.lamp(panel, 0.017, 0.012, radius: 0.0052, 0xD8281A, caption: "300 Л", capSize: 0.0021) { $0.fuelMass / 0.83 < 300 }
        c.lamp(panel, 0.012, -0.090, radius: 0.0052, 0x38B048, caption: "БАКИ", capSize: 0.0021) { $0.fuelMass / 0.83 < 1_250 }
        c.lamp(panel, 0.034, -0.090, radius: 0.0052, 0xD8281A, caption: "ПОЖАР", capSize: 0.0021) { $0.onFire }
        c.lamp(panel, 0.056, -0.090, radius: 0.0052, 0xE8A020, caption: "СРЫВ", capSize: 0.0021) { $0.isStalling }
        c.lamp(panel, 0.012, -0.126, radius: 0.0052, 0xE4E0D2, caption: "МАРКЕР", capSize: 0.0021) { _ in false }
        c.lamp(panel, 0.034, -0.126, radius: 0.0052, 0xD8281A, caption: "ГЕНЕР", capSize: 0.0021) { $0.rpm < 4_000 }
        c.lamp(panel, 0.056, -0.126, radius: 0.0052, 0xD8281A, caption: "ДАВЛ", capSize: 0.0021) { $0.rpm < 1_000 || $0.isDamaged }
        c.toggles(panel, 0.090, -0.136, apart: 0.026, ["СИРЕНА", "КРАСН", "УФО", "ФКП"], capSize: 0.0024)
        c.knob(panel, 0.204, -0.118, radius: 0.0125, at: -30, caption: "НАКАЛ", marks: 5, .bakelite)

        // At the left edge: lamps of the gear above its lever.
        let edge = c.plate(panel.moved(-0.292, 0.006, 0.004).swung(34), CockpitBuilder.rectangle(0.072, 0.236, corner: 0.012), thick: 0.006, grey)
        let sign = c.box(edge.moved(0, 0.070), 0.044, 0.070, 0.004, black)
        for (i, x) in [Float(0), -0.0115, 0.0115].enumerated() {
            c.lamp(sign, x, i == 0 ? 0.022 : 0.010, radius: 0.0038, 0x38C850) { $0.gear > 0.98 }
            c.lamp(sign, x, i == 0 ? -0.006 : -0.018, radius: 0.0038, 0xE02A18) { $0.gear < 0.98 }
        }
        c.label("ВЫП", sign, 0, 0.0315, size: 0.0026)
        c.label("УБР", sign, 0, -0.0295, size: 0.0026)
        c.gearSlot(edge.moved(0, -0.042), black, title: "ШАССИ", stops: ["УБР", "НЕЙТР", "ВЫП"])
        let other = c.plate(panel.moved(0.300, 0.004, 0.004).swung(-34), CockpitBuilder.rectangle(0.072, 0.236, corner: 0.012), thick: 0.006, grey)
        c.mount(.breathSoviet(radius: 0.0215), on: other, 0, 0.070, .russian)
        c.mount(.gaugeRussian("О₂", unit: "КГ/СМ²", [(0, -120), (200, 120)], every: 10, numbers: [0, 50, 100, 150, 200], radius: 0.0205) { _ in 135 }, on: other, 0, 0.004, Bezel(shape: .eared, width: 0.006, height: 0.008, finish: Finish(.paint, 0x27578E, gloss: 0.4, wear: 0.3)))
        c.mount(.gaugeRussian("ВА", unit: "А", [(-40, -110), (120, 110)], every: 10, numbers: [-40, 0, 40, 80, 120], radius: 0.0205) { $0.rpm > 4_000 ? 46 : -12 }, on: other, 0, -0.062, .russian)

        // The box of the guns hangs below the middle.
        let arms = c.box(.facing(-0.008, -0.582, -0.606, tilt: 10), 0.128, 0.092, 0.026, corner: 0.010, black)
        c.toggles(arms, -0.042, 0.022, apart: 0.028, ["Н-37", "НР-23", "ФКП", "БАКИ"], capSize: 0.0026)
        for (i, isRed) in [true, true, true, false].enumerated() { c.lamp(arms, -0.042 + Float(i) * 0.028, -0.010, radius: 0.0048, isRed ? 0xD8281A : 0xE4E0D2) { !isRed ? $0.fires : ($0.rounds ?? 0) > 0 } }
        c.button(arms, -0.028, -0.032, radius: 0.0062, caption: "", .red)
        c.label("СБРОС", arms, -0.006, -0.032, size: 0.0030)
    }
}
