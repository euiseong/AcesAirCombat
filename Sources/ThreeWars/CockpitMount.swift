import Foundation
import simd

/// What the shader is told about one moving part, or one picture that moves behind its opening. Matches CockpitPart in
/// CockpitShaders. Three rows and a last one whose meaning depends on the finish:
/// - bodies: where the part has moved to; last.x is how brightly a lamp shines
/// - windows and rollers: from the opening to the atlas; half the height of a roller; the edges of the picture
/// - balls: from the cockpit to a globe of radius 1; middle of its picture and the size of a degree
/// - scopes: kind, half the angle of its cone, range, number
struct CockpitPart {
    var x: SIMD4<Float>
    var y: SIMD4<Float>
    var z: SIMD4<Float>
    var last = SIMD4<Float>.zero

    static let still = CockpitPart(matrix_identity_float4x4)

    init(x: SIMD4<Float>, y: SIMD4<Float>, z: SIMD4<Float>, last: SIMD4<Float>) {
        (self.x, self.y, self.z, self.last) = (x, y, z, last)
    }

    init(_ m: simd_float4x4, glow: Float = 0) {
        let rows = m.transpose
        self.init(x: rows[0], y: rows[1], z: rows[2], last: SIMD4(glow, 0, 0, 0))
    }
}

/// How a part moves with the readings.
struct Motion {
    var matrix: (PanelReadings) -> simd_float4x4

    static func turn(_ at: Float3, _ axis: Float3, degrees: @escaping (PanelReadings) -> Double) -> Motion {
        let axis = simd_normalize(axis)
        return Motion { r in
            let turn = simd_quatf(angle: Float(degrees(r)) * .pi / 180, axis: axis)
            var m = simd_float4x4(turn)
            m.columns.3 = SIMD4(at - turn.act(at), 1)
            return m
        }
    }

    static func slide(_ way: Float3, _ metres: @escaping (PanelReadings) -> Double) -> Motion {
        Motion { r in
            var m = matrix_identity_float4x4
            m.columns.3 = SIMD4(way * Float(metres(r)), 1)
            return m
        }
    }
}

/// The rim that holds an instrument in the panel.
struct Bezel {
    enum Shape { case round, square, eared }

    var shape = Shape.round
    var width: Float = 0.005        // from the glass to the outer edge, m
    var height: Float = 0.007       // in front of the panel, m
    var finish = Finish(.paint, 0x17171A, gloss: 0.32, wear: 0.3)
    var screws = 4
    var screwFinish = Finish.gunMetal
    var sides = 44                 // of the round part

    /// Set into the panel from behind, screws beside the round rim, as on American panels of the war.
    static let american = Bezel()
    /// A black square flange on the panel.
    static let square = Bezel(shape: .square, width: 0.006, height: 0.006)
    /// A round rim with four ears for the screws, as on Russian panels.
    static let russian = Bezel(shape: .eared, width: 0.006, height: 0.008, finish: Finish(.paint, 0x1A1B1D, gloss: 0.38, wear: 0.35))
}

extension CockpitBuilder {
    /// Puts an instrument on a panel, its middle at x, y.
    mutating func mount(_ dial: Dial, on place: Place, _ x: Float, _ y: Float, turned: Float = 0, _ bezel: Bezel = .american) {
        let at = place.moved(x, y).turned(turned), r = dial.radius, h = bezel.height
        rim(at, r, bezel)

        let print = dial.prints, face = dial.face
        let id = atlas.add(size: Float2(2, 2), metresPerUnit: r, lettering: dial.lettering) { p in
            p.fill(face)
            for one in print { one(p) }
        }
        cover(at.moved(0, 0, 0.0004), with: id, unit: r, Self.circle(1.02, sides: 48), gloss: 0.12)

        // The works fill the room between face and glass.
        var level: Float = 0.0009
        let step = min(0.0009, (h - 0.0028) / Float(max(dial.works.count, 1)))
        for work in dial.works {
            install(work, at.moved(0, 0, level), radius: r, lettering: dial.lettering)
            level += step
        }
        if dial.isGlazed { glazing(at.moved(0, 0, h - 0.0018), r) }
    }

