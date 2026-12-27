import Foundation
import simd

/// Airframes are described in "builder space": x right, y up, and s metres aft of the nose,
/// which is how side and top views are read. s takes the place of z until `finish`.

/// Several channels interpolated together over a shared axis.
struct Spline {
    private let knots: [Float]
    private let values: [SIMD16<Float>]
    private var slopes: [SIMD16<Float>] = []

    /// Smooth, but never overshooting its knots, so a straight run stays straight.
    /// `startPower` flattens the first slope for noses shaped like t^power.
    init(_ knots: [Float], _ values: [SIMD16<Float>], isSmooth: Bool, creases: Set<Int> = [], startPower: Float = 1, endPower: Float = 1) {
        self.knots = knots
        self.values = values
        guard isSmooth, knots.count > 1 else { return }
        var steps: [Float] = [], secants: [SIMD16<Float>] = []
        for i in 1..<knots.count {
            let step = max(knots[i] - knots[i - 1], 1e-4)
            steps.append(step)
            secants.append((values[i] - values[i - 1]) / step)
        }
        secants[0] *= startPower
        secants[secants.count - 1] *= endPower
        slopes = [secants[0]]
        for i in 1..<max(knots.count - 1, 1) {
            let before = secants[i - 1], after = secants[i]
            let w1 = 2 * steps[i] + steps[i - 1], w2 = steps[i] + 2 * steps[i - 1]
            let mean = SIMD16(repeating: w1 + w2) / (w1 / before + w2 / after)
            slopes.append(mean.replacing(with: 0, where: (before * after) .<= 0))
        }
        if knots.count > 2 { slopes.append(secants[secants.count - 1]) } else { slopes.append(secants[0]) }
        self.creases = creases
        self.secants = secants
    }

    private var creases: Set<Int> = []
    private var secants: [SIMD16<Float>] = []

    func callAsFunction(_ x: Float) -> SIMD16<Float> {
        guard knots.count > 1, x > knots[0] else { return values[0] }
        guard x < knots[knots.count - 1] else { return values[values.count - 1] }
        var i = 1
        while knots[i] < x { i += 1 }
        let step = max(knots[i] - knots[i - 1], 1e-4)
        let t = (x - knots[i - 1]) / step
        if slopes.isEmpty { return values[i - 1] + (values[i] - values[i - 1]) * t }
        let m0 = creases.contains(i - 1) ? secants[i - 1] : slopes[i - 1]
        let m1 = creases.contains(i) ? secants[i - 1] : slopes[i]
        let t2 = t * t, t3 = t2 * t
        let low = values[i - 1] * (2 * t3 - 3 * t2 + 1) + m0 * (step * (t3 - 2 * t2 + t))
        return low + values[i] * (3 * t2 - 2 * t3) + m1 * (step * (t3 - t2))
    }
}

/// One cross-section of a fuselage, nacelle, duct or canopy: a superellipse with its own upper and lower half.
struct Section {
    var s: Float
    var shape: SIMD16<Float>
    /// The profile bends sharply here, and the shading shows an edge.
    var isCrease: Bool

    /// - Parameters:
    ///   - top, bottom: height of the profile in side view
    ///   - width: full width in top view
    ///   - mid: height of the widest point, by default halfway
    ///   - square: 2 is an ellipse, larger is boxier; `lower` sets the bottom half apart
    ///   - x: sideways position of the center
    ///   - rakeX, rakeY: metres further aft per metre right of and above the center
    init(
        _ s: Float, _ top: Float, _ bottom: Float, _ width: Float, mid: Float? = nil,
        square: Float = 2, lower: Float? = nil, x: Float = 0, rakeX: Float = 0, rakeY: Float = 0, crease: Bool = false
    ) {
        self.s = s
        shape = SIMD16(repeating: 0)
        shape[0] = top
        shape[1] = bottom
        shape[2] = width
        shape[3] = mid ?? (top + bottom) / 2
        shape[4] = square
        shape[5] = lower ?? square
        shape[6] = rakeX
        shape[7] = rakeY
        shape[8] = x
        isCrease = crease
    }

    /// Circular section.
    init(_ s: Float, radius: Float, x: Float = 0, y: Float = 0, crease: Bool = false) {
        self.init(s, y + radius, y - radius, radius * 2, x: x, crease: crease)
    }
}

