import Foundation
import simd

/// Parts that several Soviet fighters had in common: windows in sheet metal, gunsights, and what the MiGs passed on to
/// each other.
extension CockpitBuilder {
    // MARK: Windows

    /// An egg-shaped outline round the origin, counter-clockwise from the right. `top` and `foot` are 2 for an ellipse and
    /// more for squarer corners; `narrow` is how much less wide it is at the top than at the foot, as a share.
    static func egg(_ width: Float, _ height: Float, top: Float = 2.3, foot: Float = 2.6, narrow: Float = 0, points: Int = 48) -> [Float2] {
        (0..<points).map { i in
            let a = 2 * Float.pi * Float(i) / Float(points), power = 2 / (sin(a) > 0 ? top : foot)
            let y = (sin(a) < 0 ? -1 : 1) * pow(abs(sin(a)), power)
            return Float2((cos(a) < 0 ? -1 : 1) * pow(abs(cos(a)), power) * width / 2 * (1 - narrow * (y + 1) / 2), y * height / 2)
        }
    }

    /// The plane through three points, facing the pilot: its middle, x to the right and y up.
    static func plane(_ a: Float3, _ b: Float3, _ c: Float3) -> Place {
        let middle = (a + b + c) / 3
        var out = simd_normalize(simd_cross(b - a, c - a))
        if simd_dot(out, middle) > 0 { out = -out }
        let right = simd_normalize(simd_cross(Float3(0, 1, 0), out))
        return Place(origin: middle, right: right, up: simd_cross(out, right))
    }

    /// Flat glass in a broad frame of sheet metal. Both outlines lie in the plane of `place`, counter-clockwise, with
    /// the same number of points. The metal swells toward the pilot by `swell` and falls back to the glass, `depth` behind.
    mutating func window(_ place: Place, pane: [Float2], frame: [Float2], swell: Float = 0.014, depth: Float = 0.026, rivets every: Float = 0, tint: UInt32 = 0xEFF5F0, seal: Bool = true, _ finish: Finish) {
        func ring(_ share: Float, _ z: Float) -> [Float3] { zip(frame, pane).map { let p = simd_mix($0, $1, Float2(repeating: share)); return place.point(p.x, p.y, z) } }
        let lip = pane.indices.map { i in 1 - 0.006 / max(simd_distance(frame[i], pane[i]), 0.012) }
        func inner(_ z: Float) -> [Float3] { pane.indices.map { let p = simd_mix(frame[$0], pane[$0], Float2(repeating: lip[$0])); return place.point(p.x, p.y, z) } }
        skin([ring(0, -depth), ring(0, swell * 0.35), ring(0.12, swell * 0.8), ring(0.5, swell), inner(swell * 0.92), ring(1, swell * 0.5), ring(1, -depth)], finish, wraps: true, crease: 50, edges: [4])
        if seal {
            let gum = Self.inset(pane, 0.006)
            skin([ring(1, -depth + 0.012), gum.map { place.point($0.x, $0.y, -depth + 0.008) }, gum.map { place.point($0.x, $0.y, -depth - 0.004) }], Finish(.rubber, 0x191A1A, gloss: 0.2, wear: 0), wraps: true)
        }
        glass.flat(pane.map { place.point($0.x, $0.y, -depth) }, normal: place.out, Finish(.paint, tint, gloss: 1, wear: 0), part: part)
        guard every > 0 else { return }
        for share: Float in [0.16, 0.80] {
            let line = ring(share, swell * (share < 0.5 ? 0.80 : 0.95))
            var since = every / 2
            for i in line.indices {
                let a = line[i], b = line[(i + 1) % line.count], length = simd_distance(a, b)
                while since < length {
                    rivet(Place(origin: a + (b - a) / length * since, right: place.right, up: place.up), finish)
                    since += every
                }
                since -= length
            }
        }
    }

    /// A three-cornered window beside the front pane, its corners rounded off by `round`. `corners` are those of the whole
    /// frame, whose metal is `width` broad; the first two and the last one set its plane.
    mutating func sideWindow(_ corners: [Float3], width: Float, round: Float = 0.05, swell: Float = 0.008, rivets: Float = 0, _ finish: Finish) {
        let place = Self.plane(corners[0], corners[1], corners[corners.count - 1])
        let flat = Self.counterClockwise(corners.map { Float2(simd_dot($0 - place.origin, place.right), simd_dot($0 - place.origin, place.up)) })
        // The corners of the frame are rounded only a little, so that no gap opens beside it.
        window(place, pane: Self.softened(Self.inset(flat, width), radius: round), frame: Self.softened(flat, radius: 0.004), swell: swell, depth: 0.014, rivets: rivets, tint: 0xF4F8F5, finish)
    }

