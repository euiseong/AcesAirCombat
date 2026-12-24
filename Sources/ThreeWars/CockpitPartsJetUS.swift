import simd

/// What the cockpits of the first American jets have in common besides their instruments.
extension CockpitBuilder {
    /// Rows for `dome` from the edge of one frame to that of the next, blown outward by `bulge` in between. Both edges need
    /// the same number of points.
    static func blown(_ a: [Float3], _ b: [Float3], bulge: Float, rows: Int = 6) -> [[Float3]] {
        (0...rows).map { i in
            let t = Float(i) / Float(rows)
            return a.indices.map { k in
                let along = Float(k) / Float(a.count - 1), at = simd_mix(a[k], b[k], Float3(repeating: t))
                return at + simd_normalize(at * Float3(1, 1, 0.3)) * (bulge * sin(.pi * t) * sin(.pi * min(max(along, 0.06), 0.94)))
            }
        }
    }

    /// A line from one point to another as a row of points.
    static func steps(_ a: Float3, _ b: Float3, _ count: Int = 13) -> [Float3] {
        (0..<count).map { simd_mix(a, b, Float3(repeating: Float($0) / Float(count - 1))) }
    }

    /// The points of an arch moved outward from its middle.
    static func steppedOut(_ arch: [Float3], _ by: Float) -> [Float3] {
        arch.indices.map { i in
            let a = arch[max(i - 1, 0)], b = arch[min(i + 1, arch.count - 1)], way = simd_normalize(Float2(b.x - a.x, b.y - a.y))
            return arch[i] + Float3(-way.y, way.x, 0) * by
        }
    }

    /// A throttle to be gripped like the handle of a motorcycle, standing upright on an arm. `hub` is its hinge: its up is the
    /// way the arm stands, out of it lies the pilot. The grip is turned for the range of the sight.
    mutating func twistGrip(
        _ hub: Place, reach: Float, inboard: Float, radius: Float = 0.018, height: Float = 0.105, ribs: Int = 9, sweep: Double, _ finish: Finish, _ read: @escaping (PanelReadings) -> Double
    ) {
        moving(.turn(hub.origin, hub.out) { (0.5 - read($0)) * sweep }) { c in
            c.strap([hub.origin, hub.point(0, reach, 0)], normal: hub.out, width: 0.014, thick: 0.005, bends: false, .steel)
            c.tube([hub.point(0, reach - 0.006, -0.004), hub.point(0, reach - 0.006, inboard)], radius: 0.0075, sides: 12, .gunMetal)
            let foot = Place(origin: hub.point(0, reach - 0.030, inboard), right: hub.out, up: hub.right)
            var profile: [(Float, Float)] = [(0.001, 0), (radius * 1.12, 0), (radius * 1.12, 0.012), (radius, 0.014)]
            let step = (height - 0.034) / Float(ribs)
            for i in 0..<ribs {
                let z = 0.014 + Float(i) * step
                profile += [(radius, z + step * 0.55), (radius * 0.90, z + step * 0.68), (radius * 0.90, z + step * 0.87), (radius, z + step)]
            }
            profile += [(radius * 1.10, height - 0.018), (radius * 1.10, height - 0.004), (radius * 0.92, height), (0.001, height + 0.001)]
            c.turned(foot, profile, sides: 18, finish, crease: 35)
            // Microphone on top, brakes and caging at the thumb.
            c.button(foot.moved(0, 0, height), 0.002, -0.004, radius: 0.0055, .red)
            let thumb = Place(origin: foot.point(radius * 1.04, 0, height - 0.013), right: -hub.right, up: hub.up)
            c.box(thumb, 0.016, 0.012, 0.004, corner: 0.002, .gunMetal)
            c.button(thumb.moved(0, 0, 0.004), 0.002, 0, radius: 0.0030, collar: false, .steel)
        }
    }

    /// The heads of bolts along a frame made with `bar`; `stand` is half its depth.
    mutating func bolts(_ path: [Float3], every step: Float, stand: Float, size: Float = 0.0036, _ finish: Finish = Finish(.metal, 0x6E7276, gloss: 0.45)) {
        var since = step / 2
        for (a, b) in zip(path, path.dropFirst()) {
            let length = simd_distance(a, b), way = (b - a) / max(length, 1e-6)
            while since < length {
                let at = a + way * since, out = simd_normalize(-at - way * simd_dot(-at, way))
                turned(Place(origin: at + out * stand, right: way, up: simd_cross(out, way)), [(size, 0), (size * 0.8, size * 0.45), (0.0001, size * 0.62)], sides: 8, finish, crease: 70, wornEdges: false)
                since += step
            }
            since -= length
        }
    }