/// How a hull is closed at one end. No hull is ever left open.
enum End {
    /// Runs to a point as t^power: 0.5 is a round nose, 0.7 an ogive, 1 a cone.
    case tip(Float)
    case flat
    /// An intake or nozzle: a rounded lip and a tunnel that ends in a dark disc.
    case open(depth: Float, lip: Float, inside: Paint = .duct)
}

/// A length of hull in its own finish.
struct Band {
    var from: Float
    var to: Float
    var paint: Paint
}

/// The mathematical surface behind `AirframeBuilder.body`, kept so that parts can be placed on it.
struct Hull {
    let sections: [Section]
    let front: End
    let back: End
    private let spline: Spline

    init(_ sections: [Section], front: End = .flat, back: End = .flat) {
        self.sections = sections
        self.front = front
        self.back = back
        var startPower: Float = 1, endPower: Float = 1
        if case .tip(let power) = front { startPower = power }
        if case .tip(let power) = back { endPower = power }
        spline = Spline(
            sections.map(\.s), sections.map(\.shape), isSmooth: true,
            creases: Set(sections.indices.filter { sections[$0].isCrease }), startPower: startPower, endPower: endPower
        )
    }

    var start: Float { sections[0].s }
    var end: Float { sections[sections.count - 1].s }

    func shape(at s: Float) -> SIMD16<Float> {
        if case .tip(let power) = front, s < sections[1].s {
            return Self.taper(sections[0], sections[1], s, power)
        }
        if case .tip(let power) = back, s > sections[sections.count - 2].s {
            return Self.taper(sections[sections.count - 1], sections[sections.count - 2], s, power)
        }
        return spline(s)
    }

    private static func taper(_ apex: Section, _ base: Section, _ s: Float, _ power: Float) -> SIMD16<Float> {
        let t = min(max((s - apex.s) / (base.s - apex.s), 0), 1)
        var shape = apex.shape + (base.shape - apex.shape) * powf(t, power)
        shape[4] = base.shape[4]
        shape[5] = base.shape[5]
        return shape
    }

    /// `side` and `up` are the sine and cosine of the angle from straight up.
    static func point(_ shape: SIMD16<Float>, _ s: Float, side: Float, up: Float) -> Float3 {
        let power = 2 / (up >= 0 ? shape[4] : shape[5])
        let reach = up >= 0 ? shape[0] - shape[3] : shape[3] - shape[1]
        var dx = side, dy = up
        if power != 1 {
            dx = copysignf(powf(abs(side), power), side)
            dy = copysignf(powf(abs(up), power), up)
        }
        let x = dx * shape[2] / 2
        let y = shape[3] + dy * reach
        return Float3(shape[8] + x, y, s + shape[6] * x + shape[7] * (y - (shape[0] + shape[1]) / 2))
    }

    /// Point at `degrees` clockwise from the top, seen from behind: 90 is the right side.
    func point(_ s: Float, degrees: Float) -> Float3 {
        let angle = degrees * .pi / 180
        return Self.point(shape(at: s), s, side: sin(angle), up: cos(angle))
    }

    func normal(_ s: Float, degrees: Float) -> Float3 {
        let along = point(s + 0.02, degrees: degrees) - point(s - 0.02, degrees: degrees)
        let round = point(s, degrees: degrees + 2) - point(s, degrees: degrees - 2)
        let cross = simd_cross(along, round)
        return simd_length(cross) > 1e-9 ? simd_normalize(cross) : Float3(0, 1, 0)
    }
}

/// One chordwise cut of a wing, tail or fin.
struct WingStation {
    var x: Float           // span position; for fins the height
    var s: Float           // leading edge
    var chord: Float
    var y: Float           // height; for fins the sideways position
    var thickness: Float   // fraction of the chord

    init(_ x: Float, _ s: Float, _ chord: Float, _ y: Float, _ thickness: Float) {
        self.x = x
        self.s = s
        self.chord = chord
        self.y = y
        self.thickness = thickness
    }
}

enum Tip {
    case square
    /// The planform closes in a quarter ellipse over this many metres. `bias` places the
    /// outermost point along the chord: 0 at the leading edge, 1 at the trailing edge.
    case round(Float, bias: Float = 0.45)
}

struct Planform {
    var stations: [WingStation] = []
    var camber: Float = 0
    var isSmooth = false

