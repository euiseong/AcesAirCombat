import Foundation
import simd

/// What hands and feet touch.
extension CockpitBuilder {
    enum Grip {
        case german         // KG 13: upright, with a rest under the hand and a flap over the trigger
        case american       // B-8 and its forerunners: a leaning pistol grip with the trigger in front
        case russian        // a slim black grip with a guarded trigger and a brake lever
        case plain          // a straight grip on a tube
        case soviet(Finish, hasGuard: Bool = true)  // straight, ribbed or bound with cord, a red guard over the button and a long brake lever
    }

    /// The control column. It leans with the readings about its foot.
    /// - Parameters:
    ///   - foot: where it is hinged; - hand: the middle of the grip
    ///   - throw: degrees it goes to the side and to the back at full deflection
    mutating func stick(foot: Float3, hand: Float3, _ grip: Grip, reach: (side: Double, back: Double) = (11, 13), tube shaft: Finish = .gunMetal, boot: Finish? = .blackLeather) {
        if let boot {
            let ring = Place.flat(foot.x, foot.y, foot.z)
            turned(ring, [(0.085, 0), (0.080, 0.012), (0.066, 0.02), (0.069, 0.034), (0.052, 0.045), (0.054, 0.058), (0.036, 0.07), (0.022, 0.085)], sides: 20, boot, crease: 70, wornEdges: false)
        }
        moving(.turn(foot, Float3(1, 0, 0)) { $0.stick.y * reach.back }) { c in
            c.moving(.turn(foot, Float3(0, 0, -1)) { $0.stick.x * reach.side }) { c in
                let top = hand - Float3(0, 0.055, -0.004)
                c.tube([foot, simd_mix(foot, top, Float3(repeating: 0.55)) + Float3(0, 0, -0.012), top], radius: 0.0135, sides: 14, bends: true, shaft)
                c.turned(Place.flat(top.x, top.y - 0.016, top.z), [(0.017, 0), (0.017, 0.016), (0.012, 0.018)], sides: 16, .steel)
                c.grip(grip, hand)
            }
        }
    }

