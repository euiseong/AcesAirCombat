import Foundation
import simd

/// A cockpit is described in metres from the pilot's eye: x right, y up, z back, so the panel is near z = -0.7 and the
/// sills near y = -0.17. The gun line runs straight ahead through the eye.
///
/// To add an aircraft, copy the nearer of the two examples, `CockpitP51D.swift` or `CockpitMiG21.swift`, into a file of
/// its own and enter it in the table of its group: `CockpitsUS`, `CockpitsAxis`, `CockpitsKorea`, `CockpitsVietnam` or `CockpitsSoviet`.
/// Aircraft without an entry keep the old view. Then, from the big parts to the small ones:
///
/// 1. The room (CockpitRoom.swift): `walls` takes the cross-section at a few places from front to back and makes skin,
///    frames, stringers and both bulkheads; then `floor`, `console`, `coaming`.
/// 2. Windscreen and canopy: `bar` for every frame, `arch` for the points of a hoop, `pane` for flat glass, `dome` for
///    blown glass. Keep the bars slim and check that nothing hides the sight.
/// 3. Panels: `plate` returns the `Place` of its front. `mount(dial, on: place, x, y)` puts an instrument there, x to the
///    right and y up from the middle of the plate. CockpitDialsUS.swift and CockpitDialsRussian.swift hold ready-made ones,
///    most of them with a scale of (value, angle) pairs to pass in; how to make another is told at `Dial`. A tape or a
///    drum is a `window` or a `counter` of a dial, a radar screen is a `Scope`.
/// 4. The sight (CockpitSight.swift): `k14` and `aspRussian` are complete. Others are a body of boxes, `reflector` for the
///    glass, and `sight` with the marks in mil.
/// 5. For hands and feet (CockpitControls.swift): `stick`, `pedals`, `quadrant`, `lever`, `toggle`, `toggles`, `guarded`,
///    `button`, `knob`, `wheel`, `handle`, `lamp`, `signal`. Captions are in the language of the aircraft.
/// 6. `seat` or `ejectionSeat`, `headrest`, armour (`slab`), and what makes the walls look used: `pipes`, `hose`, `pocket`,
///    `box`, `label`, `placard`, `stripes`, `screws`.
/// 7. `night` and `lamps`: the light of the time.
///
/// A `Place` is a spot on a surface with its own x, y and z: `.facing` for panels, `.behind` for seat backs, `.flat` for the
/// top of a console; `wall(-1, y, z)` finds the left wall by itself, once `walls` has built it. `moved`, `turned`, `leaned`
/// and `swung` lead to the next one. Anything built inside `moving(_:)` follows the readings.
///
/// Mirrors come from `CockpitMirror` by themselves. Colours are as on a paint chart; the light does the rest.
/// Look at the result with `--cockpit-sheet out.png --ids yours --look "ahead;down;-70,-25;70,-25;back"`, by day, with
/// `--hour 23` and with `--warn 1`; with `--cockpit-bench 1` for its cost (about 150,000 corners is plenty); and in a mission
/// with `--view cockpit --look right,up`.
struct CockpitBuilder {
    /// Per moving part, four rows that the shader reads according to the finish: see CockpitShaders.
    typealias Mover = (PanelReadings, CockpitAtlas) -> CockpitPart

    let lettering: Lettering
    var night = NightLight.ultraviolet
    /// Where the lamps hang that light panel and consoles at night, at most four.
    var lamps = [Float3(-0.34, -0.12, -0.35), Float3(0.34, -0.12, -0.35)]

    // Filled by the parts.
    var solid = CockpitMesh()
    var decals = CockpitMesh()
    var glass = CockpitMesh()
    var shade = CockpitMesh()   // never seen, but keeps light out: the skin of the fuselage round the cockpit
    var atlas = CockpitAtlas()
    var movers: [Mover] = [{ _, _ in .still }]
    var scopes: [Scope] = []
    var sight: Gunsight?
    /// The side walls as built by `walls`, front to back, smoothed.
    var hull: [(z: Float, wall: [Float2])] = []
    private(set) var part = 0
    private var motions: [Motion] = []
    private var luck: UInt32 = 1

    init(_ lettering: Lettering) { self.lettering = lettering }

    // MARK: Moving parts