    private mutating func rim(_ at: Place, _ r: Float, _ bezel: Bezel) {
        let w = bezel.width, h = bezel.height, edge = min(0.0012, w * 0.3)
        let hollow: [(Float, Float)] = [(r + w - edge, h), (r + 0.0008, h), (r, h - 0.0008), (r, 0)]
        let spread = (r + w) * 0.7071 + 0.0045
        switch bezel.shape {
        case .round:
            turned(at, [(r + w, 0), (r + w, h - edge)] + hollow, sides: bezel.sides, bezel.finish)
            if bezel.screws > 0 { screws(at, Self.corners4(spread), size: 0.0055, bezel.screwFinish) }
        case .square:
            // The flange has its corners cut and a round hole in the middle.
            func ring(_ reach: Float, isRound: Bool, _ z: Float) -> [Float3] {
                (0..<28).map { i in
                    let a = 2 * Float.pi * Float(i) / 28, way = Float2(cos(a), sin(a))
                    let far = isRound ? reach : reach * min(1 / max(abs(way.x), abs(way.y)), 1.37)
                    return at.point(way.x * far, way.y * far, z)
                }
            }
            skin([ring(r + w, isRound: false, 0), ring(r + w, isRound: false, h * 0.45 - edge * 0.6), ring(r + w - edge * 0.6, isRound: false, h * 0.45), ring(r + w * 0.75, isRound: true, h * 0.45)],
                 bezel.finish, wraps: true, crease: 30, edges: [2])
            let front = at.moved(0, 0, h * 0.45)
            turned(front, [(r + w * 0.75, 0), (r + w * 0.75, h * 0.55 - edge), (r + w * 0.75 - edge, h * 0.55), (r + 0.0008, h * 0.55), (r, h * 0.55 - 0.0008), (r, -h * 0.45)],
                   sides: bezel.sides, bezel.finish)
            if bezel.screws > 0 { screws(front, Self.corners4(r + w - 0.0042), size: 0.0045, bezel.screwFinish) }
        case .eared:
            if bezel.screws > 0 {
                for (x, y) in Self.corners4(spread) {
                    turned(at.moved(x, y), [(0.0062, 0), (0.0062, h * 0.35), (0.0055, h * 0.42), (0.0001, h * 0.42)], sides: 14, bezel.finish)
                    screw(at.moved(0, 0, h * 0.42), x, y, size: 0.0056, bezel.screwFinish)
                }
            }
            turned(at, [(r + w, 0), (r + w, h - edge)] + hollow, sides: bezel.sides, bezel.finish)
        }
    }

    private static func corners4(_ d: Float) -> [(Float, Float)] { [(-d, -d), (d, -d), (d, d), (-d, d)] }

    /// A slightly domed glass.
    private mutating func glazing(_ at: Place, _ r: Float) {
        let sides = 32
        var corners = [CockpitVertex(at.point(0, 0, r * 0.03), at.out, Finish(.face, 0xFFFFFF, gloss: 1, wear: 0), part: 0)]
        var triangles: [UInt32] = []
        for ring in 1...2 {
            let share = Float(ring) / 2
            for i in 0..<sides {
                let a = 2 * Float.pi * Float(i) / Float(sides), way = Float2(cos(a), sin(a))
                let normal = simd_normalize(at.out + (at.right * way.x + at.up * way.y) * (0.10 * share))
                corners.append(CockpitVertex(at.point(way.x * r * share, way.y * r * share, r * 0.03 * (1 - share * share)), normal,
                                             Finish(.face, 0xFFFFFF, gloss: 1, wear: 0), part: 0, uv: way * share))
                let next = (i + 1) % sides
                if ring == 1 {
                    triangles += [0, UInt32(1 + i), UInt32(1 + next)]
                } else {
                    let a = UInt32(1 + i), b = UInt32(1 + next), c = UInt32(1 + sides + next), d = UInt32(1 + sides + i)
                    triangles += [a, d, c, a, c, b]
                }
            }
        }
        glass.add(corners, triangles)
    }