    private mutating func grip(_ kind: Grip, _ hand: Float3) {
        let black = Finish(.paint, 0x141313, gloss: 0.42, wear: 0.15)
        /// Height from the middle of the hand, how far ahead, half width and half depth.
        func body(_ cuts: [(y: Float, ahead: Float, width: Float, depth: Float)], _ finish: Finish) {
            let path = Self.rounded(cuts.map { Float3($0.y, $0.ahead, 0) }, steps: 4), sizes = Self.rounded(cuts.map { Float3($0.width, $0.depth, 0) }, steps: 4)
            loft(zip(path, sizes).map { p, s in
                (0..<20).map { i in
                    let a = 2 * Float.pi * Float(i) / 20
                    return hand + Float3(cos(a) * s.x, p.x, -p.y - sin(a) * s.y)
                }
            }, finish)
        }
        switch kind {
        case .german:
            body([(-0.072, -0.004, 0.0150, 0.0165), (-0.060, -0.003, 0.0185, 0.0200), (-0.052, -0.004, 0.0250, 0.0300), (-0.045, -0.002, 0.0190, 0.0225), (-0.015, 0.003, 0.0165, 0.0215),
                  (0.020, 0.008, 0.0170, 0.0220), (0.048, 0.013, 0.0185, 0.0245), (0.066, 0.017, 0.0195, 0.0265), (0.074, 0.018, 0.0150, 0.0210)], black)
            for i in 0..<4 {
                tube([hand + Float3(-0.012, -0.030 + Float(i) * 0.018, -0.0195 - Float(i) * 0.0026), hand + Float3(0.012, -0.030 + Float(i) * 0.018, -0.0195 - Float(i) * 0.0026)], radius: 0.0065, sides: 8, black)
            }
            moving(.turn(hand + Float3(0, 0.078, -0.002), Float3(1, 0, 0)) { $0.fires ? -12 : 0 }) { c in
                c.strap([hand + Float3(0, 0.077, 0.004), hand + Float3(0, 0.083, -0.018), hand + Float3(0, 0.076, -0.046), hand + Float3(0, 0.052, -0.055)], normal: Float3(0, 1, -0.3), width: 0.014, thick: 0.004, .gunMetal)
            }
            tube([hand + Float3(-0.012, 0.078, -0.002), hand + Float3(0.012, 0.078, -0.002)], radius: 0.0035, sides: 8, .steel)
            for y: Float in [0.030, 0.052] { button(.wall(-1, hand.x - 0.0175, hand.y + y, hand.z - 0.008 - y * 0.18), 0, 0, radius: 0.0045, y > 0.04 ? .red : .gunMetal) }
        case .american:
            body([(-0.058, -0.004, 0.016, 0.018), (-0.045, -0.002, 0.018, 0.021), (-0.02, 0.003, 0.0165, 0.020), (0.01, 0.006, 0.0175, 0.021), (0.035, 0.013, 0.019, 0.023), (0.052, 0.020, 0.021, 0.026), (0.062, 0.022, 0.019, 0.024), (0.066, 0.022, 0.012, 0.016)], black)
            for i in 0..<4 { // finger rests
                tube([hand + Float3(-0.013, -0.030 + Float(i) * 0.017, -0.018 - Float(i) * 0.002), hand + Float3(0.013, -0.030 + Float(i) * 0.017, -0.018 - Float(i) * 0.002)], radius: 0.0065, sides: 8, black)
            }
            trigger(hand + Float3(0, 0.030, -0.040), .gunMetal)
            let head = Place.flat(hand.x, hand.y + 0.064, hand.z - 0.020, slope: 12)
            button(head, 0.007, -0.006, radius: 0.005, .red)
            button(head, -0.008, 0.004, radius: 0.004, .gunMetal)
        case .russian:
            body([(-0.066, 0, 0.015, 0.017), (-0.045, 0.002, 0.0165, 0.020), (-0.015, 0.005, 0.0160, 0.0205), (0.02, 0.009, 0.0170, 0.022), (0.05, 0.016, 0.019, 0.025), (0.072, 0.024, 0.020, 0.027), (0.080, 0.026, 0.013, 0.018)], black)
            for i in 0..<3 {
                tube([hand + Float3(-0.012, -0.034 + Float(i) * 0.019, -0.018 - Float(i) * 0.002), hand + Float3(0.012, -0.034 + Float(i) * 0.019, -0.018 - Float(i) * 0.002)], radius: 0.007, sides: 8, black)
            }
            trigger(hand + Float3(0, 0.036, -0.046), Finish(.paint, 0x8E1510, gloss: 0.4))
            // The wheel brake lever along the front, the guard over the firing button, buttons for trim and lock.
            strap([hand + Float3(0, 0.040, -0.058), hand + Float3(0, 0.0, -0.052), hand + Float3(0, -0.05, -0.040)], normal: Float3(0, 0, -1), width: 0.010, thick: 0.003, .steel)
            let head = Place.flat(hand.x, hand.y + 0.079, hand.z - 0.024, slope: 15)
            button(head, 0.0, -0.007, radius: 0.0065, .gunMetal)
            button(head, 0.010, 0.007, radius: 0.004, .red)
            button(head, -0.010, 0.007, radius: 0.004, Finish(.paint, 0xC8C4B8, gloss: 0.4))
        case .soviet(let binding, let hasGuard):
            // Ribs all the way up, then the metal head.
            let ribs = 15
            loft((0...ribs * 2).map { i in
                let y = -0.070 + 0.125 * Float(i) / Float(ribs * 2), r: Float = i % 2 == 0 ? 0.0147 : 0.0170
                return (0..<16).map { let a = 2 * Float.pi * Float($0) / 16; return hand + Float3(cos(a) * r, y, -0.002 - sin(a) * r * 1.12) }
            }, binding, crease: 30)
            body([(0.053, 0.002, 0.0185, 0.021), (0.062, 0.004, 0.0205, 0.0245), (0.078, 0.007, 0.0205, 0.0250), (0.090, 0.008, 0.0185, 0.0225), (0.094, 0.008, 0.011, 0.014)], black)
            trigger(hand + Float3(0, 0.066, -0.034), .gunMetal)
            strap([hand + Float3(0, 0.082, -0.040), hand + Float3(0, 0.040, -0.049), hand + Float3(0, -0.02, -0.043), hand + Float3(0, -0.095, -0.036)], normal: Float3(0, 0, -1), width: 0.011, thick: 0.0035, .steel)
            tube([hand + Float3(-0.013, 0.082, -0.030), hand + Float3(0.013, 0.082, -0.030)], radius: 0.0045, sides: 10, .steel)
            let top = Place.flat(hand.x, hand.y + 0.094, hand.z - 0.008)
            button(top, 0.010, -0.010, radius: 0.0045, .gunMetal)
            if hasGuard {
                slab(top.moved(-0.003, 0.004, 0.001).leaned(-14), Self.softened([Float2(-0.008, -0.014), Float2(0.008, -0.014), Float2(0.008, 0.016), Float2(-0.008, 0.016)], radius: 0.005), height: 0.009, round: 0.003, .red)
            } else {
                button(top, -0.004, 0.006, radius: 0.0065, .red)
            }
        case .plain:
            body([(-0.06, 0, 0.015, 0.016), (-0.03, 0, 0.0165, 0.018), (0.02, 0, 0.0165, 0.018), (0.05, 0, 0.018, 0.019), (0.056, 0, 0.012, 0.013)], black)
            trigger(hand + Float3(0, 0.030, -0.026), .gunMetal)
            button(Place.flat(hand.x, hand.y + 0.055, hand.z), 0, 0, radius: 0.006, .red)
        }
    }