    /// Everything built inside follows the readings. Motions inside motions add up.
    mutating func moving(_ motion: Motion, _ build: (inout CockpitBuilder) -> Void) {
        motions.append(motion)
        let all = motions
        driven(by: { readings, _ in CockpitPart(all.reduce(matrix_identity_float4x4) { $0 * $1.matrix(readings) }) }, build)
        motions.removeLast()
    }

    /// The same with the four rows for the shader worked out by the caller.
    mutating func driven(by mover: @escaping Mover, _ build: (inout CockpitBuilder) -> Void) {
        let home = part
        movers.append(mover)
        part = movers.count - 1
        build(&self)
        part = home
    }

    /// 0..<1, the same on every run: for screws that stand at odd angles.
    mutating func chance() -> Float {
        luck = luck &* 1_664_525 &+ 1_013_904_223
        return Float(luck >> 8) / 16_777_216
    }

    // MARK: Simple bodies

    mutating func skin(_ rows: [[Float3]], _ finish: Finish, side: CockpitMesh.Side = .outward, wraps: Bool = false, crease: Float = 40, edges: [Int] = [], ridges: [Int] = []) {
        solid.skin(rows, finish, part: part, side: side, wraps: wraps, crease: crease, edges: edges, ridges: ridges)
    }

    /// Turned on a lathe round the line out of `place`. The profile, (radius, height), runs from the foot up the
    /// outside and over the top; where it goes down again it is the wall of a hollow.
    mutating func turned(_ place: Place, _ profile: [(Float, Float)], sides: Int = 20, _ finish: Finish, crease: Float = 40, wornEdges: Bool = true) {
        // Paint goes first where the profile bends outward. Between two such edges close by lies whole paint again.
        func isRidge(_ i: Int) -> Bool {
            guard wornEdges, i > 0, i < profile.count - 1 else { return false }
            let a = Float2(profile[i].0 - profile[i - 1].0, profile[i].1 - profile[i - 1].1)
            let b = Float2(profile[i + 1].0 - profile[i].0, profile[i + 1].1 - profile[i].1)
            return a.x * b.y - a.y * b.x > 1e-9
        }
        var cuts: [(Float, Float)] = [], edges: [Int] = []
        for i in profile.indices {
            if isRidge(i) {
                if i > 0, isRidge(i - 1), hypot(profile[i].0 - profile[i - 1].0, profile[i].1 - profile[i - 1].1) > 0.002 {
                    cuts.append(((profile[i].0 + profile[i - 1].0) / 2, (profile[i].1 + profile[i - 1].1) / 2))
                }
                edges.append(cuts.count)
            }
            cuts.append(profile[i])
        }
        let rows = cuts.map { r, z in
            (0..<sides).map { i -> Float3 in
                let a = 2 * Float.pi * Float(i) / Float(sides)
                return place.point(cos(a) * r, sin(a) * r, z)
            }
        }
        skin(rows, finish, wraps: true, crease: crease, edges: edges)
    }

    /// A flat piece of any outline standing `height` out of `place`, with rounded edges. Returns the place of its front.
    @discardableResult
    mutating func slab(_ place: Place, _ outline: [Float2], height: Float, round: Float = 0.0012, _ finish: Finish) -> Place {
        let round = min(round, height * 0.8)
        let outline = Self.counterClockwise(outline)
        let inner = Self.inset(outline, round)
        let middle = Self.inset(outline, round * 0.3)
        func ring(_ points: [Float2], _ z: Float) -> [Float3] { points.map { place.point($0.x, $0.y, z) } }
        skin([ring(outline, 0), ring(outline, height - round), ring(middle, height - round * 0.3), ring(inner, height)],
             finish, wraps: true, crease: 50, edges: [2])
        solid.flat(ring(inner, height), normal: place.out, finish, part: part)
        return place.moved(0, 0, height)
    }

    /// A box standing on `place`: width, height as seen from the front, and how far it sticks out.
    @discardableResult
    mutating func box(_ place: Place, _ width: Float, _ height: Float, _ depth: Float, corner: Float = 0.004, round: Float = 0.0015, _ finish: Finish) -> Place {
        slab(place, Self.rectangle(width, height, corner: corner), height: depth, round: round, finish)
    }