    mutating func install(_ work: Dial.Work, _ place: Place, radius r: Float, lettering: Lettering) {
        switch work {
        case .hand(let at, let outline, let ink, let hub, let degrees):
            let pivot = place.moved(at.x * r, at.y * r)
            moving(.turn(pivot.origin, pivot.out) { -degrees($0) }) { c in
                c.pointer(pivot, outline.map { $0 * r }, ink)
                if hub > 0 {
                    c.turned(pivot, [(hub * r, 0), (hub * r, 0.0006), (hub * r * 0.8, 0.0009), (0.0001, 0.0009)], sides: 14, Finish(.paint, 0x1B1B1C, gloss: 0.4, wear: 0))
                }
            }
        case .bead(let at, let radius, let size, let ink, let degrees):
            let spot = place.moved(at.x * r, at.y * r)
            moving(.turn(spot.point(0, radius * r), spot.out, degrees: degrees)) { c in
                c.turned(spot, [(size * r, 0), (size * r * 0.75, size * r * 0.35), (0.0001, size * r * 0.5)], sides: 14, Finish(.paint, ink, gloss: 0.8, wear: 0), crease: 80)
            }
        case .window(let at, let opening, let picture, let roller, let shift):
            window(place.moved(at.x * r, at.y * r), r, opening, picture, roller: roller, lettering: lettering, shift)
        case .ball(let at, let radius, let picture, let facesPilot, let turn):
            ball(place.moved(at.x * r, at.y * r), radius * r, picture, facesPilot: facesPilot, lettering: lettering, turn)
        case .cover(let at, let outline, let ink):
            solid.flat(outline.map { place.point(($0.x + at.x) * r, ($0.y + at.y) * r) }, normal: place.out, Finish(.paint, ink, gloss: 0.15, wear: 0), part: part)
        case .lamp(let at, let size, let ink, let isOn):
            driven(by: { readings, _ in CockpitPart(matrix_identity_float4x4, glow: isOn(readings) ? 1 : 0) }) { c in
                c.turned(place.moved(at.x * r, at.y * r), [(size * r, 0), (size * r * 0.7, size * r * 0.4), (0.0001, size * r * 0.55)], sides: 14, Finish(.lamp, ink, gloss: 0.7, wear: 0), crease: 80)
            }
        }
    }

    /// Two halves that slope away from the middle line, so that a hand catches the light as it turns.
    private mutating func pointer(_ place: Place, _ outline: [Float2], _ ink: UInt32) {
        let finish = Finish(.paint, ink, gloss: 0.2, wear: 0), n = outline.count / 2
        guard outline.count % 2 == 0, (0..<n).allSatisfy({ abs(outline[$0].x + outline[outline.count - 1 - $0].x) < 1e-5 }) else {
            solid.flat(outline.map { place.point($0.x, $0.y, 0.0002) }, normal: place.out, finish, part: part)
            return
        }
        for side: Float in [-1, 1] {
            let edge = (0..<n).map { place.point(side * outline[$0].x, outline[$0].y) }
            let ridge = (0..<n).map { place.point(0, outline[$0].y, 0.0004) }
            skin(side > 0 ? [edge, ridge] : [ridge, edge], finish, crease: 20)
        }
    }

    private mutating func window(
        _ at: Place, _ r: Float, _ opening: Dial.Opening, _ picture: Dial.Picture, roller: Bool, lettering: Lettering, _ shift: @escaping (PanelReadings) -> Dial.Shift
    ) {
        let id = atlas.add(size: picture.size, metresPerUnit: r, lettering: lettering, paint: picture.paint)
        let outline: [Float2], half: Float
        switch opening {
        case .disc(let radius): (outline, half) = (Self.circle(radius, sides: 40), radius)
        case .box(let width, let height): (outline, half) = (Self.rectangle(width, height, corner: 0), height / 2)
        }
        let size = picture.size
        driven(by: { readings, atlas in
            let (center, unit) = atlas.patches[id].frame(atlas.height), now = shift(readings)
            let a = Float(now.turned) * .pi / 180
            let u = SIMD4(cos(a), -sin(a), 0, Float(now.x)) * unit.x, v = SIMD4(sin(a), cos(a), 0, Float(now.y)) * unit.y
            let reach = size / 2 * Float2(abs(unit.x), abs(unit.y))
            return CockpitPart(x: u + SIMD4(0, 0, 0, center.x), y: v + SIMD4(0, 0, 0, center.y), z: SIMD4(half, 0, 0, 0),
                               last: SIMD4(center.x - reach.x, center.y - reach.y, center.x + reach.x, center.y + reach.y))
        }) { c in
            c.opening(at, outline, unit: r, Finish(roller ? .drum : .window, 0xFFFFFF, gloss: 0.15, wear: 0))
        }
    }

