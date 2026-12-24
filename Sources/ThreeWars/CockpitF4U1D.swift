import Foundation
import simd

/// Vought F4U-1D Corsair, 1944-45, with the one-piece hood. Places on the panel, in mm from its middle, were measured on a
/// preserved aircraft.
extension Cockpits {
    static func f4u1d(_ c: inout CockpitBuilder) {
        let green = Finish(.paint, 0x6F7436, gloss: 0.26, wear: 0.40)
        let blueGreen = Finish(.paint, 0x4F6B4E, gloss: 0.26, wear: 0.35)
        let black = Finish(.paint, 0x28282A, gloss: 0.22, wear: 0.45)
        let panel = Finish(.crackle, 0x1E1D1B, gloss: 0.20, wear: 0.35)
        let box = Finish(.paint, 0x1B1B1C, gloss: 0.32, wear: 0.50)
        c.lamps = [Float3(-0.40, -0.26, -0.50), Float3(0.40, -0.26, -0.50)]

        // MARK: The room. There is no floor, only a trough for each foot
        c.walls([
            (-1.06, [(0.300, -0.250), (0.375, -0.36), (0.420, -0.58), (0.39, -0.92), (0.26, -1.22)]),
            (-0.76, [(0.368, -0.212), (0.436, -0.36), (0.474, -0.58), (0.44, -0.92), (0.30, -1.22)]),
            (-0.44, [(0.390, -0.180), (0.452, -0.36), (0.486, -0.58), (0.45, -0.92), (0.31, -1.22)]),
            (0.02, [(0.398, -0.175), (0.456, -0.36), (0.488, -0.58), (0.45, -0.92), (0.31, -1.22)]),
            (0.52, [(0.366, -0.175), (0.424, -0.36), (0.456, -0.58), (0.42, -0.92), (0.29, -1.22)]),
        ], green, frames: green.dyed(0x656A31), stringers: [1], rivetedTo: -0.60)
        c.floor(-1.215, [(-1.05, 0.30), (0.51, 0.32)], green.dyed(0x3E4424))
        for side: Float in [-1, 1] {
            let across = [Float2(-0.078, 0.036), Float2(-0.074, 0.036), Float2(-0.072, 0), Float2(0.072, 0), Float2(0.074, 0.036), Float2(0.078, 0.036)]
            c.skin([Float(-1.02), -0.08].map { z in across.map { Float3(side * 0.165 + $0.x, -1.075 + $0.y, z) } }, blueGreen, side: .pilot, crease: 30)
        }
        // What shows between them: frames, control rods, pipes.
        for z: Float in [-0.90, -0.60, -0.30] { c.bar([Float3(-0.28, -1.155, z), Float3(0.28, -1.155, z)], width: 0.040, depth: 0.030, isPlain: true, green) }
        for (x, finish) in [(Float(-0.045), Finish.aluminium), (0.050, blueGreen)] { c.tube([Float3(x, -1.105, -1.02), Float3(x, -1.105, 0.05)], radius: 0.011, sides: 9, finish) }

        canopyF4U(&c, green, black)
        c.coaming(
            edge: [Float3(0, -0.119, -0.690), Float3(0.11, -0.127, -0.690), Float3(0.21, -0.156, -0.692), Float3(0.30, -0.214, -0.695), Float3(0.365, -0.292, -0.695), Float3(0.408, -0.385, -0.690), Float3(0.424, -0.470, -0.685)],
            front: [Float3(0, -0.158, -0.985), Float3(0.09, -0.158, -0.975), Float3(0.165, -0.160, -0.920), Float3(0.25, -0.170, -0.80), Float3(0.325, -0.180, -0.67), Float3(0.385, -0.215, -0.58), Float3(0.430, -0.330, -0.56)],
            roll: 0.0155, drop: (0.010, 0.060), Finish(.crackle, 0x201E1C, gloss: 0.10, wear: 0.15), lip: Finish(.leather, 0x201E1C, gloss: 0.22, wear: 0.05))
        c.mark8(ahead: 0.530, top: -0.066, glass: .loose(0.150, 0.118), elbow: Float3(1, 0.10, -0.55), hasPad: false, tail: 0.100)

        panelF4U(&c, panel, box)
        lowerF4U(&c, box, blueGreen)
        leftSideF4U(&c, black, box)
        rightSideF4U(&c, black, box)

        // MARK: Hands, feet, seat
        c.stick(foot: Float3(0, -1.10, -0.32), hand: Float3(0, -0.490, -0.425), .american, tube: Finish(.paint, 0x4F7274, gloss: 0.35, wear: 0.3))
        c.pedals(y: -0.90, z: -0.99, apart: 0.165, blueGreen)
        c.seat(y: -0.85, z: 0.14, width: 0.46, back: 0.56, blueGreen, cushion: Finish(.cloth, 0x6B6848, gloss: 0.05, wear: 0))
        behindF4U(&c, green, blueGreen)
    }