    private mutating func trigger(_ at: Float3, _ finish: Finish) {
        moving(.turn(at + Float3(0, 0.010, 0.008), Float3(1, 0, 0)) { $0.fires ? -14 : 0 }) { c in
            c.strap([at + Float3(0, 0.010, 0.004), at + Float3(0, 0, -0.006), at + Float3(0, -0.012, -0.007), at + Float3(0, -0.022, -0.001)], normal: Float3(0, 0, -1), width: 0.009, thick: 0.004, finish)
        }
    }

    /// Two rudder pedals, which move with the feet. `y` is their middle, `z` where they stand at rest.
    mutating func pedals(y: Float, z: Float, apart: Float = 0.15, _ finish: Finish = .aluminium) {
        for side: Float in [-1, 1] {
            moving(.slide(Float3(0, 0, -1)) { $0.pedals * Double(side) * 0.07 }) { c in
                let plate = Place.facing(side * apart, y, z, tilt: 22)
                c.box(plate, 0.095, 0.16, 0.008, corner: 0.015, round: 0.002, finish)
                for i in -3...3 { c.tube([plate.point(-0.040, Float(i) * 0.020, 0.009), plate.point(0.040, Float(i) * 0.020, 0.009)], radius: 0.0028, sides: 6, .rubber) }
                c.tube([plate.point(0, -0.07, -0.006), plate.point(0, -0.12, -0.03), Float3(side * apart * 0.6, y - 0.16, z - 0.12)], radius: 0.011, bends: true, .steel)
                c.strap([plate.point(-0.05, 0.02, 0.004), plate.point(-0.03, 0.035, 0.055), plate.point(0.03, 0.035, 0.055), plate.point(0.05, 0.02, 0.004)], normal: plate.up, width: 0.028, .brownLeather)
            }
        }
    }

    // MARK: Levers

    enum Knob { case ball, disc, barrel, wheel, flap, bar }

    /// A lever that swings on a hinge in the surface of `place`, along the direction `along` of that surface, degrees
    /// clockwise from its up. `read` gives how far it stands from the upright, degrees, positive toward `along`.
    mutating func lever(
        _ place: Place, _ x: Float, _ y: Float, length: Float, along: Float = 0, knob: Knob = .ball, size: Float = 0.013, shaft: Finish = .steel, _ finish: Finish,
        _ read: @escaping (PanelReadings) -> Double
    ) {
        let at = place.moved(x, y).turned(along)
        moving(.turn(at.origin, -at.right, degrees: read)) { c in
            c.strap([at.point(0, 0, -0.01), at.point(0, 0, length)], normal: at.right, width: 0.011, thick: 0.004, bends: false, shaft)
            c.knob(Place(origin: at.point(0, 0, length), right: at.up, up: at.out), knob, size, finish)
        }
    }