    private mutating func ball(
        _ at: Place, _ radius: Float, _ picture: Dial.Picture, facesPilot: Bool, lettering: Lettering,
        _ turn: @escaping (PanelReadings) -> (pitch: Double, roll: Double, heading: Double)
    ) {
        // The globe passes through the rim of its opening and bulges toward the glass. A degree on its picture is as
        // long as on the globe.
        let globe = radius * 1.12, middle = at.point(0, 0, -(globe * globe - radius * radius).squareRoot())
        let id = atlas.add(size: picture.size, metresPerUnit: globe * .pi / 180, lettering: lettering, paint: picture.paint)
        var toLocal = simd_float3x3(columns: (at.right, at.up, at.out)).transpose
        if facesPilot {
            // Where the line from the eye through the middle of the opening meets the globe: the eye of the pilot who sits
            // back, as he does to read the panel (`Posture`).
            let sight = simd_normalize(toLocal * -at.origin), depth = (globe * globe - radius * radius).squareRoot(), b = sight.z * depth
            let met = Float3(0, 0, depth) + sight * ((b * b + radius * radius).squareRoot() - b)
            toLocal = simd_float3x3(simd_quatf(from: simd_normalize(met), to: Float3(0, 0, 1))) * toLocal
        }
        driven(by: { readings, atlas in
            let (center, unit) = atlas.patches[id].frame(atlas.height), now = turn(readings)
            let bank = Float(now.roll), pitch = Float(now.pitch), heading = Float(now.heading)
            let level = simd_float3x3(rows: [Float3(cos(bank), sin(bank), 0), Float3(-sin(bank), cos(bank), 0), Float3(0, 0, 1)])
            let nod = simd_float3x3(rows: [Float3(1, 0, 0), Float3(0, cos(pitch), sin(pitch)), Float3(0, -sin(pitch), cos(pitch))])
            let swing = simd_float3x3(rows: [Float3(cos(heading), 0, sin(heading)), Float3(0, 1, 0), Float3(-sin(heading), 0, cos(heading))])
            let m = (swing * nod * level * toLocal).transpose * (1 / globe)   // its rows
            func row(_ r: Float3) -> SIMD4<Float> { SIMD4(r, -simd_dot(r, middle)) }
            return CockpitPart(x: row(m.columns.0), y: row(m.columns.1), z: row(m.columns.2), last: SIMD4(center.x, center.y, unit.x, unit.y))
        }) { c in
            c.opening(at, Self.circle(1, sides: 44), unit: radius, Finish(.ball, 0xFFFFFF, gloss: 0.3, wear: 0))
        }
    }

    private mutating func opening(_ at: Place, _ outline: [Float2], unit: Float, _ finish: Finish) {
        solid.flat(outline.map { at.point($0.x * unit, $0.y * unit) }, normal: at.out, finish, part: part, uv: outline)
    }

    /// A radar screen, drawn live.
    mutating func mount(_ scope: Scope, on place: Place, _ x: Float, _ y: Float, _ bezel: Bezel = .american) {
        let at = place.moved(x, y), r = scope.radius
        rim(at, r, bezel)
        scopes.append(scope)
        let row = SIMD4<Float>(Float(scope.kind.rawValue), Float(scope.halfAngle) * .pi / 180, Float(scope.range), Float(scopes.count - 1))
        let tone = Paint(scope.color).linear
        driven(by: { _, _ in CockpitPart(x: tone, y: .zero, z: .zero, last: row) }) { c in
            c.opening(at.moved(0, 0, 0.0008), Self.circle(1, sides: 44), unit: r, Finish(.scope, 0xFFFFFF, gloss: 0.4, wear: 0))
        }
        glazing(at.moved(0, 0, bezel.height - 0.0018), r)
    }
}

/// A radar screen: what is ahead, bearing to the sides and distance upward.
struct Scope {
    enum Kind: Int {
        case bearingAndRange = 0    // own aircraft at the bottom edge, range upward
        case sector                 // the same as a fan
    }

    var radius: Float               // m, of the glass
    var kind = Kind.bearingAndRange
    var halfAngle = 30.0            // degrees either side of the nose
    var range = 30_000.0            // m, at the top edge
    var color: UInt32 = 0x7BE08A
}

/// How a cockpit is lit at night.
struct NightLight {
    var flood: SIMD3<Float>         // linear light from the lamps
    var glow: SIMD3<Float>          // what the marks on the dials give off

    /// Lamps that make luminous paint shine green.
    static let ultraviolet = NightLight(flood: SIMD3(0.010, 0.008, 0.030), glow: SIMD3(0.20, 0.52, 0.22))
    static let red = NightLight(flood: SIMD3(0.110, 0.012, 0.005), glow: SIMD3(0.62, 0.075, 0.03))
}