    func at(_ x: Float) -> WingStation {
        guard let first = stations.first, let last = stations.last else { return WingStation(0, 0, 1, 0, 0.1) }
        if x <= first.x { return first }
        for (a, b) in zip(stations, stations.dropFirst()) where x <= b.x {
            let t = (x - a.x) / max(b.x - a.x, 1e-4)
            func mix(_ p: KeyPath<WingStation, Float>) -> Float { a[keyPath: p] + (b[keyPath: p] - a[keyPath: p]) * t }
            return WingStation(x, mix(\.s), mix(\.chord), mix(\.y), mix(\.thickness))
        }
        return last
    }

    /// Surface point at a fraction of the chord. Good enough for attaching parts.
    func surface(_ x: Float, _ fraction: Float, upper: Bool) -> Float3 {
        let cut = at(x)
        let half = Aerofoil.halfThickness(fraction) * cut.thickness * cut.chord
        let line = camber * 4 * fraction * (1 - fraction) * cut.chord
        return Float3(x, cut.y + line + (upper ? half : -half), cut.s + fraction * cut.chord)
    }
}

enum Aerofoil {
    /// NACA four-digit thickness, closed at the trailing edge, for a thickness of 1.
    static func halfThickness(_ f: Float) -> Float {
        guard f < 1 else { return 0 }   // exactly, so that both surfaces share one edge
        return 5 * (0.2969 * f.squareRoot() + f * (-0.1260 + f * (-0.3516 + f * (0.2843 - 0.1036 * f))))
    }
}

/// A moving part: a pivot in body space and how its vertices turn about it.
struct Hinge {
    enum Driver: Float { case gear = 0, flaps = 1, propeller = 2, fixed = 3 }

    var pivot: Float3
    var axis: Float3
    var angle: Float      // radians: stowed for gear, fully out for flaps, phase step for blades
    var driver: Driver
}

/// Collects the parts of one airframe. The same description runs twice: once in full
/// detail and once coarse, for aircraft that cover only a few dozen pixels.
struct AirframeBuilder {
    /// `cockpit` holds what would stand in the pilot's face: canopy frames, seat and pilot.
    enum Layer: Int, CaseIterable { case solid, glass, gear, flaps, blades, discs, flames, cockpit }

    let isFine: Bool
    var livery: Livery
    /// Station that becomes the origin of the body frame, normally the quarter chord.
    var origin: Float = 0
    var layer = Layer.solid
    var hinge = 0
    /// Probes and aerials do not count toward the length.
    var countsTowardSize = true
    /// Station of the nozzle that the flame being built belongs to.
    var flameBase: Float = 0

    private(set) var meshes = [AirframeMesh](repeating: AirframeMesh(), count: Layer.allCases.count)
    private(set) var hinges: [Hinge] = []
    var marks: [Mark] = []
    var fuselage = Hull([Section(0, radius: 1), Section(1, radius: 1)])
    var mainWing = Planform()
    var hood: Hull?
    var seat: PilotSeat?
    private(set) var halfSpan: Float = 0
    private(set) var firstStation: Float = .infinity
    private(set) var lastStation: Float = -.infinity
    private(set) var highest: Float = -.infinity
    private(set) var lowest: Float = .infinity

    init(livery: Livery, isFine: Bool) {
        self.livery = livery
        self.isFine = isFine
    }

    static let skin: Paint = {
        var paint = Paint(0xFF00FF)   // resolved against the livery, vertex by vertex
        paint.isSkin = true
        return paint
    }()
    var skin: Paint { Self.skin }
    /// The under color of the scheme, without lines or markings: pylons, doors, tanks.
    var underside: Paint { livery.pattern == .plain ? livery.upper : livery.under }

    mutating func addHinge(_ hinge: Hinge) -> Int {
        hinges.append(hinge)
        return hinges.count - 1
    }

    // MARK: Vertices

    mutating func emit(_ p: Float3, _ n: Float3, _ paint: Paint, _ panel: Float2) -> UInt32 {
        let finish = paint.isSkin ? livery.paint(normal: n) : paint
        var panel = panel
        switch layer {
        case .gear, .flaps, .blades: panel = Float2(Float(hinge), 0)
        case .solid where countsTowardSize, .glass where countsTowardSize, .cockpit where countsTowardSize:
            halfSpan = max(halfSpan, abs(p.x))
            firstStation = min(firstStation, p.z)
            lastStation = max(lastStation, p.z)
            highest = max(highest, p.y)
            lowest = min(lowest, p.y)
        default: break
        }
        let index = UInt32(meshes[layer.rawValue].vertices.count)
        meshes[layer.rawValue].vertices.append(AirframeVertex(
            px: p.x, py: p.y, pz: p.z, color: finish.packed, nx: n.x, ny: n.y, nz: n.z,
            skin: layer == .flames ? flameBase : (paint.isSkin ? 1 : 0), panelU: panel.x, panelV: panel.y
        ))
        return index
    }

