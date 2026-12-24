import Foundation
import simd

extension Finish {
    /// Black plastic. Unlike `.bakelite` it counts as worn, for what was never touched may be luminous at night.
    static let phenolic = Finish(.paint, 0x15120F, gloss: 0.55, wear: 0.05)
}

/// What several American fighters of the Second World War had in common.
extension CockpitBuilder {
    /// Where a hoop made by `arch` passes `x`, for a strut that meets it there.
    static func crossing(_ arch: [Float3], x: Float) -> Float3 {
        let next = arch.firstIndex { $0.x >= x } ?? arch.count - 1
        guard next > 0 else { return arch[0] }
        let a = arch[next - 1], b = arch[next]
        return simd_mix(a, b, Float3(repeating: b.x > a.x ? (x - a.x) / (b.x - a.x) : 1))
    }

    /// The same line with its points evenly apart.
    static func evenly(_ path: [Float3], _ count: Int) -> [Float3] {
        let lengths = zip(path, path.dropFirst()).map { simd_distance($0, $1) }, whole = lengths.reduce(0, +)
        var i = 0, passed: Float = 0
        return (0...count).map { step in
            let goal = whole * Float(step) / Float(count)
            while i < lengths.count - 1, passed + lengths[i] < goal { passed += lengths[i]; i += 1 }
            return simd_mix(path[i], path[i + 1], Float3(repeating: min((goal - passed) / max(lengths[i], 1e-6), 1)))
        }
    }

    /// A curved pane beside the windscreen, between the post in front and the bow behind it, both from the sill upward.
    mutating func sidePane(from post: [Float3], to bow: [Float3], bulge: Float, tint: UInt32 = 0xF4F8F5) {
        let near = Self.evenly(post, 16), far = Self.evenly(bow, 16), out = Float3(bow[0].x > 0 ? 1 : -1, 0.35, 0)
        dome((0...6).map { i in
            let t = Float(i) / 6
            return zip(near, far).map { simd_mix($0, $1, Float3(repeating: t)) + out * (bulge * sin(.pi * t)) }
        }, tint: tint)
    }

    /// The lower part of both walls in a colour of its own.
    mutating func lining(_ heights: [Float], from front: Float, to back: Float, _ finish: Finish) {
        for side: Float in [-1, 1] {
            skin((0...8).map { i in heights.map { wall(side, $0, front + (back - front) * Float(i) / 8, off: 0.0025).origin } }, finish, side: .pilot, crease: 50)
        }
    }

    // MARK: The reflector sight Mark 8

    enum Mark8Glass {
        case round(Float)           // diameter, between two fork arms
        case plate(Float, Float)    // width and height, between two cheeks
        case loose(Float, Float)    // the same, held by something else
    }

    /// The Navy's sight, which the Army used as well: a stout tube with a lens on top that throws the rings up onto a slanted
    /// glass. `top` is the height of the lens; the socket of its lamp points along `elbow`.
    mutating func mark8(ahead: Float, top: Float, glass kind: Mark8Glass, elbow: Float3 = Float3(0, -0.2, -1), hasPad: Bool = true, tail: Float = 0.150, fork: Finish = .gunMetal) {
        let black = Finish(.paint, 0x212223, gloss: 0.30, wear: 0.5), at = Place.flat(0, top, -ahead)
        turned(at, [(0.0001, -tail), (0.022, -tail), (0.025, -tail + 0.004), (0.025, -0.098), (0.034, -0.088), (0.038, -0.052), (0.046, -0.044), (0.048, -0.040), (0.048, -0.004), (0.045, 0), (0.0385, 0), (0.0385, -0.006)], sides: 36, black)
        turned(at, [(0.0385, -0.006), (0.024, -0.001), (0.0001, 0.0015)], sides: 36, Finish(.paint, 0x1A2530, gloss: 1, wear: 0), crease: 90, wornEdges: false)
        turned(at.moved(0, 0, -0.094), [(0.029, -0.006), (0.029, 0.004)], sides: 30, .gunMetal)
        for a: Float in [35, 145, 215, 325] { // clamp screws round the head
            let way = Float3(cos(a * .pi / 180), 0, -sin(a * .pi / 180))
            tube([at.origin + way * 0.046 - Float3(0, 0.022, 0), at.origin + way * 0.053 - Float3(0, 0.022, 0)], radius: 0.0042, sides: 10, .steel)
        }
        // The lamp, reached from the side.
        let foot = at.origin - Float3(0, tail - 0.020, 0), way = simd_normalize(elbow)
        tube([foot, foot + way * 0.050, foot + way * 0.062 - Float3(0, 0.006, 0), foot + way * 0.095 - Float3(0, 0.012, 0)], radius: 0.0150, sides: 16, bends: true, black)
        tube([foot + way * 0.060 - Float3(0, 0.005, 0), foot + way * 0.071 - Float3(0, 0.007, 0)], radius: 0.0172, sides: 18, .brass)
        if hasPad {
            let arc = (0...8).map { i -> Float3 in
                let a = (Float(i) * 20 - 80) * .pi / 180
                return at.origin + Float3(sin(a) * 0.057, -0.024, cos(a) * 0.057)
            }
            tube(arc, radius: 0.0145, sides: 14, bends: true, Finish(.leather, 0x191716, gloss: 0.24, wear: 0.1))
        }

        let place = Place.facing(0, 0, -ahead, tilt: -42)
        switch kind {
        case .round(let across):
            reflector(Gunsight(glass: place, size: Float2(across, across), isRound: true, reticle: Self.mark8Reticle), thick: 0.005, frame: nil)
            turned(place.moved(0, 0, -0.004), [(across / 2 + 0.0028, 0), (across / 2 + 0.0028, 0.0028), (across / 2, 0.0028), (across / 2, 0)], sides: 44, fork)
            for side: Float in [-1, 1] {
                let hinge = place.point(side * (across / 2 + 0.004), -0.004, -0.002)
                strap([at.origin + Float3(side * 0.050, -0.034, -0.004), at.origin + Float3(side * 0.052, 0.004, -0.004), hinge], normal: Float3(side, 0, 0), width: 0.017, thick: 0.005, bends: false, fork)
                tube([hinge - Float3(side * 0.003, 0, 0), hinge + Float3(side * 0.006, 0, 0)], radius: 0.0075, sides: 14, fork)
            }
        case .plate(let width, let height):
            reflector(Gunsight(glass: place, size: Float2(width, height), reticle: Self.mark8Reticle), thick: 0.005, frame: nil)
            for side: Float in [-1, 1] { // cheeks, cut slanting along the glass
                let cheek = Place(origin: Float3(side * (width / 2 + 0.001), top, -ahead), right: Float3(0, 0, -side), up: Float3(0, 1, 0)), s = side
                let low = place.point(0, -height * 0.52).y - top, high = place.point(0, height * 0.16).y - top
                slab(cheek, Self.softened([Float2(s * -0.034, -0.034), Float2(s * 0.036, -0.034), Float2(s * (height * 0.36 + 0.010), low), Float2(s * 0.004, high), Float2(s * -0.010, high), Float2(s * -0.028, 0.004)], radius: 0.007), height: 0.004, round: 0.001, black)
            }
        case .loose(let width, let height):
            reflector(Gunsight(glass: place, size: Float2(width, height), reticle: Self.mark8Reticle), thick: 0.006, frame: nil)
        }
    }