    /// A pipe, cable or rod along the points given. `bends` rounds the corners.
    mutating func tube(_ points: [Float3], radius: Float, sides: Int = 10, bends: Bool = false, clamps: Finish? = nil, _ finish: Finish) {
        let path = bends ? Self.rounded(points) : points
        let rings = Self.rings(path) { _ in (0..<sides).map { Float2(cos(2 * .pi * Float($0) / Float(sides)), sin(2 * .pi * Float($0) / Float(sides))) * radius } }
        skin(rings, finish, wraps: true, crease: 60)
        cap(rings[0], finish, facing: path[0] - path[1])
        cap(rings[rings.count - 1], finish, facing: path[path.count - 1] - path[path.count - 2])
        guard let clamps else { return }
        var since: Float = 0.06
        for (a, b) in zip(path, path.dropFirst()) {
            since += simd_distance(a, b)
            guard since > 0.15 else { continue }
            since = 0
            let way = simd_normalize(b - a) * 0.006, middle = (a + b) / 2
            tube([middle - way, middle + way], radius: radius + 0.0015, sides: sides, clamps)
        }
    }

    /// A frame of the windscreen or canopy: `width` across as the pilot sees it, `depth` away from him. A plain one has
    /// sharp edges without wear and costs a quarter: for what is long, thin or far from the eye.
    mutating func bar(_ points: [Float3], width: Float, depth: Float, bends: Bool = false, isPlain: Bool = false, screws: Float = 0, _ finish: Finish) {
        let path = bends ? Self.rounded(points) : points
        let section = Self.rectangle(depth, width, corner: isPlain ? 0 : min(width, depth) * 0.22)
        let rings = Self.rings(path, facingPilot: true) { _ in section }
        skin(rings, finish, wraps: true, crease: 35, ridges: isPlain ? [] : section.indices.filter { $0 % 4 == 1 })
        cap(rings[0], finish, facing: path[0] - path[1])
        cap(rings[rings.count - 1], finish, facing: path[path.count - 1] - path[path.count - 2])
        guard screws > 0 else { return }
        var since = screws / 2
        for (a, b) in zip(path, path.dropFirst()) {
            let length = simd_distance(a, b), way = (b - a) / max(length, 1e-6)
            while since < length {
                let at = a + way * since
                let toEye = -simd_normalize(at), up = simd_normalize(simd_cross(way, toEye))
                let out = simd_cross(up, way)
                screw(Place(origin: at + (simd_dot(out, toEye) > 0 ? out : -out) * (depth / 2), right: simd_dot(out, toEye) > 0 ? way : -way, up: up), 0, 0, size: 0.0042)
                since += screws
            }
            since -= length
        }
    }

    /// A flat band that lies along the points: belts, straps, cables' covers. `normal` points out of its face.
    mutating func strap(_ points: [Float3], normal: Float3, width: Float, thick: Float = 0.0025, bends: Bool = true, _ finish: Finish) {
        let path = bends ? Self.rounded(points) : points
        let section = Self.rectangle(thick, width, corner: thick * 0.3)
        skin(Self.rings(path, facing: normal) { _ in section }, finish, wraps: true, crease: 35)
    }

    /// A body through cross-sections, each a closed ring counter-clockwise round the way they go. Both ends are closed.
    mutating func loft(_ rings: [[Float3]], _ finish: Finish, crease: Float = 60) {
        guard let first = rings.first, let last = rings.last else { return }
        skin(rings, finish, wraps: true, crease: crease)
        func middle(_ ring: [Float3]) -> Float3 { ring.reduce(.zero, +) / Float(ring.count) }
        let way = middle(last) - middle(first)
        cap(first, finish, facing: -way)
        cap(last, finish, facing: way)
    }

    /// A pillow: soft edges, slightly swollen. Lies on `place`.
    mutating func cushion(_ place: Place, _ width: Float, _ height: Float, _ thick: Float, seams: Int = 0, _ finish: Finish) {
        let n = 14
        func swell(_ t: Float) -> Float { pow(max(1 - pow(abs(t), 5), 0), 0.45) }
        let rows = (0...n).map { i -> [Float3] in
            let v = Float(i) / Float(n) * 2 - 1
            return (0...n).map { j in
                let u = Float(j) / Float(n) * 2 - 1
                let groove = seams > 0 ? 0.16 * exp(-pow(sin(Float(seams) * .pi * (v + 1) / 2) * 6, 2)) : 0
                return place.point(u * width / 2, v * height / 2, 0.001 + thick * swell(u) * swell(v) * (1 - groove))
            }
        }
        skin(rows, finish, crease: 80)
    }

