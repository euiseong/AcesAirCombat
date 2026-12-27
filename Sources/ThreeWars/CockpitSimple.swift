import SkyCore
import simd

/// The simple cockpit. The parts are those of the real ones, with their paint, screws, glass and working dials, but it is one
/// design for all: slim frames, a low coaming and a single row of large instruments right under it, so that nearly all of
/// the picture stays open. What an aircraft gives it is its colours, its own instruments and sight, and the lines of its
/// windscreen. It is built round the eye of a pilot who sits upright and looks straight ahead.
struct SimpleCockpit {
    /// What it is made of.
    var wall: Finish
    var frame: Finish
    var panel: Finish
    var shelf = Finish(.crackle, 0x1A1B1B, gloss: 0.10, wear: 0.15)
    var lip = Finish(.leather, 0x2A2724, gloss: 0.24, wear: 0.15)
    var shell: Finish
    var cushion = Finish(.leather, 0x4A3828, gloss: 0.20, wear: 0.3)
    var bezel = Bezel.american

    /// Half the width between the sills.
    var half: Float = 0.360
    /// How far from the middle the struts of the windscreen meet the bow, and how far apart they stand at its foot.
    var strut: (top: Float, foot: Float) = (0.175, 0.205)
    /// Of the bow and the hood: 2 is an ellipse, more is boxier.
    var square: Float = 2.3
    /// Where the frames of a hood with many panes stand. Empty for a bubble.
    var hoops: [Float] = []
    /// The fuselage goes on behind the head, instead of glass all round.
    var hasSpine = false
    var night: NightLight?
    /// Has a seat that shoots the pilot out.
    var ejects: [CockpitBuilder.EjectionHandle]?
    var stick = CockpitBuilder.Grip.american

    /// Seven large instruments from left to right, the horizon in the middle, and the small ones under them.
    var dials: [Dial]
    var small: [Dial] = []
    var sight: (inout CockpitBuilder) -> Void
    /// The words at the lamps: wheels, flaps, fuel, fire.
    var words = ["GEAR", "FLAPS", "FUEL", "FIRE"]

    /// The rim of the coaming nearest the pilot, in the middle.
    static let rim = Float3(0, -0.142, -0.460)
    /// Height of the sills, and of the bow in the middle.
    static let sill: Float = -0.185, roof: Float = 0.245
    static let bow: Float = -0.500

    // MARK: Building

    func build(_ c: inout CockpitBuilder) {
        if let night { c.night = night }
        c.lamps = [Float3(-half * 0.78, -0.165, -0.405), Float3(half * 0.78, -0.165, -0.405)]
        room(&c)
        windscreen(&c)
        hood(&c)
        coaming(&c)
        instruments(&c)
        sight(&c)
        hands(&c)
        seat(&c)
    }

    private func room(_ c: inout CockpitBuilder) {
        let h = half
        func rib(_ z: Float, _ share: Float) -> CockpitBuilder.Rib {
            let w = h * share
            return (z, [(w, Self.sill), (w + 0.038, -0.36), (w + 0.046, -0.60), (w + 0.012, -0.86), (w - 0.06, -1.04)])
        }
        c.walls([rib(-1.00, 0.72), rib(-0.70, 0.92), rib(-0.40, 1.01), rib(-0.10, 1.03), rib(0.20, 1.02), rib(0.50, 0.95)],
                wall, frames: wall.dyed(Self.shade(wall, 0.86)), stringers: [1, 2])
        c.floor(-1.03, [(-0.99, h * 0.85), (0.49, h)], wall.dyed(Self.shade(wall, 0.42)))
        for side: Float in [-1, 1] {
            c.bar([Float3(side * h * 0.99, Self.sill + 0.006, -0.50), Float3(side * h * 1.02, Self.sill + 0.006, -0.10), Float3(side * h, Self.sill + 0.006, 0.20), Float3(side * h * 0.95, Self.sill + 0.006, 0.49)],
                  width: 0.034, depth: 0.026, screws: 0.085, frame)
        }
        // Across behind the seat, where the wall ends and the deck or the bulkhead begins.
        c.bar([Float3(-h * 0.95, Self.sill + 0.002, 0.492), Float3(h * 0.95, Self.sill + 0.002, 0.492)], width: 0.036, depth: 0.024, screws: 0.085, frame)
        c.pipes(-1, [-0.285], from: -0.62, to: 0.35, radius: 0.0045, .aluminium)
        c.pipes(1, [-0.275, -0.292], from: -0.62, to: 0.35, radius: 0.0040, Finish(.rubber, 0x1C1D1D, gloss: 0.2, wear: 0))
    }