    /// The simplest rivet head, for places with hundreds of them.
    private mutating func rivet(_ place: Place, _ finish: Finish) {
        turned(place, [(0.0026, 0), (0.0001, 0.0014)], sides: 6, finish, crease: 80, wornEdges: false)
    }

    /// Rivets on both sides of the frames at `ribs`, on the part of the walls that the pilot sees.
    mutating func wallRivets(ribs: [Float], from top: Float = -0.235, to foot: Float = -0.60, _ finish: Finish) {
        for side: Float in [-1, 1] {
            for z in ribs {
                for dz: Float in [-0.021, 0.021] { for y in stride(from: top, to: foot, by: -0.040) { rivet(wall(side, y, z + dz), finish) } }
            }
        }
    }

    /// The shelf of sheet metal under the tail of a hood: how wide it is at each z, half of it.
    mutating func shelf(_ rows: [(z: Float, half: Float)], y: Float, _ finish: Finish) {
        skin(rows.map { row in (0...4).map { Float3((Float($0) / 2 - 1) * row.half, y, row.z) } }, finish, side: .pilot)
        let front = rows[0]
        slab(.facing(0, y - 0.006, front.z), Self.rectangle(front.half * 2, 0.012, corner: 0.001), height: 0.003, round: 0.001, finish)
    }

    /// A wall of armoured glass behind the pilot's head, in a steel frame. `outline` is that of the glass.
    mutating func armouredGlass(_ place: Place, _ outline: [Float2], thick: Float = 0.073, frame width: Float = 0.022, _ finish: Finish) {
        let rim = outline.map { $0 * (1 + width / max(simd_length($0), 0.01)) }
        for (z, side) in [(Float(0), Float(1)), (-thick, -1)] {
            skin([rim.map { place.point($0.x, $0.y, z) }, outline.map { place.point($0.x, $0.y, z + side * 0.003) }, outline.map { place.point($0.x, $0.y, z - side * 0.008) }], finish, side: .pilot, wraps: true)
        }
        skin([rim.map { place.point($0.x, $0.y, -thick) }, rim.map { place.point($0.x, $0.y, 0) }], finish, wraps: true)
        // Seen from the edge such glass is green.
        solid.skin([outline.map { place.point($0.x, $0.y, -thick + 0.008) }, outline.map { place.point($0.x, $0.y, -0.008) }], Finish(.paint, 0x4B6B5E, gloss: 0.8, wear: 0), part: part, side: .pilot, wraps: true)
        glass.flat(outline.map { place.point($0.x, $0.y, -0.004) }, normal: place.out, Finish(.paint, 0xD9E8DF, gloss: 1, wear: 0), part: part)
        for i in outline.indices where i % max(outline.count / 10, 1) == 0 { screw(place.moved(0, 0, 0.003), outline[i].x + (rim[i].x - outline[i].x) * 0.55, outline[i].y + (rim[i].y - outline[i].y) * 0.55, size: 0.008) }
    }

    /// A tube bound with cord.
    mutating func bound(_ points: [Float3], radius: Float, turn: Float = 0.0045, _ finish: Finish) {
        let path = Self.rounded(points, steps: 24)
        let length = zip(path, path.dropFirst()).reduce(Float(0)) { $0 + simd_distance($1.0, $1.1) }
        let count = max(Int(length / turn) * 2, 4)
        // Even steps, thick and thin in turn.
        var fine: [Float3] = [], i = 0, before: Float = 0
        for k in 0...count {
            let want = length * Float(k) / Float(count)
            while i < path.count - 2, before + simd_distance(path[i], path[i + 1]) < want { before += simd_distance(path[i], path[i + 1]); i += 1 }
            fine.append(simd_mix(path[i], path[i + 1], Float3(repeating: min((want - before) / max(simd_distance(path[i], path[i + 1]), 1e-6), 1))))
        }
        loft(Self.rings(fine) { t in
            let r = radius * (Int((t * Float(count)).rounded()) % 2 == 0 ? 1 : 0.88)
            return (0..<14).map { let a = 2 * Float.pi * Float($0) / 14; return Float2(cos(a), sin(a)) * r }
        }, finish, crease: 70)
    }

    // MARK: Gunsights