    private static let noLines = Float2(0.5, 0.5)

    /// A square seen from both sides, with coordinates -1...1 across it.
    mutating func card(_ center: Float3, _ u: Float3, _ v: Float3, _ paint: Paint, tag: Float) {
        let base = UInt32(meshes[layer.rawValue].vertices.count)
        let normal = simd_normalize(simd_cross(u, v))
        for (a, b) in [(-1, -1), (1, -1), (1, 1), (-1, 1)] as [(Float, Float)] {
            _ = emit(center + u * a + v * b, normal, paint, Float2(a, b))
            meshes[layer.rawValue].vertices[meshes[layer.rawValue].vertices.count - 1].skin = tag
        }
        meshes[layer.rawValue].indices += [0, 1, 2, 0, 2, 3].map { base + $0 }
    }

    /// A round plate seen from behind.
    mutating func disc(_ center: Float3, radius: Float, _ paint: Paint, middle: Float2, rim: Float2, sides: Int = 20) {
        let aft = Float3(0, 0, 1)
        let hub = emit(center, aft, paint, middle)
        let edge = (0..<sides).map { i -> UInt32 in
            let angle = Float(i) / Float(sides) * 2 * .pi
            return emit(center + Float3(cos(angle), sin(angle), 0) * radius, aft, paint, rim)
        }
        for i in 0..<sides { meshes[layer.rawValue].indices += [hub, edge[i], edge[(i + 1) % sides]] }
    }

    /// Flat-shaded, corners counter-clockwise seen from outside.
    mutating func quad(_ a: Float3, _ b: Float3, _ c: Float3, _ d: Float3, _ paint: Paint) {
        let cross = simd_cross(c - a, d - b)
        let normal = simd_length(cross) > 1e-12 ? simd_normalize(cross) : Float3(0, 1, 0)
        let i = [a, b, c, d].map { emit($0, normal, paint, Self.noLines) }
        meshes[layer.rawValue].indices += [i[0], i[1], i[2], i[0], i[2], i[3]]
    }

    /// Skins a row of rings and closes both ends.
    ///
    /// Ring points run clockwise seen from behind the direction in which the rings advance,
    /// and the last point repeats the first. `paints` holds one entry, or one per gap between rings.
    /// `isOpen` leaves out the ends, which only flames may do.
    mutating func loft(
        _ rings: [[Float3]], paints: [Paint], panels: [[Float2]] = [], creases: Set<Int> = [], seamIsSharp: Bool = false,
        isOpen: Bool = false
    ) {
        let columns = rings[0].count
        let last = rings.count - 1
        func paint(_ gap: Int) -> Paint { paints.count == 1 ? paints[0] : paints[gap] }
        func panel(_ row: Int, _ column: Int) -> Float2 { panels.isEmpty ? Self.noLines : panels[row][column] }

        var start = 0
        while start < last {
            var end = start + 1
            while end < last && !creases.contains(end) { end += 1 }
            let normals = Self.smoothNormals(rings[start...end], seamIsSharp: seamIsSharp)
            var row = start
            while row < end {
                let finish = paint(row)
                var stop = row + 1
                while stop < end && paint(stop) == finish { stop += 1 }
                let base = UInt32(meshes[layer.rawValue].vertices.count)
                for r in row...stop {
                    for c in 0..<columns {
                        _ = emit(rings[r][c], normals[(r - start) * columns + c], finish, panel(r, c))
                    }
                }
                for r in row..<stop {
                    for c in 0..<(columns - 1) {
                        let a = base + UInt32((r - row) * columns + c), b = a + UInt32(columns)
                        // At a pole one side of the quad has no length.
                        if rings[r + 1][c] != rings[r + 1][c + 1] {
                            meshes[layer.rawValue].indices += [a, b, b + 1]
                        }
                        if rings[r][c] != rings[r][c + 1] {
                            meshes[layer.rawValue].indices += [a, b + 1, a + 1]
                        }
                    }
                }
                row = stop
            }
            start = end
        }
        if isOpen { return }
        cap(rings[0], paint(0), facesForward: true)
        cap(rings[last], paint(last - 1), facesForward: false)
    }

