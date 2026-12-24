import Foundation
import simd

/// Shenyang J-6, the Chinese-built MiG-19S that North Vietnam flew, 1971. Places on the panel were measured on a drawing of
/// the Soviet aircraft; `mm` is from the middle of the main plate. The words are Chinese, as on what Shenyang built.
extension Cockpits {
    static func mig19(_ c: inout CockpitBuilder) {
        let green = Finish(.paint, 0x9FB0A6, gloss: 0.28, wear: 0.34)       // pale grey-green
        let black = Finish(.paint, 0x202325, gloss: 0.30, wear: 0.48), box = Finish(.paint, 0x17181A, gloss: 0.32, wear: 0.5)
        c.lamps = [Float3(-0.29, -0.19, -0.44), Float3(0.29, -0.19, -0.44), Float3(0, -0.36, -0.45)]
        roomMiG15(&c, green, floor: 0x77857C)
        windscreenMiG19(&c, green)
        hoodMiG15(&c, green, crossFrames: [])
        c.coaming(
            edge: [Float3(0, -0.152, -0.580), Float3(0.13, -0.154, -0.580), Float3(0.23, -0.166, -0.575), Float3(0.304, -0.196, -0.560)],
            front: [Float3(0, -0.190, -0.985), Float3(0.10, -0.190, -0.975), Float3(0.19, -0.194, -0.90), Float3(0.312, -0.196, -0.62)],
            roll: 0.008, drop: (0.014, 0.05), Finish(.paint, 0x1D1F20, gloss: 0.10, wear: 0.15), lip: .rubber)
        sightMiG19(&c, box)
        panelMiG19(&c, green, black, box)
        leftSideMiG19(&c, green, box)
        rightSideMiG19(&c, green, box)
        feetAndSeatMiG15(&c, green, headrest: Finish(.leather, 0x5A3B24, gloss: 0.30, wear: 0.3))
    }

    /// An oval pane of armoured glass in a ring of metal with many rivets, a teardrop on each side, and a round hoop.
    private static func windscreenMiG19(_ c: inout CockpitBuilder, _ green: Finish) {
        let front = Place.facing(0, 0.004, -0.735, tilt: -55)
        c.window(front, pane: CockpitBuilder.egg(0.372, 0.520, top: 2.0, foot: 2.15, narrow: 0.10), frame: CockpitBuilder.egg(0.488, 0.650, top: 2.1, foot: 2.4, narrow: 0.08).map { $0 + Float2(0, 0.012) },
                 swell: 0.016, depth: 0.030, rivets: 0.026, tint: 0xDDEAE3, green)
        let hoop = CockpitBuilder.arch(z: -0.500, half: 0.304, sill: -0.190, top: 0.232, square: 2.1, lean: 0.060)
        c.bar(hoop, width: 0.044, depth: 0.032, screws: 0.070, green)
        let edge = CockpitBuilder.egg(0.468, 0.630, top: 2.1, foot: 2.4, narrow: 0.08).map { front.point($0.x, $0.y + 0.012, 0.001) }
        // The skin between ring and hoop above, and below the ring down to the shelf.
        let rim = Array(edge[2...22])
        c.skin([rim, rim.indices.map { hoop[30 - $0] }], green, side: .pilot)
        let foot = Array(edge[28...44])
        c.skin([foot, foot.map { Float3($0.x * 1.03, min($0.y, -0.230), $0.z - 0.005) }], green, side: .pilot)
        for side: Float in [-1, 1] {
            func at(_ x: Float, _ y: Float, _ z: Float) -> Float3 { Float3(side * x, y, z) }
            c.sideWindow([at(0.186, -0.198, -0.930), at(0.312, -0.198, -0.495), at(0.290, -0.010, -0.470), at(0.244, 0.100, -0.458), at(0.205, 0.135, -0.470)], width: 0.024, round: 0.075, swell: 0.010, rivets: 0.032, green)
            let strip = (0...13).map { edge[(40 + $0) % 48] }
            c.skin([strip.map { at($0.x * side, $0.y, $0.z) }.map { Float3(side * abs($0.x), $0.y, $0.z) }, strip.indices.map { let t = Float($0) / 13; return at(0.212 + 0.012 * t, -0.212 + 0.350 * t, -0.915 + 0.445 * t) }], green, side: .pilot)
            c.bar([at(0.184, -0.202, -0.97), at(0.264, -0.202, -0.74), at(0.312, -0.190, -0.50)], width: 0.028, depth: 0.030, bends: true, screws: 0.05, green)
        }
    }