    private var arch: [Float3] {
        CockpitBuilder.arch(z: Self.bow, half: half, sill: Self.sill, top: Self.roof, square: square, lean: 0.030)
    }

    /// A flat pane between two slim struts, one more at each side, and the bow, with its seal.
    private func windscreen(_ c: inout CockpitBuilder) {
        let bow = arch, rubber = Finish(.rubber, 0x1A1B1B, gloss: 0.2, wear: 0)
        let foot = Float3(strut.foot, -0.176, -0.900), top = CockpitBuilder.crossing(bow, x: strut.top)
        func across(_ p: Float3) -> Float3 { Float3(-p.x, p.y, p.z) }
        c.pane([across(foot), foot, top] + bow.filter { abs($0.x) < strut.top }.reversed() + [across(top)], tint: 0xEEF4EE)
        for side: Float in [-1, 1] {
            func at(_ p: Float3) -> Float3 { Float3(side * p.x, p.y, p.z) }
            c.pane([at(foot)] + bow.filter { $0.x > strut.top }.reversed().map(at) + [at(top)])
            c.bar([at(foot) + Float3(0, -0.012, -0.012), at(top)], width: 0.0165, depth: 0.034, screws: 0.060, frame)
            c.bar([at(foot) - Float3(side * 0.0095, 0, 0), at(top) - Float3(side * 0.0095, 0, 0)], width: 0.0045, depth: 0.026, isPlain: true, rubber)
            c.bar([at(foot), at(Float3(half * 0.86, Self.sill + 0.004, -0.720)), at(Float3(half, Self.sill, Self.bow))], width: 0.018, depth: 0.026, bends: true, screws: 0.070, frame)
        }
        c.bar([across(foot), foot], width: 0.016, depth: 0.026, screws: 0.080, frame)
        c.bar(bow, width: 0.021, depth: 0.034, screws: 0.050, frame)
        c.bar(bow.map { $0 * Float3(0.972, 0.972, 1) + Float3(0, 0, 0.004) }, width: 0.005, depth: 0.024, isPlain: true, rubber)
    }

    private func hood(_ c: inout CockpitBuilder) {
        let h = half
        func ring(_ z: Float, _ share: Float, _ top: Float) -> [Float3] { CockpitBuilder.arch(z: z, half: h * share, sill: Self.sill + 0.012, top: top, square: square, lean: z < -0.4 ? 0.030 : 0) }
        let front = [ring(-0.478, 1.005, 0.250), ring(-0.25, 1.02, 0.276), ring(0.02, 1.02, 0.286), ring(0.28, 1.00, 0.272), ring(0.46, 0.96, 0.240)]
        let bubble = [ring(0.70, 0.87, 0.170), ring(0.95, 0.72, 0.068), ring(1.20, 0.50, -0.055), ring(1.38, 0.24, -0.140)]
        c.dome(hasSpine ? front : front + bubble)
        c.bar(front[0], width: 0.016, depth: 0.020, screws: 0.075, frame)
        /// The hood at any place along it.
        func hoop(_ z: Float) -> [Float3] {
            let i = min(front.dropLast().lastIndex { $0[0].z <= z } ?? 0, front.count - 2), a = front[i], b = front[i + 1]
            let t = (z - a[0].z) / (b[0].z - a[0].z)
            return zip(a, b).map { simd_mix($0, $1, Float3(repeating: t)) }
        }
        for z in hoops { c.bar(hoop(z), width: 0.018, depth: 0.016, screws: 0.080, frame) }
        if !hoops.isEmpty {
            // Lengthwise members at the shoulders of the hood.
            for i in [front[0].count / 4, front[0].count * 3 / 4] { c.bar(front.map { $0[i] }, width: 0.015, depth: 0.014, bends: true, screws: 0.110, frame) }
        }
        if hasSpine {
            let end = ring(0.47, 0.965, 0.238)
            c.slab(.behind(0, 0, 0.505), CockpitBuilder.counterClockwise(end.map { Float2($0.x * 1.07, $0.y * 1.07) }), height: 0.012, wall)
            c.bar(end, width: 0.024, depth: 0.024, isPlain: true, frame)
        } else {
            c.slab(.flat(0, Self.sill - 0.004, 0.94), CockpitBuilder.softened([Float2(-h * 0.30, -0.44), Float2(h * 0.30, -0.44), Float2(h * 0.95, 0.44), Float2(-h * 0.95, 0.44)], radius: 0.04), height: 0.010, wall.dyed(Self.shade(wall, 0.55)))
            c.bar(front[4], width: 0.022, depth: 0.020, screws: 0.080, frame)
        }
    }