    private mutating func cap(_ ring: [Float3], _ paint: Paint, facesForward: Bool) {
        let count = ring.count - 1
        let center = ring.dropLast().reduce(Float3.zero, +) / Float(count)
        guard ring.contains(where: { simd_distance($0, center) > 1e-4 }) else { return }
        var normal = Float3.zero
        for i in 0..<count { normal += simd_cross(ring[i] - center, ring[i + 1] - center) }
        normal = simd_length(normal) > 1e-12 ? simd_normalize(normal) : Float3(0, 1, 0)
        if !facesForward { normal = -normal }
        // The disc continues the paint of the skin beside it, without a pattern of its own.
        let finish = paint
        let middle = emit(center, normal, finish, Self.noLines)
        let rim = ring.map { emit($0, normal, finish, Self.noLines) }
        for i in 0..<count where ring[i] != ring[i + 1] {
            meshes[layer.rawValue].indices += facesForward ? [middle, rim[i], rim[i + 1]] : [middle, rim[i + 1], rim[i]]
        }
    }

    /// Area-weighted vertex normals over a run of rings.
    private static func smoothNormals(_ rings: ArraySlice<[Float3]>, seamIsSharp: Bool) -> [Float3] {
        let first = rings.startIndex
        let columns = rings[first].count
        var normals = [Float3](repeating: .zero, count: rings.count * columns)
        for r in 0..<(rings.count - 1) {
            let near = rings[first + r], far = rings[first + r + 1]
            for c in 0..<(columns - 1) {
                let face = simd_cross(far[c + 1] - near[c], near[c + 1] - far[c])
                let a = r * columns + c, b = a + columns
                normals[a] += face
                normals[a + 1] += face
                normals[b] += face
                normals[b + 1] += face
            }
        }
        for r in 0..<rings.count {
            let row = r * columns
            let ring = rings[first + r]
            if ring.allSatisfy({ simd_distance_squared($0, ring[0]) < 1e-10 }) {
                let sum = normals[row..<(row + columns)].reduce(Float3.zero, +)
                for c in 0..<columns { normals[row + c] = sum }
            } else if !seamIsSharp {
                let sum = normals[row] + normals[row + columns - 1]
                normals[row] = sum
                normals[row + columns - 1] = sum
            }
        }
        for i in normals.indices {
            let length = simd_length(normals[i])
            normals[i] = length > 1e-12 ? normals[i] / length : Float3(0, 1, 0)
        }
        return normals
    }

    // MARK: Hulls