    /// Eight slim diamonds that close round the wing tips of a target of 10 m, and the dot in the middle.
    static func eightDiamonds(_ r: PanelReadings, atRest: Float, widest: Double) -> [SightMark] {
        let radius = r.targetRange.map { Float((5_000 / max($0, 1)).clamped(10, widest)) } ?? atRest
        return [.dot(0, 0, radius: 1.3)] + (0..<8).map { i in
            let at = Painter.onDial(radius + 2.4, Float(i) * 45)
            return i % 2 == 0 ? .diamond(at.x, at.y, width: i % 4 == 0 ? 2.2 : 5.0, height: i % 4 == 0 ? 5.0 : 2.2) : .diamond(at.x, at.y, width: 3.4, height: 3.4)
        }
    }

    /// The fixed ring of the ASP-3, broken every 45 degrees, with two short dashes in each gap.
    static func brokenRing(_ radius: Float) -> [SightMark] {
        (0..<8).flatMap { i -> [SightMark] in
            let a = Float(i) * 45
            return [.ring(radius: radius, width: 1.2, from: a + 8, to: a + 37), .ring(radius: radius, width: 1.2, from: a - 4.2, to: a - 1.4), .ring(radius: radius, width: 1.2, from: a + 1.4, to: a + 4.2)]
        }
    }