    private mutating func cap(_ ring: [Float3], _ finish: Finish, facing: Float3) {
        solid.flat(ring, normal: simd_normalize(facing), finish, part: part)
    }

    /// An instrument panel: a sheet of metal with screws round its edge. Returns the place of its front.
    @discardableResult
    mutating func plate(_ place: Place, _ outline: [Float2], thick: Float = 0.004, screws every: Float = 0.11, _ finish: Finish) -> Place {
        let front = slab(place, outline, height: thick, round: 0.001, finish)
        guard every > 0 else { return front }
        let ring = Self.inset(Self.counterClockwise(outline), 0.009)
        var since = every / 2
        for i in ring.indices {
            let a = ring[i], b = ring[(i + 1) % ring.count], length = simd_distance(a, b)
            while since < length {
                let at = a + (b - a) / length * since
                screw(front, at.x, at.y, size: 0.0065)
                since += every
            }
            since -= length
        }
        return front
    }

    // MARK: Small hardware

    /// A slotted screw head, turned any which way.
    mutating func screw(_ place: Place, _ x: Float, _ y: Float, size: Float = 0.005, _ finish: Finish = .gunMetal) {
        let at = place.moved(x, y).turned(chance() * 180), r = size / 2
        turned(at, [(r, 0), (r, 0.0006), (r * 0.72, 0.0012), (0.0001, 0.0014)], sides: 10, finish, crease: 60, wornEdges: false)
        solid.flat([at.point(-r * 0.8, -r * 0.13, 0.00146), at.point(r * 0.8, -r * 0.13, 0.00146), at.point(r * 0.8, r * 0.13, 0.00146), at.point(-r * 0.8, r * 0.13, 0.00146)],
                   normal: at.out, Finish(.paint, 0x060606, gloss: 0, wear: 0), part: part)
    }

    mutating func screws(_ place: Place, _ spots: [(Float, Float)], size: Float = 0.005, _ finish: Finish = .gunMetal) {
        for (x, y) in spots { screw(place, x, y, size: size, finish) }
    }

    /// Rivets in a row from one point to another, standing out along `normal`.
    mutating func rivets(_ a: Float3, _ b: Float3, normal: Float3, every step: Float = 0.028, _ finish: Finish) {
        let count = max(Int(simd_distance(a, b) / step), 1)
        let helper = abs(normal.y) < 0.9 ? Float3(0, 1, 0) : Float3(1, 0, 0)
        let right = simd_normalize(simd_cross(helper, normal))
        for i in 0...count {
            let place = Place(origin: simd_mix(a, b, Float3(repeating: Float(i) / Float(count))), right: right, up: simd_cross(normal, right))
            turned(place, [(0.0024, 0), (0.0018, 0.0009), (0.0001, 0.0013)], sides: 6, finish, crease: 80, wornEdges: false)
        }
    }

    // MARK: Words and pictures

