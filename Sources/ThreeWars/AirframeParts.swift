import Foundation
import simd

/// The fittings that turn a set of hulls and wings into an aircraft.
extension AirframeBuilder {
    // MARK: Cockpit

    /// A straight frame member along the canopy, `degrees` from the top on both sides.
    struct Rail {
        var degrees: Float
        var from: Float
        var to: Float
    }

    /// - Parameter arches: stations of the frames that run across the canopy
    @discardableResult
    mutating func canopy(
        _ sections: [Section], front: End = .tip(0.75), back: End = .tip(0.7),
        arches: [Float] = [], rails: [Rail] = [], frameWidth: Float = 0.05, frame: Paint? = nil
    ) -> Hull {
        hood = Hull(sections, front: front, back: back)
        // The far mesh goes without: AircraftPass draws this glass at every distance.
        guard isFine else { return Hull(sections, front: front, back: back) }
        let home = layer
        layer = .glass
        let hull = body(sections, front: front, back: back, paint: .glass, around: 28, spacing: 0.22)
        layer = .cockpit
        defer { layer = home }
        var framePaint = frame ?? livery.upper
        framePaint.gloss = min(framePaint.gloss, 0.6)
        for s in arches {
            let path = stride(from: Float(-108), through: 108, by: 12).map {
                (point: hull.point(s, degrees: $0), normal: hull.normal(s, degrees: $0))
            }
            strip(path, width: frameWidth, height: 0.012, framePaint)
        }
        for rail in rails {
            for sign: Float in rail.degrees == 0 ? [1] : [1, -1] {
                let path = (0...8).map { i -> (point: Float3, normal: Float3) in
                    let s = rail.from + (rail.to - rail.from) * Float(i) / 8
                    return (hull.point(s, degrees: rail.degrees * sign), hull.normal(s, degrees: rail.degrees * sign))
                }
                strip(path, width: frameWidth, height: 0.012, framePaint)
            }
        }
        return hull
    }

    /// Dark cockpit floor, seat and pilot. `y` is the sill, `s` the seat back, `head` the top of the helmet.
    mutating func crew(s: Float, y: Float, head: Float? = nil, width: Float = 0.6, length: Float = 1.7, helmet: Paint = Paint(0x5B4632)) {
        marks.append(Mark(
            kind: .patch, center: Float3(0, y, s - length * 0.32),
            u: Float3(width / 2, 0, 0), v: Float3(0, 0, -length / 2), depth: 0.3, color: .cockpit
        ))
        let home = layer
        defer { layer = home }
        // The first crew is the player's own; anyone behind stays in view.
        if seat == nil, let hood {
            seat = PilotSeat(s: s, sill: y, head: head ?? y + 0.46, hood: hood, fuselage: fuselage)
            layer = .cockpit
        }
        let y = (head ?? y + 0.46) - 0.525
        box(Float3(0, y + 0.12, s + 0.07), Float3(0.40, 0.62, 0.08), Paint(0x2A2E28, gloss: 0.1))
        guard isFine else { return ball(Float3(0, y + 0.395, s - 0.13), 0.14, helmet) }
        body([
            Section(s - 0.26, y + 0.10, y + 0.10, 0), Section(s - 0.14, y + 0.24, y - 0.15, 0.42, square: 2.6),
            Section(s - 0.02, y + 0.22, y - 0.15, 0.40, square: 2.6), Section(s + 0.03, y, y, 0),
        ], front: .tip(0.5), back: .tip(0.5), paint: Paint(0x4E4B38, gloss: 0.05), around: 12)
        ball(Float3(0, y + 0.395, s - 0.13), 0.13, helmet)
        ball(Float3(0, y + 0.38, s - 0.19), 0.10, Paint(0x2B2622, gloss: 0.4))
        box(Float3(0, y + 0.03, s - 0.80), Float3(width * 0.8, 0.22, 0.22), .cockpit)
    }

