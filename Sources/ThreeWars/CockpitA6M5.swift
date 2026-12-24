import simd

/// Mitsubishi A6M5 Zero, summer 1944. Light and airy: thin bars all round, no armour, the breeches of the two machine guns
/// in the cockpit, and a long low panel of olive green. `mm` on it is from its middle, between the two rows of dials.
extension Cockpits {
    static func a6m5(_ c: inout CockpitBuilder) {
        let green = Finish(.paint, 0x5E6340, gloss: 0.26, wear: 0.42)
        let black = Finish(.paint, 0x1C1D1B, gloss: 0.30, wear: 0.42)
        c.lamps = [Float3(0.26, -0.27, -0.44), Float3(-0.26, -0.26, -0.44)]

        // MARK: The room
        c.walls([
            (-1.08, [(0.250, -0.23), (0.330, -0.38), (0.348, -0.56), (0.315, -0.78), (0.23, -0.95)]),
            (-0.80, [(0.318, -0.185), (0.388, -0.36), (0.405, -0.56), (0.370, -0.80), (0.27, -0.97)]),
            (-0.50, [(0.340, -0.170), (0.402, -0.35), (0.420, -0.56), (0.385, -0.80), (0.28, -0.97)]),
            (-0.20, [(0.345, -0.165), (0.405, -0.35), (0.422, -0.56), (0.385, -0.80), (0.28, -0.97)]),
            (0.12, [(0.342, -0.165), (0.398, -0.35), (0.412, -0.56), (0.375, -0.80), (0.28, -0.97)]),
            (0.46, [(0.330, -0.165), (0.378, -0.35), (0.388, -0.56), (0.350, -0.80), (0.27, -0.97)]),
        ], green, frames: green.dyed(0x565B3A), stringers: [1, 2])
        c.floor(-0.955, [(-1.07, 0.33), (0.45, 0.35)], green.dyed(0x3B3E2A))
        canopyA6M5(&c)
        c.coaming(
            edge: [Float3(0, -0.133, -0.665), Float3(0.080, -0.134, -0.665), Float3(0.185, -0.168, -0.655), Float3(0.265, -0.212, -0.635), Float3(0.330, -0.275, -0.610), Float3(0.352, -0.340, -0.600)],
            front: [Float3(0, -0.150, -0.925), Float3(0.080, -0.150, -0.925), Float3(0.156, -0.152, -0.915), Float3(0.262, -0.168, -0.730), Float3(0.350, -0.186, -0.585), Float3(0.388, -0.330, -0.590)],
            roll: 0.0055, drop: (0.010, 0.02), Finish(.paint, 0x1B1B1B, gloss: 0.10, wear: 0.22), lip: .rubber)
        gunsA6M5(&c, black)
        panelA6M5(&c, green, black)
        c.type98(x: 0.008, ahead: 0.45)

        leftSideA6M5(&c, green, black)
        rightSideA6M5(&c, green, black)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -0.940, -0.28), hand: Float3(0, -0.445, -0.330), .plain, tube: Finish(.metal, 0xA9ADA8, gloss: 0.5))
        c.rudderBarJapan(z: -0.900)
        let shell = Finish(.metal, 0xA3A79C, gloss: 0.42)
        c.seat(y: -0.790, z: 0.165, width: 0.41, depth: 0.39, back: 0.56, lean: 13, shell, cushion: Finish(.cloth, 0x5B5638, gloss: 0.05, wear: 0), belts: Finish(.cloth, 0x8B8058, gloss: 0.05, wear: 0))
        behindA6M5(&c, green, shell)
    }

    // MARK: Glass

    private static func canopyA6M5(_ c: inout CockpitBuilder) {
        let frame = Finish(.paint, 0x1F201D, gloss: 0.22, wear: 0.50)
        let base = Float3(0.152, -0.150, -0.930), top = Float3(0.142, 0.161, -0.566), sill = Float3(0.340, -0.172, -0.560)
        func hoop(_ z: Float, _ half: Float, _ top: Float) -> [Float3] { CockpitBuilder.arch(z: z, half: half, sill: -0.168, top: top, square: 2.75, points: 28) }
        let bow = hoop(-0.556, 0.338, 0.170)
        // Flat panes only: one ahead, one on each side.
        c.pane([base * Float3(-1, 1, 1), base, top, top * Float3(-1, 1, 1)])
        c.bar([base * Float3(-1, 1, 1), base], width: 0.022, depth: 0.024, frame)
        c.bar([top * Float3(-1, 1, 1), top], width: 0.018, depth: 0.020, frame)
        for side: Float in [-1, 1] {
            func at(_ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
            let rim = bow.filter { $0.x > top.x && $0.y > -0.165 }.reversed()
            c.pane(([base, sill] + rim + [top]).map { at($0 + Float3(0.010, 0.004, -0.004)) })
            c.bar([at(base), at(top)], width: 0.022, depth: 0.024, screws: 0.045, frame)
            c.bar([at(base), at(Float3(0.262, -0.168, -0.735)), at(sill)], width: 0.022, depth: 0.026, bends: true, screws: 0.05, frame)
        }
        c.bar(bow, width: 0.024, depth: 0.020, screws: 0.10, frame)

        // The sliding hood and behind it the fixed glass: hoops, with a bar along each side and one at each corner.
        let slides = [hoop(-0.528, 0.344, 0.180), hoop(-0.225, 0.348, 0.206), hoop(0.085, 0.348, 0.214), hoop(0.395, 0.342, 0.206)]
        let stays = [hoop(0.418, 0.334, 0.198), hoop(0.850, 0.292, 0.146), hoop(1.270, 0.226, 0.052), hoop(1.640, 0.120, -0.070)]
        for group in [slides, stays] {
            c.dome(group.map { row in row.map { $0 * Float3(1.015, 1.015, 1) } })
            for (i, row) in group.enumerated() { c.bar(row, width: i == 0 || i == group.count - 1 ? 0.026 : 0.020, depth: 0.014, screws: 0.18, frame) }
            for side: Float in [-1, 1] {
                func along(_ share: Float) -> [Float3] {
                    group.map { row in
                        let height = -0.168 + (row[14].y + 0.168) * share, p = row.first { $0.y >= height } ?? row[14]
                        return Float3(p.x * -side, p.y, p.z)
                    }
                }
                c.bar(along(0.50), width: 0.018, depth: 0.012, frame)
                c.bar(along(0.955), width: 0.018, depth: 0.012, frame)
                c.bar(group.map { Float3($0[0].x * -side, -0.166, $0[0].z) }, width: 0.030, depth: 0.040, screws: 0.18, frame)
            }
        }
        // Grips to push the hood, and its lock.
        for side: Float in [-1, 1] {
            c.tube([Float3(side * 0.330, -0.140, -0.500), Float3(side * 0.302, -0.138, -0.494), Float3(side * 0.302, -0.136, -0.405), Float3(side * 0.330, -0.138, -0.398)], radius: 0.0060, bends: true, .steel)
        }
    }

    // MARK: Guns

    /// The breeches of the two 7.7 mm guns stand out over the panel, left and right of the sight.
    private static func gunsA6M5(_ c: inout CockpitBuilder, _ black: Finish) {
        let steel = Finish(.metal, 0x5A5C5E, gloss: 0.52)
        for side: Float in [-1, 1] {
            let x = side * 0.140
            let body = c.box(.facing(x, -0.166, -0.760), 0.050, 0.078, 0.205, corner: 0.005, round: 0.002, black)
            c.box(.flat(x, -0.127, -0.655), 0.046, 0.180, 0.007, corner: 0.005, round: 0.002, steel)          // the lid over the feed
            for z: Float in [-0.720, -0.590] { c.tube([Float3(x - 0.024, -0.1185, z), Float3(x + 0.024, -0.1185, z)], radius: 0.0034, sides: 8, steel) }
            c.box(body, 0.044, 0.070, 0.006, corner: 0.006, steel)
            c.turned(body.moved(0, 0.012, 0.006), [(0.015, 0), (0.015, 0.010), (0.011, 0.014), (0.011, 0.026), (0.0001, 0.028)], sides: 24, steel)
            c.screws(body.moved(0, 0, 0.006), [(-0.015, -0.026), (0.015, -0.026), (-0.015, 0.028), (0.015, 0.028)], size: 0.0062)
            // Charging handle on the outside, the chute of the belt on the inside.
            c.bar([Float3(x + side * 0.029, -0.150, -0.740), Float3(x + side * 0.029, -0.150, -0.575)], width: 0.012, depth: 0.007, steel)
            c.tube([Float3(x + side * 0.028, -0.150, -0.585), Float3(x + side * 0.056, -0.150, -0.585)], radius: 0.0065, steel)
            c.turned(Place(origin: Float3(x + side * 0.050, -0.150, -0.585), right: Float3(0, 0, -side), up: Float3(0, 1, 0)), [(0.0075, 0), (0.0105, 0.004), (0.0105, 0.018), (0.0001, 0.021)], sides: 18, .ebonite)
            c.box(.facing(x, -0.215, -0.700), 0.034, 0.030, 0.120, corner: 0.004, black)
        }
    }

    // MARK: Panel

    private static func panelA6M5(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish) {
        let at = Place.facing(0, -0.402, -0.660, tilt: 1)
        c.slab(at.moved(0, 0, -0.065), CockpitBuilder.softened([Float2(-0.38, -0.44), Float2(0.38, -0.44), Float2(0.38, 0.10), Float2(0.21, 0.228), Float2(0.11, 0.260), Float2(-0.11, 0.260), Float2(-0.21, 0.228), Float2(-0.38, 0.10)], radius: 0.02), height: 0.004, black.dyed(0x24261D))
        // One stamped sheet: ears along the top, legs below.
        for x: Float in [-0.285, -0.135, 0.135, 0.285] { c.plate(at.moved(x, 0.118), CockpitBuilder.rectangle(0.030, 0.034, corner: 0.012), screws: 0, green); c.screw(at.moved(x, 0.126, 0.004), 0, 0, size: 0.009) }
        for x: Float in [-0.200, 0, 0.200] { c.plate(at.moved(x, -0.170), CockpitBuilder.rectangle(0.036, 0.130, corner: 0.006), screws: 0, green); c.screws(at.moved(x, -0.220, 0.004), [(0, 0), (0, 0.022)], size: 0.007) }
        let panel = c.plate(at, CockpitBuilder.rectangle(0.730, 0.232, corner: 0.030), screws: 0.105, green)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000, .japanese) }

        mount(.gaugeJapan("排氣溫度計", unit: "度", [(500, -90), (900, 90)], every: 20, numbers: [500, 600, 700, 800, 900], limit: 750, radius: 0.037) { $0.exhaustHeat }, -297, 52)
        mount(.homingJapan(), -297, -52)
        mount(.clockJapan(), -207, 52)
        mount(.airspeedNavyJapan(), -120, 52)
        mount(.altimeterJapan(turn: 5, zero: 180), -120, -52)
        mount(.climbJapan(), 120, 52)
        mount(.boostJapan(rated: 20, most: 35), 120, -52)
        mount(.pressuresJapan(), 207, 52)
        mount(.gaugeJapan("油溫計", unit: "度", [(30, -135), (110, 135)], every: 5, numbers: [30, 50, 70, 90, 110], limit: 85, radius: 0.0275) { $0.oilHeat }, 207, -52)
        mount(.tachometerJapan([(5, -148), (10, -92), (15, -18), (20, 62), (25, 118), (30, 162)], numbers: [5, 10, 15, 20, 25, 30], limit: 27.5), 297, 52)
        mount(.gaugeJapan("筒溫計", unit: "度", [(0, -90), (350, 90)], every: 10, numbers: [0, 50, 100, 150, 200, 250, 300, 350], limit: 260, radius: 0.037) { $0.cylinderHeat }, 297, -52)
        for (x, y, name) in [(Float(-120), Float(52), "速度計"), (-207, 52, "時計"), (120, 52, "昇降計"), (207, 52, "壓力計")] { c.label(name, panel, x / 1_000, y / 1_000 - (abs(x) > 200 ? 0.0365 : 0.0460), size: 0.0042) }

        // Magneto switch: a black drum with a lever.
        let magneto = panel.moved(-0.207, -0.050)
        c.turned(magneto, [(0.026, 0), (0.026, 0.010), (0.022, 0.014), (0.0001, 0.014)], sides: 34, .ebonite)
        for (a, name) in [(Float(-60), "斷"), (-20, "左"), (20, "右"), (60, "兩")] {
            let spot = Painter.onDial(0.0335, a)
            c.label(name, panel, -0.207 + spot.x, -0.050 + spot.y, size: 0.0050)
        }
        c.box(magneto.moved(0, 0, 0.014).turned(60).moved(0, 0.006), 0.011, 0.044, 0.012, corner: 0.005, round: 0.003, .ebonite)
        c.label("點火", panel, -0.207, -0.0855, size: 0.0044)

        // The opening in the middle: the compass on its shelf, and the card with its errors.
        let hole = panel.moved(0, 0, 0.0004)
        c.painted(hole, CockpitBuilder.rectangle(0.112, 0.196, corner: 0.010), 0x0C0D0B)
        let rim = CockpitBuilder.rectangle(0.112, 0.196, corner: 0.010).map { hole.point($0.x, $0.y, 0.001) }
        c.tube(rim + [rim[0]], radius: 0.0022, sides: 8, green)
        let bowl = c.box(hole.moved(0, 0.034), 0.096, 0.094, 0.012, corner: 0.022, round: 0.004, black)
        c.mount(.compassJapan(radius: 0.040), on: bowl, 0, 0, .japanese)
        c.compassCardJapan(hole.moved(0, -0.054, 0.002), 0.086, 0.062)

        // Horizon and turn indicator on a plate of their own above.
        let above = c.plate(at.moved(0, 0.207, -0.004), CockpitBuilder.softened([Float2(-0.128, 0), Float2(-0.082, 0.0525), Float2(0.082, 0.0525), Float2(0.128, 0), Float2(0.082, -0.0525), Float2(-0.082, -0.0525)], radius: 0.016), screws: 0.09, black)
        c.mount(.horizonJapan(radius: 0.0375), on: above, -0.046, 0, .japanese)
        c.mount(.turnJapan(), on: above, 0.047, 0, .japanese)

        // Below on the left: lamps of the wheels, the flaps, and the handle for more power than is good for the engine.
        c.gearLampsJapan(at.moved(-0.292, -0.170, -0.004), hasMiddle: true, black)
        let flaps = c.box(at.moved(-0.236, -0.170, -0.004), 0.030, 0.078, 0.010, corner: 0.005, black)
        c.painted(flaps.moved(-0.004, -0.004), CockpitBuilder.rectangle(0.006, 0.056, corner: 0.001), 0x050505)
        for i in 0...4 { c.label("\(i * 15)", flaps, 0.0075, 0.021 - Float(i) * 0.0125, size: 0.0040) }
        c.label("下ゲ翼", flaps, 0, 0.033, size: 0.0042)
        c.moving(.slide(-flaps.up) { $0.flaps * 0.050 }) { $0.box(flaps.moved(-0.004, 0.021), 0.012, 0.0035, 0.003, corner: 0.001, .red) }
        c.handle(at.moved(-0.352, -0.150, -0.010), 0, 0, width: 0.036, length: 0.040, .red, caption: "")
        c.label("非常\n增壓", panel, -0.348, -0.052, size: 0.0046, ink: 0xE8A090)

        // Below on the right: arming the guns, and lights.
        let arms = c.plate(at.moved(0.100, -0.166, -0.004), CockpitBuilder.rectangle(0.150, 0.082, corner: 0.008), thick: 0.010, screws: 0, black)
        c.knob(arms, -0.044, 0.004, radius: 0.015, at: -45, marks: 3, .ebonite)
        c.label("機銃切換", arms, -0.044, 0.033, size: 0.0042)
        c.label("七粍七  兩  二十粍", arms, -0.044, -0.031, size: 0.0030)
        c.toggles(arms, 0.002, 0.006, apart: 0.027, ["照準器", "計器燈", "航空燈"], capSize: 0.0036)
        c.label("電路", arms, 0.029, 0.033, size: 0.0042)
        let pump = c.plate(at.moved(0.292, -0.168, -0.004), CockpitBuilder.rectangle(0.088, 0.078, corner: 0.008), thick: 0.006, screws: 0.07, green)
        c.turned(pump, [(0.017, 0), (0.017, 0.004), (0.008, 0.008), (0.008, 0.024), (0.017, 0.028), (0.020, 0.036), (0.016, 0.044), (0.0001, 0.046)], sides: 24, .brass)
        c.label("注射ポンプ", pump, 0, -0.030, size: 0.0044)
        // What hangs behind the panel shows between its legs.
        for (x, end) in [(Float(-0.105), Float(-0.18)), (-0.090, -0.15), (0.030, 0.10), (0.215, 0.24)] {
            c.tube([at.point(x, -0.10, -0.040), at.point(x, -0.20, -0.046), at.point(end, -0.30, -0.044), at.point(end, -0.44, -0.044)], radius: 0.0048, bends: true, Finish(.rubber, 0x2A2B28, gloss: 0.2, wear: 0))
        }
    }

    // MARK: Left

    private static func leftSideA6M5(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish) {
        let blue = Finish(.paint, 0x22304A, gloss: 0.45, wear: 0.22)
        let quadrant = c.wall(-1, -0.425, -0.340, off: 0.012)
        c.quadrant(quadrant, width: 0.170, height: 0.130, green.dyed(0x50553A), sweep: 64, [
            (.ball, 0.011, 0.098, .ebonite, "", { _ in 0.70 }),
            (.disc, 0.016, 0.115, .ebonite, "", { $0.throttleLever * 0.35 + 0.55 }),
            (.barrel, 0.017, 0.150, blue, "", { $0.throttleLever }),
        ])
        c.label("混合氣   回轉   絞弁", quadrant.moved(0, 0, 0.0866), 0, 0.012, size: 0.0056)
        c.label("開            閉", quadrant.moved(0, 0, 0.0866), 0, -0.012, size: 0.0056)

        // A shelf with the fuel gauges let into it.
        let top = c.console(-1, inner: 0.268, outer: 0.410, top: -0.575, bottom: -0.660, from: -0.47, to: 0.30, green)
        for x: Float in [0.40, 0.14, -0.14, -0.34] { c.bar([top.point(-0.045, x, -0.08), top.point(0.010, x, -0.36)], width: 0.024, depth: 0.012, green.dyed(0x565B3A)) }
        let gauges: [(Float, String, String, Double, [Double], ClosedRange<Double>)] = [
            (0.330, "胴體槽", "立", 60, [0, 20, 40, 60], 0...0.103), (0.252, "左翼槽", "立", 260, [0, 100, 200, 260], 0.103...1), (0.174, "右翼槽", "立", 260, [0, 100, 200, 260], 0.103...1),
        ]
        for (y, name, unit, most, numbers, share) in gauges {
            c.mount(.gaugeJapan(name, unit: unit, [(0, -120), (most, 120)], every: most > 100 ? 20 : 5, numbers: numbers) { $0.tank(share) * most }, on: top, 0.012, y, turned: 0, .japanese)
        }
        c.label("燃料計", top, -0.042, 0.252, size: 0.0060, turned: 90)
        let cock = top.moved(0.006, 0.082)
        c.turned(cock, [(0.030, 0), (0.030, 0.004), (0.014, 0.007), (0.014, 0.012), (0.0001, 0.012)], sides: 28, black)
        c.box(cock.moved(0, 0, 0.012).turned(35).moved(0, 0.010), 0.013, 0.052, 0.012, corner: 0.006, round: 0.003, Finish(.paint, 0xB01E1E, gloss: 0.4, wear: 0.2))
        for (a, name) in [(Float(-90), "閉"), (-35, "胴"), (35, "翼"), (90, "增槽")] {
            let spot = Painter.onDial(0.0385, a)
            c.label(name, top, 0.006 + spot.x, 0.082 + spot.y, size: 0.0054)
        }
        // Switches at the left hip.
        let switches = c.box(top.moved(0, -0.045), 0.110, 0.130, 0.018, corner: 0.006, black)
        c.toggles(switches, -0.032, 0.036, apart: 0.032, ["編隊燈", "着陸燈", "室內燈"], capSize: 0.0040)
        c.toggles(switches, -0.032, -0.022, apart: 0.032, ["ピトー管", "無線", "發電機"], capSize: 0.0040)
        c.label("配電盤", switches, 0, 0.057, size: 0.0048)
        c.box(top.moved(0, -0.230), 0.112, 0.150, 0.055, corner: 0.010, round: 0.004, green.dyed(0x50553A))
        c.label("酸素", top.moved(0, -0.230, 0.055), 0, 0.045, size: 0.0070)
        c.mount(.gaugeJapan("酸素", unit: "瓩/糎²", [(0, -120), (150, 120)], every: 10, numbers: [0, 50, 100, 150]) { _ in 118 }, on: top.moved(0, -0.230, 0.055), 0, -0.004, .japanese)

        // Trim of the elevator, on the wall below the throttle.
        c.wheel(.wall(-1, -0.262, -0.700, -0.200), 0, 0.050, radius: 0.066, .ebonite, spokes: 4, degrees: { $0.stick.y * 20 })
        c.label("昇降舵修正", c.wall(-1, -0.500, -0.180, off: 0.001), 0, 0, size: 0.0056)
        c.panelLamp(Float3(-0.352, -0.300, -0.520), toward: Float3(0.45, -0.28, -0.35))
        c.placard(c.wall(-1, -0.325, -0.075, off: 0.014), 0, 0, 0.120, 0.074) { p in
            p.fill(0x1B1C1A)
            p.text("制限速度", Float2(0, 0.027), size: 0.0058, 0xE0574A)
            for (i, row) in ["急降下       三六〇節", "脚下ゲ       一四〇節", "下ゲ翼       一二〇節"].enumerated() { p.text(row, Float2(0, 0.010 - Float(i) * 0.0150), size: 0.0054, 0xE8E8E0) }
        }
        c.pipes(-1, [-0.232, -0.246], from: -0.55, to: 0.44, radius: 0.0048, Finish(.metal, 0x9DA09C, gloss: 0.5))
        c.pipes(-1, [-0.505], from: -0.55, to: 0.44, radius: 0.0060, Finish(.metal, 0x9DA09C, gloss: 0.5))
        c.pocket(c.wall(-1, -0.420, 0.130), 0.170, 0.130)
    }

    // MARK: Right

    private static func rightSideA6M5(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish) {
        // The cooling flaps of the engine: a black disc with an orange crank in the front corner.
        let flaps = c.wall(1, -0.415, -0.450, off: 0.010)
        c.turned(flaps, [(0.044, 0), (0.044, 0.016), (0.038, 0.022), (0.0001, 0.022)], sides: 34, black)
        c.strap([flaps.point(-0.010, -0.014, 0.027), flaps.point(0.030, 0.056, 0.027)], normal: flaps.out, width: 0.017, thick: 0.007, bends: false, Finish(.paint, 0xD08A20, gloss: 0.4, wear: 0.35))
        c.turned(flaps.moved(0.030, 0.056, 0.030), [(0.008, 0), (0.010, 0.006), (0.013, 0.022), (0.010, 0.038), (0.0001, 0.041)], sides: 20, .ebonite)
        c.label("カウル・フラップ\n開        閉", c.wall(1, -0.474, -0.450, off: 0.001), 0, 0, size: 0.0056)
        c.panelLamp(Float3(0.356, -0.290, -0.520), toward: Float3(-0.45, -0.28, -0.35))

        // Radio on the wall.
        let radio = c.box(c.wall(1, -0.450, -0.190, off: 0.012), 0.230, 0.150, 0.075, corner: 0.008, round: 0.003, Finish(.crackle, 0x232422, gloss: 0.20, wear: 0.40))
        c.label("三式空一號無線電話機", radio, 0, 0.062, size: 0.0054)
        c.mount(.gaugeJapan("電流計", unit: "", [(0, -60), (10, 60)], every: 1, numbers: [0, 5, 10], radius: 0.0215) { $0.rpm > 500 ? 6.4 : 0 }, on: radio, -0.076, 0.020, .japanese)
        c.knob(radio, -0.018, 0.024, radius: 0.017, at: -30, caption: "同調", capSize: 0.0044, marks: 7, .ebonite)
        c.knob(radio, 0.036, 0.024, radius: 0.014, at: 60, caption: "音量", capSize: 0.0044, marks: 5, .ebonite)
        c.knob(radio, 0.084, 0.024, radius: 0.014, at: -80, caption: "感度", capSize: 0.0044, marks: 5, .ebonite)
        c.toggles(radio, -0.076, -0.036, apart: 0.030, ["電源", "送信", "受信"], capSize: 0.0042)
        for i in 0..<3 { c.turned(radio.moved(0.026 + Float(i) * 0.027, -0.036), [(0.009, 0), (0.009, 0.008), (0.006, 0.010), (0.006, 0.020), (0.0001, 0.020)], sides: 18, .brass) }
        for i in 0..<2 { c.tube([radio.point(0.026 + Float(i) * 0.027, -0.036, 0.018), radio.point(0.030 + Float(i) * 0.027, -0.060, 0.034), radio.point(0.060 + Float(i) * 0.02, -0.120, 0.010), radio.point(0.110, -0.200, -0.030)], radius: 0.0042, bends: true, .rubber) }

        // Wheels and flaps: two levers beside the seat, so that he has to change hands.
        let top = c.console(1, inner: 0.236, outer: 0.340, top: -0.640, bottom: -0.950, from: -0.24, to: 0.24, green.dyed(0x565B3A))
        for x: Float in [-0.022, 0.024] { c.painted(top.moved(x, 0.050), CockpitBuilder.rectangle(0.009, 0.200, corner: 0.002), 0x0A0A08) }
        c.lever(top, -0.022, 0.050, length: 0.115, knob: .wheel, size: 0.021, .red) { 28 - $0.gearLever * 56 }
        c.lever(top, 0.024, 0.050, length: 0.105, knob: .flap, size: 0.013, .ebonite) { 28 - $0.flapLever * 56 }
        c.label("脚", top, -0.022, 0.168, size: 0.0085)
        c.label("下ゲ翼", top, 0.026, 0.168, size: 0.0062)
        c.label("上", top, -0.041, 0.120, size: 0.0065)
        c.label("下", top, -0.041, -0.020, size: 0.0065)
        c.label("操作後ハ中立ニ戻セ", top, 0, -0.074, size: 0.0066, ink: 0xE8A090)
        let hydraulic = c.box(top.moved(0, -0.150), 0.090, 0.110, 0.020, corner: 0.008, black)
        c.mount(.gaugeJapan("油壓", unit: "瓩/糎²", [(0, -120), (100, 120)], every: 10, numbers: [0, 50, 100]) { $0.rpm > 500 ? 62 : 0 }, on: hydraulic, 0, 0.008, .japanese)

        c.pipes(1, [-0.232, -0.246], from: -0.55, to: 0.44, radius: 0.0048, Finish(.metal, 0x9DA09C, gloss: 0.5))
        c.pipes(1, [-0.300], from: -0.32, to: 0.44, radius: 0.0060, clamps: .gunMetal, Finish(.rubber, 0x242522, gloss: 0.2, wear: 0))
        c.compassCardJapan(c.wall(1, -0.408, 0.225, off: 0.004), 0.110, 0.080)
        // The tube of the hand pump, and a bottle of oxygen.
        c.turned(Place(origin: Float3(0.352, -0.640, 0.420), right: Float3(1, 0, 0), up: Float3(0, 1, 0)), [(0.0001, -0.02), (0.030, -0.01), (0.044, 0.01), (0.044, 0.02)], sides: 20, .steel)
        c.hose([Float3(0.375, -0.560, -0.470), Float3(0.300, -0.640, -0.400), Float3(0.225, -0.660, -0.300), Float3(0.205, -0.560, -0.060), Float3(0.190, -0.430, 0.070)], Finish(.rubber, 0x574A38, gloss: 0.2, wear: 0))
    }

    // MARK: Behind the pilot

    /// No armour: the bare back of the seat, a frame of tubes against rolling over, a small pad for the head, and the loop
    /// of the homing set under the long glass.
    private static func behindA6M5(_ c: inout CockpitBuilder, _ green: Finish, _ shell: Finish) {
        let lacquer = Finish(.paint, 0x285458, gloss: 0.62, wear: 0.45)
        // Lightening holes along the top of the seat and down its sides.
        let rear = Place.behind(0, -0.790, 0.165, tilt: 13)
        for x in 0..<5 { c.painted(rear.moved((Float(x) - 2) * 0.070, 0.538), CockpitBuilder.circle(0.0135, sides: 24), 0x0B0C09) }

        let post: (Float) -> [Float3] = { side in [Float3(side * 0.190, -0.420, 0.440), Float3(side * 0.182, -0.170, 0.428), Float3(side * 0.150, 0.020, 0.400), Float3(side * 0.085, 0.112, 0.392), Float3(0, 0.122, 0.390)] }
        for side: Float in [-1, 1] {
            c.tube(post(side), radius: 0.0125, sides: 14, bends: true, green)
            c.tube([Float3(side * 0.130, 0.070, 0.398), Float3(side * 0.150, -0.165, 0.830)], radius: 0.0095, green)
        }
        c.tube([Float3(-0.152, -0.015, 0.402), Float3(0.152, -0.015, 0.402)], radius: 0.0095, green)
        c.headrest(.behind(0, -0.010, 0.352, tilt: 6), 0.135, 0.105, plate: green, pad: Finish(.leather, 0x3A2F22, gloss: 0.22, wear: 0.3))

        let deck = Place.flat(0, -0.180, 1.05)
        c.slab(deck, CockpitBuilder.softened([Float2(-0.325, 0.60), Float2(-0.285, 0.20), Float2(-0.215, -0.22), Float2(-0.090, -0.60), Float2(0.090, -0.60), Float2(0.215, -0.22), Float2(0.285, 0.20), Float2(0.325, 0.60)], radius: 0.02), height: 0.010, lacquer)
        for y: Float in [0.42, 0.16, -0.10, -0.36] { c.bar([deck.point(-0.255 - y * 0.10, y, 0.012), deck.point(0.255 + y * 0.10, y, 0.012)], width: 0.020, depth: 0.012, lacquer.dyed(0x224A4E)) }
        let loop = Float3(0, -0.020, 0.760)
        c.tube((0...28).map { loop + Float3(sin(Float($0) * .pi / 14) * 0.105, cos(Float($0) * .pi / 14) * 0.105, 0) }, radius: 0.0075, sides: 10, Finish(.paint, 0x2A2B28, gloss: 0.35, wear: 0.3))
        c.turned(.flat(0, -0.170, 0.760), [(0.040, 0), (0.040, 0.010), (0.015, 0.016), (0.015, 0.050), (0.0001, 0.050)], sides: 22, Finish(.paint, 0x2A2B28, gloss: 0.35, wear: 0.3))
        c.box(deck.moved(0.110, 0.34, 0.010), 0.120, 0.150, 0.060, corner: 0.008, round: 0.003, Finish(.paint, 0x262723, gloss: 0.3, wear: 0.4))
        c.tube([deck.point(0.110, 0.30, 0.060), deck.point(0.040, 0.20, 0.030), deck.point(0.020, 0.29, 0.020)], radius: 0.0045, bends: true, .rubber)
    }
}