    /// `place` looks at the side of the knob, with the lever coming from below.
    private mutating func knob(_ at: Place, _ kind: Knob, _ size: Float, _ finish: Finish) {
        switch kind {
        case .ball:
            let ball = (0...8).map { i -> (Float, Float) in
                let a = Float.pi * (Float(i) / 8 - 0.5)
                return (max(cos(a), 0.01) * size, sin(a) * size)
            }
            turned(at, ball, sides: 18, finish, crease: 80, wornEdges: false)
        case .disc: turned(at.moved(0, 0, -size * 0.3), [(0.001, 0), (size * 0.9, 0), (size, size * 0.15), (size, size * 0.45), (size * 0.9, size * 0.6), (0.001, size * 0.6)], sides: 22, finish)
        case .barrel: turned(at.moved(0, 0, -size * 1.6), [(0.001, 0), (size * 0.7, 0), (size * 0.8, size * 0.2), (size * 0.8, size * 3), (size * 0.7, size * 3.2), (0.001, size * 3.2)], sides: 20, finish)
        case .wheel:
            turned(at.moved(0, 0, -size * 0.25), [(size * 0.72, 0), (size, 0), (size, size * 0.5), (size * 0.72, size * 0.5), (size * 0.72, 0)], sides: 24, finish)
            turned(at.moved(0, 0, -size * 0.12), [(0.001, 0), (size * 0.75, 0), (size * 0.75, size * 0.24), (0.001, size * 0.24)], sides: 16, finish)
        case .flap: box(at.moved(0, size * 0.4, -size * 0.35), size * 1.1, size * 2.6, size * 0.7, corner: size * 0.4, round: size * 0.25, finish)
        case .bar: box(at.moved(0, 0, -size * 1.5), size * 1.1, size * 0.9, size * 3, corner: size * 0.3, round: size * 0.2, finish)
        }
    }

    /// The box that levers stand in: a half-round plate on the wall with a slot for each lever.
    /// `levers` go from the wall inward, `sweep` says how far each travels, degrees, from back to front.
    mutating func quadrant(
        _ place: Place, width: Float, height: Float, _ finish: Finish, sweep: Double = 70,
        _ levers: [(knob: Knob, size: Float, length: Float, finish: Finish, caption: String, read: (PanelReadings) -> Double)]
    ) {
        let spacing: Float = 0.023
        let half = width / 2
        let outline = Self.softened([Float2(-half, -height / 2), Float2(half, -height / 2), Float2(half, height * 0.1), Float2(half * 0.55, height / 2), Float2(-half * 0.55, height / 2), Float2(-half, height * 0.1)], radius: 0.02)
        let hub = place.moved(0, -height * 0.30)
        // One housing: slices with a slot for a lever between them.
        let slot: Float = 0.0055
        for i in 0...levers.count { slab(place.moved(0, 0, Float(i) * spacing), outline, height: spacing - slot, round: 0.0008, finish) }
        for (i, lever) in levers.enumerated() {
            let at = hub.moved(0, 0, Float(i + 1) * spacing - slot / 2)
            moving(.turn(at.origin, at.out) { (0.5 - lever.read($0)) * sweep }) { c in
                c.strap([at.point(0, 0, 0), at.point(0, lever.length, 0)], normal: at.out, width: 0.012, thick: 0.004, bends: false, .steel)
                c.knob(at.moved(0, lever.length, 0), lever.knob, lever.size, lever.finish)
            }
        }
        let front = place.moved(0, 0, Float(levers.count + 1) * spacing - slot)
        turned(front.moved(0, -height * 0.30), [(0.016, 0), (0.016, 0.005), (0.012, 0.008), (0.001, 0.008)], sides: 18, .steel)
        screws(front, [(-half + 0.010, -height / 2 + 0.010), (half - 0.010, -height / 2 + 0.010), (-half * 0.6, height * 0.36), (half * 0.6, height * 0.36)], size: 0.006)
        for (i, lever) in levers.enumerated() where !lever.caption.isEmpty {
            label(lever.caption, front, 0, -height / 2 + 0.024 + Float(levers.count - 1 - i) * 0.0065, size: 0.0030)
        }
    }

    // MARK: Switches

    /// A switch with a bat-shaped lever, up when on. `caption` is printed under it, `above` over it.
    mutating func toggle(_ place: Place, _ x: Float, _ y: Float, _ caption: String = "", above: String = "", size: Float = 1, capSize: Float = 0.0024, isOn: Bool = true, reads: ((PanelReadings) -> Bool)? = nil) {
        let at = place.moved(x, y)
        turned(at, [(0.0075 * size, 0), (0.0075 * size, 0.0014), (0.0048 * size, 0.0016), (0.0048 * size, 0.0045), (0.0035 * size, 0.0052)], sides: 12, .steel)
        let tilt = isOn ? -24.0 : 24.0
        moving(.turn(at.point(0, 0, 0.003), at.right) { r in reads.map { $0(r) ? -24 : 24 } ?? tilt }) { c in
            let foot = Place(origin: at.point(0, 0, 0.003), right: at.right, up: at.up)
            c.turned(foot, [(0.0018 * size, 0), (0.0022 * size, 0.009 * size), (0.0032 * size, 0.0165 * size), (0.0026 * size, 0.0195 * size), (0.0002, 0.0205 * size)], sides: 10, .steel, crease: 70)
        }
        if !caption.isEmpty { label(caption, place, x, y - 0.0125 * size - capSize * 0.8, size: capSize) }
        if !above.isEmpty { label(above, place, x, y + 0.0135 * size + capSize * 0.6, size: capSize) }
    }