    /// Painted straight onto the surface. `size` is the height of a capital letter, m. Lines are parted by \n.
    mutating func label(
        _ text: String, _ place: Place, _ x: Float, _ y: Float, size: Float = 0.0028, ink: UInt32 = Ink.white, narrow: Float = 1, turned: Float = 0
    ) {
        for (i, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() where !line.isEmpty {
            let line = String(line), wide = Painter.width(line, lettering) * size * narrow
            // Painted white and coloured by the shader, so that its soft edges do not turn dark.
            let id = atlas.add(size: Float2(wide * 1.04 + size * 0.4, size * 1.9), metresPerUnit: 1, lettering: lettering, key: "\(line)|\(size)|\(narrow)") {
                $0.text(line, .zero, size: size, 0xFFFFFF, narrow: narrow)
            }
            let spot = place.moved(x, y).turned(turned).moved(0, -Float(i) * size * 1.75, 0.0003)
            let first = decals.vertices.count
            decals.add(corners(of: id).map { CockpitVertex(spot.point($0.x, $0.y), spot.out, Finish(.paint, ink, gloss: 0.1, wear: 0), part: part, uv: $0) },
                       [0, 1, 2, 0, 2, 3])
            pending.append(Pending(isDecal: true, vertices: first..<decals.vertices.count, patch: id))
        }
    }

    /// Paint of another colour on part of a flat surface.
    mutating func painted(_ place: Place, _ outline: [Float2], _ ink: UInt32, gloss: Float = 0.25) {
        solid.flat(outline.map { place.point($0.x, $0.y, 0.0003) }, normal: place.out, Finish(.paint, ink, gloss: gloss, wear: 0.01), part: part)
    }

    /// Slanting stripes of two colours over a rectangle, for handles that are dangerous to pull.
    mutating func stripes(_ place: Place, _ width: Float, _ height: Float, _ a: UInt32 = 0xD9A514, _ b: UInt32 = 0x141414, every step: Float = 0.012) {
        let id = atlas.add(size: Float2(width, height), metresPerUnit: 1, lettering: lettering) { p in
            p.fill(a)
            for x in stride(from: -width / 2 - height, to: width / 2 + height, by: 2 * step) {
                p.shape([Float2(x, -height / 2), Float2(x + step, -height / 2), Float2(x + step + height, height / 2), Float2(x + height, height / 2)], b)
            }
        }
        cover(place.moved(0, 0, 0.0004), with: id, unit: 1, corners(of: id), gloss: 0.3, shines: false)
    }

    /// A picture of any kind on a thin plate of its own. The painter's unit is the metre.
    mutating func placard(_ place: Place, _ x: Float, _ y: Float, _ width: Float, _ height: Float, thick: Float = 0.0008, _ paint: @escaping (Painter) -> Void) {
        let front = box(place.moved(x, y), width, height, thick, corner: 0.001, round: 0.0003, .aluminium)
        let id = atlas.add(size: Float2(width, height) * 0.98, metresPerUnit: 1, lettering: lettering, paint: paint)
        cover(front.moved(0, 0, 0.0002), with: id, unit: 1, corners(of: id), gloss: 0.3, shines: false)
    }

    /// A flat piece showing a picture. `outline` counts in units of the picture, `unit` says how many metres each is.
    /// Its light ink `shines` at night like that of the dials.
    mutating func cover(_ place: Place, with id: Int, unit: Float, _ outline: [Float2], gloss: Float, shines: Bool = true) {
        let first = solid.vertices.count
        solid.flat(outline.map { place.point($0.x * unit, $0.y * unit) }, normal: place.out, Finish(.face, 0xFFFFFF, gloss: gloss, wear: shines ? 0 : 0.01),
                   part: part, uv: outline)
        pending.append(Pending(isDecal: false, vertices: first..<solid.vertices.count, patch: id))
    }

    private func corners(of id: Int) -> [Float2] {
        let half = Float2(Float(atlas.patches[id].size.x), Float(atlas.patches[id].size.y)) / atlas.patches[id].pixelsPerUnit / 2
        return [Float2(-half.x, -half.y), Float2(half.x, -half.y), half, Float2(-half.x, half.y)]
    }

    /// Vertices whose u and v still count from the middle of a picture, because the atlas is not laid out yet.
    private struct Pending {
        var isDecal: Bool
        var vertices: Range<Int>
        var patch: Int
    }
    private var pending: [Pending] = []

    // MARK: Done

    /// Lays out the atlas and splits large faces, so that the light can be baked into them.
    mutating func finish() {
        atlas.arrange()
        for entry in pending {
            let (center, unit) = atlas.patches[entry.patch].frame(atlas.height)
            if entry.isDecal { decals.place(entry.vertices, center, unit) } else { solid.place(entry.vertices, center, unit) }
        }
        pending = []
        solid = solid.refined(longest: 0.055)
    }
}

// MARK: Outlines and paths

extension CockpitBuilder {
    /// Corners counter-clockwise, rounded off.
    static func rectangle(_ width: Float, _ height: Float, corner: Float = 0.004) -> [Float2] {
        let r = min(corner, min(width, height) / 2 * 0.98), w = width / 2 - r, h = height / 2 - r
        guard r > 0.0002 else { return [Float2(-w, -h), Float2(w, -h), Float2(w, h), Float2(-w, h)] }
        let steps = r > 0.01 ? 5 : 3
        return [(Float2(w, -h), Float(-90)), (Float2(w, h), 0), (Float2(-w, h), 90), (Float2(-w, -h), 180)].flatMap { center, start in
            (0...steps).map { i in
                let a = (start + 90 * Float(i) / Float(steps)) * .pi / 180
                return center + Float2(cos(a), sin(a)) * r
            }
        }
    }