    mutating func ball(_ c: Float3, _ radius: Float, _ paint: Paint) {
        let rows = isFine ? 8 : 4, sides = isFine ? 12 : 6
        loft((0...rows).map { k in
            let turn = Float(k) / Float(rows) * .pi
            let r = k == 0 || k == rows ? 0 : radius * sin(turn)
            return (0...sides).map { i in
                let angle = Float(i % sides) / Float(sides) * 2 * .pi
                return c + Float3(sin(angle) * r, cos(angle) * r, -radius * cos(turn))
            }
        }, paints: [paint])
    }

    // MARK: Piston engines

    /// Blades that are drawn at rest, and the disc they blur into.
    mutating func propeller(
        x: Float = 0, y: Float = 0, s: Float, radius: Float, blades: Int, chord: Float,
        paint: Paint = .bladeBlack, tip: Paint = Paint(0xD8B32A, gloss: 0.3), hub: Float = 0.14
    ) {
        guard isFine else { return }
        let home = layer
        let center = Float3(x, y, s)
        layer = .blades
        hinge = addHinge(Hinge(pivot: center, axis: Float3(0, 0, 1), angle: 0, driver: .propeller))
        // Radius, chord and thickness as fractions, then the blade angle in degrees.
        let cuts: [(r: Float, chord: Float, thick: Float, angle: Float)] = [
            (hub, 0.55, 0.45, 62), (0.30, 0.90, 0.16, 52), (0.50, 1.0, 0.10, 40), (0.72, 0.95, 0.08, 31),
            (0.90, 0.78, 0.07, 26), (0.97, 0.52, 0.06, 25), (1.0, 0.12, 0.06, 25),
        ]
        for blade in 0..<blades {
            let turn = Float(blade) / Float(blades) * 2 * .pi
            let outward = Float3(sin(turn), cos(turn), 0)
            let tangent = Float3(cos(turn), -sin(turn), 0)
            let rings = cuts.map { cut -> [Float3] in
                let angle = cut.angle * .pi / 180
                let across = tangent * cos(angle) + Float3(0, 0, sin(angle))
                let through = simd_cross(across, outward)
                return (0...8).map { i in
                    let t = Float(i % 8) / 8 * 2 * .pi
                    return center + outward * cut.r * radius
                        + across * cos(t) * cut.chord * chord / 2
                        + through * sin(t) * cut.thick * cut.chord * chord / 2
                }
            }
            loft(rings, paints: cuts.indices.dropLast().map { $0 >= 4 ? tip : paint })
        }
        layer = .discs
        // The shader reads the blade count and the blade width relative to the radius from one number.
        card(center, Float3(radius, 0, 0), Float3(0, radius, 0), paint, tag: Float(blades) + min(chord / radius, 0.9))
        layer = home
    }

    mutating func spinner(from s0: Float = 0, to s1: Float, radius: Float, x: Float = 0, y: Float = 0, power: Float = 0.55, paint: Paint) {
        body([Section(s0, y, y, 0, x: x), Section(s1, radius: radius, x: x, y: y)], front: .tip(power), paint: paint, around: 24)
        rod(Float3(x, y, s1 - 0.05), Float3(x, y, s1 + 0.75), 0.06, .dullMetal)   // the shaft it turns on
    }

    /// Cylinders and crankcase inside an open cowling.
    mutating func radialEngine(x: Float = 0, y: Float = 0, s: Float, radius: Float, cylinders: Int = 9) {
        guard isFine else { return }
        for i in 0..<cylinders {
            let angle = Float(i) / Float(cylinders) * 2 * .pi
            let out = Float3(sin(angle), cos(angle), 0)
            let center = Float3(x, y, s)
            rod(center + out * radius * 0.30, center + out * radius * 0.96, radius * 0.17, to: radius * 0.21, Paint(0x3E4041, gloss: 0.35))
        }
        body([
            Section(s - 0.22, y, y, 0, x: x), Section(s - 0.05, radius: radius * 0.34, x: x, y: y),
            Section(s + 0.10, radius: radius * 0.36, x: x, y: y),
        ], front: .tip(0.5), paint: Paint(0x6B6F70, gloss: 0.4), around: 16)
    }