    /// Between two steep posts a narrow pane, held by the same posts the plate of the sight; a curved pane at each side.
    private static func canopyF4U(_ c: inout CockpitBuilder, _ green: Finish, _ black: Finish) {
        let frame = Finish(.paint, 0x232322, gloss: 0.28, wear: 0.50), rubber = Finish(.rubber, 0x151515, gloss: 0.2, wear: 0)
        let bow = CockpitBuilder.arch(z: -0.470, half: 0.388, sill: -0.180, top: 0.152, square: 2.3, lean: 0.035, points: 28)
        let base = Float3(0.146, -0.150, -0.935), top = CockpitBuilder.crossing(bow, x: 0.082)
        func at(_ side: Float, _ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
        c.pane([at(-1, base), base, top] + bow.filter { abs($0.x) < 0.082 }.reversed() + [at(-1, top)], tint: 0xE7F0EA)
        for side: Float in [-1, 1] {
            let post = [at(side, base), at(side, top)], hoop = bow.filter { $0.x >= 0.082 }.reversed().map { at(side, $0) }
            c.sidePane(from: post, to: hoop, bulge: 0.022)
            c.bar(post, width: 0.030, depth: 0.050, frame)
            for edge: Float in [-0.010, 0.010] { // two rows of rivets
                let shift = Float3(side * edge, 0, 0), toEye = simd_normalize(-simd_mix(post[0], post[1], Float3(repeating: 0.5)))
                c.rivets(post[0] + shift + toEye * 0.0255, post[1] + shift + toEye * 0.0255, normal: toEye, every: 0.034, frame)
            }
            c.bar([post[0] - Float3(side * 0.018, 0, 0.012), post[1] - Float3(side * 0.018, 0.004, 0.010)], width: 0.007, depth: 0.030, isPlain: true, rubber)
            c.bar([at(side, base), at(side, Float3(0.262, -0.168, -0.76)), hoop[0]], width: 0.028, depth: 0.03, bends: true, screws: 0.065, frame)
            // What holds the plate of the sight.
            let plate = Place.facing(0, 0, -0.530, tilt: -42)
            for y: Float in [-0.036, 0.036] {
                let edge = plate.point(side * 0.072, y, 0), t = (edge.z - base.z) / (top.z - base.z)
                c.strap([edge, at(side, simd_mix(base, top, Float3(repeating: t))) + Float3(0, 0, 0.012)], normal: plate.out, width: 0.016, thick: 0.006, bends: false, .gunMetal)
            }
        }
        c.bar([at(-1, base), base], width: 0.020, depth: 0.03, isPlain: true, frame)
        c.bar(bow, width: 0.034, depth: 0.040, screws: 0.090, frame)

        // The hood, blown in one piece; its front bow is green, with big bolts.
        let hood = [(Float(-0.446), Float(0.396), Float(0.168)), (-0.24, 0.404, 0.205), (0.0, 0.404, 0.222), (0.26, 0.392, 0.210), (0.52, 0.366, 0.170)].map { CockpitBuilder.arch(z: $0, half: $1, sill: -0.180, top: $2, square: 2.3, lean: $0 < -0.3 ? 0.035 : 0, points: 28) }
        c.dome(hood)
        c.bar(hood[0], width: 0.026, depth: 0.030, screws: 0.078, green)
        c.bar(hood[4], width: 0.030, depth: 0.024, isPlain: true, screws: 0.09, green)
        c.tube([Float3(0, 0.158, -0.400), Float3(0, 0.140, -0.372), Float3(0, 0.106, -0.340)], radius: 0.0055, bends: true, Finish(.paint, 0x1D1E1F, gloss: 0.35, wear: 0.4))
        c.box(.facing(0, 0.161, -0.396, tilt: 20), 0.034, 0.024, 0.006, corner: 0.005, green)
        for side: Float in [-1, 1] {
            c.bar(hood.map { at(side, Float3($0[$0.count - 1].x, -0.180, $0[0].z)) }, width: 0.030, depth: 0.028, screws: 0.10, green)
            c.bar([Float3(side * 0.381, -0.204, -0.425), Float3(side * 0.381, -0.204, 0.495)], width: 0.020, depth: 0.010, isPlain: true, green.dyed(0x5C6130))
            for i in 0..<5 { // the track, in short lengths
                let z = -0.33 + Float(i) * 0.115
                c.box(.wall(side, side * 0.372, -0.204, z), 0.104, 0.014, 0.004, corner: 0, .steel)
            }
            // Pull these and the hood flies away.
            let grip = Float3(side * 0.376, -0.122, -0.418), way = simd_normalize(Float3(-side * 0.50, -0.70, 0.50)), red = Finish(.paint, 0x9E242C, gloss: 0.4, wear: 0.35)
            c.box(Place(origin: grip, right: Float3(0, 0, -side), up: Float3(0, 1, 0)), 0.036, 0.030, 0.014, corner: 0.006, green)
            c.tube([grip, grip + way * 0.016], radius: 0.0105, sides: 12, green)
            c.tube([grip + way * 0.012, grip + way * 0.068], radius: 0.0075, sides: 12, red)
            c.tube([grip + way * 0.066, grip + way * 0.074], radius: 0.0105, sides: 12, red)
            let cable = hood[0].filter { $0.x > 0 && $0.y > -0.11 && $0.y < 0.06 }.reversed().map { at(side, Float3($0.x - 0.017, $0.y, $0.z + 0.006)) }
            c.tube(Array(cable), radius: 0.0016, sides: 6, .steel)
        }
    }

    // MARK: The panel

    private static func panelF4U(_ c: inout CockpitBuilder, _ finish: Finish, _ box: Finish) {
        let arch = (0...30).map { i -> Float2 in
            let a = Float.pi * Float(i) / 30
            return Float2((cos(a) < 0 ? -1 : 1) * pow(abs(cos(a)), 2 / 2.25) * 0.432, pow(sin(a), 2 / 2.25) * 0.330 - 0.188)
        }
        let foot: [Float2] = [Float2(-0.432, -0.188), Float2(0.268, -0.188), Float2(0.284, -0.232), Float2(0.384, -0.232), Float2(0.402, -0.188), Float2(0.432, -0.188)]
        let panel = c.plate(.facing(0, -0.280, -0.750, tilt: 2), arch.dropFirst().dropLast() + foot, thick: 0.005, screws: 0.120, finish)
        func mount(_ dial: Dial, _ x: Float, _ y: Float, knob: (Float, Float)? = nil) {
            c.mount(dial, on: panel, x / 1_000, y / 1_000)
            if let knob { c.setter(panel, knob.0 / 1_000, knob.1 / 1_000) }
        }
        mount(.radialTachometerUS(good: 20...25, redline: 27), -322, -60)
        mount(.altimeterUS(), -230, 0, knob: (-272, -30))
        mount(.directionalGyroUS(), -112, 10, knob: (-112, -44))
        mount(.remoteCompassNavy(course: 90), 0, -22, knob: (-36, -62))
        mount(.gyroHorizonNavy(inches: 3.3, isMarkedCaged: true), 117, -6, knob: (118, -66))
        mount(.clockNavy(hours: 24), 250, -20, knob: (228, -66))
        mount(.radialManifoldUS(good: 30...40, redline: 53.5), -214, -102)
        mount(.airspeedNavy(), -110, -122)
        mount(.turnAndBankUS(), -4, -130)
        mount(.climbUS(), 104, -128, knob: (74, -172))
        mount(.cylinderHeadUS([(0, -62), (100, -35), (200, 0), (300, 40), (350, 58)]), 218, -130)
        mount(.engineUnitUS(), 334, -180)
        c.label("F4U-1D", panel, -0.230, 0.056, size: 0.013)
        c.lamp(panel, -0.150, 0.092, radius: 0.0060, 0xE02A18, caption: "STALL", capSize: 0.0036) { $0.isStalling }
        c.lamp(panel, -0.106, 0.100, radius: 0.0060, 0xE8A020, caption: "CARB AIR", capSize: 0.0036) { $0.onFire }
        c.lamp(panel, 0.172, 0.082, radius: 0.0060, 0xE8A020, caption: "FUEL", capSize: 0.0036) { $0.fuel < 50 / 237 }
        // The selector of the drop tanks, a red pointer.
        let selector = panel.moved(-0.342, -0.146)
        c.turned(selector, [(0.034, 0), (0.034, 0.004), (0.030, 0.007), (0.0001, 0.007)], sides: 36, box)
        c.label("DROPPABLE", selector.moved(0, 0, 0.007), 0, 0.024, size: 0.0046)
        c.label("TANK", selector.moved(0, 0, 0.007), 0, 0.0165, size: 0.0046)
        c.label("ATTACK", selector.moved(0, 0, 0.007), 0.012, 0.002, size: 0.0032)
        c.slab(selector.moved(0, 0, 0.007).turned(155), CockpitBuilder.softened([Float2(-0.008, -0.010), Float2(0.008, -0.010), Float2(0.006, 0.044), Float2(-0.006, 0.044)], radius: 0.005), height: 0.013, round: 0.003, Finish(.paint, 0xC0303A, gloss: 0.4, wear: 0.35))

        // Switches for guns and bombs stand on the roll at both sides of the sight.
        let arms = c.box(.facing(-0.176, -0.130, -0.735, tilt: 16, turn: 6), 0.170, 0.060, 0.034, corner: 0.006, box)
        c.guarded(arms, -0.070, 0.004, "MASTER", capSize: 0.0030)
        c.toggles(arms, -0.040, 0.006, apart: 0.0215, ["L GUNS", "R GUNS", "LEFT", "CENTER", "RIGHT", "NOSE"], capSize: 0.0026)
        c.label("GUNS          BOMBS", arms, 0.010, 0.0235, size: 0.0034)
        let aim = c.box(.facing(0.180, -0.127, -0.738, tilt: 16, turn: -6), 0.105, 0.056, 0.034, corner: 0.006, box)
        c.toggles(aim, -0.034, 0.004, apart: 0.022, ["SIGHT", "CAMERA"], capSize: 0.0028)
        c.knob(aim, 0.030, 0.003, radius: 0.011, at: 40, caption: "RHEOSTAT", capSize: 0.0028, marks: 6)
        c.box(.facing(0, -0.158, -0.612), 0.050, 0.030, 0.090, corner: 0.008, round: 0.003, box)
        c.panelLamp(Float3(-0.425, -0.345, -0.590), toward: Float3(0.55, 0.03, -0.42))
        c.panelLamp(Float3(0.425, -0.345, -0.590), toward: Float3(-0.55, 0.03, -0.42))
    }

    /// The narrow pedestal, the air duct and the frames around it.
    private static func lowerF4U(_ c: inout CockpitBuilder, _ box: Finish, _ blueGreen: Finish) {
        let pedestal = c.box(.facing(-0.020, -0.625, -0.790, tilt: 6), 0.125, 0.270, 0.050, corner: 0.006, box)
        c.toggles(pedestal, -0.044, 0.108, apart: 0.022, ["PITOT", "GUN HT", "FORM", "RUN"], capSize: 0.0028)
        for side: Float in [-1, 1] { // these charge the guns
            c.turned(pedestal.moved(side * 0.036, 0.058), [(0.010, 0), (0.010, 0.004), (0.006, 0.006), (0.006, 0.016), (0.0140, 0.018), (0.0150, 0.022), (0.0150, 0.032), (0.0120, 0.035), (0.0001, 0.036)], sides: 26, .steel)
            c.label(side < 0 ? "CHARGE\nLEFT" : "CHARGE\nRIGHT", pedestal, side * 0.036, 0.034, size: 0.0032)
        }
        c.notice(pedestal, 0, 0.004, 0.110, 0.018, ["DO NOT CHARGE GUNS", "WITH WINGS FOLDED"], size: 0.0040)
        c.knob(pedestal, -0.032, -0.032, radius: 0.012, at: 20, caption: "PANEL LT", capSize: 0.0030, marks: 5)
        c.knob(pedestal, 0.032, -0.032, radius: 0.012, at: -60, caption: "SIDE LT", capSize: 0.0030, marks: 5)
        c.wheel(pedestal, 0, -0.094, radius: 0.034, box, spokes: 4)
        // Frames carry the panel; the duct brings warm air.
        for side: Float in [-1, 1] { c.bar([Float3(side * 0.258, -0.475, -0.780), Float3(side * 0.264, -1.14, -0.780)], width: 0.034, depth: 0.026, isPlain: true, blueGreen) }
        c.box(.facing(0.105, -0.535, -0.800), 0.090, 0.085, 0.060, corner: 0.006, blueGreen)
        c.hose([Float3(0.268, -0.480, -0.770), Float3(0.262, -0.62, -0.745), Float3(0.286, -0.80, -0.68), Float3(0.292, -0.98, -0.60), Float3(0.275, -1.12, -0.56)], radius: 0.030, Finish(.rubber, 0x1A1A1A, gloss: 0.24, wear: 0))
        c.pipes(-1, [-0.72, -0.74, -0.76], from: -1.00, to: -0.40, radius: 0.0050, Finish(.paint, 0xB59A2E, gloss: 0.3, wear: 0.3))
        c.pipes(1, [-0.72, -0.745], from: -1.00, to: -0.40, radius: 0.0060, .aluminium)
        c.box(.facing(0, -0.487, -0.705), 0.440, 0.012, 0.012, corner: 0.004, box)          // the chart board, pushed in
    }

    // MARK: The sides

    private static func leftSideF4U(_ c: inout CockpitBuilder, _ black: Finish, _ box: Finish) {
        let knob = Finish(.paint, 0x141414, gloss: 0.5, wear: 0.25), red = Finish(.paint, 0xC0303A, gloss: 0.4, wear: 0.35), light = Finish(.paint, 0xD8D8D0, gloss: 0.4, wear: 0.2)
        let quadrant = c.wall(-1, -0.425, -0.335, off: 0.014)
        c.quadrant(quadrant, width: 0.205, height: 0.145, box, sweep: 60, [
            (.disc, 0.013, 0.108, .red, "", { _ in 0.72 }),
            (.ball, 0.012, 0.114, knob, "", { $0.boost > 0.1 ? 0.95 : 0.5 }),
            (.disc, 0.016, 0.116, knob, "", { $0.throttleLever * 0.35 + 0.55 }),
            (.barrel, 0.024, 0.132, knob, "", { $0.throttleLever }),
        ])
        c.label("MIXTURE  SUPERCH  PROP  THROTTLE", quadrant.moved(0, 0, 0.1095), 0, 0.020, size: 0.0042)
        c.pipes(-1, [-0.372, -0.388], from: -0.95, to: 0.46, radius: 0.0050, .rubber)

        // The flap lever runs along a quarter circle that stands well back from the panel.
        let plate = Place.facing(-0.392, -0.455, -0.590, tilt: 14, turn: 20), radius: Float = 0.105
        let fan = [Float2(-0.022, -0.030)] + (0...14).map { Painter.onDial(radius, 18 + Float($0) * 10) } + [Float2(-0.022, -radius * 0.9)]
        let flaps = c.slab(plate, CockpitBuilder.softened(fan, radius: 0.008), height: 0.008, box)
        for (i, name) in ["UP", "10", "20", "30", "40", "50"].enumerated() {
            let a = 34 + Float(i) * 21, spot = Painter.onDial(radius * 0.84, a), tick = [Painter.onDial(radius * 0.93, a), Painter.onDial(radius * 0.99, a)]
            c.label(name, flaps, spot.x, spot.y, size: 0.0056)
            let across = simd_normalize(Float2(tick[0].y, -tick[0].x)) * 0.0006
            c.painted(flaps, [tick[0] - across, tick[1] - across, tick[1] + across, tick[0] + across], Ink.white)
        }
        c.label("FLAPS", flaps, 0.030, -0.006, size: 0.0056)
        c.moving(.turn(flaps.origin, -flaps.out) { 34 + $0.flapLever * 105 }) { c in
            c.turned(flaps, [(0.013, 0), (0.013, 0.006), (0.008, 0.009), (0.0001, 0.009)], sides: 20, .steel)
            c.strap([flaps.point(0, 0, 0.004), flaps.point(0, radius * 0.6, 0.005), flaps.point(0, radius + 0.030, 0.012)], normal: flaps.out, width: 0.011, thick: 0.004, bends: false, .steel)
            c.box(flaps.moved(0, radius + 0.034, 0.004), 0.036, 0.017, 0.016, corner: 0.006, round: 0.003, knob)
        }

        // Low and forward: the lever of the wheels and two small windows that show where they are.
        let low = c.plate(.facing(-0.332, -0.684, -0.650, tilt: 34, turn: 16), CockpitBuilder.rectangle(0.190, 0.190, corner: 0.010), thick: 0.014, black)
        for (x, name, reads) in [(Float(0.004), "TAIL\nWHEEL", { (r: PanelReadings) in min(1, r.gear * 1.15) }), (0.046, "LANDING\nGEAR", { $0.gear })] {
            let window = c.box(low.moved(x, 0.020), 0.032, 0.080, 0.006, corner: 0.004, box)
            c.placard(window, 0, 0, 0.022, 0.068) { p in
                p.fill(0x0C0C0D)
                p.text("UP", Float2(0, 0.0275), size: 0.0050, Ink.cream)
                p.text("DOWN", Float2(0, -0.0285), size: 0.0050, Ink.cream)
                for y: Float in [-0.018, 0.018] { p.line(Float2(-0.011, y), Float2(-0.004, y), width: 0.0010, Ink.cream) }
            }
            c.moving(.slide(window.up) { 0.018 - reads($0) * 0.036 }) { c in
                c.painted(window.moved(0, 0, 0.0012), [Float2(-0.004, 0), Float2(0.002, 0.004), Float2(0.010, 0.004), Float2(0.010, -0.004), Float2(0.002, -0.004)], Ink.orange)
            }
            c.label(name, low, x, 0.076, size: 0.0044)
        }
        let gear = low.moved(-0.054, 0.012)
        c.box(gear, 0.014, 0.110, 0.002, corner: 0.005, .gunMetal)
        c.lever(gear, 0, 0, length: 0.072, along: 0, knob: .wheel, size: 0.021, light) { 28 - $0.gearLever * 58 }
        for (name, y) in [("UP", Float(0.066)), ("DIVE\nBRAKE", 0.012), ("DOWN", -0.062)] { c.label(name, gear, -0.022, y, size: 0.0038) }
        c.notice(low, 0, -0.072, 0.150, 0.022, ["LANDING GEAR DOWN BELOW 200 KTS", "AS DIVE BRAKE BELOW 350 KTS"], size: 0.0044)

        let top = c.console(-1, inner: 0.280, outer: 0.478, top: -0.610, bottom: -1.03, from: -0.47, to: 0.36, black)
        let tabs = c.box(top.moved(0.006, -0.060), 0.150, 0.250, 0.030, corner: 0.010, box)
        c.wheel(.wall(-1, -0.270, -0.640, 0.010), 0, 0, radius: 0.066, box, spokes: 5, degrees: { $0.stick.y * 20 })
        c.wheel(tabs, -0.018, 0.074, radius: 0.034, box, spokes: 4, caption: "RUDDER")
        c.knob(tabs, -0.018, -0.040, radius: 0.026, caption: "AILERON", capSize: 0.0042, marks: 9, box)
        c.label("TRIM TABS   L        R", tabs, -0.010, -0.104, size: 0.0046)
        let levers = c.box(top.moved(0.004, 0.170, 0), 0.150, 0.130, 0.012, corner: 0.006, box)
        for (i, (name, finish)) in [("TAIL WHEEL LOCK", knob), ("ARRESTING HOOK", Finish(.paint, 0xC9A62C, gloss: 0.4, wear: 0.3)), ("WING FOLD", red)].enumerated() {
            let x = -0.046 + Float(i) * 0.046
            c.box(levers.moved(x, 0.006), 0.007, 0.090, 0.001, corner: 0.002, .gunMetal)
            c.lever(levers, x, 0.006, length: 0.046, along: 0, knob: i == 1 ? .bar : .ball, size: 0.010, finish) { r in i == 0 ? (r.gear > 0.5 ? 26 : -26) : -26 }
            c.label(name.replacingOccurrences(of: " ", with: "\n"), levers, x, -0.046, size: 0.0030)
        }
        c.notice(c.wall(-1, -0.296, -0.080, off: 0.004), 0, 0, 0.140, 0.078, ["RESTRICTIONS       KNOTS", "DIVE BELOW 10,000 FT   425", "FLAPS 20 DEG           200", "FLAPS 50 DEG           130", "HOOD OPEN              300"], size: 0.0058)
        c.pocket(c.wall(-1, -0.450, 0.200), 0.210, 0.150)
        c.pipes(-1, [-0.545, -0.560], from: -0.25, to: 0.46, radius: 0.0045, .aluminium)
    }

    private static func rightSideF4U(_ c: inout CockpitBuilder, _ black: Finish, _ box: Finish) {
        let knob = Finish(.paint, 0x141414, gloss: 0.5, wear: 0.25)
        // Four small dials under the panel.
        let small = c.plate(.facing(0.374, -0.612, -0.665, tilt: 24, turn: -18), CockpitBuilder.softened([Float2(-0.105, -0.080), Float2(0.100, -0.080), Float2(0.100, 0.055), Float2(0.080, 0.080), Float2(-0.105, 0.080)], radius: 0.008), thick: 0.014, black)
        c.mount(.gaugeUS("HYDRAULIC", unit: "P.S.I.", [(0, -130), (2_000, 130)], every: 100, numbers: [0, 500, 1_000, 1_500, 2_000], good: 950...1_150) { $0.rpm > 400 ? 1_050 : 0 }, on: small, -0.062, 0.036)
        c.mount(.gaugeUS("FUEL", unit: "U.S. GAL.", [(0, -130), (237, 130)], every: 10, numbers: [0, 50, 100, 150, 200], redline: 50) { $0.fuel * 237 }, on: small, 0.020, 0.036)
        c.mount(.gaugeUS("VOLTS", unit: "D.C.", [(0, -110), (30, 110)], every: 2, numbers: [0, 10, 20, 30]) { $0.rpm > 900 ? 28 : 24 }, on: small, 0.002, -0.036)
        c.mount(.gaugeUS("OXYGEN", unit: "P.S.I.", [(0, -130), (2_000, 130)], every: 200, numbers: [0, 1_000, 2_000], redline: 300) { _ in 1_640 }, on: small, 0.066, -0.036)
        c.placard(small, -0.064, -0.036, 0.054, 0.046) { p in
            p.fill(0xCBC6B2)
            for (i, line) in ["COMPASS", "TO FLY  STEER", "N      001", "E      089", "S      181", "W      272"].enumerated() { p.text(line, Float2(0, 0.0175 - Float(i) * 0.0070), size: 0.0040, 0x26262A) }
        }

        // Three levers on the wall: cowl flaps, oil cooler, intercooler.
        let levers = c.box(c.wall(1, -0.430, -0.440, off: 0.022), 0.150, 0.095, 0.016, corner: 0.006, box)
        for (i, name) in ["COWL FLAPS", "OIL COOLER", "INTERCOOLER"].enumerated() {
            let y = 0.028 - Float(i) * 0.028
            c.box(levers.moved(0, y), 0.110, 0.006, 0.001, corner: 0.001, .gunMetal)
            c.lever(levers, 0, y, length: 0.040, along: -90, knob: .ball, size: 0.0100, knob) { _ in [-24, 10, -6][i] }
            c.label("OPEN      \(name)      CLOSE", levers, 0, y - 0.011, size: 0.0032)
        }

        let top = c.console(1, inner: 0.280, outer: 0.478, top: -0.610, bottom: -1.03, from: -0.47, to: 0.36, black)
        let board = c.box(top.moved(0, 0.250, 0).leaned(-14), 0.175, 0.160, 0.042, corner: 0.006, box)
        c.toggles(board, -0.066, 0.052, apart: 0.0265, ["BATTERY", "GENERATOR", "FUEL PUMP", "PRIMER", "STARTER", "OIL DIL"], capSize: 0.0028)
        c.toggles(board, -0.066, 0.014, apart: 0.0265, ["RUNNING", "FORM", "SECTION", "APPROACH", "TAIL", "MASTER"], capSize: 0.0028)
        for i in 0..<8 { c.button(board, -0.066 + Float(i) * 0.0190, -0.026, radius: 0.0050, collar: false, .phenolic) }
        c.label("CIRCUIT BREAKERS - PUSH TO RESET", board, 0, -0.039, size: 0.0034)
        for (i, ink) in [UInt32(0xC82018), 0x2F9A48, 0xD89018].enumerated() { c.lamp(board, -0.050 + Float(i) * 0.032, -0.060, radius: 0.0055, ink) { _ in false } }
        c.button(board, 0.056, -0.060, radius: 0.0090, Finish(.paint, 0xE4E0D2, gloss: 0.5, wear: 0.1))
        c.label("KEY", board, 0.076, -0.060, size: 0.0036)
        let radio = c.box(top.moved(0, 0.065), 0.170, 0.175, 0.038, box)
        for (i, name) in ["VOLUME", "CHANNEL", "MHF TUNE", "SENSITIVITY"].enumerated() {
            c.knob(radio, i % 2 == 0 ? -0.042 : 0.042, i < 2 ? 0.046 : -0.036, radius: i < 2 ? 0.020 : 0.015, at: Float(i) * 55 - 50, caption: name, capSize: 0.0038, marks: 8)
        }
        c.guarded(radio, 0, 0.048, "GUARD", cover: box, capSize: 0.0036)
        c.lamp(radio, 0, 0.002, radius: 0.0060, 0x37C84A, caption: "VHF", capSize: 0.0036) { $0.rpm > 0 }
        let codes = c.box(top.moved(0, -0.120), 0.170, 0.150, 0.034, box)
        c.knob(codes, -0.040, 0.030, radius: 0.020, at: -40, caption: "IFF CODE", capSize: 0.0038, marks: 6)
        c.guarded(codes, 0.030, 0.034, "EMERGENCY", capSize: 0.0036)
        c.guarded(codes, 0.030, -0.026, "DESTRUCTOR", capSize: 0.0036)
        c.toggles(codes, -0.052, -0.040, apart: 0.030, ["IFF", "ZB"], capSize: 0.0036)

        c.hose([Float3(0.425, -0.560, -0.52), Float3(0.360, -0.590, -0.47), Float3(0.296, -0.592, -0.32), Float3(0.268, -0.580, -0.12), Float3(0.225, -0.52, 0.02), Float3(0.205, -0.43, 0.08)], radius: 0.0140, Finish(.rubber, 0x222322, gloss: 0.22, wear: 0))
        let hand = c.box(c.wall(1, -0.285, -0.190, off: 0.004), 0.090, 0.060, 0.030, box)
        c.toggle(hand, -0.022, 0.002, "OFF", above: "ON", size: 1.3, capSize: 0.0036)
        c.button(hand, 0.022, 0.004, radius: 0.0080, caption: "SIGNAL", capSize: 0.0034, .red)
        c.placard(c.wall(1, -0.300, 0.120, off: 0.004), 0, 0, 0.150, 0.080) { p in
            p.fill(0x15293C)
            p.text("LANDING CHECK-OFF LIST", Float2(0, 0.030), size: 0.0062, Ink.white)
            for (i, line) in ["TAIL WHEEL - LOCKED", "WHEELS - DOWN", "PROP - 2400 RPM", "FLAPS - 50 DEGREES", "COWL FLAPS - CLOSED"].enumerated() { p.text(line, Float2(0, 0.0165 - Float(i) * 0.0115), size: 0.0056, Ink.white) }
        }
        c.pipes(1, [-0.372, -0.388], from: -0.95, to: 0.46, radius: 0.0050, .rubber)
        c.pipes(1, [-0.545], from: -0.25, to: 0.46, radius: 0.0070, .aluminium)
    }

    /// The plate of armour with its warning, the pad in the shape of a shield, and the spine, over which one can just look.
    private static func behindF4U(_ c: inout CockpitBuilder, _ green: Finish, _ blueGreen: Finish) {
        let wall: Float = 0.535, half: Float = 0.362, top: Float = 0.085
        let front = CockpitBuilder.arch(z: wall, half: half, sill: -0.200, top: top, square: 2.2, points: 28)
        c.solid.flat(Array(front.reversed()), normal: Float3(0, 0, -1), green.dyed(0x5E632F), part: 0)
        c.bar(front, width: 0.026, depth: 0.020, isPlain: true, screws: 0.09, green)
        let spine = [(wall, half, top), (1.0, 0.335, 0.066), (1.4, 0.295, 0.045)].map { z, half, top in CockpitBuilder.arch(z: z, half: half, sill: -0.22, top: top, square: 2.2, points: 22).filter { $0.y > -0.12 } }
        c.skin(spine, Finish(.paint, 0x1B2838, gloss: 0.5, wear: 0.05), crease: 80)
        for x: Float in [-0.26, 0.26] { c.bar([Float3(x, -0.24, wall - 0.008), Float3(x, 0.02, wall - 0.008)], width: 0.030, depth: 0.018, isPlain: true, screws: 0.07, green) }

        let plate = Place.behind(0, -0.30, 0.310, tilt: 10)
        c.slab(plate, CockpitBuilder.softened([Float2(-0.270, -0.46), Float2(0.270, -0.46), Float2(0.255, -0.02), Float2(0.165, 0.30), Float2(0.115, 0.425), Float2(-0.115, 0.425), Float2(-0.165, 0.30), Float2(-0.255, -0.02)], radius: 0.05), height: 0.011, blueGreen)
        for side: Float in [-1, 1] {
            for (x, y) in [(Float(0.236), Float(-0.035)), (0.222, 0.030), (0.205, 0.095), (0.187, 0.160), (0.168, 0.225), (0.150, 0.290), (0.118, 0.350)] {
                c.turned(plate.moved(side * x, y, 0.011), [(0.0055, 0), (0.0050, 0.002), (0.0028, 0.0034), (0.0001, 0.0038)], sides: 9, blueGreen)
            }
        }
        // Seen by the pilot who turns round it stands upright, like the pad.
        c.label("CAUTION", plate.moved(0, 0, 0.0113), 0, 0.130, size: 0.017, ink: 0xD8DCCB)
        c.label("SHOULDER HARNESS\nMUST GO OVER BRACE TUBE\nIN BACK OF SEAT", plate.moved(0, 0, 0.0113), 0, 0.098, size: 0.0085, ink: 0xD8DCCB)
        let shield = CockpitBuilder.softened([Float2(-0.122, -0.080), Float2(0.122, -0.080), Float2(0.118, -0.010), Float2(0.082, 0.070), Float2(0.040, 0.098), Float2(-0.040, 0.098), Float2(-0.082, 0.070), Float2(-0.118, -0.010)], radius: 0.028)
        let pad = Place.behind(0, -0.012, 0.248, tilt: 8)
        c.slab(pad.moved(0, 0.006, -0.012), shield.map { $0 * 1.10 }, height: 0.010, round: 0.002, blueGreen)
        c.slab(pad, shield, height: 0.052, round: 0.024, Finish(.leather, 0x1A1816, gloss: 0.16, wear: 0.05))
        c.tube([Float3(-0.42, -0.285, 0.262), Float3(0.42, -0.285, 0.262)], radius: 0.015, sides: 16, blueGreen)
    }
}