    private func coaming(_ c: inout CockpitBuilder) {
        let h = half, rim = Self.rim
        c.coaming(
            edge: [rim, Float3(h * 0.50, rim.y - 0.001, rim.z), Float3(h * 0.74, rim.y - 0.006, rim.z + 0.001), Float3(h * 0.90, rim.y - 0.021, rim.z + 0.004), Float3(h * 0.995, rim.y - 0.060, rim.z + 0.010)],
            front: [Float3(0, -0.180, -0.925), Float3(strut.foot * 0.6, -0.180, -0.922), Float3(strut.foot, -0.181, -0.890), Float3(h * 0.86, -0.184, -0.720), Float3(h * 0.995, -0.188, -0.520)],
            roll: 0.0115, drop: (0.026, 0.026), crown: 0.004, shelf, lip: lip)
        // The slots that blow warm air onto the glass, and what fixes the shelf.
        for side: Float in [-1, 1] {
            let slot = Place.flat(side * strut.foot * 0.52, -0.1735, -0.840, slope: 4)
            c.box(slot, strut.foot * 0.62, 0.022, 0.004, corner: 0.010, round: 0.0015, Finish(.paint, 0x0C0D0D, gloss: 0.3, wear: 0.2))
            for i in -2...2 { c.box(slot.moved(Float(i) * strut.foot * 0.10, 0, 0.004), 0.003, 0.018, 0.0015, corner: 0.001, round: 0.0004, .gunMetal) }
        }
    }

    // MARK: The panel

    /// It leans toward his eye. The instruments he flies by stand on a plate of their own, proud of the rest.
    private func instruments(_ c: inout CockpitBuilder) {
        let w = half - 0.012, s = min(half / 0.360, 1.04)
        let back = Place.facing(0, -0.250, -0.455, tilt: 16)
        func outline(_ w: Float, top: Float, foot: Float, cut: Float) -> [Float2] {
            CockpitBuilder.softened([Float2(-w, foot), Float2(w, foot), Float2(w, top - cut), Float2(w - cut * 1.1, top - cut * 0.28), Float2(w - cut * 2.6, top), Float2(-w + cut * 2.6, top), Float2(-w + cut * 1.1, top - cut * 0.28), Float2(-w, top - cut)], radius: 0.016)
        }
        let base = c.plate(back, outline(w, top: 0.096, foot: -0.128, cut: 0.045), screws: 0, panel)
        // Clear of the lamps and their words.
        let edge = w - 0.010
        for side: Float in [-1, 1] { c.screws(base, [(side * edge, 0.047), (side * edge, -0.035), (side * edge, -0.116), (side * 0.10, -0.119)]) }
        let row: Float = 0.045
        let raised = c.slab(base.moved(0, row), CockpitBuilder.rectangle(0.472 * s, 0.092, corner: 0.018), height: 0.0055, round: 0.0018, panel.dyed(Self.shade(panel, (panel.rgb >> 8) & 0xFF > 0x48 ? 1.06 : 1.22))).moved(0, -row)
        // Nothing but round rims fit so close together; the screws of the plate hold them.
        for (i, dial) in dials.prefix(7).enumerated() {
            let place = i - 3, isMiddle = place == 0
            var dial = dial
            dial.radius = (isMiddle ? 0.0405 : 0.0355) * s
            let x = Float(place.signum()) * (0.0905 + Float(max(abs(place) - 1, 0)) * 0.0870) * s
            let isRaised = abs(place) < 3
            var rim = bezel
            if rim.shape != .round { rim.shape = .round }
            rim.width = 0.0048
            rim.height = isMiddle ? 0.0095 : 0.0080
            rim.screws = 0
            rim.sides = 56
            c.mount(dial, on: isRaised ? raised : base, x, row, rim)
        }
        for x: Float in [-0.2275, -0.134, -0.0445, 0.0445, 0.134, 0.2275] { for y in [row - 0.0385, row + 0.0385] { c.screw(raised, x * s, y, size: 0.0050) } }
        lamps(&c, base, w)
        // The row he reads only when he looks down.
        let count = min(small.count, 7)
        for (i, dial) in small.prefix(7).enumerated() {
            var dial = dial
            dial.radius = 0.0235 * s
            c.mount(dial, on: base, (Float(i) - Float(count - 1) / 2) * 0.080 * s, -0.050, Bezel(shape: bezel.shape, width: 0.0045, height: 0.0065, finish: bezel.finish, screws: 4, sides: 36))
        }
        c.toggles(base, -w + 0.050, -0.103, apart: 0.026, ["", "", "", "", ""])
        c.guarded(base, w - 0.130, -0.100)
        for i in 0..<3 { c.knob(base, w - 0.095 + Float(i) * 0.030, -0.103, radius: 0.0095, at: Float(i) * 50 - 40) }
        // Between the knees, with the tap of the fuel.
        let pedestal = c.box(.facing(0, -0.520, -0.490, tilt: 14), 0.190, 0.250, 0.060, corner: 0.014, round: 0.004, panel.dyed(Self.shade(panel, 0.9)))
        c.screws(pedestal, [(-0.083, -0.112), (0.083, -0.112), (-0.083, 0.112), (0.083, 0.112)])
        c.toggles(pedestal, -0.060, 0.082, apart: 0.024, ["", "", ""])
        c.knob(pedestal, 0.052, 0.080, radius: 0.014, at: 30, marks: 5)
        c.turned(pedestal.moved(0, -0.010), [(0.044, 0), (0.044, 0.004), (0.040, 0.006), (0.0001, 0.006)], sides: 36, .aluminium)
        c.lever(pedestal, 0, -0.010, length: 0.040, along: 90, knob: .bar, size: 0.015, .red) { _ in -25 }
    }