    /// The magnetic compass in its case, for the frame of a windscreen or a coaming.
    mutating func compassCase(_ place: Place, case finish: Finish, card: Bool = true) {
        let front = box(place, 0.062, 0.062, 0.045, corner: 0.012, round: 0.004, finish)
        mount(.standbyCompassKorea(), on: front, 0, 0.003, Bezel(width: 0.004, height: 0.005, screws: 0))
        for side: Float in [-1, 1] { screw(front, side * 0.009, -0.0275, size: 0.0045, .brass) }
        guard card else { return }
        placard(place.moved(0, -0.048, 0.012), 0, 0, 0.056, 0.026) { p in
            p.fill(0xDAD4BE)
            p.text("TO FLY   N  30  60  E  120  150", Float2(0, 0.006), size: 0.0026, 0x181818)
            p.text("STEER   1  31  59  88  119  151", Float2(0, 0.0), size: 0.0026, 0x181818)
            p.text("SWUNG", Float2(0, -0.007), size: 0.0024, 0x181818)
        }
    }

    /// Circuit breakers in rows: black buttons with a white head, their load printed under them.
    mutating func breakers(_ place: Place, _ x: Float, _ y: Float, columns: Int, rows: Int, apart: Float2 = Float2(0.020, 0.024), names: [String] = []) {
        for row in 0..<rows {
            for column in 0..<columns {
                let at = place.moved(x + Float(column) * apart.x, y - Float(row) * apart.y)
                turned(at, [(0.0066, 0), (0.0066, 0.0025), (0.0040, 0.0028), (0.0040, 0.0095), (0.0001, 0.0095)], sides: 8, .bakelite)
                let index = row * columns + column
                label(names.isEmpty ? ["5", "10", "5", "15", "20", "5", "35"][index % 7] : names[index % names.count], place, x + Float(column) * apart.x, y - Float(row) * apart.y - 0.0105, size: 0.0022)
            }
        }
    }

    /// A sheet with round holes, through which one sees what is mounted behind it. The outline must be convex, and the
    /// holes may not touch. Returns the place of its front.
    @discardableResult
    mutating func pierced(_ place: Place, _ outline: [Float2], holes: [(at: Float2, radius: Float)], thick: Float = 0.003, _ finish: Finish) -> Place {
        let rim = Self.counterClockwise(outline)
        skin([rim.map { place.point($0.x, $0.y, 0) }, rim.map { place.point($0.x, $0.y, thick) }], finish, wraps: true, crease: 30, edges: [1])
        for (i, hole) in holes.enumerated() {
            // Every hole gets the part of the sheet that is nearest to it.
            var cell = rim
            for (k, other) in holes.enumerated() where k != i {
                let way = other.at - hole.at, apart = simd_length(way)
                let reach = (apart * apart + hole.radius * hole.radius - other.radius * other.radius) / (2 * apart)
                func beyond(_ p: Float2) -> Float { simd_dot(p - hole.at, way) / apart - reach }
                cell = cell.indices.flatMap { n -> [Float2] in
                    let a = cell[n], b = cell[(n + 1) % cell.count], da = beyond(a), db = beyond(b)
                    let crossing = (da > 0) != (db > 0) ? [simd_mix(a, b, Float2(repeating: da / (da - db)))] : []
                    return (da <= 0 ? [a] : []) + crossing
                }
            }
            let corners = cell.map { atan2($0.y - hole.at.y, $0.x - hole.at.x) }
            let angles = (corners + (0..<30).map { Float($0) / 15 * .pi - .pi }).sorted()
            func edge(_ angle: Float) -> Float2 {
                let way = Float2(cos(angle), sin(angle))
                var least = Float.infinity
                for n in cell.indices {
                    let a = cell[n] - hole.at, side = cell[(n + 1) % cell.count] - cell[n]
                    let slant = way.x * side.y - way.y * side.x
                    if slant > 1e-9 { least = min(least, (a.x * side.y - a.y * side.x) / slant) }
                }
                return hole.at + way * least
            }
            func ring(_ radius: Float, _ z: Float) -> [Float3] { angles.map { place.point(hole.at.x + cos($0) * radius, hole.at.y + sin($0) * radius, z) } }
            skin([angles.map { let p = edge($0); return place.point(p.x, p.y, thick) }, ring(hole.radius + 0.0008, thick), ring(hole.radius, thick - 0.0008), ring(hole.radius, 0)],
                 finish, wraps: true, crease: 30, edges: [1])
        }
        return place.moved(0, 0, thick)
    }