    /// Fuselages, nacelles, ducts, tanks, spinners.
    @discardableResult
    mutating func body(
        _ sections: [Section], front: End = .flat, back: End = .flat, paint: Paint? = nil,
        bands: [Band] = [], around: Int = 32, spacing: Float = 0.32
    ) -> Hull {
        let hull = Hull(sections, front: front, back: back)
        let paint = paint ?? skin
        // Kept a multiple of four, so that a point always falls on the widest part of each side.
        let columns = isFine ? around : max(8, around * 3 / 32 * 4)
        let step = isFine ? spacing : spacing * 3.5

        var stations: [Float] = []
        for i in 1..<sections.count {
            let a = sections[i - 1].s, b = sections[i].s
            var count = max(1, Int(((b - a) / step).rounded(.up)))
            var isBlunt = false, isBluntBack = false
            if case .tip(let power) = front, i == 1, power < 0.95 { isBlunt = true }
            if case .tip(let power) = back, i == sections.count - 1, power < 0.95 { isBluntBack = true }
            if isBlunt || isBluntBack { count = max(count, isFine ? 6 : 3) }
            for k in 0..<count {
                let u = Float(k) / Float(count)
                // Rings crowd toward a blunt end, where the outline turns fastest.
                let t = isBlunt ? u * u : (isBluntBack ? 1 - (1 - u) * (1 - u) : u)
                stations.append(a + (b - a) * t)
            }
        }
        stations.append(hull.end)
        for band in bands {
            for edge in [band.from, band.to] where edge > hull.start && edge < hull.end {
                if let near = stations.firstIndex(where: { abs($0 - edge) < 0.02 }) {
                    stations[near] = edge
                } else {
                    stations.append(edge)
                }
            }
        }
        stations.sort()

        let angles = (0...columns).map { i -> Float2 in
            let angle = Float(i % columns) / Float(columns) * 2 * .pi
            return Float2(sin(angle), cos(angle))
        }
        func ring(_ shape: SIMD16<Float>, _ s: Float) -> [Float3] {
            angles.map { Hull.point(shape, s, side: $0.x, up: $0.y) }
        }
        func inset(_ shape: SIMD16<Float>, _ d: Float) -> SIMD16<Float> {
            var shape = shape
            shape[0] -= d
            shape[1] += d
            shape[2] -= 2 * d
            return shape
        }

        var rings: [[Float3]] = [], paints: [Paint] = [], panels: [[Float2]] = [], creases: Set<Int> = []
        func add(_ shape: SIMD16<Float>, _ s: Float, _ gapPaint: Paint, frame: Float?) {
            if !rings.isEmpty { paints.append(gapPaint) }
            rings.append(ring(shape, s))
            panels.append((0...columns).map { i in
                frame.map { Float2($0, Float(i) / Float(columns) * 8 + 0.5) } ?? Self.noLines
            })
        }
        let isSkin = paint.isSkin
        func frame(_ s: Float) -> Float? { isSkin ? Self.frameIndex(s - hull.start) : nil }
        func finish(_ s: Float) -> Paint { bands.last { s > $0.from && s < $0.to }?.paint ?? paint }

        if case .open(let depth, let lip, let inside) = front {
            let shape = hull.shape(at: hull.start)
            add(inset(shape, lip * 1.6), hull.start + depth, inside, frame: nil)
            add(inset(shape, lip), hull.start + lip * 1.5, inside, frame: nil)
            add(inset(shape, lip * 0.45), hull.start, finish(hull.start + 0.001), frame: frame(hull.start))
            stations[0] = hull.start + lip * 0.5
        }
        for (i, s) in stations.enumerated() {
            let middle = i == 0 ? s + 0.001 : (stations[i - 1] + s) / 2
            add(hull.shape(at: s), s, finish(middle), frame: frame(s))
            if hull.sections.contains(where: { $0.isCrease && abs($0.s - s) < 1e-4 }) { creases.insert(rings.count - 1) }
        }
        if case .open(let depth, let lip, let inside) = back {
            let shape = hull.shape(at: hull.end)
            creases.insert(rings.count - 1)
            add(inset(shape, lip), hull.end, finish(hull.end - 0.001), frame: nil)
            creases.insert(rings.count - 1)
            add(inset(shape, lip * 1.3), hull.end - depth, inside, frame: nil)
        }
        loft(rings, paints: paints, panels: panels, creases: creases)
        return hull
    }

    /// Counts frames along a fuselage; the uneven spacing keeps it from looking like graph paper.
    private static func frameIndex(_ distance: Float) -> Float {
        let gaps: [Float] = [0.85, 1.15, 0.7, 1.3, 0.95, 0.75, 1.25]
        let cycle = gaps.reduce(0, +)
        let laps = (distance / cycle).rounded(.down)
        var rest = distance - laps * cycle
        var index = laps * Float(gaps.count)
        for gap in gaps {
            if rest <= gap { return index + rest / gap }
            rest -= gap
            index += 1
        }
        return index
    }

    // MARK: Wings

    /// The right half of a wing or tailplane; use inside `mirrored`.
    @discardableResult
    mutating func wing(
        _ stations: [WingStation], tip: Tip = .round(0.25), camber: Float = 0.012, isSmooth: Bool = false,
        paint: Paint? = nil
    ) -> Planform {
        aerofoil(stations, tip: tip, camber: camber, isSmooth: isSmooth, isVertical: false, paint: paint)
        return Planform(stations: stations, camber: camber, isSmooth: isSmooth)
    }

    /// A fin or strake. Station `x` is the height; list heights downward for a ventral fin.
    mutating func fin(_ stations: [WingStation], tip: Tip = .round(0.2), isSmooth: Bool = false, paint: Paint? = nil) {
        aerofoil(stations, tip: tip, camber: 0, isSmooth: isSmooth, isVertical: true, paint: paint)
    }

