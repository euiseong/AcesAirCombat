import simd

/// Mikoyan-Gurevich MiG-21MF, 1972. Positions on the panel were taken from a photograph; `mm` is from the white stripe,
/// toward which a pilot pushes the stick in a spin. The second example, for a jet: see `CockpitBuilder`.
extension Cockpits {
    static func mig21(_ c: inout CockpitBuilder) {
        let teal = Finish(.paint, 0x72A9A1, gloss: 0.28, wear: 0.32)
        let black = Finish(.paint, 0x1A1B1D, gloss: 0.30, wear: 0.50)
        c.night = .red
        c.lamps = [Float3(-0.27, -0.16, -0.36), Float3(0.27, -0.16, -0.36), Float3(0, -0.40, -0.45)]

        // MARK: The room, narrow
        c.walls([
            (-1.00, [(0.215, -0.20), (0.255, -0.34), (0.262, -0.55), (0.24, -0.78), (0.19, -0.96)]),
            (-0.70, [(0.265, -0.18), (0.305, -0.33), (0.315, -0.55), (0.29, -0.80), (0.23, -0.98)]),
            (-0.40, [(0.285, -0.17), (0.325, -0.33), (0.335, -0.55), (0.31, -0.80), (0.24, -0.98)]),
            (-0.10, [(0.290, -0.16), (0.330, -0.33), (0.340, -0.55), (0.31, -0.80), (0.24, -0.98)]),
            (0.20, [(0.285, -0.15), (0.330, -0.33), (0.335, -0.55), (0.31, -0.80), (0.24, -0.98)]),
            (0.45, [(0.280, -0.15), (0.320, -0.33), (0.325, -0.55), (0.30, -0.80), (0.24, -0.98)]),
        ], teal, frames: teal.dyed(0x699D96), stringers: [1])
        c.floor(-0.97, [(-0.98, 0.28), (0.44, 0.31)], teal.dyed(0x55827B))
        canopyMiG21(&c, teal)
        c.coaming(
            edge: [Float3(0, -0.118, -0.560), Float3(0.12, -0.120, -0.560), Float3(0.21, -0.123, -0.555), Float3(0.276, -0.138, -0.545)],
            front: [Float3(0, -0.128, -0.98), Float3(0.10, -0.130, -0.95), Float3(0.19, -0.138, -0.84), Float3(0.274, -0.150, -0.62)],
            roll: 0.007, drop: (0.03, 0.05), Finish(.leather, 0x1B1C1C, gloss: 0.14, wear: 0.1))
        c.aspRussian()

        // MARK: The panel
        let outline: [Float2] = [Float2(-0.300, -0.175), Float2(0.290, -0.175), Float2(0.296, 0.090), Float2(0.255, 0.150), Float2(0.100, 0.165), Float2(-0.110, 0.165), Float2(-0.265, 0.150), Float2(-0.305, 0.090)]
        let panel = c.plate(.facing(0.004, -0.306, -0.62, tilt: 6), CockpitBuilder.softened(outline, radius: 0.025), teal)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000, .russian) }
        c.painted(panel, [Float2(-0.006, -0.174), Float2(0.006, -0.174), Float2(0.006, 0.120), Float2(-0.006, 0.120)], 0xF2F2EC)
        mount(.airspeedRussian(), -254, 48)
        mount(.attitudeRussian(), -146, 66)
        mount(.climbTurnSlipRussian(), -46, 66)
        mount(.altimeterRussian(), -254, -42)
        mount(.compassRussian(), -146, -48)
        mount(.machRussian(), -52, -34)
        mount(.radioAltimeterRussian(), -250, -130)
        mount(.clockRussian(), -150, -136)
        mount(.accelerometerRussian(), -234, 122)
        mount(.tachometerRussian(), 232, 32)
        mount(.gaugeRussian("ТВГ", unit: "°C × 100", [(4, -120), (9, 105)], every: 0.5, numbers: [4, 5, 6, 7, 8, 9], redline: 7.2) { $0.exhaust / 100 }, 232, -38)
        mount(.gaugeRussian("ТОПЛИВО", unit: "Л × 1000", [(0, -165), (3, 0), (3.4, 22)], every: 0.2, numbers: [0, 1, 2, 3], nameAcross: 0.24) { $0.fuelMass / 780 }, 174, -59)
        mount(.gaugeRussian("МАСЛО", unit: "КГ/СМ²", [(0, -120), (8, 120)], every: 1, numbers: [0, 4, 8], good: 3...5, radius: 0.0165) { $0.oilPressure / 98_066 }, 179, 52)
        mount(.gaugeRussian("ГИДРО", unit: "КГ/СМ²", [(0, -120), (300, 120)], every: 50, numbers: [0, 150, 300], good: 180...215, radius: 0.0165) { $0.rpmShare > 0.3 ? 205 : 0 }, 179, 4)

        // Radar under its rubber hood, right of the stripe.
        c.mount(Scope(radius: 0.050, halfAngle: 30, range: 20_000, color: 0xA8E060), on: panel, 0.082, 0.028, Bezel(width: 0.010, height: 0.014, finish: black))
        c.turned(panel.moved(0.082, 0.028), [(0.066, 0), (0.066, 0.020), (0.070, 0.027), (0.068, 0.035), (0.072, 0.042), (0.069, 0.046), (0.063, 0.040), (0.061, 0.030), (0.060, 0.012)], sides: 44, .rubber, crease: 60, wornEdges: false)

        // Lamps: each lights by itself when something is wrong.
        let lamps = c.box(panel.moved(0.210, 0.104), 0.108, 0.058, 0.005, black)
        c.signal(lamps, -0.034, 0.016, 0.032, 0.017, "ПОЖАР", 0xD8281A) { $0.onFire }
        c.signal(lamps, 0.000, 0.016, 0.032, 0.017, "450 Л", 0xD8281A) { $0.fuel < 0.17 }
        c.signal(lamps, 0.034, 0.016, 0.032, 0.017, "ГИДРО", 0xD8281A) { $0.isDamaged }
        c.signal(lamps, -0.034, -0.004, 0.032, 0.017, "ФОРСАЖ", 0x38B048) { $0.boost > 0.1 }
        c.signal(lamps, 0.000, -0.004, 0.032, 0.017, "СТОП", 0xE8A020) { $0.isStalling }
        c.signal(lamps, 0.034, -0.004, 0.032, 0.017, "ЩИТКИ", 0x38B048) { $0.flaps > 0.05 }
        for (i, part) in ["ВПЕР", "ПРАВ", "ЗАД", "ЛЕВ"].enumerated() { c.lamp(lamps, -0.038 + Float(i) * 0.025, -0.020, radius: 0.0038, 0xE8A020, caption: part, capSize: 0.0020) { r in r.threatBearing.map { Int(($0 / (.pi / 2)).rounded()) & 3 == i } == true && sin(r.flightTime * 14) > -0.4 } }
        c.knob(panel, -0.190, 0.139, radius: 0.011, at: 60, caption: "РС  СС  ПУСК", marks: 6, black)
        c.lamp(panel, -0.166, 0.137, 0x38B048, caption: "ГОТОВ") { $0.missileIsReady }
        c.lamp(panel, -0.142, 0.142, radius: 0.005, 0xE8A020, caption: "1") { ($0.missiles.first ?? 0) > 0 }
        c.lamp(panel, -0.122, 0.142, radius: 0.005, 0xE8A020, caption: "2") { ($0.missiles.last ?? 0) > 0 }
        c.toggles(panel, 0.040, -0.100, apart: 0.030, ["АККУМ", "ГЕНЕР", "ПВД", "АГД КСИ", "РСИУ", "СПО", "РВ", "АРК"], capSize: 0.0026)
        c.toggles(panel, 0.040, -0.145, apart: 0.030, ["НАСОС 1", "НАСОС 2", "ЗАЖИГ", "ФКП", "ПРИЦЕЛ", "ПУШКА", "НАКАЛ", "ОБОГРЕВ"], capSize: 0.0026)
        c.toggles(panel, -0.076, -0.100, apart: 0.030, ["АП", "ДЕМПФ"], capSize: 0.0026)
        c.guarded(panel, -0.082, -0.148, "СБРОС")
        c.button(panel, -0.040, -0.140, radius: 0.008, caption: "КНОПКА АП", .red)
        let knee = c.plate(.facing(0.004, -0.555, -0.625, tilt: 12), CockpitBuilder.rectangle(0.200, 0.140, corner: 0.02), teal)
        c.painted(knee, [Float2(-0.006, -0.07), Float2(0.006, -0.07), Float2(0.006, 0.07), Float2(-0.006, 0.07)], 0xF2F2EC)
        c.toggles(knee, -0.080, 0.025, apart: 0.024, ["ФАРЫ", "БАНО", "КРАСН"], capSize: 0.0026)
        c.mount(.gaugeRussian("КИСЛОР", unit: "КГ/СМ²", [(0, -120), (150, 120)], every: 10, numbers: [0, 50, 100, 150]) { _ in 118 }, on: knee, 0.055, 0.015, .russian)

        leftSideMiG21(&c, teal, black)
        rightSideMiG21(&c, teal, black)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -0.96, -0.34), hand: Float3(0, -0.440, -0.370), .russian, tube: teal)
        c.pedals(y: -0.80, z: -0.88, apart: 0.125)
        c.ejectionSeat(y: -0.80, z: 0.10, width: 0.38, lean: 17, head: Float2(0.34, 0.20), Finish(.paint, 0x2B2D2E, gloss: 0.3, wear: 0.5), cushion: Finish(.cloth, 0x5C5F4C, gloss: 0.05, wear: 0),
                       headrest: Finish(.leather, 0xB3AE9E, gloss: 0.25, wear: 0.2), handles: [.knees])
    }

    /// A flat pane that lies far back, thick bars, a round hoop; the hood is metal from behind the pilot's head on.
    private static func canopyMiG21(_ c: inout CockpitBuilder, _ teal: Finish) {
        let rubber = Finish(.rubber, 0x1A1B1B, gloss: 0.2, wear: 0)
        func at(_ side: Float, _ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
        let base = Float3(0.135, -0.140, -0.985), top = Float3(0.158, 0.130, -0.470), sill = Float3(0.282, -0.172, -0.560)
        let hoop = CockpitBuilder.arch(z: -0.545, half: 0.284, sill: -0.170, top: 0.205, square: 2.15, lean: 0.115)
        c.pane([at(-1, base), base, top, Float3(0.10, 0.180, -0.440), Float3(-0.10, 0.180, -0.440), at(-1, top)], tint: 0xE4EFEA)
        for side: Float in [-1, 1] {
            c.pane([at(side, base), at(side, sill), at(side, Float3(0.262, 0.0, -0.500)), at(side, top)])
            c.bar([at(side, base), at(side, top)], width: 0.036, depth: 0.045, screws: 0.05, teal)
            c.bar([at(side, base) - Float3(side * 0.020, 0, 0), at(side, top) - Float3(side * 0.020, 0, 0)], width: 0.007, depth: 0.05, rubber)
            c.bar([at(side, base), at(side, Float3(0.225, -0.155, -0.77)), at(side, sill)], width: 0.026, depth: 0.03, bends: true, screws: 0.06, teal)
        }
        c.bar([Float3(-0.150, 0.150, -0.455), Float3(-0.08, 0.186, -0.440), Float3(0.08, 0.186, -0.440), Float3(0.150, 0.150, -0.455)], width: 0.030, depth: 0.03, bends: true, teal)
        c.bar(hoop, width: 0.027, depth: 0.036, screws: 0.05, teal)
        c.bar(CockpitBuilder.arch(z: -0.525, half: 0.287, sill: -0.170, top: 0.211, square: 2.15, lean: 0.112), width: 0.012, depth: 0.016, rubber)
        let rows = [(Float(-0.500), Float(0.288), Float(0.212), Float(0.110)), (-0.30, 0.290, 0.235, 0.06), (-0.10, 0.290, 0.245, 0.02), (0.12, 0.288, 0.240, 0), (0.34, 0.285, 0.225, 0)]
            .map { z, half, top, lean in CockpitBuilder.arch(z: z, half: half, sill: -0.155, top: top, square: 2.15, lean: lean) }
        c.bar(rows[0], width: 0.024, depth: 0.026, screws: 0.05, teal)
        c.dome(rows)
        c.bar(rows[4], width: 0.040, depth: 0.03, screws: 0.05, teal)
        let hump = [(Float(0.36), Float(0.282), Float(0.222)), (0.60, 0.270, 0.205), (0.85, 0.250, 0.180)].map { z, half, top in CockpitBuilder.arch(z: z, half: half, sill: -0.155, top: top, square: 2.15) }
        c.skin(hump, teal, side: .pilot)
        c.solid.flat(hump[2].reversed(), normal: Float3(0, 0, -1), teal, part: 0)
        c.slab(.flat(0, -0.160, 0.60), [Float2(-0.285, -0.27), Float2(0.285, -0.27), Float2(0.285, 0.24), Float2(-0.285, 0.24)], height: 0.012, teal)
        for side: Float in [-1, 1] {
            c.bar(rows.map { Float3($0[0].x * -side, -0.158, $0[0].z) }, width: 0.040, depth: 0.030, screws: 0.08, teal)
            c.tube(rows.map { Float3($0[0].x * -side * 0.93, -0.140, $0[0].z) }, radius: 0.006, rubber)
        }
        // The handle that throws the hood off, red and white.
        let release = c.box(c.wall(1, -0.215, -0.30, off: 0.002), 0.13, 0.022, 0.010, .red)
        c.stripes(release, 0.124, 0.018, 0xF0F0EA, 0xC02A20)
        c.label("СБРОС ФОНАРЯ", c.wall(1, -0.240, -0.30, off: 0.001), 0, 0, size: 0.0048)
    }

    /// On a side piece of the panel, turned toward the pilot: the lever, and the aircraft from above with a lamp at each leg.
    private static func gearMiG21(_ c: inout CockpitBuilder, _ teal: Finish, _ black: Finish) {
        let side = c.plate(c.wall(-1, -0.270, -0.515, off: 0.022).swung(-22), CockpitBuilder.rectangle(0.078, 0.170, corner: 0.012), thick: 0.010, teal)
        let slot = c.box(side.moved(0, 0.040), 0.034, 0.076, 0.004, black)
        c.lever(slot, -0.004, 0, length: 0.034, knob: .wheel, size: 0.012, black) { 30 - $0.gearLever * 60 }
        for (y, name) in [(Float(0.030), "УБР"), (0, "НЕЙТР"), (-0.030, "ВЫП")] { c.label(name, slot, 0.009, y, size: 0.0026) }
        c.label("ШАССИ", side, 0, -0.008, size: 0.0040)
        let sign = c.box(side.moved(0, -0.046), 0.054, 0.056, 0.004, black)
        c.painted(sign, [Float2(-0.002, -0.021), Float2(0.002, -0.021), Float2(0.002, -0.008), Float2(0.017, -0.010), Float2(0.002, 0.011), Float2(0, 0.023), Float2(-0.002, 0.011), Float2(-0.017, -0.010), Float2(-0.002, -0.008)], 0xD8D6CC)
        for (x, y) in [(Float(0), Float(0.014)), (-0.011, -0.013), (0.011, -0.013)] { c.lamp(sign, x, y, radius: 0.0034, 0x38C850) { $0.gear > 0.98 } }
        c.lamp(sign, 0.018, 0.018, radius: 0.0034, 0xE02A18) { $0.gear < 0.02 }
    }

    private static func leftSideMiG21(_ c: inout CockpitBuilder, _ teal: Finish, _ black: Finish) {
        let top = c.console(-1, inner: 0.170, outer: 0.330, top: -0.580, bottom: -0.94, from: -0.56, to: 0.28, teal)
        c.quadrant(c.wall(-1, -0.520, -0.30, off: 0.012), width: 0.200, height: 0.120, black, sweep: 58, [(.barrel, 0.021, 0.130, black, "СТОП   МАЛЫЙ ГАЗ   МАКС   ФОРСАЖ", { $0.throttleLever * 0.8 + $0.boost * 0.2 })])
        // Flap buttons and the drag chute.
        let flaps = c.box(top.moved(0.022, 0.300).leaned(-16), 0.100, 0.075, 0.020, black)
        for (i, name) in ["УБР", "25", "45"].enumerated() { c.button(flaps, -0.030 + Float(i) * 0.030, 0.004, radius: 0.0095, caption: name, capSize: 0.0036, i == 0 ? Finish(.paint, 0x3E7A4A, gloss: 0.4) : black) }
        c.label("ЩИТКИ", flaps, 0, 0.026, size: 0.0040)
        c.button(top, 0.045, 0.215, radius: 0.012, caption: "ПАРАШЮТ", capSize: 0.0034, .red)
        c.button(top, 0.010, 0.215, radius: 0.009, caption: "СБРОС", capSize: 0.0034, .red)
        let radio = c.box(top.moved(0.018, 0.090), 0.105, 0.110, 0.030, black)
        c.knob(radio, -0.022, 0.016, radius: 0.018, at: 80, caption: "КАНАЛ", marks: 10, black)
        c.knob(radio, 0.030, 0.026, radius: 0.010, at: -30, caption: "ГРОМК", black)
        c.lamp(radio, 0.030, -0.022, radius: 0.005, 0x38B048, caption: "ПРИЕМ") { _ in true }
        let auto = c.box(top.moved(0.018, -0.045), 0.105, 0.120, 0.026, teal)
        for row in 0..<3 { c.toggles(auto, -0.036, 0.036 - Float(row) * 0.036, apart: 0.024, [["КОНУС", "АВТ", "РУЧН", "ПВД"], ["СПС", "ТОРМ", "АБС", "НОС"], ["КИСЛ", "ШЛЕМ", "ВЕНТ", "ОБДУВ"]][row], capSize: 0.0026) }
        c.wheel(c.wall(-1, -0.480, 0.04), 0, 0, radius: 0.034, Finish(.paint, 0x2C62A0, gloss: 0.4, wear: 0.3), spokes: 4, caption: "")
        gearMiG21(&c, teal, black)
        // Fuses under a rail, cables, a table of limits.
        let fuses = c.box(c.wall(-1, -0.310, -0.20, off: 0.004), 0.260, 0.055, 0.012, teal)
        for i in 0..<8 { c.toggle(fuses, -0.112 + Float(i) * 0.032, 0.004, ["АЗС", "ПУ", "РЛС", "РЗ", "АРК", "СРЗО", "МРП", "САУ"][i], isOn: true) }
        c.pipes(-1, [-0.400, -0.420], from: -0.92, to: 0.42, radius: 0.007, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.438, -0.452], from: -0.92, to: 0.42, radius: 0.0045, .aluminium)
        c.placard(c.wall(-1, -0.245, -0.36, off: 0.003), 0, 0, 0.100, 0.060) { p in
            p.fill(0xE6E3D6)
            p.text("ОГРАНИЧЕНИЯ", Float2(0, 0.022), size: 0.0046, 0x9A1C14)
            for (i, row) in ["V ПР   1300 КМ/ЧАС", "М   2,05", "ШАССИ   700", "ЩИТКИ 45°   450", "ПАРАШЮТ   320"].enumerated() { p.text(row, Float2(0, 0.012 - Float(i) * 0.0088), size: 0.0040, 0x151515) }
        }
    }

    private static func rightSideMiG21(_ c: inout CockpitBuilder, _ teal: Finish, _ black: Finish) {
        let top = c.console(1, inner: 0.170, outer: 0.330, top: -0.580, bottom: -0.94, from: -0.56, to: 0.28, teal)
        // Long rows of switches with green guards.
        let board = c.plate(c.wall(1, -0.470, -0.22, off: 0.014).leaned(12), CockpitBuilder.rectangle(0.420, 0.150, corner: 0.01), thick: 0.016, teal)
        let names = [["БОРТ АЭР", "ГЕНЕР", "ПО-750", "ПО-1500", "ТЕХН", "РСБН", "РАДИО", "ДАТЧИК", "РВ УВ", "ПЕРИСК", "СТЕКЛО"],
                     ["РЛС", "ЗЕМЛЯ", "ПОМЕХИ", "ИЗЛУЧ", "ОХЛАЖ", "ПУШКА", "НАГР 1", "НАГР 2", "НАГР 3", "НАГР 4", "ФКП"]]
        for row in 0..<2 {
            for (i, name) in names[row].enumerated() {
                let x = -0.185 + Float(i) * 0.037, y = 0.044 - Float(row) * 0.052
                if (i + row * 2) % 5 == 3 { c.guarded(board, x, y, name, cover: Finish(.paint, 0x3E7A4A, gloss: 0.4)) } else { c.toggle(board, x, y, name, capSize: 0.0026, isOn: c.chance() < 0.75) }
            }
        }
        for i in 0..<14 { c.button(board, -0.188 + Float(i) * 0.029, -0.058, radius: 0.0058, collar: false, Finish(.paint, 0x4A2C1C, gloss: 0.5, wear: 0.1)) }
        let oxygen = c.box(top.moved(-0.010, 0.270).leaned(-14), 0.110, 0.120, 0.040, black)
        c.mount(.gaugeRussian("КП", unit: "АТМ", [(0, -120), (20, 120)], every: 1, numbers: [0, 10, 20]) { _ in 11 }, on: oxygen, 0, 0.020, .russian)
        c.knob(oxygen, -0.026, -0.036, radius: 0.012, at: 20, .red)
        c.knob(oxygen, 0.026, -0.036, radius: 0.012, at: -50, black)
        let codes = c.box(top.moved(-0.012, 0.110), 0.105, 0.120, 0.028, black)
        c.knob(codes, 0, 0.018, radius: 0.020, at: 120, caption: "КОД СРЗО", marks: 12, black)
        c.toggles(codes, -0.024, -0.036, apart: 0.024, ["ВКЛ", "БЕДСТ", "СТЕР"], capSize: 0.0026)
        let climate = c.box(top.moved(-0.012, -0.040), 0.105, 0.130, 0.024, teal)
        c.knob(climate, -0.026, 0.026, radius: 0.014, at: 30, caption: "ТЕМП", marks: 6, black)
        c.knob(climate, 0.026, 0.026, radius: 0.014, at: -40, caption: "СВЕТ", marks: 6, black)
        c.toggles(climate, -0.030, -0.030, apart: 0.030, ["АВТ", "ГОР", "ХОЛ"], capSize: 0.0026)
        c.lever(c.wall(1, -0.320, -0.47), 0, 0, length: 0.040, along: 0, knob: .bar, size: 0.016, .red) { _ in 20 }
        c.label("АВАР ШАССИ", c.wall(1, -0.350, -0.47, off: 0.001), 0, 0, size: 0.0042)
        c.pipes(1, [-0.285, -0.303, -0.374], from: -0.92, to: 0.42, radius: 0.007, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.hose([Float3(0.190, -0.575, -0.46), Float3(0.165, -0.560, -0.36), Float3(0.168, -0.555, -0.16), Float3(0.175, -0.48, -0.02), Float3(0.165, -0.40, 0.05)], Finish(.rubber, 0x3E4642, gloss: 0.2, wear: 0))
    }
}