    /// A row of switches, evenly spaced from x to the right.
    mutating func toggles(_ place: Place, _ x: Float, _ y: Float, apart: Float = 0.024, _ captions: [String], capSize: Float = 0.0024) {
        for (i, caption) in captions.enumerated() { toggle(place, x + Float(i) * apart, y, caption, capSize: capSize, isOn: chance() < 0.7) }
    }

    /// A switch under a hinged cover that has to be lifted first.
    mutating func guarded(_ place: Place, _ x: Float, _ y: Float, _ caption: String = "", cover: Finish = .red, capSize: Float = 0.0024) {
        let at = place.moved(x, y)
        box(at, 0.017, 0.034, 0.002, corner: 0.002, .gunMetal)
        let lid = at.moved(0, 0, 0.002)
        slab(lid, Self.softened([Float2(-0.0075, -0.012), Float2(0.0075, -0.012), Float2(0.0075, 0.015), Float2(-0.0075, 0.015)], radius: 0.002), height: 0.014, round: 0.003, cover)
        tube([lid.point(-0.0085, 0.0155, 0.003), lid.point(0.0085, 0.0155, 0.003)], radius: 0.002, sides: 8, .steel)
        if !caption.isEmpty { label(caption, place, x, y - 0.0215 - capSize * 0.6, size: capSize) }
    }

    mutating func button(_ place: Place, _ x: Float, _ y: Float, radius: Float = 0.006, collar: Bool = true, caption: String = "", capSize: Float = 0.0024, _ finish: Finish) {
        let at = place.moved(x, y)
        if collar { turned(at, [(radius * 1.45, 0), (radius * 1.45, 0.0022), (radius * 1.15, 0.0028), (radius * 1.08, 0.0008)], sides: 18, .gunMetal) }
        turned(at, [(radius, 0), (radius, 0.0032), (radius * 0.8, 0.0040), (0.0001, 0.0042)], sides: 16, finish, crease: 50)
        if !caption.isEmpty { label(caption, place, x, y - radius * 1.5 - capSize * 1.1, size: capSize) }
    }

    /// A round knob with a pointer, `at` degrees clockwise from the top.
    mutating func knob(_ place: Place, _ x: Float, _ y: Float, radius: Float = 0.010, at angle: Float = 0, caption: String = "", capSize: Float = 0.0024, marks: Int = 0, _ finish: Finish = .bakelite) {
        let spot = place.moved(x, y).turned(angle)
        let outline = (0..<36).map { i -> Float2 in   // fluted
            let a = 2 * Float.pi * Float(i) / 36
            return Float2(sin(a), cos(a)) * radius * (i % 3 == 0 ? 0.93 : 1)
        }
        let top = slab(spot, outline, height: radius * 1.1, round: radius * 0.12, finish)
        solid.flat([top.point(-radius * 0.07, radius * 0.2, 0.0002), top.point(radius * 0.07, radius * 0.2, 0.0002), top.point(radius * 0.07, radius * 0.88, 0.0002), top.point(-radius * 0.07, radius * 0.88, 0.0002)],
                   normal: top.out, Finish(.paint, Ink.white, gloss: 0.2, wear: 0), part: part)
        for i in 0..<marks {
            let a = Float(i) * 270 / Float(max(marks - 1, 1)) - 135
            let from = Painter.onDial(radius * 1.25, a), to = Painter.onDial(radius * 1.55, a), side = Float2(to.y - from.y, from.x - to.x) * 0.12
            decalLine(place.moved(x, y), from, to, side)
        }
        if !caption.isEmpty { label(caption, place, x, y - radius * 1.6 - capSize, size: capSize) }
    }

    private mutating func decalLine(_ place: Place, _ a: Float2, _ b: Float2, _ side: Float2) {
        solid.flat([a - side, b - side, b + side, a + side].map { place.point($0.x, $0.y, 0.0003) }, normal: place.out, Finish(.paint, Ink.white, gloss: 0.1, wear: 0), part: part)
    }