    /// Rounds the corners of any outline by up to `radius`.
    static func softened(_ points: [Float2], radius: Float) -> [Float2] {
        points.indices.flatMap { i -> [Float2] in
            let b = points[i], a = points[(i + points.count - 1) % points.count], c = points[(i + 1) % points.count]
            let r = min(radius, simd_distance(a, b) * 0.45, simd_distance(b, c) * 0.45)
            let from = b + simd_normalize(a - b) * r, to = b + simd_normalize(c - b) * r
            return (0...4).map { k in
                let t = Float(k) / 4
                return simd_mix(simd_mix(from, b, Float2(repeating: t)), simd_mix(b, to, Float2(repeating: t)), Float2(repeating: t))
            }
        }
    }

    static func counterClockwise(_ points: [Float2]) -> [Float2] {
        let area = points.indices.reduce(Float(0)) { sum, i in
            let a = points[i], b = points[(i + 1) % points.count]
            return sum + a.x * b.y - b.x * a.y
        }
        return area < 0 ? points.reversed() : points
    }

    static func circle(_ radius: Float, sides: Int = 40) -> [Float2] {
        (0..<sides).map { i in
            let a = 2 * Float.pi * Float(i) / Float(sides)
            return Float2(cos(a), sin(a)) * radius
        }
    }

    /// The outline moved inward everywhere. It must run counter-clockwise.
    static func inset(_ points: [Float2], _ distance: Float) -> [Float2] {
        points.indices.map { i in
            let a = points[(i + points.count - 1) % points.count], b = points[i], c = points[(i + 1) % points.count]
            func left(_ d: Float2) -> Float2 { simd_length_squared(d) > 1e-14 ? simd_normalize(Float2(-d.y, d.x)) : .zero }
            let n1 = left(b - a), n2 = left(c - b)
            let sum = n1 + n2
            guard simd_length_squared(sum) > 0.05 else { return b + n1 * distance }
            return b + sum / max(simd_dot(sum, sum) / 2, 0.35) * distance
        }
    }

    /// A smooth line through the points.
    static func rounded(_ points: [Float3], steps: Int = 7) -> [Float3] {
        guard points.count > 2 else { return points }
        var path: [Float3] = []
        for i in 0..<(points.count - 1) {
            let a = points[max(i - 1, 0)], b = points[i], c = points[i + 1], d = points[min(i + 2, points.count - 1)]
            for k in 0..<steps {
                let t = Float(k) / Float(steps), t2 = t * t, t3 = t2 * t
                let p0 = a * (-t3 + 2 * t2 - t), p1 = b * (3 * t3 - 5 * t2 + 2)
                let p2 = c * (-3 * t3 + 4 * t2 + t), p3 = d * (t3 - t2)
                path.append((p0 + p1 + p2 + p3) / 2)
            }
        }
        return path + [points[points.count - 1]]
    }

    /// The cross-section carried along a path. Its x runs toward the pilot, or along `facing`; without either the
    /// section turns as little as it can.
    static func rings(_ path: [Float3], facingPilot: Bool = false, facing: Float3? = nil, _ section: (Float) -> [Float2]) -> [[Float3]] {
        var a = Float3.zero
        return path.indices.map { i in
            let ahead = path[min(i + 1, path.count - 1)] - path[i], behind = path[i] - path[max(i - 1, 0)]
            func unit(_ v: Float3) -> Float3 { simd_length_squared(v) > 1e-14 ? simd_normalize(v) : .zero }
            let way = unit(unit(ahead) + unit(behind))
            if facingPilot { a = -path[i] } else if let facing { a = facing } else if i == 0 { a = abs(way.y) < 0.9 ? Float3(0, 1, 0) : Float3(1, 0, 0) }
            a = unit(a - way * simd_dot(a, way))
            let b = simd_cross(way, a)
            // Where the path bends, the cut through it is longer.
            let bend = unit(ahead) == .zero || unit(behind) == .zero ? 1 : max(simd_dot(way, unit(ahead)), 0.5)
            let side = unit(unit(ahead) - unit(behind))
            return section(Float(i) / Float(path.count - 1)).map { p in
                let flat = a * p.x + b * p.y
                return path[i] + flat + side * simd_dot(flat, side) * (1 / bend - 1)
            }
        }
    }
}