    /// A row of exhaust stubs; use inside `mirrored`.
    mutating func stacks(x: Float, y: Float, from: Float, to: Float, count: Int, drop: Float = 0) {
        guard isFine else { return }
        for i in 0..<count {
            let t = Float(i) / Float(max(count - 1, 1))
            let start = Float3(x - 0.08, y - drop * t, from + (to - from) * t)
            rod(start, start + Float3(0.13, -0.02, 0.12), 0.036, to: 0.040, sides: 6, Paint(0x3B332E, gloss: 0.35))
        }
        let length = to - from + 2.6
        for sign: Float in [1, -1] {
            marks.append(Mark(kind: .soot, center: Float3(sign * x, y - drop / 2 - 0.05, from + 0.05 + length / 2),
                              u: Float3(0, -0.10, length / 2), v: Float3(0, -sign * (0.24 + drop / 2), 0), depth: 0.45))
        }
    }

    // MARK: Jets

    /// Afterburner flame behind a nozzle. Built at full length; the shader draws it out with boost.
    mutating func burner(x: Float = 0, y: Float, s: Float, radius: Float, length: Float) {
        guard isFine else { return }
        let home = layer
        layer = .flames
        flameBase = s
        for (shell, width, reach) in [(0, 0.92, 1.0), (1, 0.55, 0.62)] as [(Float, Float, Float)] {
            let steps = 12, sides = 16
            let rings = (0...steps).map { k -> [Float3] in
                let t = Float(k) / Float(steps)
                let r = radius * width * (1 - powf(t, 1.6)) + 0.01
                return (0...sides).map { i in
                    let angle = Float(i % sides) / Float(sides) * 2 * .pi
                    return Float3(x + sin(angle) * r, y + cos(angle) * r, s - 0.25 + t * length * reach)
                }
            }
            let panels = (0...steps).map { k in [Float2](repeating: Float2(Float(k) / Float(steps), shell), count: sides + 1) }
            loft(rings, paints: [Paint(0xFFB070)], panels: panels, isOpen: true)
        }
        // The fire inside the pipe, seen from behind. The shader tells it by a second coordinate of 2 (rim) to 3 (middle).
        disc(Float3(x, y, s - 0.12), radius: radius, Paint(0xFFB070), middle: Float2(0, 3), rim: Float2(0, 2))
        layer = home
    }

    /// Upright plate that stands on the upper wing surface; use inside `mirrored`.
    mutating func fence(x: Float, height: Float, from f0: Float = -0.01, to f1: Float = 0.75) {
        guard isFine else { return }
        let steps = 6
        var low: [Float3] = [], high: [Float3] = []
        for i in 0...steps {
            let f = f0 + (f1 - f0) * Float(i) / Float(steps)
            let p = mainWing.surface(x, max(f, 0), upper: true) + Float3(0, 0, min(f, 0) * mainWing.at(x).chord)
            low.append(p - Float3(0, 0.05, 0))
            high.append(p + Float3(0, height * (i == 0 ? 0.45 : 1), 0))
        }
        let half = Float3(0.012, 0, 0)
        for i in 0..<steps {
            block(
                [low[i] - half, low[i] + half, low[i + 1] + half, low[i + 1] - half],
                [high[i] - half, high[i] + half, high[i + 1] + half, high[i + 1] - half], livery.upper
            )
        }
    }

    // MARK: Stores, guns, aerials

    /// Hangs under the main wing, with its top inside it. Use inside `mirrored`, after the wing.
    mutating func pylon(x: Float, s: Float, chord: Float, drop: Float, sweep: Float = 0.3) {
        guard isFine else { return }
        let y = mainWing.at(x).y
        fin([
            WingStation(y, s, chord, x, 0.07), WingStation(y - drop, s + sweep, chord * 0.85, x, 0.07),
        ], tip: .square, paint: underside)
    }