    /// Two rings, 100 and 50 mil across, for the lead at 100 and at 50 miles an hour of crossing speed; a cross with a
    /// tick at every 5 mil, and two short bars below that lead the eye to a target seen from the turn.
    private static func mark8Reticle(_ readings: PanelReadings) -> [SightMark] {
        var marks: [SightMark] = [.ring(radius: 50, width: 1.2), .ring(radius: 25, width: 1.1), .dot(0, 0, radius: 1.3)]
        for step in 1...9 where step != 5 {
            let r = Float(step) * 5, half: Float = step % 2 == 0 ? 1.8 : 1.2
            marks += [.line(-r, -half, -r, half, width: 0.9), .line(r, -half, r, half, width: 0.9), .line(-half, -r, half, -r, width: 0.9)]
        }
        for side: Float in [-1, 1] { marks.append(.line(side * 36.5, -36.5, side * 43, -43, width: 1.2)) }
        return marks
    }

    // MARK: Small things

    /// Round holes that make a frame lighter, along its face toward the pilot; `depth` is that of the frame.
    mutating func lighteningHoles(_ path: [Float3], every step: Float, radius: Float, depth: Float, from start: Float = 0.05, _ finish: Finish) {
        var since = step - start
        for (a, b) in zip(path, path.dropFirst()) {
            let length = simd_distance(a, b), way = (b - a) / max(length, 1e-6)
            while since + length >= step {
                let at = a + way * (step - since), toEye = -simd_normalize(at)
                since -= step
                let out = simd_normalize(toEye - way * simd_dot(toEye, way)), up = simd_cross(out, way)
                let place = Place(origin: at + out * (depth / 2), right: way, up: up)
                turned(place, [(radius + 0.0025, 0), (radius + 0.0012, 0.0014), (radius, 0.0008)], sides: 18, finish, wornEdges: false)
                painted(place.moved(0, 0, 0.0002), Self.circle(radius, sides: 18), 0x070707, gloss: 0)
            }
            since += length
        }
    }

    /// An instrument on a square flange of its own with a screw in every corner.
    mutating func flanged(_ dial: Dial, on place: Place, _ x: Float, _ y: Float, _ finish: Finish = Finish(.paint, 0x17171A, gloss: 0.30, wear: 0.35)) {
        let half = dial.radius + 0.0048
        let front = box(place.moved(x, y), 2 * half, 2 * half, 0.0024, corner: 0.005, round: 0.0008, finish)
        for (sx, sy) in [(Float(-1), Float(-1)), (1, -1), (1, 1), (-1, 1)] { screw(front, sx * (half - 0.0048), sy * (half - 0.0048), size: 0.0050) }
        mount(dial, on: front, 0, 0, Bezel(width: 0.0032, height: 0.0065, finish: finish, screws: 0))
    }

    /// The little knob beside an instrument that sets or cages it.
    mutating func setter(_ place: Place, _ x: Float, _ y: Float, radius: Float = 0.0065, _ finish: Finish = .phenolic) {
        turned(place.moved(x, y), [(radius * 0.62, 0), (radius * 0.62, 0.006), (radius, 0.007), (radius, 0.0135), (radius * 0.86, 0.015), (0.0001, 0.015)], sides: 16, finish)
    }

    /// A card with lines of small print, white on black.
    mutating func notice(_ place: Place, _ x: Float, _ y: Float, _ width: Float, _ height: Float, _ lines: [String], size: Float = 0.0034, face: UInt32 = 0x121212, ink: UInt32 = Ink.white) {
        placard(place, x, y, width, height) { p in
            p.fill(face)
            for (i, line) in lines.enumerated() { p.text(line, Float2(0, (Float(lines.count - 1) / 2 - Float(i)) * size * 1.75), size: size, ink) }
        }
    }
}