    /// A small lamp with a coloured cap. The caption stands beside, below or on it, as the aircraft had it.
    mutating func lamp(_ place: Place, _ x: Float, _ y: Float, radius: Float = 0.0065, _ ink: UInt32, caption: String = "", capSize: Float = 0.0024, isOn: @escaping (PanelReadings) -> Bool) {
        let at = place.moved(x, y)
        turned(at, [(radius * 1.4, 0), (radius * 1.4, 0.0025), (radius * 1.1, 0.0032), (radius * 1.02, 0.0032)], sides: 18, .gunMetal)
        driven(by: { r, _ in CockpitPart(matrix_identity_float4x4, glow: isOn(r) ? 1 : 0) }) { c in
            c.turned(at, [(radius, 0.001), (radius, 0.0045), (radius * 0.75, 0.0068), (0.0001, 0.0078)], sides: 18, Finish(.lamp, ink, gloss: 0.75, wear: 0), crease: 70)
        }
        if !caption.isEmpty { label(caption, place, x, y - radius * 1.5 - capSize * 1.1, size: capSize) }
    }

    /// A lit panel: words that shine when something is the matter.
    mutating func signal(_ place: Place, _ x: Float, _ y: Float, _ width: Float, _ height: Float, _ text: String, _ ink: UInt32, capSize: Float = 0.0026, isOn: @escaping (PanelReadings) -> Bool) {
        let front = box(place.moved(x, y), width, height, 0.004, corner: 0.0015, .gunMetal)
        driven(by: { r, _ in CockpitPart(matrix_identity_float4x4, glow: isOn(r) ? 1 : 0) }) { c in
            c.box(front, width - 0.003, height - 0.003, 0.0012, corner: 0.001, round: 0.0004, Finish(.lamp, ink, gloss: 0.6, wear: 0))
            c.label(text, front.moved(0, 0, 0.0012), 0, Float(text.filter { $0 == "\n" }.count) * capSize * 0.87, size: capSize, ink: 0x0B0B0B)
        }
    }

    /// A hand wheel or crank on the wall.
    mutating func wheel(_ place: Place, _ x: Float, _ y: Float, radius: Float, _ finish: Finish, spokes: Int = 0, caption: String = "", degrees: ((PanelReadings) -> Double)? = nil) {
        let at = place.moved(x, y)
        turned(at, [(radius * 0.25, 0), (radius * 0.25, 0.012), (radius * 0.1, 0.014)], sides: 14, .steel)
        moving(.turn(at.origin, at.out) { r in degrees.map { -$0(r) } ?? 0 }) { c in
            if spokes == 0 {
                c.slab(at.moved(0, 0, 0.012), (0..<48).map { i in
                    let a = 2 * Float.pi * Float(i) / 48
                    return Float2(cos(a), sin(a)) * radius * (i % 4 < 2 ? 1 : 0.95)
                }, height: 0.014, round: 0.002, finish)
            } else {
                c.turned(at.moved(0, 0, 0.012), [(radius * 0.86, 0), (radius, 0.003), (radius, 0.009), (radius * 0.86, 0.012), (radius * 0.8, 0.006), (radius * 0.86, 0)], sides: 36, finish, crease: 70)
                for i in 0..<spokes {
                    let a = 2 * Float.pi * Float(i) / Float(spokes)
                    c.tube([at.point(0, 0, 0.012), at.point(cos(a) * radius * 0.88, sin(a) * radius * 0.88, 0.018)], radius: 0.004, sides: 8, finish)
                }
            }
        }
        if !caption.isEmpty { label(caption, place, x, y - radius - 0.007, size: 0.0030) }
    }

    /// A handle to pull: a T, a ring or a striped loop on a rod.
    mutating func handle(_ place: Place, _ x: Float, _ y: Float, width: Float = 0.05, length: Float = 0.03, _ finish: Finish, caption: String = "") {
        let at = place.moved(x, y)
        turned(at, [(0.010, 0), (0.010, 0.004), (0.007, 0.006)], sides: 14, .gunMetal)
        tube([at.origin, at.point(0, 0, length)], radius: 0.0045, sides: 10, .steel)
        tube([at.point(-width / 2, 0, length), at.point(width / 2, 0, length)], radius: 0.0075, sides: 12, finish)
        if !caption.isEmpty { label(caption, place, x, y - 0.017, size: 0.0026) }
    }
}