    /// The control column of the Navy: a straight grip with a round top and checkered sides over a grey collar.
    mutating func navyStick(foot: Float3, hand: Float3) {
        let black = Finish(.paint, 0x1B1C1E, gloss: 0.38, wear: 0.2)
        stick(foot: foot, hand: hand, .plain, tube: black)
        moving(.turn(foot, Float3(1, 0, 0)) { $0.stick.y * 13 }) { c in
            c.moving(.turn(foot, Float3(0, 0, -1)) { $0.stick.x * 11 }) { c in
                c.turned(.flat(hand.x, hand.y + 0.046, hand.z), [(0.0180, 0), (0.0195, 0.003), (0.0195, 0.008), (0.0165, 0.016), (0.0095, 0.021), (0.0001, 0.0225)], sides: 28, black)
                c.button(.flat(hand.x, hand.y + 0.061, hand.z, slope: -14), -0.008, 0.004, radius: 0.0048, .red)
                c.turned(.flat(hand.x, hand.y - 0.078, hand.z), [(0.016, 0), (0.0235, 0.002), (0.0235, 0.016), (0.016, 0.019)], sides: 28, Finish(.paint, 0x8A8D90, gloss: 0.4, wear: 0.4))
                for side: Float in [-1, 1] {
                    let cheek = Place.wall(-side, hand.x + side * 0.0158, hand.y - 0.006, hand.z)
                    c.placard(cheek, 0, 0, 0.022, 0.084, thick: 0.0022) { p in
                        p.fill(0x0C0C0D)
                        for i in -34...34 {
                            let x = Float(i) * 0.0031
                            p.line(Float2(x - 0.045, -0.045), Float2(x + 0.045, 0.045), width: 0.0007, 0x35373A)
                            p.line(Float2(x - 0.045, 0.045), Float2(x + 0.045, -0.045), width: 0.0007, 0x35373A)
                        }
                    }
                }
            }
        }
    }

    /// A yellow loop to pull in an emergency, hanging from its wire at `at`.
    mutating func yellowLoop(_ at: Float3, caption: String) {
        let hang = Place.facing(at.x, at.y, at.z, tilt: 18)
        turned(hang.moved(0, 0.034, -0.012), [(0.010, 0), (0.010, 0.010), (0.006, 0.014), (0.0001, 0.014)], sides: 18, .steel)
        tube([hang.point(0, 0.034, 0), hang.point(0, 0.024, 0.004)], radius: 0.003, .steel)
        let ring = (0...24).map { i -> Float3 in
            let a = 2 * Float.pi * Float(i) / 24
            return hang.point(sin(a) * 0.022, cos(a) * 0.030 - 0.006, 0.004)
        }
        tube(ring, radius: 0.0052, sides: 10, Finish(.paint, 0xE0B020, gloss: 0.4, wear: 0.25))
        label(caption, hang, 0, 0.050, size: 0.0032)
    }

    /// The box from which a radio is worked: a big selector with its channel in a window, loudness, and a row of switches.
    mutating func radioBox(_ place: Place, _ width: Float, _ height: Float, _ depth: Float, _ name: String, channels: Int = 10, at angle: Float = 60, switches: [String], _ finish: Finish) {
        let front = box(place, width, height, depth, corner: 0.005, round: 0.002, finish)
        label(name, front, 0, height / 2 - 0.010, size: 0.0038)
        knob(front, -width * 0.20, height * 0.10, radius: min(width, height) * 0.16, at: angle, caption: "CHANNEL", marks: channels)
        knob(front, width * 0.24, height * 0.18, radius: 0.0095, at: -40, caption: "VOLUME", marks: 5)
        let apart = min(0.026, width * 0.8 / Float(max(switches.count, 1)))
        toggles(front, -apart * Float(switches.count - 1) / 2, -height * 0.27, apart: apart, switches, capSize: 0.0021)
        screws(front, [(-1, -1), (1, -1), (1, 1), (-1, 1)].map { ($0.0 * (width / 2 - 0.006), $0.1 * (height / 2 - 0.006)) }, size: 0.006)
    }
}

extension Painter {
    /// A line of a list, its left end at `x`.
    func row(_ string: String, _ x: Float, _ y: Float, size: Float, _ ink: UInt32) {
        text(string, Float2(x + Self.width(string, lettering) * size / 2, y), size: size, ink)
    }
}