    /// The gyro sight ASP-5N: a low broad box with a square pad, knobs at both sides, and a wide plate of glass that opens
    /// like a fan toward its curved upper edge.
    private static func sightMiG19(_ c: inout CockpitBuilder, _ black: Finish) {
        let glass = Place.facing(0, 0.0, -0.500, tilt: -38), top: Float = -0.060, z: Float = -0.500
        let half: [Float2] = [Float2(0.062, -0.0425), Float2(0.095, 0.022), Float2(0.090, 0.034), Float2(0.066, 0.0395), Float2(0.034, 0.0420)]
        let outline = half + [Float2(0, 0.0428)] + half.reversed().map { Float2(-$0.x, $0.y) }
        c.tube((outline + [outline[0], outline[1]]).map { glass.point($0.x, $0.y, -0.002) }, radius: 0.0022, sides: 8, black)
        var sight = Gunsight(glass: glass, size: Float2(0.184, 0.084)) { CockpitBuilder.eightDiamonds($0, atRest: 40, widest: 56) }
        sight.color = 0xFFB347
        c.reflector(sight, thick: 0.003, outline: outline, frame: nil)

        let face = c.box(.facing(0, top - 0.052, z - 0.150), 0.176, 0.104, 0.190, corner: 0.014, round: 0.005, black)
        let deck = Place.flat(0, top, z - 0.034)
        c.turned(deck, [(0.046, 0), (0.046, 0.010), (0.043, 0.013), (0.038, 0.013), (0.038, 0.004)], sides: 40, black)
        c.turned(deck, [(0.038, 0.004), (0.024, 0.009), (0.0001, 0.012)], sides: 40, Finish(.paint, 0x1B2830, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        for side: Float in [-1, 1] {
            c.strap([Float3(side * 0.066, top - 0.004, z - 0.024), glass.point(side * 0.066, -0.036, -0.003), glass.point(side * 0.084, 0.0, -0.003)], normal: Float3(side, 0, 0), width: 0.012, thick: 0.004, bends: false, black)
            c.knob(.wall(-side, side * 0.088, top - 0.034, z - 0.010), 0, 0, radius: 0.015, at: side * 40, .bakelite)
            c.knob(.wall(-side, side * 0.088, top - 0.074, z - 0.014), 0, 0, radius: 0.011, at: side * -20, .bakelite)
        }
        // The square pad, and under it the window for the size of the target.
        c.box(face.moved(0, 0.014), 0.094, 0.064, 0.004, corner: 0.006, black)
        c.cushion(face.moved(0, 0.014, 0.003), 0.088, 0.058, 0.022, Finish(.leather, 0x171615, gloss: 0.25, wear: 0.1))
        c.placard(face, 0, -0.034, 0.070, 0.017) { p in
            p.fill(0x121314)
            for i in 0...12 { p.line(Float2(-0.030 + Float(i) * 0.005, -0.0075), Float2(-0.030 + Float(i) * 0.005, i % 3 == 0 ? -0.002 : -0.0045), width: 0.0005, Ink.white) }
            for (i, metres) in [7, 12, 20, 30, 45].enumerated() { p.text("\(metres)", Float2(-0.030 + Float(i) * 0.015, 0.0030), size: 0.0040, Ink.white) }
        }
        for side: Float in [-1, 1] {
            c.knob(face, side * 0.066, 0.022, radius: 0.0105, at: side * 55, .bakelite)
            c.label(side < 0 ? "陀螺 固定" : "亮度", face, side * 0.066, 0.004, size: 0.0030)
            c.lamp(face, side * 0.066, -0.014, radius: 0.0048, side < 0 ? 0x38B048 : 0xE8A020, caption: side < 0 ? "截获" : "雷达", capSize: 0.0030) { side > 0 ? $0.rpm > 1_000 : ($0.targetRange ?? .infinity) < 2_000 }
        }
    }

    private static func panelMiG19(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish, _ box: Finish) {
        let outline: [Float2] = [Float2(-0.215, -0.165), Float2(0.215, -0.165), Float2(0.305, -0.080), Float2(0.305, 0.135), Float2(0.270, 0.165), Float2(-0.270, 0.165), Float2(-0.305, 0.135), Float2(-0.305, -0.080)]
        c.slab(.facing(0, -0.350, -0.692, tilt: 6), CockpitBuilder.softened([Float2(-0.345, -0.21), Float2(0.345, -0.21), Float2(0.318, 0.10), Float2(0.285, 0.150), Float2(-0.285, 0.150), Float2(-0.318, 0.10)], radius: 0.03), height: 0.004, green.dyed(0x4C5650))
        let panel = c.plate(.facing(0, -0.338, -0.648, tilt: 6), CockpitBuilder.softened(outline, radius: 0.016), black)
        // Where the two halves of the plate meet.
        c.painted(panel, [Float2(0.0242, -0.164), Float2(0.0258, -0.164), Float2(0.0258, 0.164), Float2(0.0242, 0.164)], 0x070707)
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: panel, x / 1_000, y / 1_000, .russian) }

        mount(.attitudeRussian(radius: 0.0455, sky: 0x3E8E92, ground: 0x1D1A17, name: "地平仪", hasBall: true), -56, 2)
        mount(.airspeedSoviet([(0, 0), (200, 14), (400, 60), (600, 108), (800, 152), (1_000, 192), (1_200, 228), (1_400, 260), (1_600, 290), (2_000, 344)], numbers: [200, 400, 600, 800, 1_000, 1_200, 1_400, 1_600, 2_000], factor: 0.01, ticks: (50, 100), name: "空速", unit: "公里/小时"), -162, 0)
        mount(.altimeterSoviet(turn: 20, name: "高度", unit: "公里"), -253, 0)
        mount(.radioAltimeterSoviet(name: "无线电高度", unit: "米"), -250, 98)
        mount(.compassRussian(quarters: ["0", "9", "18", "27"]), -162, 90)
        mount(.clockRussian(), -165, -97)
        mount(.turnSlipSoviet(name: "转弯", left: "左", right: "右"), -72, -104)
        mount(.gaugeRussian("力臂", unit: "公里", [(0, -90), (15, 90)], every: 1, numbers: [0, 5, 10, 15], radius: 0.0140) { max($0.altitude / 1_000, 0) }, -40, 88)
        mount(.climbSoviet(300, every: 50, fine: 10, name: "米/秒", up: "上升", down: "下降"), 73, 15)
        mount(.tachometerSoviet(engines: 2, hasArcs: false, unit: "转/分 × 1000"), 155, 90)
        mount(.exhaustTwinSoviet(), 165, 0)
        mount(.machSoviet([(0.4, -140), (0.8, -30), (1.0, 34), (1.5, 140)], numbers: [0.4, 0.6, 0.8, 1.0, 1.2, 1.4]), 67, -98)
        mount(.gaugeSoviet("油量", unit: "升", [(0, -130), (2_100, 130)], ticks: (100, 300), numbers: [0, 300, 600, 900, 1_200, 1_500, 1_800, 2_100], redline: 550) { $0.fuelMass / 0.83 }, 158, -92)
        mount(.gaugeRussian("伏特", unit: "V", [(0, -110), (30, 110)], every: 2, numbers: [0, 10, 20, 30], radius: 0.0130) { $0.rpm > 4_000 ? 28.2 : 24 }, 216, -92)

        // Six lamps in two columns.
        let six = c.box(panel.moved(0.254, 0.008), 0.060, 0.074, 0.005, box)
        c.signal(six, -0.0140, 0.023, 0.026, 0.020, "左加力", 0x38B048) { $0.boost > 0.1 }
        c.signal(six, 0.0140, 0.023, 0.026, 0.020, "右加力", 0x38B048) { $0.boost > 0.1 }
        c.signal(six, -0.0140, 0.000, 0.026, 0.020, "滑油", 0xE8A020) { $0.oilPressure < 1.5e5 }
        c.signal(six, 0.0140, 0.000, 0.026, 0.020, "失速", 0xE8A020) { $0.isStalling }
        c.signal(six, -0.0140, -0.023, 0.026, 0.020, "剩油550", 0xD8281A, capSize: 0.0022) { $0.fuelMass / 0.83 < 550 }
        c.signal(six, 0.0140, -0.023, 0.026, 0.020, "起火", 0xD8281A) { $0.onFire }
        c.lamp(panel, 0.250, 0.110, 0xE4E0D2, caption: "信标", capSize: 0.0032) { _ in false }
        c.lamp(panel, 0.280, 0.110, 0xD8281A, caption: "液压", capSize: 0.0032) { $0.isDamaged }
        c.toggles(panel, 0.248, 0.076, apart: 0.030, ["灯光", "告警"], capSize: 0.0030)

        // The side pieces, lower and turned toward the pilot.
        let wing = CockpitBuilder.softened([Float2(-0.050, -0.180), Float2(0.050, -0.180), Float2(0.050, 0.098), Float2(-0.050, 0.098)], radius: 0.014)
        let left = c.plate(panel.moved(-0.302, -0.012, 0.004).swung(80).moved(-0.051, 0), wing, black), right = c.plate(panel.moved(0.302, -0.012, 0.004).swung(-80).moved(0.051, 0), wing, black)
        c.gearLamps(left.moved(0, 0.062), width: 0.086, swept: 0.022, box, title: "起落架")
        c.gearSlot(left.moved(0.012, -0.040), height: 0.082, box, title: "收放", stops: ["收", "中", "放"])
        c.guarded(left, -0.034, -0.030, "主轮刹车", capSize: 0.0028)
        c.mount(.breathSoviet(name: "氧气", radius: 0.0225), on: left, 0.008, -0.132, .russian)
        c.mount(.cabinSoviet(limit: 15, name: "座舱高度", unit: "公里"), on: right, 0, 0.040, .russian)
        c.mount(.gaugeRussian("氧气", unit: "公斤/厘米²", [(0, -120), (160, 120)], every: 10, numbers: [0, 50, 100, 150], radius: 0.0225) { _ in 128 }, on: right, 0, -0.048, .russian)
        c.lamp(right, -0.022, -0.110, 0xD8281A, caption: "座舱减压", capSize: 0.0030) { _ in false }
        c.knob(right, 0.020, -0.112, radius: 0.0120, at: 50, caption: "通风", capSize: 0.0032, marks: 5, .bakelite)

        // The pedestal: rounds left, hydraulics and brakes.
        let foot = c.plate(.facing(-0.018, -0.610, -0.612, tilt: 10), CockpitBuilder.rectangle(0.186, 0.200, corner: 0.026), thick: 0.012, black)
        let rounds = c.box(foot.moved(0.018, 0.058), 0.122, 0.064, 0.005, box)
        for (i, name) in ["左炮", "机身炮", "右炮"].enumerated() {
            let full = i == 1 ? 55 : 70, x = -0.038 + Float(i) * 0.038
            c.mount(.roundsTapeSoviet(name, full: full) { Double($0.rounds ?? 0) / 195 * Double(full) }, on: rounds, x, -0.006, Bezel(shape: .round, width: 0.0025, height: 0.005, screws: 0))
            c.lamp(rounds, x, 0.0235, radius: 0.0034, 0xD8281A) { ($0.rounds ?? 0) < 20 }
        }
        c.mount(.gaugeRussian("液压", unit: "公斤/厘米²", [(0, -120), (250, 120)], every: 10, numbers: [0, 50, 100, 150, 200, 250], good: 180...215, radius: 0.0215) { $0.rpm > 2_000 ? ($0.isDamaged ? 60 : 206) : 0 }, on: foot, -0.036, -0.042, .russian)
        c.mount(.gaugeRussian("刹车", unit: "公斤/厘米²", [(0, -120), (12, 120)], every: 1, numbers: [0, 4, 8, 12], radius: 0.0215) { $0.brakes * 9 }, on: foot, 0.034, -0.042, .russian)

        // On the shelf at the left: a slanting box of buttons, and beside the sight the accelerometer.
        let buttons = c.box(.facing(-0.235, -0.136, -0.600, tilt: 24, turn: 14), 0.128, 0.046, 0.030, corner: 0.006, box)
        for (i, name) in ["罗盘", "放伞", "抛伞", "炮装弹", "炮装弹"].enumerated() { c.button(buttons, -0.049 + Float(i) * 0.0245, 0.004, radius: 0.0072, caption: name, capSize: 0.0030, i == 1 || i == 2 ? .red : .bakelite) }
        let stand = Place.facing(-0.146, -0.112, -0.605, tilt: 4)
        c.turned(stand.moved(0, 0, -0.045), [(0.0001, 0), (0.026, 0), (0.030, 0.008), (0.030, 0.045)], sides: 32, box)
        c.mount(.accelerometerRussian(limit: 8), on: stand, 0, 0, Bezel(shape: .round, width: 0.004, height: 0.007, screws: 0))
        c.box(.facing(-0.146, -0.150, -0.640), 0.020, 0.030, 0.030, box)
    }