    private mutating func aerofoil(
        _ stations: [WingStation], tip: Tip, camber: Float, isSmooth: Bool, isVertical: Bool, paint: Paint?
    ) {
        struct Cut { var x, y, s, chord, thickness: Float; var across: Float2; var distance: Float }
        // Work along the distance from the root, so that bends and vertical fins need no special case.
        let places = stations.map { isVertical ? Float2($0.y, $0.x) : Float2($0.x, $0.y) }
        var distances: [Float] = [0]
        for i in 1..<places.count { distances.append(distances[i - 1] + max(simd_distance(places[i], places[i - 1]), 1e-3)) }
        let spline = Spline(distances, stations.indices.map { i in
            var values = SIMD16<Float>(repeating: 0)
            values[0] = places[i].x
            values[1] = places[i].y
            values[2] = stations[i].s
            values[3] = stations[i].chord
            values[4] = stations[i].thickness
            return values
        }, isSmooth: isSmooth)
        let total = distances[distances.count - 1]

        func cut(_ d: Float) -> Cut {
            let v = spline(d)
            // The thickness stands square to the span, averaged over a short stretch at a bend.
            let a = spline(max(d - 0.12, 0)), b = spline(min(d + 0.12, total))
            var along = Float2(b[0] - a[0], b[1] - a[1])
            along = simd_length(along) > 1e-6 ? simd_normalize(along) : Float2(1, 0)
            return Cut(x: v[0], y: v[1], s: v[2], chord: v[3], thickness: v[4], across: Float2(-along.y, along.x), distance: d)
        }

        /// Metres the leading edge moves aft per metre of span.
        func sweep(_ i: Int) -> Float { (stations[i].s - stations[i - 1].s) / (distances[i] - distances[i - 1]) }
        var rows: [Cut] = [], creases: Set<Int> = []
        var tipStart = total
        if case .round(let length, _) = tip { tipStart = total - min(length, total * 0.9) }
        for i in 1..<distances.count {
            let a = distances[i - 1], b = min(distances[i], tipStart)
            guard b > a + 1e-4 else { continue }
            let step: Float = isFine ? (isSmooth ? 0.35 : 1.1) : (isSmooth ? 1.5 : 50)
            let count = max(1, Int(((b - a) / step).rounded(.up)))
            if i > 1, !isSmooth, abs(sweep(i) - sweep(i - 1)) > 4 { creases.insert(rows.count) }   // foot of a dorsal fin
            if b - a < 0.08 { creases.formUnion([rows.count, rows.count + 1]) }   // a saw tooth
            for k in 0..<count { rows.append(cut(a + (b - a) * Float(k) / Float(count))) }
        }
        rows.append(cut(tipStart))
        if case .round(let length, let bias) = tip {
            let steps = isFine ? 7 : 2
            for k in 1...steps {
                let angle = Float(k) / Float(steps) * .pi / 2
                var row = cut(tipStart + min(length, total * 0.9) * sin(angle))
                let shrink = k == steps ? 0 : cos(angle)
                row.s += row.chord * (1 - shrink) * bias
                row.chord *= shrink
                rows.append(row)
            }
        }

        // Around the section: trailing edge, over the top to the leading edge, back underneath.
        let half = isFine ? 9 : 3
        var fractions: [(f: Float, side: Float)] = []
        for k in 0...half { fractions.append(((1 + cos(Float(k) / Float(half) * .pi)) / 2, 1)) }
        for k in 1...half { fractions.append(((1 - cos(Float(k) / Float(half) * .pi)) / 2, -1)) }
        let ribSpacing = max(0.75, total / 7)

        var rings: [[Float3]] = [], panels: [[Float2]] = []
        for row in rows {
            rings.append(fractions.map { point in
                let f = point.f
                let offset = (point.side * Aerofoil.halfThickness(f) * row.thickness + camber * 4 * f * (1 - f)) * row.chord
                return Float3(row.x + row.across.x * offset, row.y + row.across.y * offset, row.s + f * row.chord)
            })
            panels.append(fractions.map { point in
                // Lines at 18 % (spar) and 74 % (flaps, ailerons, rudder) of the chord.
                let f = point.f
                let v = f < 0.18 ? 0.5 + f / 0.36 : (f < 0.74 ? 1 + (f - 0.18) / 0.56 : 2 + (f - 0.74) / 0.52)
                return Float2(row.distance / ribSpacing + 0.35, v + 100)     // the shader tells wings from bodies by the hundred
            })
        }
        loft(rings, paints: [paint ?? skin], panels: panels, creases: creases, seamIsSharp: true)
    }

    // MARK: Small parts

    /// A round bar, tapered if the radii differ.
    mutating func rod(_ a: Float3, _ b: Float3, _ r0: Float, to r1: Float? = nil, sides: Int = 8, _ paint: Paint) {
        let axis = simd_normalize(b - a)
        let e1 = simd_normalize(simd_cross(axis, abs(axis.y) < 0.9 ? Float3(0, 1, 0) : Float3(1, 0, 0)))
        let e2 = simd_cross(e1, axis)
        func ring(_ center: Float3, _ radius: Float) -> [Float3] {
            (0...sides).map { i in
                let angle = Float(i % sides) / Float(sides) * 2 * .pi
                return center + (e1 * cos(angle) + e2 * sin(angle)) * radius
            }
        }
        loft([ring(a, r0), ring(b, r1 ?? r0)], paints: [paint])
    }