    /// Two at each end of the row: wheels and flaps on the left, fuel and fire on the right.
    private func lamps(_ c: inout CockpitBuilder, _ base: Place, _ w: Float) {
        let x = w - 0.0165
        func lamp(_ x: Float, _ y: Float, _ ink: UInt32, _ word: String, _ isOn: @escaping (PanelReadings) -> Bool) {
            c.lamp(base, x, y, radius: 0.0058, ink, isOn: isOn)
            c.label(word, base, x, y - 0.0145, size: 0.0036 * min(1, 5 / Float(max(word.count, 1))))
        }
        lamp(-x, 0.030, 0x37C84A, words[0]) { $0.gear > 0.98 || $0.gear > 0.02 && sin($0.flightTime * 9) > 0 }
        lamp(-x, -0.004, 0xE8A020, words[1]) { $0.flaps > 0.02 }
        lamp(x, 0.030, 0xE8A020, words[2]) { $0.fuel < 0.17 && !$0.isEndless }
        lamp(x, -0.004, 0xE02A18, words[3]) { $0.onFire || $0.isDamaged && sin($0.flightTime * 6) > 0 }
    }

    // MARK: Hands and seat

    private func hands(_ c: inout CockpitBuilder) {
        let box = Finish(.paint, 0x1B1C1D, gloss: 0.32, wear: 0.5), h = half
        for side: Float in [-1, 1] {
            let top = c.console(side, inner: h - 0.105, outer: h + 0.030, top: -0.520, bottom: -0.98, from: -0.52, to: 0.24, wall.dyed(Self.shade(wall, 0.80)))
            let plate = c.box(top.moved(0, 0.155), 0.112, 0.230, 0.005, corner: 0.006, box)
            c.screws(plate, [(-0.049, -0.107), (0.049, -0.107), (-0.049, 0.107), (0.049, 0.107)])
            if side < 0 {
                c.wheel(plate, 0, 0.045, radius: 0.034, .bakelite)
                c.knob(plate, -0.028, -0.030, radius: 0.012, at: -40, marks: 5)
                c.guarded(plate, 0.026, -0.030)
                c.toggles(plate, -0.030, -0.080, apart: 0.030, ["", "", ""])
            } else {
                for (i, y) in [Float(0.075), 0.030, -0.015].enumerated() { c.knob(plate, -0.028, y, radius: 0.012, at: [30, -60, 10][i], marks: 6); c.toggles(plate, 0.012, y, apart: 0.026, ["", ""]) }
                c.button(plate, -0.026, -0.070, radius: 0.0075, .red)
                c.button(plate, 0.010, -0.070, radius: 0.0075, .yellow)
            }
            let rear = c.box(top.moved(0, -0.170), 0.108, 0.200, 0.022, corner: 0.010, round: 0.003, Finish(.crackle, 0x232425, gloss: 0.2, wear: 0.4))
            for i in 0..<3 { c.knob(rear, -0.030 + Float(i) * 0.030, 0.050, radius: 0.0105, at: Float(i) * 70 - 60) }
            c.box(rear.moved(0, -0.035), 0.080, 0.070, 0.004, corner: 0.004, box)
        }
        c.quadrant(c.wall(-1, -0.415, -0.270, off: 0.012), width: 0.200, height: 0.125, box, sweep: 60, [
            (.barrel, 0.0170, 0.125, Finish(.paint, 0x141414, gloss: 0.5, wear: 0.2), "", { $0.throttleLever * 0.82 + $0.boost * 0.18 }),
            (.ball, 0.0110, 0.100, .red, "", { _ in 0.8 }),
        ])
        let switches = c.box(c.wall(1, -0.395, -0.250, off: 0.010), 0.230, 0.100, 0.018, corner: 0.008, round: 0.003, box)
        c.toggles(switches, -0.085, 0.022, apart: 0.028, ["", "", "", "", "", "", ""])
        c.toggles(switches, -0.085, -0.024, apart: 0.028, ["", "", "", ""])
        c.knob(switches, 0.045, -0.022, radius: 0.013, at: 20, marks: 6)
        c.knob(switches, 0.083, -0.022, radius: 0.013, at: -70, marks: 6)
        c.stick(foot: Float3(0, -0.985, -0.34), hand: Float3(0, -0.480, -0.385), stick, tube: wall)
        c.pedals(y: -0.84, z: -0.90)
    }