    mutating func tank(x: Float, y: Float, from s0: Float, to s1: Float, radius: Float, paint: Paint? = nil) {
        let length = s1 - s0
        body([
            Section(s0, y, y, 0, x: x), Section(s0 + length * 0.30, radius: radius, x: x, y: y),
            Section(s0 + length * 0.55, radius: radius, x: x, y: y), Section(s1, y, y, 0, x: x),
        ], front: .tip(0.55), back: .tip(0.75), paint: paint ?? underside, around: 20)
    }

    /// A barrel, from its root to its muzzle. Like the aerials it does not count toward the length.
    mutating func gun(x: Float, y: Float, from back: Float, to front: Float, radius: Float = 0.028) {
        probe(Float3(x, y, back), Float3(x, y, front), radius, radius, .gunMetal)
    }

    /// An aerial or pitot tube. It is left out of the length, as published figures usually do.
    mutating func probe(_ a: Float3, _ b: Float3, _ r0: Float = 0.02, _ r1: Float = 0.012, _ paint: Paint = .steel) {
        guard isFine else { return }
        countsTowardSize = false
        rod(a, b, r0, to: r1, sides: 6, paint)
        countsTowardSize = true
    }

    /// An aerial that stands on the hood. Seen from inside, it would hang in the air like the rest of the frame.
    mutating func hoodMast(_ a: Float3, _ b: Float3, _ r0: Float, _ r1: Float, _ paint: Paint) {
        let home = layer
        layer = .cockpit
        probe(a, b, r0, r1, paint)
        layer = home
    }

    // MARK: Moving parts

    enum Fold { case inward, outward, forward, aft }

    /// One undercarriage leg, built extended. The shader folds it about its top as `gear` falls to 0.
    /// For the pair of main legs use it inside `mirrored`.
    mutating func gearLeg(
        top: Float3, axle: Float3, wheel radius: Float, width: Float, fold: Fold, degrees: Float = 88,
        strut: Float = 0.055, wheels: Int = 1, door: Float = 0.32
    ) {
        guard isFine else { return }
        let home = layer
        layer = .gear
        let axis: Float3 = fold == .inward || fold == .outward ? Float3(0, 0, 1) : Float3(1, 0, 0)
        let sign: Float = fold == .outward || fold == .forward ? 1 : -1
        hinge = addHinge(Hinge(pivot: top, axis: axis, angle: sign * degrees * .pi / 180, driver: .gear))

        let isPair = wheels > 1
        // A single wheel sits beside its strut, a pair straddles it.
        let foot = isPair || fold == .forward || fold == .aft && top.x == 0 ? axle : axle - Float3(width * 0.75, 0, 0)
        rod(top, foot + (top - foot) * 0.35, strut, .steel)
        rod(foot + (top - foot) * 0.4, foot, strut * 0.72, Paint(0xC9CCCE, gloss: 0.8))
        rod(foot - Float3(width * 0.6, 0, 0), foot + Float3(width * 0.6, 0, 0), strut * 0.7, .steel)
        let places: [Float] = isPair ? [-width * 0.85, width * 0.85] : [0]
        for shift in places {
            let c = axle + Float3(shift, 0, 0)
            let half = Float3(width / 2, 0, 0)
            wheelTire(c, half: width / 2, radius: radius)
            rod(c - half * 1.04, c + half * 1.04, radius * 0.48, sides: 12, .dullMetal)
        }
        if door > 0 {
            // The plate that covers the leg when it is stowed.
            let side = fold == .inward || fold == .outward ? Float3(0, 0, door / 2) : Float3(door / 2, 0, 0)
            let away = fold == .inward ? Float3(0.09, 0, 0) : (fold == .outward ? Float3(-0.09, 0, 0) : Float3(0, 0, fold == .aft ? -0.09 : 0.09))
            let thin = simd_normalize(away) * 0.02
            let a = top + away, b = top + (axle - top) * 0.72 + away
            block([a - side, a + side, a + side + thin, a - side + thin], [b - side, b + side, b + side + thin, b - side + thin], underside)
        }
        layer = home
    }

