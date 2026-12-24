import simd

/// Nakajima Ki-84-I Hayate, late 1944. Armoured glass in a deep stepped frame, a broad band behind it, and a panel of three
/// rows of three under a black arch. `mm` on the panel is from the middle of its centre dial.
extension Cockpits {
    /// The tanks and how much of all the fuel each holds. The one in the leading edge is emptied first, the one in the
    /// fuselage last.
    private static let tanks: [(name: String, share: ClosedRange<Double>, litres: Double)] = [("胴", 0...0.311, 217), ("翼", 0.311...0.807, 346), ("前緣", 0.807...1, 134)]

    private static func tankInUse(_ r: PanelReadings) -> Int { r.fuel > tanks[2].share.lowerBound ? 2 : r.fuel > tanks[1].share.lowerBound ? 1 : 0 }

    static func ki84(_ c: inout CockpitBuilder) {
        let green = Finish(.paint, 0x4F5238, gloss: 0.26, wear: 0.45)
        let black = Finish(.paint, 0x1C1D1B, gloss: 0.30, wear: 0.42)
        c.lamps = [Float3(-0.27, -0.25, -0.42), Float3(0.27, -0.25, -0.42)]

        // MARK: The room
        c.walls([
            (-1.10, [(0.250, -0.21), (0.330, -0.38), (0.348, -0.58), (0.315, -0.82), (0.23, -0.98)]),
            (-0.80, [(0.316, -0.175), (0.385, -0.36), (0.402, -0.58), (0.368, -0.83), (0.27, -0.99)]),
            (-0.50, [(0.336, -0.160), (0.398, -0.35), (0.416, -0.58), (0.382, -0.83), (0.28, -0.99)]),
            (-0.20, [(0.342, -0.155), (0.402, -0.35), (0.418, -0.58), (0.382, -0.83), (0.28, -0.99)]),
            (0.12, [(0.340, -0.155), (0.396, -0.35), (0.410, -0.58), (0.374, -0.83), (0.28, -0.99)]),
            (0.46, [(0.326, -0.155), (0.374, -0.35), (0.384, -0.58), (0.346, -0.83), (0.27, -0.99)]),
        ], green, frames: green.dyed(0x474A32), stringers: [1, 3])
        c.floor(-0.975, [(-1.09, 0.33), (0.45, 0.35)], green.dyed(0x34362A))
        canopyKi84(&c, green)
        c.coaming(
            edge: [Float3(0, -0.094, -0.560), Float3(0.110, -0.096, -0.560), Float3(0.210, -0.124, -0.560), Float3(0.282, -0.190, -0.560), Float3(0.326, -0.285, -0.560), Float3(0.350, -0.400, -0.560)],
            front: [Float3(0, -0.130, -0.945), Float3(0.090, -0.130, -0.945), Float3(0.160, -0.134, -0.930), Float3(0.262, -0.152, -0.730), Float3(0.346, -0.170, -0.590), Float3(0.392, -0.390, -0.590)],
            roll: 0.0085, drop: (0.012, 0.03), Finish(.paint, 0x1B1B1B, gloss: 0.10, wear: 0.22), lip: .blackLeather)
        panelKi84(&c, green, black)
        c.type3(x: 0.006, ahead: 0.41)

        leftSideKi84(&c, green, black)
        rightSideKi84(&c, green, black)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -0.955, -0.28), hand: Float3(0, -0.455, -0.335), .plain, tube: .gunMetal)
        c.rudderBarJapan(z: -0.920, toeBrakes: true)
        let shell = green.dyed(0x5A5E44)
        c.seat(y: -0.800, z: 0.165, width: 0.42, depth: 0.39, back: 0.56, lean: 13, shell, cushion: Finish(.cloth, 0x625A3C, gloss: 0.05, wear: 0), belts: Finish(.cloth, 0x8B8058, gloss: 0.05, wear: 0))
        c.lever(Place.wall(-1, -0.232, -0.700, 0.020), 0, 0, length: 0.090, along: 0, knob: .barrel, size: 0.010, .ebonite) { _ in 24 }
        behindKi84(&c, green, black)
    }

    // MARK: Glass

    private static func canopyKi84(_ c: inout CockpitBuilder, _ green: Finish) {
        let frame = green.dyed(0x3A3D2B), rubber = Finish(.rubber, 0x181916, gloss: 0.2, wear: 0)
        let base = Float3(0.158, -0.128, -0.955), top = Float3(0.146, 0.158, -0.605), sill = Float3(0.334, -0.158, -0.580)
        let mirror = Float3(-1, 1, 1)
        // Sixty-five millimetres of glass: a second frame, set back and smaller, holds its inner face.
        let inward = simd_normalize(Float3(0, -(top.z - base.z), top.y - base.y)) * 0.050
        let near = base * Float3(0.89, 1, 1) + Float3(0, 0.014, 0.017) + inward, far = top * Float3(0.89, 1, 1) - Float3(0, 0.014, 0.017) + inward
        c.pane([base * mirror, base, top, top * mirror], tint: 0xEDF4EF)
        c.bar([base * mirror, base], width: 0.030, depth: 0.030, frame)
        c.bar([top * mirror, top], width: 0.030, depth: 0.030, frame)
        c.bar([near * mirror, near], width: 0.014, depth: 0.018, rubber)
        c.bar([far * mirror, far], width: 0.014, depth: 0.018, frame)
        for side: Float in [-1, 1] {
            func at(_ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
            let outside: Float3 = Float3(side * 0.006, 0, 0)
            c.solid.flat([at(base), at(near), at(far), at(top)], normal: Float3(-side, 0, 0), rubber, part: c.part)
            c.bar([at(base) + outside, at(top) + outside], width: 0.036, depth: 0.034, screws: 0.040, frame)
            c.bar([at(near), at(far)], width: 0.016, depth: 0.020, screws: 0.055, frame)
            c.pane([base, sill, Float3(0.318, 0.010, -0.580), Float3(0.276, 0.110, -0.580), Float3(0.215, 0.152, -0.582), top].map { at($0 + Float3(0.010, 0.004, -0.004)) })
            c.bar([at(base), at(Float3(0.262, -0.146, -0.745)), at(sill)], width: 0.030, depth: 0.030, bends: true, screws: 0.05, frame)
        }
        // The broad band, then the hood with a single hoop, and a deep strip of metal along its foot.
        c.bar(CockpitBuilder.arch(z: -0.555, half: 0.337, sill: -0.190, top: 0.172, square: 2.7), width: 0.080, depth: 0.014, screws: 0.080, frame)
        func hoop(_ z: Float, _ half: Float, _ top: Float) -> [Float3] { CockpitBuilder.arch(z: z, half: half, sill: -0.152, top: top, square: 2.55, points: 28) }
        let hood = [hoop(-0.495, 0.340, 0.182), hoop(-0.26, 0.344, 0.200), hoop(-0.02, 0.344, 0.206), hoop(0.190, 0.342, 0.204), hoop(0.500, 0.332, 0.188)]
        let stay = [hoop(0.530, 0.322, 0.180), hoop(0.80, 0.296, 0.140), hoop(1.10, 0.246, 0.072), hoop(1.40, 0.165, -0.030), hoop(1.58, 0.080, -0.110)]
        for group in [hood, stay] { c.dome(group.map { row in row.map { $0 * Float3(1.015, 1.015, 1) } }) }
        for (row, width) in [(hood[0], Float(0.026)), (hood[3], 0.024), (hood[4], 0.030), (stay[0], 0.030), (stay[4], 0.024)] { c.bar(row, width: width, depth: 0.015, screws: 0.15, frame) }
        c.bar(stay.map { $0[14] }, width: 0.026, depth: 0.014, screws: 0.18, frame)
        for side: Float in [-1, 1] {
            c.bar([Float3(side * 0.337, -0.150, -0.585)] + hood.map { Float3($0[0].x * -side, -0.150, $0[0].z) }, width: 0.052, depth: 0.022, screws: 0.12, frame)
            c.bar([Float3(side * 0.331, -0.154, 0.485)] + stay.map { Float3($0[0].x * -side, -0.154, $0[0].z) }, width: 0.036, depth: 0.024, screws: 0.16, frame)
            c.tube(hood.map { Float3($0[0].x * -side * 0.955, -0.190, $0[0].z) }, radius: 0.0055, .steel)
        }
    }

    // MARK: Panel

    private static func panelKi84(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish) {
        let at = Place.facing(0, -0.366, -0.655, tilt: 1)
        c.slab(at.moved(0, 0, -0.065), CockpitBuilder.softened([Float2(-0.38, -0.50), Float2(0.38, -0.50), Float2(0.38, 0.02), Float2(0.21, 0.215), Float2(-0.21, 0.215), Float2(-0.38, 0.02)], radius: 0.02), height: 0.004, black.dyed(0x20221B))
        // The arch over the panel: a small gauge, and the levers that charge the guns.
        let arch = c.plate(at.moved(0, 0.203, -0.004), CockpitBuilder.softened([Float2(-0.262, -0.055), Float2(0.262, -0.055), Float2(0.215, 0.028), Float2(0.120, 0.066), Float2(-0.120, 0.066), Float2(-0.215, 0.028)], radius: 0.03), screws: 0.09, black)
        c.mount(.gaugeJapan("真空計", unit: "糎", [(0, -120), (20, 120)], every: 1, numbers: [0, 10, 20], good: 9...13, radius: 0.0175) { $0.rpm > 500 ? 11 : 0 }, on: arch, 0.106, 0.012, .japanese)
        for (i, name) in ["胴體砲", "翼砲"].enumerated() {
            let x = -0.128 + Float(i) * 0.046
            c.painted(arch.moved(x, 0.006), CockpitBuilder.rectangle(0.006, 0.040, corner: 0.002), 0x050505)
            c.lever(arch, x, 0.006, length: 0.026, knob: .ball, size: 0.0075, .ebonite) { _ in 26 }
            c.label(name, arch, x, -0.026, size: 0.0044)
        }
        c.label("裝塡", arch, -0.105, 0.036, size: 0.0046)
        c.lamp(arch, 0.168, 0.004, radius: 0.0055, 0xD8281A, caption: "過給警報", capSize: 0.0036) { $0.boost > 0.02 }

        // Wings of the panel, lower and a little farther ahead.
        let left = c.plate(at.moved(-0.281, -0.045, -0.012), CockpitBuilder.rectangle(0.150, 0.215, corner: 0.022), screws: 0.10, green)
        let right = c.plate(at.moved(0.281, -0.045, -0.012), CockpitBuilder.rectangle(0.150, 0.215, corner: 0.022), screws: 0.10, green)
        // The middle: a riveted plate of its own.
        let middle = c.plate(at.moved(0, 0.002), CockpitBuilder.softened([Float2(-0.190, -0.148), Float2(0.190, -0.148), Float2(0.190, 0.115), Float2(0.150, 0.158), Float2(-0.150, 0.158), Float2(-0.190, 0.115)], radius: 0.016), screws: 0, green)
        for (a, b) in [(Float2(-0.182, -0.140), Float2(0.182, -0.140)), (Float2(-0.182, -0.140), Float2(-0.182, 0.110)), (Float2(0.182, -0.140), Float2(0.182, 0.110)), (Float2(-0.145, 0.150), Float2(0.145, 0.150))] {
            c.rivets(middle.point(a.x, a.y), middle.point(b.x, b.y), normal: middle.out, every: 0.030, green)
        }
        func mount(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: middle, x / 1_000, y / 1_000 - 0.002, .japanese) }
        mount(.airspeedArmyJapan(), -122, 97)
        mount(.horizonJapan(radius: 0.0420), 0, 103)
        mount(.altimeterJapan(turn: 10, zero: 0), 122, 97)
        mount(.compassJapan(radius: 0.037, type: "九八式"), -122, 0)
        mount(.turnJapan(), 0, 0)
        mount(.climbJapan(), 122, 0)
        mount(.tachometerJapan([(5, -140), (35, 140)], numbers: [5, 10, 15, 20, 25, 30, 35], limit: 30), -122, -98)
        mount(.boostJapan(rated: 25, most: 45), -20, -93)
        mount(.clockJapan(radius: 0.0265), 60, -90)
        mount(.gaugeJapan("電壓計", unit: "ボルト", [(0, -120), (40, 120)], every: 2, numbers: [0, 10, 20, 30, 40], good: 24...29) { $0.rpm > 500 ? 27 : 24 }, 132, -96)

        c.mount(.gaugeJapan("油壓計", unit: "瓩/糎²", [(0, -120), (120, 120)], every: 10, numbers: [0, 40, 80, 120], good: 60...80) { $0.rpm > 500 ? 70 : 0 }, on: left, -0.026, 0.062, .japanese)
        c.label("作動油", left, -0.026, 0.028, size: 0.0044)
        c.lever(left.moved(0.042, 0.062), 0, 0, length: 0.024, knob: .barrel, size: 0.0065, .red) { _ in -20 }
        c.label("非常\n增速", left, 0.042, 0.040, size: 0.0046, ink: 0xE8A090)
        // Ignition.
        let magneto = left.moved(-0.022, -0.036)
        c.turned(magneto, [(0.023, 0), (0.023, 0.009), (0.019, 0.013), (0.0001, 0.013)], sides: 32, .ebonite)
        c.box(magneto.moved(0, 0, 0.013).turned(60).moved(0, 0.005), 0.010, 0.038, 0.011, corner: 0.005, round: 0.003, .ebonite)
        for (a, name) in [(Float(-60), "斷"), (-20, "左"), (20, "右"), (60, "兩")] {
            let spot = Painter.onDial(0.0300, a)
            c.label(name, left, -0.022 + spot.x, -0.036 + spot.y, size: 0.0048)
        }
        c.label("點火開閉器", left, -0.022, -0.069, size: 0.0044)
        for (i, name) in ["前", "後"].enumerated() { c.button(left, 0.042, -0.022 - Float(i) * 0.030, radius: 0.0075, caption: name, capSize: 0.0044, .ebonite) }

        c.mount(.compassJapan(radius: 0.0250, type: "豫備"), on: right, -0.026, 0.062, .japanese)
        c.toggles(right, -0.044, 0.004, apart: 0.029, ["照準器", "計器燈", "航空燈", "着陸燈"], capSize: 0.0038)
        c.toggles(right, -0.044, -0.044, apart: 0.029, ["ピトー", "無線", "發電機", "蓄電池"], capSize: 0.0038)
        c.label("電路開閉器", right, 0, -0.080, size: 0.0046)
        c.knob(right, 0.042, 0.064, radius: 0.012, at: 40, caption: "調光", capSize: 0.0040, marks: 7, .ebonite)

        // The strip below with the gauges of the engine.
        let strip = c.plate(at.moved(-0.026, -0.194, -0.006), CockpitBuilder.rectangle(0.540, 0.076, corner: 0.010), screws: 0.09, green.dyed(0x474A32))
        func low(_ dial: Dial, _ x: Float) { c.mount(dial, on: strip, x / 1_000 + 0.026, 0, .japanese) }
        c.gearLampsJapan(strip.moved(-0.236, 0), hasMiddle: false, black)
        low(.gaugeJapan("筒溫計", unit: "×100度", [(0, -120), (350, 120)], every: 25, numbers: [0, 100, 200, 300], factor: 0.01, limit: 260, radius: 0.0245) { $0.cylinderHeat }, -197)
        low(.gaugeJapan("排氣溫度", unit: "×100度", [(500, -120), (900, 120)], every: 20, numbers: [500, 600, 700, 800, 900], factor: 0.01, limit: 750, radius: 0.0245) { $0.exhaustHeat }, -134)
        low(.gaugeJapan("油溫計", unit: "度", [(0, -120), (120, 120)], every: 10, numbers: [0, 40, 80, 120], limit: 90, radius: 0.0245) { $0.oilHeat }, -71)
        low(.gaugeJapan("油壓計", unit: "瓩/糎²", [(0, -120), (10, 120)], every: 1, numbers: [0, 5, 10], good: 4...7, radius: 0.0245) { $0.oilPressure / 98_066 }, -8)
        low(.gaugeJapan("燃壓計", unit: "瓩/糎²", [(0, -120), (0.6, 120)], every: 0.05, numbers: [0, 0.2, 0.4, 0.6], digits: 1, good: 0.25...0.35, radius: 0.0245) { $0.oilPressure > 1e5 ? 0.3 : 0 }, 55)
        low(.gaugeJapan("水噴射壓", unit: "瓩/糎²", [(0, -120), (1, 120)], every: 0.1, numbers: [0, 0.5, 1], digits: 1, radius: 0.0245) { $0.boost * 0.6 }, 118)
        c.mount(.fuelJapan(most: 350) { let tank = tanks[tankInUse($0)]; return (tank.share, tank.litres) }, on: strip, 0.216, -0.004, .japanese)
        // Its selector turns with the tank in use.
        let chooser = c.box(at.moved(0.300, -0.216, -0.004), 0.072, 0.072, 0.008, corner: 0.012, black)
        c.moving(.turn(chooser.origin, chooser.out) { 50 - Double(tankInUse($0)) * 50 }) { $0.knob(chooser, 0, -0.004, radius: 0.013, .ebonite) }
        for (i, tank) in tanks.enumerated() {
            let spot = Painter.onDial(0.0245, Float(i) * 50 - 50)
            c.label(tank.name, chooser, spot.x, spot.y - 0.004, size: 0.0050)
        }
        c.label("燃料計切換", chooser, 0, -0.027, size: 0.0040)
        for (x, end) in [(Float(-0.12), Float(-0.20)), (-0.105, -0.17), (0.050, 0.11), (0.065, 0.13)] {
            c.tube([at.point(x, -0.20, -0.040), at.point(x, -0.27, -0.046), at.point(end, -0.36, -0.044), at.point(end, -0.49, -0.044)], radius: 0.0048, bends: true, Finish(.rubber, 0x2A2B28, gloss: 0.2, wear: 0))
        }
    }

    // MARK: Left

    private static func leftSideKi84(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish) {
        let quadrant = c.wall(-1, -0.420, -0.330, off: 0.004)
        c.quadrant(quadrant, width: 0.180, height: 0.130, green.dyed(0x444731), sweep: 64, [
            (.disc, 0.012, 0.092, .ebonite, "", { _ in 0.30 }),
            (.ball, 0.010, 0.100, .ebonite, "", { _ in 0.72 }),
            (.ball, 0.010, 0.106, Finish(.paint, 0x8E1F16, gloss: 0.4, wear: 0.2), "", { _ in 0.70 }),
            (.disc, 0.016, 0.120, .ebonite, "", { $0.throttleLever * 0.35 + 0.55 }),
            (.barrel, 0.018, 0.148, .ebonite, "", { $0.throttleLever }),
        ])
        let face = quadrant.moved(0, 0, 0.1326)
        c.label("過給 混合 混合 回轉 絞弁", face, 0, 0.014, size: 0.0056)
        c.label("開                閉", face, 0, -0.010, size: 0.0056)
        // The gun button sits on the end of the throttle, where the thumb is; its cable runs down to the wall.
        c.tube([face.point(-0.060, -0.050, 0), face.point(-0.090, -0.080, -0.020), face.point(-0.130, -0.090, -0.100)], radius: 0.0040, bends: true, .rubber)

        // Trim wheel of the elevator with its scale.
        c.wheel(.wall(-1, -0.300, -0.610, -0.180), 0, 0, radius: 0.078, .ebonite, spokes: 5, degrees: { $0.stick.y * 20 })
        let scale = c.box(c.wall(-1, -0.520, -0.180, off: 0.006), 0.130, 0.030, 0.008, corner: 0.004, black)
        for i in -3...3 { c.label("\(abs(i))", scale, Float(i) * 0.018, -0.006, size: 0.0042) }
        c.label("下ゲ       昇降舵修正       上ゲ", scale, 0, 0.0075, size: 0.0040)
        c.moving(.slide(-scale.right) { $0.stick.y * 0.030 }) { $0.box(scale.moved(0.004, 0.0005), 0.003, 0.010, 0.003, corner: 0.001, .red) }

        // On the floor: wheels, with a guard over the lever, and flaps.
        let floor = c.console(-1, inner: 0.236, outer: 0.360, top: -0.740, bottom: -0.975, from: -0.36, to: 0.12, green.dyed(0x474A32))
        for x: Float in [-0.026, 0.026] { c.painted(floor.moved(x, 0.060), CockpitBuilder.rectangle(0.009, 0.210, corner: 0.002), 0x0A0A08) }
        c.lever(floor, -0.026, 0.060, length: 0.120, knob: .wheel, size: 0.021, .red) { 28 - $0.gearLever * 56 }
        c.lever(floor, 0.026, 0.060, length: 0.110, knob: .flap, size: 0.013, .ebonite) { $0.flapLever * 56 - 28 }
        let guarding = floor.moved(-0.026, -0.055, 0.012)
        c.strap([guarding.point(-0.016, 0, -0.010), guarding.point(-0.016, 0, 0.024), guarding.point(0.016, 0, 0.024), guarding.point(0.016, 0, -0.010)], normal: guarding.up, width: 0.014, thick: 0.003, bends: false, Finish(.paint, 0xC79A1E, gloss: 0.35, wear: 0.35))
        c.label("脚", floor, -0.026, 0.182, size: 0.0085)
        c.label("下ゲ翼", floor, 0.028, 0.182, size: 0.0062)
        c.label("上", floor, -0.046, 0.130, size: 0.0065)
        c.label("下", floor, -0.046, -0.010, size: 0.0065)
        c.label("下", floor, 0.046, 0.130, size: 0.0065)
        c.label("上", floor, 0.046, -0.010, size: 0.0065)
        c.lever(floor, 0.036, 0.215, length: 0.085, knob: .ball, size: 0.012, green.dyed(0x9A9D8A)) { _ in -22 }
        c.label("油壓", floor, 0.012, 0.212, size: 0.0060)
        c.handle(floor, -0.036, 0.214, width: 0.036, length: 0.050, .red)
        c.label("脚非常", floor, -0.036, -0.092, size: 0.0056, ink: 0xE8A090)

        // Lock of the tail wheel, cold air, lamp, cables, pocket.
        c.lever(c.wall(-1, -0.560, 0.170, off: 0.008), 0, 0, length: 0.080, along: 0, knob: .ball, size: 0.012, .ebonite) { _ in 26 }
        c.label("尾輪固定", c.wall(-1, -0.520, 0.170, off: 0.001), 0, 0, size: 0.0060)
        c.handle(c.wall(-1, -0.235, -0.470, off: 0.006), 0, 0, width: 0.034, length: 0.032, .ebonite)
        c.label("冷氣", c.wall(-1, -0.262, -0.470, off: 0.001), 0, 0, size: 0.0056)
        c.panelLamp(Float3(-0.352, -0.300, -0.480), toward: Float3(0.45, -0.28, -0.40))
        c.placard(c.wall(-1, -0.320, -0.100, off: 0.014), 0, 0, 0.130, 0.080) { p in
            p.fill(0x1B1C1A)
            p.text("制限速度", Float2(0, 0.029), size: 0.0058, 0xE0574A)
            for (i, row) in ["急降下       八〇〇粁/時", "脚下ゲ       二五〇粁/時", "下ゲ翼       二〇〇粁/時"].enumerated() { p.text(row, Float2(0, 0.011 - Float(i) * 0.0155), size: 0.0054, 0xE8E8E0) }
        }
        c.pipes(-1, [-0.222, -0.236], from: -0.55, to: 0.44, radius: 0.0048, Finish(.metal, 0x9DA09C, gloss: 0.5))
        c.pipes(-1, [-0.480], from: -0.20, to: 0.44, radius: 0.0058, clamps: .gunMetal, Finish(.rubber, 0x242522, gloss: 0.2, wear: 0))
        c.pocket(c.wall(-1, -0.400, 0.090), 0.180, 0.135)
    }

    // MARK: Right

    private static func rightSideKi84(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish) {
        // Cooling flaps and oil cooler on the upper wall.
        let cooling = c.wall(1, -0.385, -0.360, off: 0.010)
        c.quadrant(cooling, width: 0.150, height: 0.105, green.dyed(0x444731), sweep: 60, [
            (.flap, 0.011, 0.092, .ebonite, "", { $0.rpm > 500 ? 0.35 : 0.9 }),
            (.disc, 0.013, 0.100, Finish(.paint, 0xC79A1E, gloss: 0.4, wear: 0.25), "", { _ in 0.45 }),
        ])
        c.label("氣筒冷却   油冷却", cooling.moved(0, 0, 0.0636), 0, 0.008, size: 0.0056)
        c.label("閉            開", cooling.moved(0, 0, 0.0636), 0, -0.012, size: 0.0056)
        c.panelLamp(Float3(0.352, -0.300, -0.500), toward: Float3(-0.45, -0.28, -0.35))

        // Radio.
        let radio = c.box(c.wall(1, -0.420, -0.130, off: 0.012), 0.200, 0.150, 0.062, corner: 0.008, round: 0.003, Finish(.crackle, 0x2B2C28, gloss: 0.20, wear: 0.42))
        c.label("九九式飛三號無線機", radio, 0, 0.062, size: 0.0054)
        c.mount(.gaugeJapan("電流計", unit: "", [(0, -60), (10, 60)], every: 1, numbers: [0, 5, 10], radius: 0.0215) { $0.rpm > 500 ? 5.8 : 0 }, on: radio, -0.062, 0.020, .japanese)
        c.knob(radio, 0.000, 0.022, radius: 0.017, at: 25, caption: "同調", capSize: 0.0044, marks: 7, .ebonite)
        c.knob(radio, 0.056, 0.022, radius: 0.014, at: -50, caption: "音量", capSize: 0.0044, marks: 5, .ebonite)
        for (i, name) in ["一", "二", "三", "斷"].enumerated() { c.button(radio, -0.066 + Float(i) * 0.028, -0.034, radius: 0.0080, caption: name, capSize: 0.0050, i == 3 ? .red : .ebonite) }
        c.turned(radio.moved(0.062, -0.036), [(0.010, 0), (0.010, 0.008), (0.007, 0.010), (0.007, 0.022), (0.0001, 0.022)], sides: 18, .brass)
        c.tube([radio.point(0.062, -0.036, 0.020), radio.point(0.066, -0.062, 0.036), radio.point(0.085, -0.120, 0.010), radio.point(0.110, -0.190, -0.030)], radius: 0.0044, bends: true, .rubber)

        // Circuit breakers and the switches of the starter, below the panel.
        let top = c.console(1, inner: 0.236, outer: 0.392, top: -0.590, bottom: -0.975, from: -0.52, to: -0.22, green)
        let breakers = c.box(top.moved(0, 0.030), 0.140, 0.210, 0.018, corner: 0.006, black)
        for row in 0..<3 {
            for i in 0..<4 {
                let x = -0.048 + Float(i) * 0.032, y = 0.076 - Float(row) * 0.040
                c.button(breakers, x, y, radius: 0.0072, i == 3 && row == 0 ? .red : Finish(.paint, 0xC9C6BA, gloss: 0.4, wear: 0.05))
                c.label([["照準", "機銃", "砲", "爆彈"], ["無線", "燈火", "計器", "暖房"], ["燃壓", "水", "尾輪", "豫備"]][row][i], breakers, x, y - 0.0165, size: 0.0046)
            }
        }
        c.label("遮斷器", breakers, 0, 0.096, size: 0.0048)
        c.guarded(breakers, -0.040, -0.062, "始動", capSize: 0.0050)
        c.toggles(breakers, 0.004, -0.060, apart: 0.032, ["昇壓", "加熱"], capSize: 0.0046)

        // Fuel cocks and primer on the floor, the hand pump beside the seat.
        let low = c.console(1, inner: 0.236, outer: 0.360, top: -0.745, bottom: -0.975, from: -0.215, to: 0.16, green.dyed(0x474A32))
        for (i, name) in ["胴體", "主翼"].enumerated() {
            let y = 0.140 - Float(i) * 0.078
            c.turned(low.moved(-0.018, y), [(0.026, 0), (0.026, 0.004), (0.012, 0.007), (0.012, 0.014), (0.0001, 0.014)], sides: 26, black)
            c.box(low.moved(-0.018, y, 0.014).turned(i == 0 ? 0 : 90).moved(0, 0.008), 0.012, 0.046, 0.011, corner: 0.005, round: 0.003, Finish(.paint, 0xB01E1E, gloss: 0.4, wear: 0.25))
            c.label(name, low, 0.034, y, size: 0.0062)
        }
        c.label("燃料弁", low, -0.018, 0.176, size: 0.0056)
        c.turned(low.moved(0.032, 0.020), [(0.015, 0), (0.015, 0.004), (0.007, 0.008), (0.007, 0.036), (0.016, 0.040), (0.019, 0.048), (0.015, 0.056), (0.0001, 0.058)], sides: 24, .brass)
        c.label("注射", low, 0.032, -0.008, size: 0.0056)
        c.turned(low.moved(-0.010, -0.080), [(0.026, 0), (0.026, 0.030), (0.020, 0.036), (0.0001, 0.036)], sides: 26, .gunMetal)
        c.lever(low.moved(-0.010, -0.080, 0.020), 0, 0, length: 0.190, knob: .barrel, size: 0.014, .ebonite) { _ in -24 }
        c.label("手動ポンプ", low, 0.004, -0.130, size: 0.0060)

        c.pipes(1, [-0.222, -0.236], from: -0.55, to: 0.44, radius: 0.0048, Finish(.metal, 0x9DA09C, gloss: 0.5))
        c.pipes(1, [-0.560], from: -0.18, to: 0.44, radius: 0.0058, Finish(.metal, 0x9DA09C, gloss: 0.5))
        c.compassCardJapan(c.wall(1, -0.320, 0.225, off: 0.014), 0.110, 0.080)
        // Crank of the hood on the rail.
        let crank = c.wall(1, -0.285, 0.050, off: 0.008)
        c.turned(crank, [(0.026, 0), (0.026, 0.012), (0.020, 0.017), (0.0001, 0.017)], sides: 24, green)
        c.strap([crank.point(0, 0, 0.021), crank.point(-0.052, 0.018, 0.021)], normal: crank.out, width: 0.014, thick: 0.005, bends: false, .steel)
        c.turned(crank.moved(-0.052, 0.018, 0.021), [(0.007, 0), (0.009, 0.005), (0.0115, 0.018), (0.009, 0.034), (0.0001, 0.037)], sides: 20, .ebonite)
    }

    // MARK: Behind the pilot

    private static func behindKi84(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish) {
        let armour = green.dyed(0x43462F)
        // Thirteen millimetres of steel, shaped like head and shoulders.
        let plate = Place.behind(0, -0.170, 0.345, tilt: 7)
        c.slab(plate, CockpitBuilder.softened([Float2(-0.255, -0.42), Float2(0.255, -0.42), Float2(0.255, -0.090), Float2(0.200, 0.030), Float2(0.125, 0.100), Float2(0.115, 0.255), Float2(0.070, 0.305), Float2(-0.070, 0.305), Float2(-0.115, 0.255), Float2(-0.125, 0.100), Float2(-0.200, 0.030), Float2(-0.255, -0.090)], radius: 0.04), height: 0.013, round: 0.003, armour)
        c.screws(plate.moved(0, 0, 0.013), [(-0.215, -0.095), (0.215, -0.095)], size: 0.014)
        c.headrest(plate.moved(0, 0.155, 0.032), 0.170, 0.235, plate: armour, pad: Finish(.leather, 0x241F1A, gloss: 0.24, wear: 0.25))
        for side: Float in [-1, 1] {
            c.tube([plate.point(side * 0.085, 0.225, -0.006), Float3(side * 0.150, -0.150, 0.800)], radius: 0.0110, green)
            c.tube([plate.point(side * 0.200, 0.000, -0.006), Float3(side * 0.250, -0.150, 0.560)], radius: 0.0095, green)
        }
        let deck = Place.flat(0, -0.168, 1.03)
        c.slab(deck, CockpitBuilder.softened([Float2(-0.320, 0.58), Float2(-0.300, 0.25), Float2(-0.235, -0.08), Float2(-0.070, -0.56), Float2(0.070, -0.56), Float2(0.235, -0.08), Float2(0.300, 0.25), Float2(0.320, 0.58)], radius: 0.02), height: 0.010, green)
        for y: Float in [0.42, 0.18, -0.06, -0.30] { c.bar([deck.point(-0.225 - y * 0.14, y, 0.012), deck.point(0.225 + y * 0.14, y, 0.012)], width: 0.022, depth: 0.012, green.dyed(0x474A32)) }
        c.box(deck.moved(-0.080, 0.05, 0.010), 0.170, 0.170, 0.075, corner: 0.010, round: 0.004, black)
        c.box(deck.moved(0.115, 0.06, 0.010), 0.120, 0.140, 0.050, corner: 0.010, round: 0.004, black)
        c.tube([deck.point(-0.080, -0.02, 0.070), deck.point(0.020, -0.08, 0.040), deck.point(0.100, 0.00, 0.045)], radius: 0.0050, bends: true, .rubber)
        let hatch = c.plate(deck.moved(0, 0.30, 0.010), CockpitBuilder.rectangle(0.30, 0.17, corner: 0.03), thick: 0.004, screws: 0.055, green)
        c.label("無線機", hatch, 0, 0, size: 0.0110, turned: 180)
    }
}
