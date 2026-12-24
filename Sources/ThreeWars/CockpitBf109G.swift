import simd

/// Messerschmitt Bf 109 G-6, early 1944, with the framed hood that swings to the right. Everything inside is black-grey,
/// RLM 66. `mm` on the panel is from its middle line, halfway between the two rows of large dials.
extension Cockpits {
    private static let copper = Finish(.paint, 0x9A5F3C, gloss: 0.62, wear: 0.25)

    static func bf109g(_ c: inout CockpitBuilder) {
        let grey = Finish(.paint, 0x494D51, gloss: 0.24, wear: 0.46)
        let dark = Finish(.paint, 0x232527, gloss: 0.30, wear: 0.50)
        c.lamps = [Float3(-0.26, -0.17, -0.42), Float3(0.26, -0.17, -0.42)]

        // MARK: The room, narrow, with the feet almost as high as the seat
        c.walls([
            (-1.08, [(0.225, -0.24), (0.285, -0.37), (0.300, -0.54), (0.27, -0.76), (0.20, -0.92)]),
            (-0.80, [(0.262, -0.20), (0.330, -0.35), (0.347, -0.54), (0.31, -0.77), (0.23, -0.93)]),
            (-0.52, [(0.288, -0.185), (0.337, -0.34), (0.352, -0.54), (0.32, -0.77), (0.24, -0.93)]),
            (-0.24, [(0.290, -0.18), (0.330, -0.34), (0.342, -0.54), (0.32, -0.77), (0.24, -0.93)]),
            (0.08, [(0.284, -0.18), (0.322, -0.34), (0.334, -0.54), (0.31, -0.77), (0.24, -0.93)]),
            (0.42, [(0.270, -0.18), (0.308, -0.34), (0.318, -0.54), (0.30, -0.77), (0.23, -0.93)]),
        ], grey, frames: grey.dyed(0x42464A), stringers: [2])
        c.floor(-0.92, [(-1.07, 0.29), (0.41, 0.31)], grey.dyed(0x2B2D30))
        windscreenBf109(&c, grey)
        hoodBf109(&c, grey)
        c.coaming(
            edge: [Float3(0, -0.121, -0.558), Float3(0.10, -0.125, -0.558), Float3(0.180, -0.152, -0.558), Float3(0.252, -0.208, -0.555), Float3(0.305, -0.300, -0.545)],
            front: [Float3(0, -0.150, -0.815), Float3(0.10, -0.150, -0.815), Float3(0.185, -0.155, -0.800), Float3(0.245, -0.170, -0.690), Float3(0.292, -0.190, -0.560)],
            roll: 0.008, drop: (0.02, 0.02), crown: 0, Finish(.crackle, 0x232526, gloss: 0.10, wear: 0.15), lip: Finish(.rubber, 0x222325, gloss: 0.2, wear: 0))
        panelBf109(&c, grey, dark)
        c.revi16(x: 0.006, ahead: 0.42, body: 0.090, dark.dyed(0x2A2C2F))
        // The arm on which the sight swings aside, to the right.
        c.tube([Float3(0.052, -0.128, -0.462), Float3(0.088, -0.130, -0.475), Float3(0.096, -0.150, -0.545)], radius: 0.0085, bends: true, .gunMetal)
        c.turned(.flat(0.088, -0.142, -0.478), [(0.013, 0), (0.013, 0.020), (0.010, 0.024), (0.0001, 0.025)], sides: 20, dark)

        leftSideBf109(&c, grey, dark)
        rightSideBf109(&c, grey, dark)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -0.89, -0.27), hand: Float3(0, -0.500, -0.345), .german, tube: grey)
        c.pedals(y: -0.74, z: -0.96, apart: 0.155)
        c.seat(y: -0.770, z: 0.150, width: 0.40, depth: 0.38, back: 0.52, lean: 17, grey.dyed(0x34373A), cushion: Finish(.leather, 0x3B3128, gloss: 0.2, wear: 0.3), belts: Finish(.cloth, 0x86806C, gloss: 0.05, wear: 0))
        behindBf109(&c, grey, dark)
    }

    // MARK: Flat glass in thick bars

    /// Armoured glass between two heavy posts, a flat pane at each side, and the hoop with a flat top.
    private static func windscreenBf109(_ c: inout CockpitBuilder, _ grey: Finish) {
        let rubber = Finish(.rubber, 0x1A1B1C, gloss: 0.2, wear: 0)
        let base = Float3(0.190, -0.158, -0.812), top = Float3(0.158, 0.160, -0.482), sill = Float3(0.288, -0.184, -0.475)
        c.pane([base * Float3(-1, 1, 1), base, top, top * Float3(-1, 1, 1)], tint: 0xEEF4F0)
        c.bar([base * Float3(-1, 1, 1), base], width: 0.024, depth: 0.03, screws: 0.07, grey)
        c.bar([top * Float3(-1, 1, 1), top], width: 0.022, depth: 0.04, grey)
        for side: Float in [-1, 1] {
            func at(_ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
            c.pane([base, sill, Float3(0.230, 0.118, -0.462), top].map { at($0 + Float3(0.012, 0, -0.004)) })
            c.bar([at(base), at(top)], width: 0.040, depth: 0.042, screws: 0.05, grey)
            c.bar([at(base) - Float3(side * 0.022, 0, 0), at(top) - Float3(side * 0.022, 0, 0)], width: 0.006, depth: 0.046, rubber)
            c.bar([at(base), at(Float3(0.246, -0.174, -0.640)), at(sill)], width: 0.030, depth: 0.03, screws: 0.06, grey)
            // The brace in the upper corner of the hoop.
            c.slab(.facing(0, 0, -0.466), [Float2(side * 0.168, 0.170), Float2(side * 0.206, 0.170), Float2(side * 0.240, 0.070), Float2(side * 0.226, 0.070)], height: 0.010, grey)
        }
        c.bar([(-0.291, -0.186), (-0.233, 0.110), (-0.198, 0.172), (0.198, 0.172), (0.233, 0.110), (0.291, -0.186)].map { Float3($0.0, $0.1, -0.455) }, width: 0.036, depth: 0.030, screws: 0.06, grey)
    }

    /// The hood, a box of flat panes hinged along its right edge, and behind it the fixed part that runs down to the back.
    private static func hoodBf109(_ c: inout CockpitBuilder, _ grey: Finish) {
        typealias Hoop = (z: Float, sill: Float2, shoulder: Float2, roof: Float2)
        func points(_ hoop: Hoop, _ side: Float) -> [Float3] { [hoop.sill, hoop.shoulder, hoop.roof].map { Float3(side * $0.x, $0.y, hoop.z) } }
        // The glass lies on the outside of the frames.
        func glass(_ hoop: Hoop, _ side: Float) -> [Float3] { points(hoop, side).map { $0 + 0.013 * simd_normalize(Float3($0.x, $0.y + 0.10, 0)) } }
        func glaze(_ c: inout CockpitBuilder, _ a: Hoop, _ b: Hoop) {
            for side: Float in [-1, 1] {
                let p = glass(a, side), q = glass(b, side)
                for i in 0..<2 { c.pane([p[i], q[i], q[i + 1], p[i + 1]]) }
            }
            c.pane([glass(a, -1)[2], glass(b, -1)[2], glass(b, 1)[2], glass(a, 1)[2]])
        }
        func frame(_ c: inout CockpitBuilder, _ hoop: Hoop, _ width: Float) {
            c.bar(points(hoop, -1) + points(hoop, 1).reversed(), width: width, depth: 0.024, screws: 0.08, grey)
        }
        func rails(_ c: inout CockpitBuilder, _ hoops: [Hoop], _ widths: [Float]) {
            for side: Float in [-1, 1] { for i in 0..<3 { c.bar(hoops.map { points($0, side)[i] }, width: widths[i], depth: 0.024, screws: i == 2 ? 0 : 0.09, grey) } }
        }
        let hood: [Hoop] = [
            (-0.418, Float2(0.289, -0.172), Float2(0.231, 0.118), Float2(0.196, 0.178)),
            (-0.050, Float2(0.289, -0.172), Float2(0.233, 0.122), Float2(0.197, 0.186)),
            (0.300, Float2(0.278, -0.172), Float2(0.224, 0.118), Float2(0.188, 0.182)),
        ]
        for (i, hoop) in hood.enumerated() { frame(&c, hoop, i == 1 ? 0.026 : 0.032) }
        rails(&c, hood, [0.036, 0.022, 0.028])
        for (a, b) in zip(hood, hood.dropFirst()) { glaze(&c, a, b) }
        // The front half of each side pane slides back a hand's breadth, on two thin rails.
        for side: Float in [-1, 1] {
            func along(_ share: Float, _ z: Float) -> Float3 { Float3(side * (0.286 - 0.056 * share), -0.172 + 0.290 * share, z) }
            c.bar([along(0.13, -0.405), along(0.13, -0.065)], width: 0.010, depth: 0.012, grey)
            c.bar([along(0.13, -0.240), along(0.97, -0.240)], width: 0.012, depth: 0.012, grey)
            c.box(Place(origin: along(0.165, -0.258), right: Float3(0, 0, side), up: Float3(0, 1, 0)).moved(0, 0, 0.004), 0.018, 0.008, 0.007, corner: 0.003, grey)
        }
        for z: Float in [-0.34, -0.10, 0.18] {   // hinges
            c.box(.wall(1, 0.276, -0.184, z), 0.044, 0.018, 0.010, corner: 0.004, grey)
            c.tube([Float3(0.266, -0.176, z - 0.024), Float3(0.266, -0.176, z + 0.024)], radius: 0.0045, grey)
        }
        c.lever(.wall(-1, -0.272, -0.190, -0.170), 0, 0, length: 0.050, along: 90, knob: .barrel, size: 0.008, .red) { _ in 66 }
        c.label("AUF     ZU", c.wall(-1, -0.235, -0.170, off: 0.001), 0, 0, size: 0.0050)

        let rear: [Hoop] = [
            (0.322, Float2(0.278, -0.174), Float2(0.222, 0.112), Float2(0.186, 0.178)),
            (0.640, Float2(0.240, -0.180), Float2(0.194, 0.040), Float2(0.150, 0.100)),
            (1.020, Float2(0.150, -0.186), Float2(0.110, -0.110), Float2(0.060, -0.075)),
        ]
        for hoop in rear { frame(&c, hoop, 0.030) }
        rails(&c, rear, [0.034, 0.024, 0.026])
        for (a, b) in zip(rear, rear.dropFirst()) { glaze(&c, a, b) }
    }

    // MARK: Panel

    private static func panelBf109(_ c: inout CockpitBuilder, _ grey: Finish, _ dark: Finish) {
        let edge: [Float2] = [Float2(0.084, -0.150), Float2(0.112, -0.122), Float2(0.178, -0.122), Float2(0.216, -0.158), Float2(0.236, -0.232), Float2(0.330, -0.232), Float2(0.336, -0.040), Float2(0.322, 0.085), Float2(0.262, 0.190), Float2(0.180, 0.250), Float2(0.080, 0.276)]
        c.slab(.facing(0, -0.400, -0.640), CockpitBuilder.softened([Float2(0.330, -0.225), Float2(0.330, 0.070), Float2(0.170, 0.235), Float2(-0.170, 0.235), Float2(-0.330, 0.070), Float2(-0.330, -0.225)], radius: 0.02), height: 0.004, dark.dyed(0x101112))
        let panel = c.plate(.facing(0, -0.400, -0.592), CockpitBuilder.softened(edge + edge.reversed().map { Float2(-$0.x, $0.y) }, radius: 0.026), thick: 0.004, screws: 0.09, grey)
        func mount(_ dial: Dial, _ x: Float, _ y: Float, _ ring: UInt32? = nil) { c.mount(dial, on: panel, x / 1_000, y / 1_000, .german(ring)) }

        // The instruments for blind flying hang together on a plate of their own, in rubber.
        let blind = c.plate(panel.moved(-0.079, 0.006, 0.002), CockpitBuilder.softened([Float2(-0.120, -0.118), Float2(0.112, -0.118), Float2(0.120, 0.010), Float2(0.120, 0.128), Float2(-0.120, 0.128)], radius: 0.022), thick: 0.004, screws: 0, grey.dyed(0x42464A))
        for (x, y) in [(Float(-0.104), Float(-0.100)), (0.094, -0.100), (-0.104, 0.112), (0.106, 0.112)] {
            c.turned(blind.moved(x, y), [(0.0095, 0), (0.0095, 0.003), (0.007, 0.005), (0.0001, 0.005)], sides: 16, .rubber)
            c.screw(blind.moved(0, 0, 0.005), x, y, size: 0.0065)
        }
        func fly(_ dial: Dial, _ x: Float, _ y: Float) { c.mount(dial, on: blind, x / 1_000 + 0.079, y / 1_000 - 0.006, .german()) }
        fly(.compassGerman(), -142, 62)
        fly(.horizonGerman(), -27, 62)
        fly(.altimeterGerman(), -132, -60)
        fly(.airspeedGerman(), -32, -58)
        mount(.boostGerman([(0.6, 195), (0.8, 262), (1.0, 330), (1.2, 360), (1.4, 405), (1.6, 450), (1.8, 510)], numbers: [0.6, 0.8, 1.0, 1.2, 1.4, 1.6, 1.8], limit: 1.42), 118, 62)
        mount(.tachometerGerman([(4, 212), (6, 240), (10, 285), (14, 330), (18, 360), (22, 390), (26, 465), (30, 510), (34, 535)], numbers: [6, 10, 14, 18, 22, 26, 30], limit: 28), 114, -58)
        mount(.homingGerman(), 206, 62)
        mount(.propellerGerman(diameter: 3.0, gear: 0.593), 198, -44)
        let heat = c.box(panel.moved(0.268, -0.034), 0.060, 0.060, 0.007, corner: 0.006, dark)
        c.mount(.gaugeGerman("KÜHLSTOFF", unit: "°C", [(40, -135), (130, 135)], every: 10, numbers: [40, 70, 100, 130], limit: 115, radius: 0.0235) { $0.coolant }, on: heat, 0, 0, Bezel(width: 0.0045, height: 0.0055, screws: 0))
        c.label("DRÜCKEN = SCHMIERSTOFF", panel, 0.268, -0.0685, size: 0.0024)
        mount(.gaugeGerman("KRAFTSTOFF", unit: "l × 100", [(0, -90), (400, 170)], every: 20, numbers: [0, 100, 200, 300, 400], factor: 0.01) { $0.fuel * 400 }, 284, -110, Bezel.GermanPipe.fuel)
        mount(.pressuresGerman(oil: 10), 284, -184, Bezel.GermanPipe.oil)
        mount(.clockGerman(), 128, 184)
        c.roundsGerman(panel.moved(-0.112, 0.183), 0.077, 0.088, strips: 3, full: 800, dark)
        for x: Float in [-0.193, 0.190] { c.lamp(panel, x, 0.158, 0xD8281A, caption: "MG 151") { ($0.rounds ?? 0) == 0 } }

        // Ignition, the pull that cuts the electrics, and lamps.
        let ignition = c.box(panel.moved(-0.266, 0.030), 0.082, 0.078, 0.008, corner: 0.034, dark)
        c.lever(ignition, 0, -0.004, length: 0.012, along: 45, knob: .bar, size: 0.013, .ebonite) { _ in 0 }
        for (a, text) in [(Float(-75), "0"), (-30, "M1"), (15, "M2"), (60, "M1+2")] {
            let at = Painter.onDial(0.028, a)
            c.label(text, ignition, at.x, at.y - 0.004, size: 0.0038)
        }
        c.button(panel, -0.258, 0.085, radius: 0.0085, caption: "NETZAUSSCHALTER", .red)
        c.lamp(panel, -0.232, 0.122, 0x37C84A, caption: "FAHRWERK") { $0.gear > 0.98 }
        c.lamp(panel, 0.224, -0.095, radius: 0.0070, 0xE02A18, caption: "RESTSTAND") { $0.fuel < 0.075 }

        // The box that shows the legs, and the two buttons that work them.
        let legs = c.box(panel.moved(-0.298, -0.176), 0.046, 0.084, 0.012, corner: 0.005, dark)
        c.label("FAHRWERK", legs, 0, 0.035, size: 0.0040)
        c.label("EIN", legs, 0, 0.0115, size: 0.0032)
        c.label("AUS", legs, 0, -0.0215, size: 0.0032)
        for x: Float in [-0.011, 0.011] {
            c.lamp(legs, x, 0.022, radius: 0.0052, 0xE02A18) { $0.gear < 0.02 }
            c.lamp(legs, x, -0.010, radius: 0.0052, 0x37C84A) { $0.gear > 0.98 }
        }
        let keys = c.box(panel.moved(-0.246, -0.176), 0.040, 0.098, 0.010, corner: 0.006, dark)
        for (y, name) in [(Float(0.026), "EIN"), (-0.022, "AUS")] {
            c.button(keys, 0, y, radius: 0.0105, .ebonite)
            c.label(name, keys, 0, y + 0.0185, size: 0.0044)
        }
        c.tube([keys.point(-0.017, 0.048, 0.004), keys.point(-0.017, 0.040, 0.018), keys.point(0.017, 0.040, 0.018), keys.point(0.017, 0.048, 0.004)], radius: 0.0022, sides: 8, .steel)
        c.handle(panel, 0.226, -0.172, width: 0.032, length: 0.030, .red, caption: "NOTZUG")
        c.lever(panel, 0.140, -0.114, length: 0.032, along: 0, knob: .ball, size: 0.008, .brass) { _ in -24 }
        c.label("SCHEIBEN-\nSPÜLUNG", panel, 0.172, -0.108, size: 0.0024)

        // The pedestal in bare metal, worn by the knees; the breech of the cannon comes through it under a cover.
        let metal = Finish(.paint, 0x70757A, gloss: 0.34, wear: 0.85)
        let middle = c.plate(.facing(0, -0.605, -0.600, tilt: 4), CockpitBuilder.softened([Float2(-0.083, -0.105), Float2(0.083, -0.105), Float2(0.083, 0.070), Float2(-0.083, 0.070)], radius: 0.012), thick: 0.024, screws: 0.05, metal)
        let bombs = c.box(middle.moved(-0.026, 0.008), 0.084, 0.078, 0.008, corner: 0.006, dark)
        c.knob(bombs, -0.012, 0.000, radius: 0.014, at: -45, marks: 4, .ebonite)
        c.label("ABWURFWAFFEN", bombs, 0, 0.030, size: 0.0036)
        for i in 0..<4 { c.lamp(bombs, 0.026, 0.018 - Float(i) * 0.013, radius: 0.0036, 0x37C84A) { _ in false } }
        c.toggles(middle, 0.036, 0.020, apart: 0.024, ["REVI", "LAMPE"], capSize: 0.0028)
        c.guarded(middle, 0.048, -0.040, "MG 151")
        let breech = [(Float(-0.62), Float(0.066), Float(0.066)), (-0.50, 0.074, 0.074), (-0.40, 0.070, 0.066), (-0.345, 0.050, 0.044)].map { z, half, high in
            (0..<24).map { i -> Float3 in
                let a = 2 * Float.pi * Float(i) / 24
                func round(_ v: Float) -> Float { (v < 0 ? -1 : 1) * pow(abs(v), 0.62) }
                return Float3(round(cos(a)) * half, -0.790 + round(sin(a)) * high, z)
            }
        }
        c.loft(breech, metal)
        c.box(.flat(0, -0.905, -0.48), 0.120, 0.27, 0.08, metal)
    }

    // MARK: Sides

    private static func leftSideBf109(_ c: inout CockpitBuilder, _ grey: Finish, _ dark: Finish) {
        // One lever on a round plate; its grip lies across, with the rocker for the propeller under the thumb.
        let throttle = c.wall(-1, -0.405, -0.375, off: 0.010)
        c.turned(throttle.moved(0, -0.030), [(0.072, 0), (0.072, 0.016), (0.066, 0.020), (0.0001, 0.020)], sides: 40, dark)
        c.moving(.turn(throttle.point(0, -0.030), throttle.out) { (0.5 - $0.throttleLever) * 58 }) { c in
            c.strap([throttle.point(0, -0.030, 0.024), throttle.point(0, 0.060, 0.024), throttle.point(0, 0.086, 0.036)], normal: throttle.out, width: 0.016, thick: 0.005, bends: false, .steel)
            let grip = throttle.moved(0, 0.094, 0.018)
            c.turned(grip, [(0.0001, 0), (0.014, 0), (0.0165, 0.003), (0.0165, 0.072), (0.014, 0.076), (0.0001, 0.076)], sides: 24, .ebonite)
            c.box(Place(origin: grip.point(0.004, 0.0155, 0.056), right: grip.right, up: -grip.out), 0.010, 0.020, 0.005, corner: 0.003, .gunMetal)
        }
        c.turned(throttle.moved(0, -0.030, 0.020), [(0.014, 0), (0.014, 0.010), (0.010, 0.013), (0.0001, 0.013)], sides: 20, .steel)
        for (a, text) in [(Float(48), "AUS"), (18, "LEERLAUF"), (-22, "START")] {
            let at = Painter.onDial(0.057, a)
            c.label(text, throttle.moved(0, -0.030, 0.020), at.x, at.y, size: 0.0038, turned: a)
        }
        c.label("GEMISCH\nSELBSTTÄTIG", throttle.moved(0, 0, 0.020), 0, -0.066, size: 0.0030)

        // Fuel cock under it, tail wheel lock behind it.
        c.lever(c.wall(-1, -0.535, -0.400, off: 0.012), 0, 0, length: 0.060, along: 90, knob: .barrel, size: 0.010, Finish(.paint, Bezel.GermanPipe.fuel, gloss: 0.4, wear: 0.4)) { _ in 34 }
        c.label("BRANDHAHN\nZU     AUF", c.wall(-1, -0.565, -0.375, off: 0.001), 0, 0, size: 0.0038)
        c.lever(c.wall(-1, -0.300, -0.090, off: 0.004), 0, 0, length: 0.062, along: 90, knob: .ball, size: 0.012, dark) { $0.isOnWheels ? 28 : -28 }
        c.label("SPORNRAD\nFEST     LOS", c.wall(-1, -0.268, -0.090, off: 0.001), 0, 0.004, size: 0.0044)

        // Two spoked wheels on one axle by the hip: flaps outside, tailplane inside.
        let axle = c.wall(-1, -0.600, -0.010, off: 0.006)
        c.box(axle.moved(0, 0, 0), 0.090, 0.090, 0.014, corner: 0.020, grey)
        c.wheel(axle.moved(0, 0, 0.010), 0, 0, radius: 0.140, dark, spokes: 5, degrees: { $0.flaps * 900 })
        c.wheel(axle.moved(0, 0, 0.048), 0, 0, radius: 0.140, dark.dyed(0x2C2F31), spokes: 5, degrees: { $0.stick.y * 24 })
        for (i, name) in ["LANDEKLAPPEN", "HÖHENFLOSSE"].enumerated() { c.label(name, c.wall(-1, -0.415 - Float(i) * 0.013, -0.010, off: 0.001), 0, 0, size: 0.0052) }
        let trim = c.box(c.wall(-1, -0.545, -0.215, off: 0.004), 0.040, 0.090, 0.014, corner: 0.006, dark)
        c.placard(trim, 0.006, 0, 0.018, 0.076) { p in
            p.fill(0x141414)
            for i in -2...6 {
                let y = -Float(i - 2) * 0.0084
                p.line(Float2(-0.008, y), Float2(i % 2 == 0 ? 0.000 : -0.004, y), width: 0.0006, Ink.white)
                if i % 2 == 0 { p.text(i == 0 ? "0" : i < 0 ? "+\(-i)" : "-\(i)", Float2(0.0046, y), size: 0.0040, Ink.white) }
            }
        }
        c.moving(.slide(trim.up) { $0.stick.y * 0.008 }) { $0.box(trim.moved(-0.012, 0.004), 0.010, 0.0025, 0.002, corner: 0.0005, round: 0.0003, .red) }

        // The lever that throws the hood off; the lamp for the panel; the primer pump on its post.
        c.lever(c.wall(-1, -0.232, -0.470, off: 0.014), 0, 0, length: 0.070, along: 180, knob: .bar, size: 0.014, shaft: .red, .red) { _ in -34 }
        c.label("KABINENNOTABWURF", c.wall(-1, -0.215, -0.395, off: 0.001), 0, 0, size: 0.0040, ink: 0xE0B8A8)
        c.panelLamp(Float3(-0.318, -0.262, -0.440), toward: Float3(0.30, -0.18, -0.24), copper)
        c.tube([Float3(-0.215, -0.78, -0.42), Float3(-0.215, -0.590, -0.40)], radius: 0.014, grey)
        c.turned(.flat(-0.215, -0.592, -0.40), [(0.006, 0), (0.006, 0.020), (0.017, 0.024), (0.019, 0.032), (0.016, 0.040), (0.0001, 0.042)], sides: 24, .red)
        c.pipes(-1, [-0.705, -0.722], from: -1.02, to: 0.38, radius: 0.0055, Finish(.paint, Bezel.GermanPipe.fuel, gloss: 0.35, wear: 0.3))
        c.pipes(-1, [-0.480], from: -1.02, to: 0.38, radius: 0.0045, clamps: .gunMetal, Finish(.rubber, 0x202122, gloss: 0.2, wear: 0))
        c.placard(c.wall(-1, -0.330, 0.150, off: 0.004), 0, 0, 0.100, 0.072) { p in
            p.fill(0x1B1D1F)
            p.text("ACHTUNG", Float2(0, 0.026), size: 0.0052, 0xE2574A)
            for (i, row) in ["FAHRWERK AUS", "UNTER 350 km/h", "LANDEKLAPPEN AUS", "UNTER 250 km/h"].enumerated() { p.text(row, Float2(0, 0.012 - Float(i) * 0.0125), size: 0.0048, Ink.white) }
        }
    }

    private static func rightSideBf109(_ c: inout CockpitBuilder, _ grey: Finish, _ dark: Finish) {
        let blue = Finish(.paint, Bezel.GermanPipe.oxygen, gloss: 0.38, wear: 0.42)
        // The upright plate with the circuit breakers: a black and a white button for each.
        let breakers = c.plate(c.wall(1, -0.385, -0.345, off: 0.012).leaned(4), CockpitBuilder.rectangle(0.160, 0.160, corner: 0.010), thick: 0.012, dark)
        let names = [["NETZ", "LICHTM.", "ANLASSER", "REVI"], ["FuG 16", "FuG 25", "STAUROHR", "KENNL."], ["GERÄTE-L.", "KRST.-P.", "WAFFEN", "UV-L."]]
        for (row, line) in names.enumerated() {
            for (i, name) in line.enumerated() {
                let x = -0.057 + Float(i) * 0.038, y = 0.052 - Float(row) * 0.050
                c.box(breakers.moved(x, y), 0.020, 0.030, 0.007, corner: 0.003, .ebonite)
                c.button(breakers.moved(0, 0, 0.007), x, y + 0.0065, radius: 0.0052, collar: false, Finish(.paint, 0xC9C6BA, gloss: 0.4, wear: 0.05))
                c.button(breakers.moved(0, 0, 0.005), x, y - 0.0070, radius: 0.0052, collar: false, .ebonite)
                c.label(name, breakers, x, y - 0.0205, size: 0.0031)
            }
        }
        // Radiator flaps, worked by a brass handle.
        let flaps = c.box(c.wall(1, -0.505, -0.430, off: 0.010), 0.070, 0.050, 0.010, corner: 0.012, grey)
        c.lever(flaps, 0, -0.004, length: 0.056, along: 90, knob: .barrel, size: 0.010, shaft: .brass, .brass) { _ in 18 }
        c.label("KÜHLERKLAPPEN", flaps, 0, 0.018, size: 0.0038)
        c.label("AUF  RUHE  ZU  AUTOM.", flaps, 0, -0.019, size: 0.0029)
        c.panelLamp(Float3(0.318, -0.262, -0.440), toward: Float3(-0.30, -0.18, -0.24), copper)

        // Oxygen, all of it blue.
        let regulator = c.wall(1, -0.590, -0.235, off: 0.010)
        c.box(regulator, 0.120, 0.110, 0.022, corner: 0.030, round: 0.005, blue)
        c.turned(regulator.moved(0, 0, 0.022), [(0.046, 0), (0.046, 0.016), (0.040, 0.026), (0.022, 0.031), (0.0001, 0.032)], sides: 36, blue, crease: 60)
        c.label("ATEMGERÄT", regulator.moved(0, 0, 0.0545), 0, 0, size: 0.0044)
        c.knob(regulator.moved(0, 0, 0.022), 0.048, 0.044, radius: 0.012, at: 20, blue.dyed(0x2F78A8))
        let bottle = c.box(c.wall(1, -0.505, -0.140, off: 0.010).leaned(16), 0.058, 0.058, 0.014, corner: 0.010, blue)
        c.mount(.gaugeGerman("SAUERSTOFF", unit: "kg/cm²", [(0, -120), (250, 120)], every: 25, numbers: [0, 150, 250], radius: 0.0215) { _ in 138 }, on: bottle, 0, 0, .german(Bezel.GermanPipe.oxygen))
        c.mount(.oxygenFlowGerman(), on: c.box(c.wall(1, -0.505, -0.072, off: 0.010).leaned(16), 0.058, 0.058, 0.014, corner: 0.010, blue), 0, 0, .german(Bezel.GermanPipe.oxygen))
        c.hose([regulator.point(0, -0.050, 0.030), Float3(0.262, -0.690, -0.200), Float3(0.225, -0.680, -0.080), Float3(0.215, -0.560, 0.010), Float3(0.180, -0.430, 0.040)], Finish(.rubber, 0x3F4A50, gloss: 0.2, wear: 0))

        // The radio behind it.
        let radio = c.box(c.wall(1, -0.540, 0.055, off: 0.006), 0.115, 0.130, 0.045, corner: 0.008, round: 0.003, Finish(.crackle, 0x4B4F52, gloss: 0.2, wear: 0.4))
        c.label("FuG 16 ZY", radio, 0, 0.052, size: 0.0052)
        c.knob(radio, -0.026, 0.018, radius: 0.017, at: -40, caption: "FREQUENZ", capSize: 0.0032, marks: 4, .ebonite)
        c.knob(radio, 0.028, 0.018, radius: 0.012, at: 60, caption: "LAUT", capSize: 0.0032, marks: 7, .ebonite)
        c.toggles(radio, -0.026, -0.034, apart: 0.026, ["EIN", "TON", "FT"], capSize: 0.0030)
        c.pipes(1, [-0.270], from: -0.52, to: 0.38, radius: 0.0055, clamps: .gunMetal, Finish(.rubber, 0x202122, gloss: 0.2, wear: 0))
        c.pipes(1, [-0.705], from: -1.02, to: 0.38, radius: 0.0055, blue)
        c.pipes(1, [-0.724, -0.740], from: -1.02, to: 0.38, radius: 0.005, Finish(.paint, Bezel.GermanPipe.oil, gloss: 0.35, wear: 0.3))
        c.compassCardGerman(c.wall(1, -0.340, -0.110, off: 0.004))
    }

    // MARK: Behind the pilot

    /// Armoured glass in a steel frame behind the head, so that some light and the tail show through; plate below it.
    private static func behindBf109(_ c: inout CockpitBuilder, _ grey: Finish, _ dark: Finish) {
        let steel = grey.dyed(0x34383B)
        let head = Place.behind(0, 0.005, 0.290, tilt: 5)
        let w: Float = 0.168, h: Float = 0.145
        c.pane([head.point(-w, -h), head.point(w, -h), head.point(w, h), head.point(-w, h)], tint: 0xF6F9F7)
        for (a, b) in [(Float2(-w, -h), Float2(w, -h)), (Float2(w, -h), Float2(w, h)), (Float2(w, h), Float2(-w, h)), (Float2(-w, h), Float2(-w, -h))] {
            c.tube([head.point(a.x, a.y, -0.028), head.point(b.x, b.y, -0.028)], radius: 0.013, steel)
            c.strap([head.point(a.x, a.y, 0.004), head.point(b.x, b.y, 0.004)], normal: head.out, width: 0.026, thick: 0.006, bends: false, steel)
        }
        c.screws(head.moved(0, 0, 0.007), [(-w, -h), (0, -h), (w, -h), (w, 0), (w, h), (0, h), (-w, h), (-w, 0)], size: 0.010)
        for side: Float in [-1, 1] { c.tube([head.point(side * w, h, -0.02), Float3(side * 0.190, 0.176, 0.300)], radius: 0.007, steel) }
        c.slab(.behind(0, -0.34, 0.320, tilt: 8), CockpitBuilder.softened([Float2(-0.24, -0.20), Float2(0.24, -0.20), Float2(0.25, 0.13), Float2(0.17, 0.20), Float2(-0.17, 0.20), Float2(-0.25, 0.13)], radius: 0.04), height: 0.008, steel)
        c.headrest(.behind(0, -0.185, 0.288, tilt: 8), 0.150, 0.060, plate: steel, pad: .blackLeather)

        // The shelf over the fuel tank, and what lies on it.
        let deck = Place.flat(0, -0.196, 0.70)
        c.slab(deck, CockpitBuilder.softened([Float2(-0.268, 0.36), Float2(-0.235, 0.05), Float2(-0.135, -0.36), Float2(0.135, -0.36), Float2(0.235, 0.05), Float2(0.268, 0.36)], radius: 0.01), height: 0.010, grey)
        let hatch = c.plate(deck.moved(0, 0.10, 0.010), CockpitBuilder.rectangle(0.24, 0.24, corner: 0.03), thick: 0.004, screws: 0.05, dark)
        c.label("KRAFTSTOFFBEHÄLTER", hatch, 0, 0.03, size: 0.0080, turned: 180)
        c.box(deck.moved(0.150, 0.18, 0.010), 0.09, 0.16, 0.05, corner: 0.008, round: 0.003, dark)
        c.tube([deck.point(0.150, 0.10, 0.03), deck.point(0.150, 0.0, 0.03), deck.point(0.06, -0.12, 0.018), deck.point(0.02, -0.34, 0.018)], radius: 0.006, bends: true, .rubber)
    }
}