    private mutating func wheelTire(_ c: Float3, half: Float, radius: Float) {
        let sides = 18
        let profile: [(Float, Float)] = [(-1, 0.80), (-0.8, 0.95), (0, 1), (0.8, 0.95), (1, 0.80)]
        loft(profile.map { x, r in
            (0...sides).map { i in
                let angle = Float(i % sides) / Float(sides) * 2 * .pi
                // Up, then forward, which is the order `loft` wants for rings that advance along +x.
                return c + Float3(x * half, cos(angle) * r * radius, -sin(angle) * r * radius)
            }
        }, paints: [.rubber])
    }

    /// A flap plate under the trailing edge of the main wing; use inside `mirrored`.
    mutating func flap(from x0: Float, to x1: Float, degrees: Float = 40) {
        guard isFine else { return }
        let home = layer
        layer = .flaps
        let a = mainWing.surface(x0, 0.74, upper: false), b = mainWing.surface(x1, 0.74, upper: false)
        hinge = addHinge(Hinge(pivot: a, axis: simd_normalize(b - a), angle: degrees * .pi / 180, driver: .flaps))
        let c = mainWing.surface(x1, 0.99, upper: false), d = mainWing.surface(x0, 0.99, upper: false)
        let up = Float3(0, 0.035, 0), thin = Float3(0, 0.008, 0)
        block([a, b, c, d], [a + up, b + up, c + thin, d + thin], underside)
        layer = home
    }

    // MARK: Markings

    /// A marking on the main wing. Negative x is the left wing.
    mutating func wingMark(_ kind: Mark.Kind, x: Float, chord fraction: Float = 0.45, size: Float, upper: Bool) {
        var center = mainWing.surface(abs(x), fraction, upper: upper)
        let inner = mainWing.surface(abs(x) - 0.3, fraction, upper: upper), outer = mainWing.surface(abs(x) + 0.3, fraction, upper: upper)
        var along = simd_normalize(Float3(outer.x - inner.x, outer.y - inner.y, 0))
        if x < 0 {
            center.x = -center.x
            along.y = -along.y
        }
        marks.append(Mark(kind: kind, center: center, u: along * (upper ? size : -size), v: Float3(0, 0, -size), depth: 0.3))
    }

    /// The same marking on both sides of the fuselage.
    mutating func sideMarks(_ kind: Mark.Kind, s: Float, y: Float? = nil, size: Float) {
        let shape = fuselage.shape(at: s)
        let height = y ?? shape[3]
        for sign: Float in [1, -1] {
            marks.append(Mark(
                kind: kind, center: Float3(sign * shape[2] / 2, height, s),
                u: Float3(0, 0, -sign * size), v: Float3(0, size, 0), depth: max(0.3, shape[2] * 0.42)
            ))
        }
    }

    /// A marking on both sides of a fin.
    mutating func finMarks(_ kind: Mark.Kind, s: Float, y: Float, x: Float = 0, size: Float) {
        for sign: Float in [1, -1] {
            marks.append(Mark(
                kind: kind, center: Float3(x, y, s), u: Float3(0, 0, -sign * size), v: Float3(0, size, 0), depth: 0.25
            ))
        }
    }

    /// A rectangle of flat paint seen from above, such as an anti-glare panel ahead of the windscreen.
    mutating func topPatch(from s0: Float, to s1: Float, y: Float, width: Float, depth: Float = 0.35, _ paint: Paint) {
        marks.append(Mark(
            kind: .patch, center: Float3(0, y, (s0 + s1) / 2),
            u: Float3(width / 2, 0, 0), v: Float3(0, 0, -(s1 - s0) / 2), depth: depth, color: paint
        ))
    }
}
