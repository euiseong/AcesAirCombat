import simd

/// Focke-Wulf Fw 190 D-9, winter 1944. A roomy, tidy cockpit: flat consoles with push buttons, a windscreen that lies far
/// back behind a broad flat hoop, and a clear hood. `mm` on the panel is from its middle line, at the main row of dials.
extension Cockpits {
    private static let rearTank = 292.0, frontTank = 232.0        // litres; the rear one is emptied first

    private static func fliesOnFrontTank(_ r: PanelReadings) -> Bool { r.fuel <= frontTank / (frontTank + rearTank) }

    static func fw190d9(_ c: inout CockpitBuilder) {
        let grey = Finish(.paint, 0x494D51, gloss: 0.24, wear: 0.42)       // RLM 66
        let dark = Finish(.paint, 0x232527, gloss: 0.30, wear: 0.45)
        c.lamps = [Float3(-0.27, -0.20, -0.40), Float3(0.27, -0.20, -0.40)]

        // MARK: The room
        c.walls([
            (-1.12, [(0.255, -0.25), (0.318, -0.40), (0.330, -0.58), (0.30, -0.82), (0.23, -0.98)]),
            (-0.82, [(0.312, -0.20), (0.370, -0.37), (0.385, -0.58), (0.35, -0.83), (0.27, -0.99)]),
            (-0.52, [(0.334, -0.18), (0.388, -0.36), (0.402, -0.58), (0.37, -0.83), (0.28, -0.99)]),
            (-0.22, [(0.340, -0.17), (0.392, -0.36), (0.406, -0.58), (0.37, -0.83), (0.28, -0.99)]),
            (0.10, [(0.336, -0.165), (0.386, -0.36), (0.400, -0.58), (0.36, -0.83), (0.28, -0.99)]),
            (0.45, [(0.318, -0.165), (0.365, -0.36), (0.375, -0.58), (0.34, -0.83), (0.27, -0.99)]),
        ], grey, frames: grey.dyed(0x42464A), stringers: [1])
        c.floor(-0.975, [(-1.11, 0.33), (0.44, 0.35)], grey.dyed(0x2B2D30))
        canopyFw190(&c, grey)
        // The thick roll of leather runs over the panel and down both sides to the consoles.
        c.coaming(
            edge: [Float3(0, -0.090, -0.420), Float3(0.120, -0.092, -0.420), Float3(0.205, -0.112, -0.424), Float3(0.268, -0.162, -0.432), Float3(0.306, -0.245, -0.456), Float3(0.326, -0.345, -0.490), Float3(0.336, -0.452, -0.518)],
            front: [Float3(0, -0.164, -1.035), Float3(0.090, -0.164, -1.035), Float3(0.162, -0.168, -1.020), Float3(0.245, -0.176, -0.800), Float3(0.310, -0.200, -0.620), Float3(0.375, -0.330, -0.610), Float3(0.388, -0.452, -0.610)],
            roll: 0.0215, drop: (0.012, 0.03), crown: 0.004, Finish(.crackle, 0x242628, gloss: 0.10, wear: 0.15), lip: Finish(.leather, 0x3C2A1F, gloss: 0.26, wear: 0.30))
        panelFw190(&c, grey, dark)
        c.revi16(x: 0.006, ahead: 0.47, body: 0.125, Finish(.paint, 0x3E3A35, gloss: 0.28, wear: 0.45))

        leftSideFw190(&c, grey, dark)
        rightSideFw190(&c, grey, dark)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -0.955, -0.33), hand: Float3(-0.008, -0.475, -0.395), .german, tube: .steel)
        c.pedals(y: -0.80, z: -0.98, apart: 0.160, Finish(.metal, 0xB8BCBE, gloss: 0.45))
        c.seat(y: -0.810, z: 0.160, width: 0.42, depth: 0.40, back: 0.58, lean: 21, Finish(.paint, 0x5F7078, gloss: 0.28, wear: 0.55), cushion: Finish(.leather, 0x4A3A2A, gloss: 0.2, wear: 0.3), belts: Finish(.cloth, 0x86806C, gloss: 0.05, wear: 0))
        behindFw190(&c, grey, dark)
    }

    // MARK: Glass

    private static func canopyFw190(_ c: inout CockpitBuilder, _ grey: Finish) {
        let rubber = Finish(.rubber, 0x1A1B1C, gloss: 0.2, wear: 0)
        let base = Float3(0.166, -0.174, -1.045), top = Float3(0.152, 0.152, -0.478), sill = Float3(0.336, -0.180, -0.480)
        c.pane([base * Float3(-1, 1, 1), base, top, top * Float3(-1, 1, 1)], tint: 0xEEF4F0)
        c.bar([base * Float3(-1, 1, 1), base], width: 0.020, depth: 0.03, grey)
        c.bar([top * Float3(-1, 1, 1), top], width: 0.020, depth: 0.03, grey)
        for side: Float in [-1, 1] {
            func at(_ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
            c.pane([base, sill, Float3(0.318, 0.020, -0.474), Float3(0.270, 0.125, -0.470), top].map { at($0 + Float3(0.012, 0.004, -0.004)) })
            c.bar([at(base), at(top)], width: 0.034, depth: 0.036, screws: 0.032, grey)
            c.bar([at(base) - Float3(side * 0.019, 0, 0), at(top) - Float3(side * 0.019, 0, 0)], width: 0.005, depth: 0.040, rubber)
            c.bar([at(base), at(Float3(0.256, -0.182, -0.760)), at(sill)], width: 0.026, depth: 0.03, bends: true, screws: 0.05, grey)
        }
        // The hoop: a broad flat band, joined over the pilot's head.
        c.bar(CockpitBuilder.arch(z: -0.470, half: 0.342, sill: -0.186, top: 0.166, square: 3.3, lean: 0.010), width: 0.064, depth: 0.014, screws: 0.045, grey.dyed(0x44484C))
        c.box(.facing(0, 0.166, -0.4535), 0.0025, 0.060, 0.0012, corner: 0.0003, round: 0.0002, Finish(.paint, 0x0C0D0E, gloss: 0.1, wear: 0.02))
        for x: Float in [-0.012, 0.012] { for y: Float in [0.146, 0.166, 0.186] { c.screw(.facing(x, y, -0.4530), 0, 0, size: 0.0050) } }

        // One clear bubble in a thin frame, wound back by a crank.
        let rows = [(Float(-0.420), Float(0.341), Float(0.178), Float(3.0)), (-0.28, 0.346, 0.212, 2.7), (-0.10, 0.348, 0.240, 2.45), (0.12, 0.345, 0.248, 2.35), (0.38, 0.330, 0.226, 2.3), (0.70, 0.288, 0.158, 2.2), (1.05, 0.215, 0.050, 2.1), (1.35, 0.130, -0.060, 2.0), (1.55, 0.050, -0.140, 2.0)].map { z, half, top, square in
            CockpitBuilder.arch(z: z, half: half, sill: -0.168, top: top, square: square)
        }
        c.dome(rows)
        c.bar(rows[0].map { $0 * Float3(0.985, 0.985, 1) }, width: 0.028, depth: 0.018, screws: 0.12, grey)
        for side: Float in [-1, 1] {
            c.bar(rows.map { Float3($0[0].x * -side, -0.174, $0[0].z) }, width: 0.034, depth: 0.044, screws: 0.16, grey)
            c.tube(rows.dropLast(3).map { Float3($0[0].x * -side * 0.945, -0.200, $0[0].z) }, radius: 0.006, .steel)
        }
    }

    // MARK: Panel

    private static func panelFw190(_ c: inout CockpitBuilder, _ grey: Finish, _ dark: Finish) {
        let at = Place.facing(0, -0.392, -0.690, tilt: 2)
        c.slab(at.moved(0, 0, -0.075), CockpitBuilder.softened([Float2(-0.36, -0.42), Float2(0.36, -0.42), Float2(0.36, 0.10), Float2(0.25, 0.25), Float2(-0.25, 0.25), Float2(-0.36, 0.10)], radius: 0.02), height: 0.004, dark.dyed(0x1C1E20))
        for (x, y) in [(Float(-0.13), Float(-0.225)), (-0.115, -0.232), (0.105, -0.228), (0.120, -0.236)] {
            c.tube([at.point(x, -0.155, -0.050), at.point(x, y, -0.052), at.point(x * 1.5, y - 0.05, -0.050), at.point(x * 1.6, -0.41, -0.050)], radius: 0.0050, bends: true, Finish(.rubber, 0x2A2C2E, gloss: 0.2, wear: 0))
        }
        for x: Float in [-0.22, 0.22] { c.bar([at.point(x, 0.06, -0.066), at.point(x, -0.41, -0.066)], width: 0.030, depth: 0.018, screws: 0.06, grey.dyed(0x35383B)) }
        let half: [Float2] = [Float2(0.182, -0.064), Float2(0.200, -0.140), Float2(0.338, -0.140), Float2(0.338, -0.040), Float2(0.292, 0.022), Float2(0.262, 0.058)]
        let panel = c.plate(at, CockpitBuilder.softened(half + half.reversed().map { Float2(-$0.x, $0.y) }, radius: 0.014), screws: 0.075, grey)
        func mount(_ dial: Dial, _ x: Float, _ y: Float, _ ring: UInt32? = nil) { c.mount(dial, on: panel, x / 1_000, y / 1_000, .german(ring)) }
        mount(.airspeedGerman(), -204, 8)
        mount(.horizonGerman(), -96, -2)
        mount(.climbGerman(), 9, 0)
        mount(.compassGerman(), 107, 0)
        mount(.boostGerman([(0.5, 195), (0.7, 228), (0.9, 270), (1.5, 360), (1.9, 440), (2.5, 515)], numbers: [0.7, 0.9, 1.1, 1.3, 1.5, 1.7, 1.9, 2.1, 2.5], limit: 1.8), 205, 0)
        mount(.altimeterGerman(), -270, -82)
        mount(.tachometerGerman([(0, 210), (36, 510)], numbers: [0, 6, 12, 18, 24, 30, 36], limit: 32.5), 264, -88)
        // How fast he may dive, by height in kilometres, round the rim of the airspeed indicator.
        for (speed, height) in [(500.0, "9 km"), (600, "7"), (700, "5"), (800, "3"), (850, "2")] {
            let a = Float(Dial.angle(speed, [(500, 382), (600, 442), (700, 487), (750, 510), (900, 585)].map { (value: $0.0, angle: $0.1) })), spot = Painter.onDial(0.0500, a)
            c.label(height, panel, -0.204 + spot.x, 0.008 + spot.y, size: 0.0044, ink: 0xFF6A55)
        }

        // Behind the roll: rounds left, and the needles of the homing set.
        let shelf = c.plate(at.moved(0, 0.134, -0.016), CockpitBuilder.softened([Float2(-0.232, -0.070), Float2(0.232, -0.070), Float2(0.212, 0.045), Float2(0.150, 0.092), Float2(-0.150, 0.092), Float2(-0.212, 0.045)], radius: 0.02), screws: 0.08, grey.dyed(0x42464A))
        c.roundsGerman(shelf.moved(-0.128, 0.002), 0.106, 0.122, strips: 4, lamps: true, full: 1_450, dark)
        for (i, name) in ["MG 131", "MG 151"].enumerated() { c.label(name, shelf, -0.155 + Float(i) * 0.054, -0.0655, size: 0.0032) }
        c.mount(.homingGerman(), on: shelf, 0.128, -0.006, .german())
        c.lamp(shelf, 0.186, -0.004, radius: 0.0050, 0xD8281A, caption: "STAUROHR", capSize: 0.0026) { _ in false }

        // The strip below, set farther ahead.
        let strip = c.plate(at.moved(0.030, -0.112, -0.022), CockpitBuilder.rectangle(0.322, 0.082, corner: 0.010), screws: 0.08, grey.dyed(0x42464A))
        func low(_ dial: Dial, _ x: Float, _ ring: UInt32?) { c.mount(dial, on: strip, (x - 30) / 1_000, 0, .german(ring)) }
        low(.pressuresGerman(oil: 15), -94, Bezel.GermanPipe.fuel)
        low(.gaugeGerman("KÜHLSTOFF", unit: "°C", [(0, -120), (130, 120)], every: 10, numbers: [0, 60, 100, 130], limit: 110) { $0.coolant }, -33, Bezel.GermanPipe.coolant)
        low(.gaugeGerman("SCHMIERSTOFF", unit: "°C", [(0, -120), (130, 120)], every: 10, numbers: [0, 60, 100, 130], limit: 115) { $0.oilHeat }, 28, Bezel.GermanPipe.oil)
        low(.gaugeGerman("MW 50", unit: "kg/cm²", [(0, -120), (1, 120)], every: 0.1, numbers: [0, 0.5, 1], digits: 1, good: 0.4...0.6) { $0.boost * 0.5 }, 89, nil)
        low(.fuelFw190(rear: rearTank, front: frontTank, fliesOnFrontTank), 150, Bezel.GermanPipe.fuel)

        // Lamps of the tanks, and the selector of the gauge between them, which follows the tank in use.
        let tanks = c.plate(at.moved(0.214, -0.176, -0.014), CockpitBuilder.rectangle(0.050, 0.064, corner: 0.006), screws: 0, dark)
        c.lamp(tanks, -0.012, 0.018, radius: 0.0050, 0xD8281A, caption: "VORN", capSize: 0.0028) { fliesOnFrontTank($0) && $0.tank(0...(frontTank / (frontTank + rearTank))) * frontTank < 80 }
        c.lamp(tanks, -0.012, -0.013, radius: 0.0050, 0xE8E4D4, caption: "HINTEN", capSize: 0.0028) { $0.tank((frontTank / (frontTank + rearTank))...1) * rearTank < 10 }
        c.moving(.turn(tanks.point(0.013, 0.004), tanks.out) { fliesOnFrontTank($0) ? 40 : -40 }) { $0.knob(tanks, 0.013, 0.004, radius: 0.008, .ebonite) }

        // Oxygen on the right, its blue tap beside it.
        let oxygen = c.plate(at.moved(0.274, -0.196, -0.010), CockpitBuilder.softened([Float2(-0.034, -0.068), Float2(0.072, -0.068), Float2(0.072, 0.046), Float2(-0.034, 0.046)], radius: 0.012), screws: 0.08, grey)
        c.mount(.oxygenFlowGerman(), on: oxygen, 0, 0.010, .german(Bezel.GermanPipe.oxygen))
        c.mount(.gaugeGerman("SAUERSTOFF", unit: "kg/cm²", [(0, -120), (250, 120)], every: 25, numbers: [0, 150, 250], radius: 0.0215) { _ in 138 }, on: c.box(at.moved(0.300, -0.300, -0.010), 0.062, 0.062, 0.006, corner: 0.010, grey), 0, 0, .german(Bezel.GermanPipe.oxygen))
        c.wheel(oxygen, 0.050, -0.012, radius: 0.020, Finish(.paint, Bezel.GermanPipe.oxygen, gloss: 0.4, wear: 0.4), caption: "")

        // Red handles to pull, and the lever of the fuel cocks in its slot.
        let left = c.plate(at.moved(-0.205, -0.196, -0.012), CockpitBuilder.softened([Float2(-0.100, -0.062), Float2(0.092, -0.062), Float2(0.092, 0.036), Float2(-0.100, 0.052)], radius: 0.012), screws: 0.08, grey)
        c.handle(left, -0.068, 0.012, width: 0.040, length: 0.030, .red, caption: "FAHRWERK\nNOTZUG")
        let cocks = c.box(left.moved(0.010, -0.006), 0.026, 0.094, 0.006, corner: 0.004, dark)
        c.painted(cocks, [Float2(-0.003, -0.040), Float2(0.003, -0.040), Float2(0.003, 0.040), Float2(-0.003, 0.040)], 0x050505)
        c.lever(cocks, 0, 0.004, length: 0.044, along: 0, knob: .barrel, size: 0.009, .red) { _ in 34 }
        for (i, name) in ["AUF", "VORN ZU", "HINTEN ZU", "ZU"].enumerated() { c.label(name, left, 0.040, 0.028 - Float(i) * 0.0225, size: 0.0032) }
        for (i, name) in ["BOMBEN", "FLÜGELLAST"].enumerated() {
            let x = -0.078 + Float(i) * 0.048
            c.handle(at.moved(0, 0, -0.022), x, -0.176, width: 0.030, length: 0.034, .red)
            c.label(name, strip, x - 0.030, -0.0365, size: 0.0028)
        }

        // Between the pedals: the weapons panel, with a lamp for each load and the delay of the bombs.
        let arms = c.plate(at.moved(0, -0.268, 0.004), CockpitBuilder.softened([Float2(-0.090, -0.075), Float2(0.090, -0.075), Float2(0.090, 0.060), Float2(-0.090, 0.060)], radius: 0.012), thick: 0.016, screws: 0.07, dark)
        for i in 0..<4 { c.lamp(arms, -0.045 + Float(i) * 0.030, 0.036, radius: 0.0052, 0x37C84A) { _ in false } }
        c.knob(arms, -0.042, -0.012, radius: 0.017, at: -60, caption: "VERZUG", capSize: 0.0034, marks: 5, .ebonite)
        c.knob(arms, 0.012, -0.012, radius: 0.012, at: 40, caption: "STURZ", capSize: 0.0034, marks: 4, .ebonite)
        c.guarded(arms, 0.058, -0.004, "WAFFEN\nEIN", capSize: 0.0030)
        c.label("ZÜNDERSCHALTKASTEN", arms, 0, -0.062, size: 0.0040)
    }

    // MARK: Consoles

    private static func leftSideFw190(_ c: inout CockpitBuilder, _ grey: Finish, _ dark: Finish) {
        let top = c.console(-1, inner: 0.218, outer: 0.398, top: -0.462, bottom: -0.96, from: -0.52, to: 0.30, grey)
        // Throttle: a grey ribbed grip that lies across the slot.
        let slot = c.box(top.moved(-0.052, 0.255), 0.062, 0.250, 0.022, corner: 0.010, round: 0.004, dark)
        c.painted(slot, [Float2(-0.004, -0.112), Float2(0.004, -0.112), Float2(0.004, 0.112), Float2(-0.004, 0.112)], 0x050505)
        for (y, name) in [(Float(-0.088), "AUS"), (-0.036, "ANLASSEN"), (0.040, "STEIGEN"), (0.094, "START")] { c.label(name, slot, 0.018, y, size: 0.0040, turned: 90) }
        let hub = slot.moved(0, 0, -0.03)
        c.moving(.turn(hub.origin, -hub.right) { -34 + $0.throttleLever * 68 }) { c in
            c.strap([hub.point(0, 0, 0), hub.point(0, 0, 0.125)], normal: hub.right, width: 0.016, thick: 0.005, bends: false, .steel)
            let grip = Place(origin: hub.point(-0.020, 0, 0.132), right: hub.up, up: hub.out)
            let ribs = (0...12).flatMap { i -> [(Float, Float)] in [(0.0165, 0.004 + Float(i) * 0.006), (0.0150, 0.0065 + Float(i) * 0.006)] }
            c.turned(grip, [(0.0001, 0), (0.0145, 0), (0.0165, 0.002)] + ribs + [(0.0165, 0.084), (0.0145, 0.087), (0.0001, 0.087)], sides: 24, Finish(.paint, 0xA9ABA6, gloss: 0.38, wear: 0.25), wornEdges: false)
        }

        // Ignition, emergency power, and what cuts the electrics.
        let start = c.box(top.moved(0.036, 0.300), 0.094, 0.132, 0.014, corner: 0.010, dark)
        c.knob(start, -0.012, 0.022, radius: 0.019, at: 60, marks: 4, .ebonite)
        for (a, name) in [(Float(-135), "0"), (-45, "M1"), (45, "M2"), (135, "M1+2")] {
            let spot = Painter.onDial(0.036, a)
            c.label(name, start, -0.012 + spot.x, 0.022 + spot.y, size: 0.0040)
        }
        c.toggle(start, 0.030, -0.034, "MW 50", capSize: 0.0036, isOn: false) { $0.boost > 0.02 }
        c.button(start, -0.022, -0.036, radius: 0.0095, caption: "NETZ AUS", capSize: 0.0034, .red)

        // Wheels and flaps: lamps in three columns, push buttons below them.
        let lights = c.box(top.moved(-0.004, 0.082), 0.150, 0.082, 0.014, corner: 0.010, dark)
        for (x, name) in [(Float(-0.046), "LINKS"), (0, "KLAPPEN"), (0.046, "RECHTS")] { c.label(name, lights, x, 0.032, size: 0.0040) }
        for x: Float in [-0.046, 0.046] {
            c.lamp(lights, x, 0.016, radius: 0.0062, 0xE02A18) { $0.gear < 0.02 }
            c.lamp(lights, x, -0.022, radius: 0.0062, 0x37C84A) { $0.gear > 0.98 }
        }
        c.lamp(lights, 0, 0.016, radius: 0.0062, 0xE02A18) { $0.flaps < 0.02 }
        c.lamp(lights, 0, -0.003, radius: 0.0062, 0xE8A020) { $0.flaps > 0.1 && $0.flaps < 0.7 }
        c.lamp(lights, 0, -0.022, radius: 0.0062, 0x37C84A) { $0.flaps > 0.95 }
        for (y, name) in [(Float(0.016), "EIN"), (-0.003, "START"), (-0.022, "AUS")] { c.label(name, lights, 0.021, y, size: 0.0030) }
        let keys = c.box(top.moved(-0.004, -0.010), 0.150, 0.078, 0.014, corner: 0.010, dark)
        c.label("FAHRWERK", keys, -0.042, 0.030, size: 0.0040)
        c.label("LANDEKLAPPEN", keys, 0.034, 0.030, size: 0.0040)
        for (x, name) in [(Float(-0.057), "EIN"), (-0.027, "AUS"), (0.004, "EIN"), (0.034, "START"), (0.063, "AUS")] {
            c.button(keys, x, 0.004, radius: 0.0088, caption: name, capSize: 0.0036, x < -0.04 || x == 0.004 ? Finish(.paint, 0x8E1F16, gloss: 0.4, wear: 0.1) : x == 0.034 ? Finish(.paint, 0xB88A1A, gloss: 0.4, wear: 0.1) : Finish(.paint, 0x2F7A44, gloss: 0.4, wear: 0.1))
        }

        // Tailplane trim, radio, primer.
        let trim = c.box(top.moved(0.036, -0.108), 0.088, 0.088, 0.014, corner: 0.010, dark)
        c.mount(.gaugeGerman("HÖHENFLOSSE", unit: "GRAD", [(-5, -90), (5, 90)], every: 1, numbers: [-5, 0, 5], radius: 0.0200) { $0.stick.y * 1.5 + 0.5 }, on: trim, -0.014, 0.012, .german())
        c.toggle(trim, 0.030, 0.012, "TRIMM", capSize: 0.0034)
        let radio = c.box(top.moved(-0.040, -0.196), 0.096, 0.112, 0.026, corner: 0.010, round: 0.003, Finish(.crackle, 0x4B4F52, gloss: 0.2, wear: 0.4))
        c.label("FuG 16 ZY", radio, 0, 0.044, size: 0.0048)
        c.knob(radio, -0.020, 0.014, radius: 0.017, at: -50, caption: "FREQUENZ", capSize: 0.0032, marks: 4, .ebonite)
        c.knob(radio, 0.026, 0.016, radius: 0.012, at: 30, caption: "LAUT", capSize: 0.0032, marks: 7, .ebonite)
        c.toggles(radio, -0.020, -0.030, apart: 0.022, ["Y", "ZF", "FT"], capSize: 0.0032)
        c.turned(top.moved(0.052, -0.215), [(0.016, 0), (0.016, 0.004), (0.008, 0.008), (0.008, 0.060), (0.020, 0.064), (0.023, 0.074), (0.019, 0.084), (0.0001, 0.087)], sides: 26, Finish(.paint, 0xC9C4B0, gloss: 0.4, wear: 0.2))
        c.label("EINSPRITZPUMPE", top, 0.052, -0.248, size: 0.0040)

        // The wall above.
        c.panelLamp(Float3(-0.374, -0.300, -0.300), toward: Float3(0.30, -0.22, -0.50))
        c.placard(c.wall(-1, -0.325, -0.020, off: 0.014), 0, 0, 0.140, 0.076) { p in
            p.fill(0x1B1D1F)
            p.text("ZULÄSSIGE GESCHWINDIGKEIT", Float2(0, 0.028), size: 0.0048, 0xE2574A)
            for (i, row) in ["HÖHE  km     9     7     5     3     2", "km/h       500   600   700   800   850", "FAHRWERK 300    KLAPPEN 300"].enumerated() { p.text(row, Float2(0, 0.012 - Float(i) * 0.0155), size: 0.0046, Ink.white) }
        }
        c.pipes(-1, [-0.232, -0.246], from: -0.50, to: 0.42, radius: 0.0050, clamps: .gunMetal, Finish(.rubber, 0x202122, gloss: 0.2, wear: 0))
        c.pipes(-1, [-0.410], from: -0.50, to: 0.42, radius: 0.0055, Finish(.paint, Bezel.GermanPipe.fuel, gloss: 0.35, wear: 0.3))
        c.pocket(c.wall(-1, -0.345, 0.190), 0.150, 0.115)
    }

    private static func rightSideFw190(_ c: inout CockpitBuilder, _ grey: Finish, _ dark: Finish) {
        let top = c.console(1, inner: 0.218, outer: 0.398, top: -0.462, bottom: -0.96, from: -0.52, to: 0.30, grey)
        // Clock and compass card lie at the front, tipped toward him.
        let front = c.box(top.moved(0, 0.334).leaned(-14), 0.150, 0.092, 0.022, corner: 0.010, dark)
        c.mount(.clockGerman(), on: front, -0.036, 0.004, .german())
        c.placard(front, 0.036, 0.004, 0.056, 0.066) { p in
            p.fill(0xD9D5C4)
            p.text("DEVIATION", Float2(0, 0.0275), size: 0.0040, 0x181818)
            for (i, row) in [("N", "358"), ("O", "91"), ("S", "181"), ("W", "269")].enumerated() {
                p.text(row.0, Float2(-0.014, 0.015 - Float(i) * 0.0135), size: 0.0058, 0x181818)
                p.text(row.1, Float2(0.010, 0.015 - Float(i) * 0.0135), size: 0.0058, 0x9A1C14)
            }
        }
        let start = c.box(top.moved(0, 0.232), 0.150, 0.092, 0.014, corner: 0.010, dark)
        c.guarded(start, -0.048, 0.006, "ANLASSER", capSize: 0.0034)
        c.toggles(start, -0.012, 0.008, apart: 0.026, ["LICHTM.", "BATTERIE", "HEIZUNG"], capSize: 0.0032)
        c.label("BORDNETZ", start, 0.014, 0.034, size: 0.0040)

        // The circuit breakers lie under two hinged lids; the front one stands open.
        let field = c.box(top.moved(0, -0.010), 0.160, 0.330, 0.016, corner: 0.008, dark)
        let names = [["REVI", "MG 131", "MG 151", "BOMBEN"], ["FuG 16", "FuG 25", "PEIL-G.", "KENNL."], ["KRST.-V.", "KRST.-H.", "MW 50", "STAUR."]]
        for (row, line) in names.enumerated() {
            for (i, name) in line.enumerated() {
                let x = -0.057 + Float(i) * 0.038, y = 0.134 - Float(row) * 0.050
                c.box(field.moved(x, y), 0.021, 0.030, 0.007, corner: 0.003, .ebonite)
                c.button(field.moved(0, 0, 0.007), x, y + 0.0065, radius: 0.0052, collar: false, Finish(.paint, 0xC9C6BA, gloss: 0.4, wear: 0.05))
                c.button(field.moved(0, 0, 0.005), x, y - 0.0070, radius: 0.0052, collar: false, .ebonite)
                c.label(name, field, x, y - 0.0205, size: 0.0032)
            }
        }
        let hinge = field.moved(0.076, 0.084)
        c.slab(Place(origin: hinge.origin, right: hinge.up, up: simd_normalize(hinge.out + hinge.right * 0.25)), [Float2(-0.076, 0.004), Float2(0.076, 0.004), Float2(0.076, 0.105), Float2(-0.076, 0.105)], height: 0.004, grey)
        let lid = c.plate(field.moved(0, -0.082), CockpitBuilder.rectangle(0.150, 0.146, corner: 0.010), thick: 0.006, screws: 0.06, grey)
        c.label("SELBSTSCHALTER", lid, 0, 0.030, size: 0.0056)
        c.box(lid.moved(-0.050, -0.010), 0.014, 0.040, 0.010, corner: 0.004, .ebonite)
        c.placard(lid, 0.018, -0.022, 0.078, 0.040) { p in
            p.fill(0xD9D5C4)
            for (i, row) in ["V 24   GERÄTELEUCHTEN", "D 1     STAUROHRHEIZUNG", "E 14   TRIMMUNG"].enumerated() { p.text(row, Float2(0, 0.0115 - Float(i) * 0.0115), size: 0.0040, 0x181818) }
        }
        c.box(top.moved(0, -0.268), 0.150, 0.100, 0.034, corner: 0.012, round: 0.004, Finish(.crackle, 0x4B4F52, gloss: 0.2, wear: 0.4))
        c.label("FuG 25a", top.moved(0, 0, 0.034), 0, -0.236, size: 0.0050)
        c.knob(top.moved(0, 0, 0.034), -0.030, -0.268, radius: 0.015, at: 30, marks: 2, .ebonite)
        c.lamp(top.moved(0, 0, 0.034), 0.030, -0.268, radius: 0.0050, 0xE8E4D4) { _ in false }

        // Crank of the hood on the wall, and the red lever that throws it off.
        let crank = c.wall(1, -0.310, -0.320, off: 0.006)
        c.turned(crank, [(0.030, 0), (0.030, 0.012), (0.024, 0.018), (0.0001, 0.018)], sides: 26, grey)
        c.strap([crank.point(0, 0, 0.022), crank.point(0.052, -0.050, 0.022)], normal: crank.out, width: 0.016, thick: 0.006, bends: false, .steel)
        c.turned(crank.moved(0.052, -0.050, 0.022), [(0.008, 0), (0.010, 0.006), (0.0125, 0.020), (0.010, 0.040), (0.0001, 0.043)], sides: 20, .ebonite)
        c.label("HAUBE\nAUF     ZU", c.wall(1, -0.256, -0.320, off: 0.001), 0, 0.004, size: 0.0050)
        c.lever(c.wall(1, -0.262, -0.440, off: 0.006), 0, 0, length: 0.068, along: 0, knob: .bar, size: 0.015, shaft: .red, .red) { _ in -52 }
        c.label("HAUBENNOTABWURF", c.wall(1, -0.240, -0.180, off: 0.001), 0, 0, size: 0.0046, ink: 0xE0B8A8)
        c.panelLamp(Float3(0.376, -0.330, -0.420), toward: Float3(-0.35, -0.16, -0.45))
        c.hose([Float3(0.352, -0.500, -0.540), Float3(0.205, -0.520, -0.440), Float3(0.200, -0.560, -0.250), Float3(0.205, -0.480, -0.020), Float3(0.190, -0.400, 0.070)], Finish(.rubber, 0x3F4A50, gloss: 0.2, wear: 0))
        c.pipes(1, [-0.405, -0.418], from: -0.50, to: 0.42, radius: 0.0048, Finish(.paint, Bezel.GermanPipe.oxygen, gloss: 0.35, wear: 0.3))
        c.pipes(1, [-0.228], from: -0.50, to: 0.42, radius: 0.0055, clamps: .gunMetal, Finish(.rubber, 0x202122, gloss: 0.2, wear: 0))
        c.compassCardGerman(c.wall(1, -0.306, -0.060, off: 0.004))
    }

    // MARK: Behind the pilot

    /// The head armour hangs in the hood on a frame of tubes and slides with it.
    private static func behindFw190(_ c: inout CockpitBuilder, _ grey: Finish, _ dark: Finish) {
        let steel = grey.dyed(0x3C4044)
        let head = Place.behind(0, -0.030, 0.318, tilt: 14)
        c.slab(head, CockpitBuilder.softened([Float2(-0.165, -0.150), Float2(0.165, -0.150), Float2(0.170, -0.040), Float2(0.120, 0.070), Float2(0.075, 0.170), Float2(-0.075, 0.170), Float2(-0.120, 0.070), Float2(-0.170, -0.040)], radius: 0.045), height: 0.013, round: 0.003, steel)
        c.headrest(head.moved(0, 0.015, 0.032), 0.165, 0.130, plate: steel, pad: Finish(.leather, 0x4A3426, gloss: 0.24, wear: 0.3))
        for side: Float in [-1, 1] {
            c.tube([head.point(side * 0.060, 0.150, -0.006), Float3(side * 0.110, 0.060, 0.560), Float3(side * 0.180, -0.150, 0.760)], radius: 0.010, grey)
            c.tube([head.point(side * 0.135, -0.110, -0.006), Float3(side * 0.180, -0.150, 0.760)], radius: 0.009, grey)
            c.tube([head.point(side * 0.150, -0.060, 0.004), Float3(side * 0.318, -0.165, 0.300)], radius: 0.008, grey)
        }
        c.tube([Float3(-0.110, 0.060, 0.560), Float3(0.110, 0.060, 0.560)], radius: 0.009, grey)
        c.slab(.behind(0, -0.37, 0.330, tilt: 9), CockpitBuilder.softened([Float2(-0.25, -0.22), Float2(0.25, -0.22), Float2(0.25, 0.13), Float2(0.19, 0.19), Float2(-0.19, 0.19), Float2(-0.25, 0.13)], radius: 0.04), height: 0.008, steel)

        let deck = Place.flat(0, -0.186, 0.98)
        c.slab(deck, CockpitBuilder.softened([Float2(-0.315, 0.58), Float2(-0.300, 0.30), Float2(-0.225, -0.05), Float2(-0.060, -0.56), Float2(0.060, -0.56), Float2(0.225, -0.05), Float2(0.300, 0.30), Float2(0.315, 0.58)], radius: 0.02), height: 0.010, grey)
        for y: Float in [0.38, 0.14, -0.10] { c.bar([deck.point(-0.225 - y * 0.12, y, 0.012), deck.point(0.225 + y * 0.12, y, 0.012)], width: 0.022, depth: 0.012, grey.dyed(0x42464A)) }
        let hatch = c.plate(deck.moved(0, 0.26, 0.010), CockpitBuilder.rectangle(0.26, 0.17, corner: 0.03), thick: 0.004, screws: 0.05, dark)
        c.label("FuG 16 ZY", hatch, 0, 0.02, size: 0.0085, turned: 180)
        c.box(deck.moved(0, 0.02, 0.010), 0.17, 0.15, 0.055, corner: 0.010, round: 0.004, dark)
    }
}