    private func seat(_ c: inout CockpitBuilder) {
        if let ejects {
            c.ejectionSeat(y: -0.80, z: 0.12, shell, cushion: cushion, headrest: Finish(.leather, 0x2A2522, gloss: 0.28, wear: 0.25), handles: ejects)
            return
        }
        c.seat(y: -0.80, z: 0.13, shell, cushion: cushion)
        let plate = Place.behind(0, -0.300, 0.330, tilt: 8)
        c.slab(plate, CockpitBuilder.softened([Float2(-0.200, -0.42), Float2(0.200, -0.42), Float2(0.200, 0.16), Float2(0.105, 0.390), Float2(-0.105, 0.390), Float2(-0.200, 0.16)], radius: 0.05), height: 0.008, round: 0.002, frame)
        c.headrest(plate.moved(0, 0.295, 0.030), 0.160, 0.120, plate: frame, pad: cushion)
    }

    /// A mirror with an arm that reaches the nearest frame: the roof for one in the middle, the bow for one at the side.
    func hang(_ mirror: CockpitMirror, _ c: inout CockpitBuilder) {
        let housing = frame.dyed(Self.shade(frame, 0.7))
        c.mirror(mirror, housing: housing)
        let back = mirror.center - mirror.normal * 0.014, side = mirror.center.x
        if mirror.isPeriscope {
            c.box(.facing(side, Self.roof + 0.004, back.z - 0.012), mirror.size.x + 0.016, 0.085, 0.030, corner: 0.006, round: 0.002, housing)
        } else {
            // A bent arm from its back to the nearest place on the bow.
            let post = CockpitBuilder.foot(of: mirror, from: .zero, on: arch.filter { side == 0 || $0.x * side > 0 })
            c.tube([back, simd_mix(back, post, Float3(0.45, 0.30, 0.75)), post], radius: 0.0058, bends: true, .gunMetal)
            c.box(Place(origin: post, right: Float3(1, 0, 0), up: Float3(0, 1, 0)), 0.024, 0.024, 0.016, corner: 0.004, round: 0.002, .gunMetal)
        }
    }

    /// The same colour, so much brighter.
    private static func shade(_ finish: Finish, _ share: Float) -> UInt32 {
        (0..<3).reduce(0) { sum, i in sum | UInt32(min(Float(finish.rgb >> (8 * UInt32(i)) & 0xFF) * share, 255)) << (8 * UInt32(i)) }
    }
}