    /// The gyro sights ASP-3 and ASP-4 of the MiG-15 and MiG-17: a tall box, on top of it one lens under the glass, on its
    /// face half a ball of black rubber for the forehead, below that the dial for the size of the target. `drop` is how far the
    /// box reaches down from the lens.
    mutating func aspBall(
        x: Float = 0, ahead: Float = 0.50, width: Float = 0.128, drop: Float = 0.135, glass pane: Float2 = Float2(0.100, 0.082), pad: Float = 0.044, color: UInt32 = 0xF6B24A, reticle: @escaping (PanelReadings) -> [SightMark]
    ) {
        let black = Finish(.crackle, 0x1B1C1E, gloss: 0.26, wear: 0.45), smooth = Finish(.paint, 0x151617, gloss: 0.40, wear: 0.40)
        let top = -pane.y / 2 * 0.77 - 0.026, z = -ahead
        // Three steps: the head with the lens, the box behind the pad, and the gyro's housing that goes down to the panel.
        let face = box(.facing(x, top - drop / 2, z - 0.130), width, drop, 0.166, corner: 0.016, round: 0.006, black)
        box(.facing(x, top - drop * 0.85, z - 0.190), width * 0.80, drop * 1.3, 0.10, corner: 0.012, round: 0.005, black)
        let deck = Place.flat(x, top, z - 0.030)
        turned(deck, [(0.043, 0), (0.043, 0.009), (0.040, 0.012), (0.035, 0.012), (0.035, 0.004)], sides: 36, smooth)
        turned(deck, [(0.035, 0.004), (0.022, 0.009), (0.0001, 0.011)], sides: 36, Finish(.paint, 0x1B2830, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        screws(deck, [(-width * 0.42, 0.045), (width * 0.42, 0.045), (-width * 0.42, -0.050), (width * 0.42, -0.050)], size: 0.006)
        // The pad, in a metal cup.
        let cup = face.moved(0, drop / 2 - pad - 0.004)
        turned(cup, [(pad + 0.004, 0), (pad + 0.004, 0.006), (pad + 0.001, 0.008)], sides: 36, smooth)
        let ball = (0...8).map { i -> (Float, Float) in
            let a = Float.pi / 2 * Float(i) / 8
            return (max(cos(a), 0.003) * pad, 0.006 + sin(a) * pad * 0.80)
        }
        turned(cup, ball, sides: 36, Finish(.rubber, 0x161616, gloss: 0.22, wear: 0), crease: 80, wornEdges: false)
        let low = face.moved(0, -drop / 2 + 0.020)
        placard(low, 0, 0, 0.058, 0.026) { p in
            p.fill(0x121314)
            for i in 0...12 {
                let a = -60 + Float(i) * 10
                p.line(Float2(0, -0.026) + Painter.onDial(i % 3 == 0 ? 0.028 : 0.030, a * 0.75), Float2(0, -0.026) + Painter.onDial(0.034, a * 0.75), width: 0.0006, Ink.white)
            }
            for (i, metres) in [7, 11, 20, 35].enumerated() { p.text("\(metres)", Float2(0, -0.026) + Painter.onDial(0.0225, (-60 + Float(i) * 40) * 0.75), size: 0.0042, Ink.white) }
        }
        for side: Float in [-1, 1] { knob(low, side * width * 0.36, 0.002, radius: 0.0095, at: side * 50, smooth) }
        // Gyro or fixed on the left, the lamp's dimmer on the right.
        lever(.wall(1, x - width / 2, top - 0.034, z - 0.005), 0, 0, length: 0.026, along: 90, knob: .ball, size: 0.0075, .red) { _ in 0 }
        knob(.wall(-1, x + width / 2, top - 0.040, z - 0.020), 0, 0, radius: 0.013, at: 30, smooth)
        var sight = Gunsight(glass: .facing(x, -0.002, z, tilt: -40), size: pane, reticle: reticle)
        sight.color = color
        reflector(sight, thick: 0.005)
        for side: Float in [-1, 1] {
            box(.flat(x + side * (pane.x / 2 + 0.004), top - 0.002, z - 0.022), 0.012, 0.046, 0.016, corner: 0.003, smooth)
        }
    }

    // MARK: MiGs

    /// The stand of the throttle on the left wall. The grip is a cylinder lying across, which is turned to set the range of
    /// the sight. The slotted plate behind it is that of the flaps.
    mutating func throttleMiG(_ y: Float, _ z: Float, _ finish: Finish, grip: Finish, knob: Knob = .barrel, caption: String, levers: Int = 1, flaps: (title: String, stops: [String])?) {
        let read: (PanelReadings) -> Double = { $0.throttleLever * 0.82 + $0.boost * 0.18 }
        quadrant(wall(-1, y, z, off: 0.012), width: 0.205, height: 0.125, finish, sweep: 60, (0..<levers).map { (knob, 0.0185, 0.128 - Float($0) * 0.010, grip, $0 == 0 ? caption : "", read) })
        guard let flaps else { return }
        let plate = box(wall(-1, y + 0.018, z + 0.165, off: 0.012), 0.072, 0.112, 0.030, corner: 0.010, finish)
        lever(plate, -0.012, 0, length: 0.040, knob: .flap, size: 0.012, .steel) { 28 - $0.flapLever * 56 }
        for (i, stop) in flaps.stops.enumerated() { label(stop, plate, 0.018, 0.036 - Float(i) * 0.072 / Float(max(flaps.stops.count - 1, 1)), size: 0.0034) }
        label(flaps.title, plate, 0, -0.050, size: 0.0036)
    }

    /// The gear lever in its upright slot, up, neutral and down, with the red catch that has to be pressed first.
    mutating func gearSlot(_ place: Place, height: Float = 0.105, _ finish: Finish, title: String, stops: [String]) {
        let slot = box(place, 0.046, height, 0.005, corner: 0.006, finish)
        painted(slot, [Float2(-0.0125, -height * 0.38), Float2(-0.0065, -height * 0.38), Float2(-0.0065, height * 0.38), Float2(-0.0125, height * 0.38)], 0x050505)
        lever(slot, -0.0095, 0, length: 0.046, knob: .wheel, size: 0.0125, .bakelite) { 34 - $0.gearLever * 68 }
        for (i, stop) in stops.enumerated() { label(stop, slot, 0.0095, height * (0.33 - 0.33 * Float(i)), size: 0.0027) }
        label(title, place, 0, -height / 2 - 0.007, size: 0.0036)
    }

    /// The aircraft from above with a lamp for every leg: red while it is up, green when it is locked down.
    mutating func gearLamps(_ place: Place, width: Float = 0.095, height: Float = 0.050, swept: Float = 0.012, _ finish: Finish, title: String = "") {
        let sign = box(place, width, height, 0.004, corner: 0.004, finish)
        let half: [Float2] = [Float2(0.0035, 0.012), Float2(0.026, 0.002 - swept * 0.5), Float2(0.026, -0.003 - swept * 0.5), Float2(0.0035, 0.001), Float2(0.003, -0.012), Float2(0.009, -0.016), Float2(0.009, -0.019), Float2(0.0015, -0.018)]
        painted(sign, [Float2(0, 0.021)] + half + half.reversed().map { Float2(-$0.x, $0.y) }, 0xD8D6CC)
        for (x, y) in [(Float(0), Float(0.011)), (-0.017, -0.002), (0.017, -0.002)] {
            lamp(sign, x - 0.0033, y, radius: 0.0027, 0x38C850) { $0.gear > 0.98 }
            lamp(sign, x + 0.0045, y, radius: 0.0027, 0xE02A18) { $0.gear < 0.98 }
        }
        if !title.isEmpty { label(title, place, 0, -height / 2 - 0.006, size: 0.0032) }
    }

    /// Two taps with red handles that let the spare air into gear and flaps, between four gauges.
    mutating func airTaps(_ place: Place, width: Float = 0.250, _ finish: Finish, taps: [String], gauges: [String], unit: String = "КГ/СМ²") {
        let board = plate(place, Self.rectangle(width, 0.110, corner: 0.010), thick: 0.010, finish)
        for (i, name) in gauges.enumerated() {
            let x = (Float(i) - 1.5) * width * 0.235, isBottle = i < 2
            mount(.gaugeRussian(name, unit: unit, [(0, -130), (isBottle ? 150 : 80, 130)], every: isBottle ? 10 : 5, numbers: isBottle ? [0, 50, 100, 150] : [0, 40, 80], radius: 0.0185) {
                [118, 124, 52, $0.brakes * 9][i]
            }, on: board, x, 0.024, Bezel(shape: .round, width: 0.0045, height: 0.007, screws: 0))
        }
        for (i, name) in taps.enumerated() {
            let tap = board.moved((Float(i) - 0.5) * width * 0.44, -0.026)
            turned(tap, [(0.0095, 0), (0.0095, 0.006), (0.0065, 0.008), (0.0065, 0.014)], sides: 16, .steel)
            slab(tap.moved(0, 0, 0.012).turned(i == 0 ? 8 : -6), Self.softened([Float2(-0.027, -0.006), Float2(0, -0.0085), Float2(0.027, -0.006), Float2(0.027, 0.006), Float2(0, 0.0085), Float2(-0.027, 0.006)], radius: 0.005), height: 0.008, round: 0.002, .red)
            label(name, board, (Float(i) - 0.5) * width * 0.44, -0.0455, size: 0.0032)
        }
    }

    /// A round lid on a low foot, as on oxygen regulators. Returns its top.
    mutating func turnedBox(_ place: Place, radius: Float = 0.044, height: Float = 0.040, _ finish: Finish) -> Place {
        turned(place, [(radius * 1.12, 0), (radius * 1.12, height * 0.35), (radius, height * 0.45), (radius, height * 0.92), (radius * 0.94, height), (0.0001, height)], sides: 36, finish)
        // Ribbed for the hand.
        slab(place.moved(0, 0, height * 0.45), (0..<72).map { i in
            let a = 2 * Float.pi * Float(i) / 72
            return Float2(cos(a), sin(a)) * radius * (i % 4 < 2 ? 1.045 : 1.0)
        }, height: height * 0.44, round: 0.0008, finish)
        return place.moved(0, 0, height)
    }

    /// The control box of the radio compass: a window with the tuning scale, two cranks and a meter.
    mutating func radioCompassBox(_ place: Place, _ finish: Finish, title: String = "АРК-5", words: [String] = ["ОТКЛ  КОМП  АНТ  РАМКА", "ГРОМК", "НАСТР"]) {
        let front = box(place, 0.140, 0.112, 0.055, corner: 0.006, round: 0.003, finish)
        mount(.gaugeRussian(title, unit: "КГЦ", [(150, -130), (1_300, 130)], every: 50, numbers: [150, 400, 700, 1_000, 1_300], radius: 0.024) { _ in 590 }, on: front, -0.026, 0.022, Bezel(shape: .round, width: 0.004, height: 0.006, screws: 0))
        mount(.halfSoviet("", unit: "", 0, 10, every: 1, numbers: [], radius: 0.0125) { _ in 6.4 }, on: front, 0.040, 0.034, Bezel(shape: .round, width: 0.003, height: 0.005, screws: 0))
        knob(front, 0.040, 0.004, radius: 0.0095, at: -40, .bakelite)
        knob(front, -0.036, -0.032, radius: 0.012, at: 60, marks: 4, .bakelite)
        knob(front, 0.030, -0.030, radius: 0.014, at: 110, .bakelite)
        label(words[0], front, -0.036, -0.0505, size: 0.0021)
        label(words[1], front, 0.040, -0.0095, size: 0.0021)
        label(words[2], front, 0.030, -0.0505, size: 0.0024)
        for side: Float in [-1, 1] { tube([front.point(side * 0.062, 0.034, 0), front.point(side * 0.062, 0.034, 0.016), front.point(side * 0.062, -0.034, 0.016), front.point(side * 0.062, -0.034, 0)], radius: 0.003, bends: true, .steel) }
    }
}