    /// Twin levers in the middle, ahead of them the switches of the engines, behind them the round oxygen regulator.
    private static func leftSideMiG19(_ c: inout CockpitBuilder, _ green: Finish, _ box: Finish) {
        c.throttleMiG(-0.470, -0.300, box, grip: .bakelite, caption: "停车   慢车   最大   加力", levers: 2, flaps: nil)
        let row = c.plate(c.wall(-1, -0.258, -0.235, off: 0.010).leaned(8), CockpitBuilder.rectangle(0.330, 0.056, corner: 0.006), thick: 0.012, box)
        c.toggles(row, -0.146, 0.005, apart: 0.0292, ["电瓶", "左发电", "右发电", "左油泵", "右油泵", "左起动", "右起动", "左加力", "右加力", "点火", "空速管"], capSize: 0.0030)
        let fire = c.plate(c.wall(-1, -0.330, -0.440, off: 0.010).leaned(6), CockpitBuilder.rectangle(0.120, 0.056, corner: 0.006), thick: 0.010, green)
        for (i, name) in ["左灭火", "右灭火"].enumerated() { c.guarded(fire, -0.042 + Float(i) * 0.026, 0.006, name, capSize: 0.0030) }
        c.lamp(fire, 0.012, 0.008, radius: 0.0055, 0xD8281A, caption: "左发", capSize: 0.0030) { $0.onFire }
        c.lamp(fire, 0.038, 0.008, radius: 0.0055, 0xD8281A, caption: "右发", capSize: 0.0030) { $0.onFire }
        let radar = c.box(c.wall(-1, -0.335, -0.110, off: 0.006), 0.110, 0.064, 0.030, box)
        c.knob(radar, -0.032, 0.006, radius: 0.0125, at: 40, caption: "雷达", capSize: 0.0034, marks: 4, .bakelite)
        c.toggles(radar, 0.002, 0.006, apart: 0.026, ["高压", "干扰"], capSize: 0.0032)
        c.lamp(radar, 0.044, 0.016, radius: 0.0048, 0x38B048) { $0.rpm > 1_000 }
        // Round and ribbed, on the wall, with its hose.
        let oxygen = c.turnedBox(c.wall(-1, -0.420, 0.060, off: 0.006), radius: 0.052, height: 0.042, box)
        c.mount(.gaugeRussian("氧气", unit: "大气压", [(0, -120), (20, 120)], every: 1, numbers: [0, 10, 20], radius: 0.022) { _ in 11 }, on: oxygen, 0, 0.004, Bezel(shape: .round, width: 0.005, height: 0.007, screws: 0))
        c.hose([Float3(-0.330, -0.475, 0.060), Float3(-0.285, -0.560, 0.040), Float3(-0.215, -0.560, 0.030), Float3(-0.180, -0.48, 0.05), Float3(-0.160, -0.40, 0.07)], Finish(.rubber, 0x4A5048, gloss: 0.2, wear: 0))

        let top = c.console(-1, inner: 0.195, outer: 0.362, top: -0.600, bottom: -0.94, from: -0.55, to: 0.30, green)
        let flaps = c.box(top.moved(0.006, 0.355).leaned(-14), 0.112, 0.076, 0.022, box)
        for (i, name) in ["收", "15°", "25°"].enumerated() {
            c.button(flaps, -0.034 + Float(i) * 0.034, 0.004, radius: 0.0100, caption: name, capSize: 0.0040, .bakelite)
            c.lamp(flaps, -0.034 + Float(i) * 0.034, 0.026, radius: 0.0032, 0x38B048) { r in [r.flaps < 0.05, r.flaps >= 0.05 && r.flaps < 0.7, r.flaps >= 0.7][i] }
        }
        c.label("襟翼", flaps, 0, -0.031, size: 0.0040)
        let radio = c.box(top.moved(0.006, 0.225).leaned(-8), 0.118, 0.128, 0.040, box)
        c.knob(radio, -0.026, 0.028, radius: 0.018, at: 70, caption: "波道", capSize: 0.0034, marks: 6, .bakelite)
        c.knob(radio, 0.032, 0.032, radius: 0.010, at: -30, caption: "音量", capSize: 0.0032, .bakelite)
        c.lamp(radio, 0.034, -0.010, radius: 0.0048, 0x38B048, caption: "收信", capSize: 0.0030) { _ in true }
        c.toggles(radio, -0.030, -0.036, apart: 0.026, ["电台", "静噪", "备用"], capSize: 0.0030)
        let fuses = c.box(top.moved(0.006, 0.070), 0.118, 0.130, 0.026, box)
        for i in 0..<12 { c.button(fuses, -0.038 + Float(i % 4) * 0.025, 0.036 - Float(i / 4) * 0.036, radius: 0.0066, collar: false, caption: ["10", "5", "20", "5", "10", "15", "5", "30", "5", "5", "10", "20"][i], capSize: 0.0028, .bakelite) }
        c.pipes(-1, [-0.204], from: -0.70, to: 0.32, radius: 0.0065, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.505, -0.519], from: -0.70, to: 0.32, radius: 0.0042, .aluminium)
        c.placard(c.wall(-1, -0.275, 0.060, off: 0.004), 0, 0, 0.100, 0.062) { p in
            p.fill(0xE6E3D6)
            p.text("使用限制", Float2(0, 0.022), size: 0.0052, 0x9A1C14)
            for (i, line) in ["M   1.35", "表速   1150 公里/小时", "襟翼 25°   450", "起落架   500", "减速伞   280"].enumerated() { p.text(line, Float2(0, 0.0115 - Float(i) * 0.0088), size: 0.0040, 0x151515) }
        }
    }

    /// Two long rows of switches over each other, the radio compass, and on the shelf four gauges with the taps of the
    /// spare air between them.
    private static func rightSideMiG19(_ c: inout CockpitBuilder, _ green: Finish, _ box: Finish) {
        let names = [["地平仪", "罗盘", "转弯", "燃油", "雷达", "高度表", "信标", "电台", "识别", "照相枪", "航行灯", "着陆灯", "座舱灯"],
                     ["左泵", "右泵", "增压", "加温", "瞄准具", "左炮", "右炮", "机身炮", "挂弹", "风挡", "通风", "尾灯", "备用"]]
        for (i, row) in names.enumerated() {
            let board = c.plate(c.wall(1, -0.258 - Float(i) * 0.070, -0.250, off: 0.010).leaned(8), CockpitBuilder.rectangle(0.420, 0.060, corner: 0.006), thick: 0.012, box)
            for (k, name) in row.enumerated() {
                let x = -0.189 + Float(k) * 0.0315
                if i == 1, (5...7).contains(k) { c.guarded(board, x, 0.007, name, capSize: 0.0030) } else { c.toggle(board, x, 0.006, name, capSize: 0.0030, isOn: c.chance() < 0.75) }
            }
        }
        c.radioCompassBox(c.wall(1, -0.335, 0.060, off: 0.008).leaned(10), box, title: "罗盘", words: ["关  罗盘  天线  环形", "音量", "调谐"])
        let top = c.console(1, inner: 0.195, outer: 0.362, top: -0.600, bottom: -0.94, from: -0.55, to: 0.30, green)
        let codes = c.box(top.moved(-0.004, 0.350).leaned(-12), 0.112, 0.086, 0.030, box)
        c.knob(codes, -0.026, 0.008, radius: 0.016, at: 120, caption: "识别", capSize: 0.0034, marks: 6, .bakelite)
        c.toggles(codes, 0.012, 0.010, apart: 0.026, ["接通", "遇险"], capSize: 0.0030)
        c.airTaps(Place(origin: top.point(-0.004, 0.160, 0.006), right: top.up, up: -top.right).leaned(-20), width: 0.240, box, taps: ["应急放起落架", "应急放襟翼"], gauges: ["起落架", "襟翼", "主气瓶", "刹车"], unit: "公斤/厘米²")
        c.lever(c.wall(1, -0.460, -0.480, off: 0.004), 0, 0, length: 0.075, along: 180, knob: .bar, size: 0.014, Finish(.paint, 0x27578E, gloss: 0.4, wear: 0.3)) { _ in 25 }
        c.label("座舱增压", c.wall(1, -0.420, -0.480, off: 0.001), 0, 0, size: 0.0044)
        let heat = c.box(top.moved(-0.004, -0.050), 0.108, 0.120, 0.026, box)
        c.knob(heat, -0.026, 0.024, radius: 0.014, at: 30, caption: "温度", capSize: 0.0034, marks: 6, .bakelite)
        c.knob(heat, 0.026, 0.024, radius: 0.014, at: -40, caption: "亮度", capSize: 0.0034, marks: 6, .bakelite)
        c.toggles(heat, -0.030, -0.030, apart: 0.030, ["自动", "热", "冷"], capSize: 0.0032)
        c.pipes(1, [-0.204], from: -0.70, to: 0.32, radius: 0.0065, Finish(.rubber, 0x222322, gloss: 0.2, wear: 0))
        c.pipes(1, [-0.505, -0.519], from: -0.70, to: 0.32, radius: 0.0055, .aluminium)
        c.tube([c.wall(1, -0.228, -0.015).origin, c.wall(1, -0.230, -0.010, off: 0.030).origin, c.wall(1, -0.230, 0.115, off: 0.030).origin, c.wall(1, -0.228, 0.120).origin], radius: 0.0065, bends: true, .red)
        c.label("抛座舱盖", c.wall(1, -0.258, 0.052, off: 0.001), 0, 0, size: 0.0050)
    }
}