    /// A block given by its lower and upper face, each in the same circular order.
    mutating func block(_ low: [Float3], _ high: [Float3], _ paint: Paint) {
        // One test decides which way round the corners run; testing each face on its own fails for thin, twisted plates.
        let rise = high.reduce(Float3.zero, +) - low.reduce(Float3.zero, +)
        let runsUpward = simd_dot(simd_cross(high[2] - high[0], high[3] - high[1]), rise) > 0
        let l = runsUpward ? low : low.reversed(), h = runsUpward ? high : high.reversed()
        quad(h[0], h[1], h[2], h[3], paint)
        quad(l[3], l[2], l[1], l[0], paint)
        for i in 0..<4 { quad(l[i], l[(i + 1) % 4], h[(i + 1) % 4], h[i], paint) }
    }

    /// An upright block: center, then width, height and length.
    mutating func box(_ c: Float3, _ size: Float3, _ paint: Paint) {
        let h = size / 2
        func face(_ y: Float) -> [Float3] {
            [Float3(-h.x, y, -h.z), Float3(h.x, y, -h.z), Float3(h.x, y, h.z), Float3(-h.x, y, h.z)].map { $0 + c }
        }
        block(face(-h.y), face(h.y), paint)
    }

    /// A flat bar laid along a surface: canopy frames.
    mutating func strip(_ path: [(point: Float3, normal: Float3)], width: Float, height: Float, _ paint: Paint) {
        var rings: [[Float3]] = []
        for i in path.indices {
            let ahead = path[min(i + 1, path.count - 1)].point - path[max(i - 1, 0)].point
            let n = path[i].normal
            let across = simd_normalize(simd_cross(n, ahead)) * width / 2
            let p = path[i].point
            let high = n * height, low = -n * height
            rings.append([p + high + across, p + low + across, p + low - across, p + high - across])
        }
        for (a, b) in zip(rings, rings.dropFirst()) {
            for i in 0..<4 { quad(a[i], b[i], b[(i + 1) % 4], a[(i + 1) % 4], paint) }
        }
        if let first = rings.first, let last = rings.last {
            quad(first[0], first[1], first[2], first[3], paint)
            quad(last[3], last[2], last[1], last[0], paint)
        }
    }

    // MARK: Symmetry

    /// Runs `build` for the right side and adds its reflection on the left.
    mutating func mirrored(_ build: (inout AirframeBuilder) -> Void) {
        let starts = meshes.map { ($0.vertices.count, $0.indices.count) }
        let firstHinge = hinges.count
        build(&self)
        let added = hinges.count - firstHinge
        for i in firstHinge..<hinges.count {
            var twin = hinges[i]
            twin.pivot.x = -twin.pivot.x
            twin.axis = Float3(twin.axis.x, -twin.axis.y, -twin.axis.z)
            hinges.append(twin)
        }
        for layer in Layer.allCases {
            let hasHinge = layer == .gear || layer == .flaps || layer == .blades
            let (firstVertex, firstIndex) = starts[layer.rawValue]
            let mesh = meshes[layer.rawValue]
            let shift = UInt32(mesh.vertices.count - firstVertex)
            meshes[layer.rawValue].vertices += mesh.vertices[firstVertex...].map { vertex in
                var twin = vertex
                twin.px = -twin.px
                twin.nx = -twin.nx
                if hasHinge { twin.panelU += Float(added) }
                return twin
            }
            for t in stride(from: firstIndex, to: mesh.indices.count, by: 3) {
                meshes[layer.rawValue].indices += [
                    mesh.indices[t] + shift, mesh.indices[t + 2] + shift, mesh.indices[t + 1] + shift,
                ]
            }
        }
    }

    /// Moves everything from stations to the body frame. Call once, at the end.
    mutating func finish() {
        for layer in meshes.indices {
            for i in meshes[layer].vertices.indices {
                meshes[layer].vertices[i].pz -= origin
                if layer == Layer.flames.rawValue { meshes[layer].vertices[i].skin -= origin }
            }
        }
        for i in hinges.indices { hinges[i].pivot.z -= origin }
        for i in marks.indices { marks[i].center.z -= origin }
        seat?.move(aft: -origin)
    }
}
