import Foundation
import simd

/// What a cockpit surface is made of. The shader gives each kind its own grain and shine.
struct Finish {
    /// Must match the numbers in CockpitShaders.
    enum Kind: UInt32 {
        case paint = 0      // smooth paint that rubs off at the edges
        case crackle        // the wrinkled black paint of panels and boxes
        case metal          // bare
        case leather
        case rubber
        case cloth
        case wood
        case lamp           // shines as brightly as its part says
        case face           // a picture from the atlas that stays put
        case window         // a picture that moves behind an opening
        case drum           // the same, on a roller
        case ball           // a globe seen through an opening
        case scope          // a radar screen
        case mirror
    }

    var kind = Kind.paint
    var rgb: UInt32         // sRGB, as picked from a paint chart
    var gloss: Float        // 0 matt ... 1 polished
    var wear: Float         // 0 new ... 1 rubbed down to the metal along every edge

    init(_ kind: Kind = .paint, _ rgb: UInt32, gloss: Float = 0.25, wear: Float = 0.4) {
        self.kind = kind
        self.rgb = rgb
        self.gloss = gloss
        self.wear = wear
    }

    /// The same stuff in another colour.
    func dyed(_ rgb: UInt32) -> Finish {
        var other = self
        other.rgb = rgb
        return other
    }

    static let steel = Finish(.metal, 0x8E9092, gloss: 0.62)
    static let aluminium = Finish(.metal, 0xB4B6B8, gloss: 0.50)
    static let brass = Finish(.metal, 0xA98A4C, gloss: 0.55)
    static let gunMetal = Finish(.metal, 0x3A3C3F, gloss: 0.55)
    static let rubber = Finish(.rubber, 0x1C1C1D, gloss: 0.12, wear: 0)
    static let bakelite = Finish(.paint, 0x15120F, gloss: 0.55, wear: 0)
    static let brownLeather = Finish(.leather, 0x4A2F1C, gloss: 0.32, wear: 0.2)
    static let blackLeather = Finish(.leather, 0x1B1917, gloss: 0.30, wear: 0.2)
    static let webbing = Finish(.cloth, 0x8A8064, gloss: 0.05, wear: 0)
    static let red = Finish(.paint, 0xA3140F, gloss: 0.45, wear: 0.3)
    static let yellow = Finish(.paint, 0xC79A1A, gloss: 0.4, wear: 0.3)

    fileprivate var packed: UInt32 {
        let alpha = UInt32((min(max(gloss, 0), 1) * 255).rounded())
        return (rgb >> 16) & 0xFF | rgb & 0xFF00 | (rgb & 0xFF) << 16 | alpha << 24
    }
}

/// 48 bytes; must match CockpitVertex in CockpitShaders. Metres from the pilot's eye: x right, y up, z back.
struct CockpitVertex {
    var px, py, pz: Float
    var color: UInt32       // sRGB, gloss in the top byte
    var nx, ny, nz: Float
    var tags: UInt32        // moving part in the low 16 bits, then the kind of finish
    var u, v: Float         // place in the atlas, or in the opening of an instrument
    var edge: Float         // m to the nearest edge where paint rubs off
    var wear: Float

    var position: Float3 { Float3(px, py, pz) }
    var normal: Float3 { Float3(nx, ny, nz) }

    init(_ p: Float3, _ n: Float3, _ finish: Finish, part: Int, uv: Float2 = .zero, edge: Float = 1) {
        (px, py, pz) = (p.x, p.y, p.z)
        (nx, ny, nz) = (n.x, n.y, n.z)
        color = finish.packed
        tags = UInt32(part) | finish.kind.rawValue << 16
        (u, v) = (uv.x, uv.y)
        self.edge = edge
        wear = finish.wear
    }

    static func midway(_ a: CockpitVertex, _ b: CockpitVertex) -> CockpitVertex {
        var c = a
        (c.px, c.py, c.pz) = ((a.px + b.px) / 2, (a.py + b.py) / 2, (a.pz + b.pz) / 2)
        let n = a.normal + b.normal
        let normal = simd_length_squared(n) > 1e-8 ? simd_normalize(n) : a.normal
        (c.nx, c.ny, c.nz) = (normal.x, normal.y, normal.z)
        (c.u, c.v) = ((a.u + b.u) / 2, (a.v + b.v) / 2)
        c.edge = (a.edge + b.edge) / 2
        return c
    }
}

/// Triangles of a cockpit, counter-clockwise seen from the side their normals point to.
struct CockpitMesh {
    private(set) var vertices: [CockpitVertex] = []
    private(set) var indices: [UInt32] = []

    mutating func add(_ corners: [CockpitVertex], _ triangles: [UInt32]) {
        let base = UInt32(vertices.count)
        vertices += corners
        indices += triangles.map { $0 + base }
    }

    enum Side { case pilot, outward }

    /// A surface over a grid of points, rows by columns. Neighbouring faces are shaded as one when they meet at less
    /// than `crease` degrees. It faces the pilot, or `outward`: then each row runs counter-clockwise round the way
    /// the rows go.
    /// - Parameters:
    ///   - edges: rows that stand out, where hands rub the paint off
    ///   - ridges: the same for columns
    mutating func skin(
        _ rows: [[Float3]], _ finish: Finish, part: Int, side: Side = .outward, wraps: Bool = false, crease: Float = 40, edges: [Int] = [], ridges: [Int] = []
    ) {
        let m = rows.count, n = rows.first?.count ?? 0
        guard m > 1, n > 1 else { return }
        let columns = wraps ? n : n - 1
        var normals = [Float3](repeating: .zero, count: (m - 1) * columns)
        var turnedOut: Float = 0
        for i in 0..<(m - 1) {
            for j in 0..<columns {
                let a = rows[i][j], b = rows[i][(j + 1) % n], c = rows[i + 1][(j + 1) % n], d = rows[i + 1][j]
                let cross = simd_cross(c - a, d - b)
                let area = simd_length(cross)
                guard area > 1e-10 else { continue }
                normals[i * columns + j] = cross / area
                turnedOut -= simd_dot(cross, a + b + c + d)
            }
        }
        let sign: Float = side == .pilot && turnedOut < 0 ? -1 : 1
        let limit = cos(crease * .pi / 180)
        func smooth(_ i: Int, _ j: Int, corner row: Int, _ column: Int) -> Float3 {
            let own = normals[i * columns + j]
            var sum = Float3.zero
            for r in [row - 1, row] where r >= 0 && r < m - 1 {
                for q in [column - 1, column] {
                    let c = wraps ? (q + columns) % columns : q
                    guard c >= 0, c < columns else { continue }
                    let other = normals[r * columns + c]
                    if simd_dot(own, other) > limit { sum += other }
                }
            }
            return simd_length_squared(sum) > 1e-8 ? simd_normalize(sum) : own
        }
        func toEdge(_ row: Int, _ column: Int) -> Float {
            if edges.contains(row) || ridges.contains(column) { return 0 }
            let across = [row - 1, row + 1].filter(edges.contains).map { simd_distance(rows[$0][column], rows[row][column]) }
            let along = [(column + n - 1) % n, (column + 1) % n].filter(ridges.contains).map { simd_distance(rows[row][$0], rows[row][column]) }
            return (across + along).min() ?? 1
        }
        // Faces that are shaded as one share their corners; up to four different ones can meet in a point.
        var made = [SIMD4<UInt32>](repeating: SIMD4(repeating: .max), count: m * n)
        func corner(_ face: (Int, Int), _ r: Int, _ q: Int) -> UInt32 {
            let normal = smooth(face.0, face.1, corner: r, q) * sign, point = r * n + q % n
            for k in 0..<4 {
                let known = made[point][k]
                if known == .max {
                    made[point][k] = UInt32(vertices.count)
                    vertices.append(CockpitVertex(rows[r][q % n], normal, finish, part: part, edge: toEdge(r, q % n)))
                    return made[point][k]
                }
                if simd_distance_squared(vertices[Int(known)].normal, normal) < 1e-8 { return known }
            }
            return made[point][3]
        }
        for i in 0..<(m - 1) {
            for j in 0..<columns where normals[i * columns + j] != .zero {
                let a = corner((i, j), i, j), b = corner((i, j), i, j + 1), c = corner((i, j), i + 1, j + 1), d = corner((i, j), i + 1, j)
                indices += sign > 0 ? [a, b, c, a, c, d] : [a, c, b, a, d, c]
            }
        }
    }

    /// A flat piece with any outline, corners counter-clockwise as seen from where `normal` points.
    mutating func flat(_ outline: [Float3], normal: Float3, _ finish: Finish, part: Int, uv: [Float2] = []) {
        let helper = abs(normal.y) < 0.9 ? Float3(0, 1, 0) : Float3(1, 0, 0)
        let x = simd_normalize(simd_cross(helper, normal)), y = simd_cross(normal, x)
        let triangles = Self.triangulate(outline.map { Float2(simd_dot($0, x), simd_dot($0, y)) })
        add(outline.enumerated().map { CockpitVertex($1, normal, finish, part: part, uv: uv.isEmpty ? .zero : uv[$0]) }, triangles)
    }

    /// Turns places counted from the middle of a picture into places in the atlas.
    mutating func place(_ range: Range<Int>, _ center: Float2, _ unit: Float2) {
        for i in range { (vertices[i].u, vertices[i].v) = (center.x + vertices[i].u * unit.x, center.y + vertices[i].v * unit.y) }
    }

    /// Cuts the ears off one after the other. The outline may be concave but must not cross itself.
    static func triangulate(_ points: [Float2]) -> [UInt32] {
        func cross(_ a: Float2, _ b: Float2, _ c: Float2) -> Float { (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) }
        var left = Array(points.indices)
        let area = points.indices.reduce(Float(0)) { sum, i in
            let a = points[i], b = points[(i + 1) % points.count]
            return sum + a.x * b.y - b.x * a.y
        }
        if area < 0 { left.reverse() }
        var triangles: [UInt32] = []
        while left.count > 3 {
            let ear = left.indices.first { i in
                let a = left[(i + left.count - 1) % left.count], b = left[i], c = left[(i + 1) % left.count]
                guard cross(points[a], points[b], points[c]) > 1e-12 else { return false }
                return !left.contains { p in
                    p != a && p != b && p != c && cross(points[a], points[b], points[p]) >= 0
                        && cross(points[b], points[c], points[p]) >= 0 && cross(points[c], points[a], points[p]) >= 0
                }
            } ?? 0
            triangles += [left[(ear + left.count - 1) % left.count], left[ear], left[(ear + 1) % left.count]].map { UInt32($0) }
            left.remove(at: ear)
        }
        return triangles + left.map { UInt32($0) }
    }

    /// Splits long edges, so that the light baked into the corners follows every hollow. Neighbours split the same
    /// edge in the same place, so no gaps open.
    func refined(longest: Float) -> CockpitMesh {
        var mesh = self
        for _ in 0..<7 {
            var middles: [UInt64: UInt32] = [:]
            var next: [UInt32] = []
            next.reserveCapacity(mesh.indices.count * 2)
            func middle(_ a: UInt32, _ b: UInt32) -> UInt32? {
                let from = mesh.vertices[Int(a)].position, to = mesh.vertices[Int(b)].position
                guard simd_distance_squared(from, to) > longest * longest else { return nil }
                let key = UInt64(min(a, b)) << 32 | UInt64(max(a, b))
                if let known = middles[key] { return known }
                let id = UInt32(mesh.vertices.count)
                mesh.vertices.append(.midway(mesh.vertices[Int(a)], mesh.vertices[Int(b)]))
                middles[key] = id
                return id
            }
            for t in stride(from: 0, to: mesh.indices.count, by: 3) {
                let a = mesh.indices[t], b = mesh.indices[t + 1], c = mesh.indices[t + 2]
                switch (middle(a, b), middle(b, c), middle(c, a)) {
                case (nil, nil, nil): next += [a, b, c]
                case (let x?, nil, nil): next += [a, x, c, x, b, c]
                case (nil, let y?, nil): next += [a, b, y, a, y, c]
                case (nil, nil, let z?): next += [a, b, z, z, b, c]
                case (let x?, let y?, nil): next += [a, x, y, a, y, c, x, b, y]
                case (nil, let y?, let z?): next += [a, b, y, a, y, z, z, y, c]
                case (let x?, nil, let z?): next += [a, x, z, x, b, z, z, b, c]
                case (let x?, let y?, let z?): next += [a, x, z, x, b, y, z, y, c, x, y, z]
                }
            }
            let isDone = next.count == mesh.indices.count
            mesh.indices = next
            if isDone { break }
        }
        return mesh
    }
}

/// A flat spot to build on: x to the right and y up along the surface, z out of it toward the pilot.
struct Place {
    var origin: Float3
    var right: Float3
    var up: Float3

    var out: Float3 { simd_cross(right, up) }

    /// Upright in front of the pilot. `tilt` leans the top away from him, `turn` swings the face to his right; degrees.
    static func facing(_ x: Float, _ y: Float, _ z: Float, tilt: Float = 0, turn: Float = 0) -> Place {
        Place(origin: Float3(x, y, z), right: Float3(1, 0, 0), up: Float3(0, 1, 0)).swung(turn).leaned(tilt)
    }

    /// Upright behind the pilot, such as a seat back: it looks forward, its x runs to his left. `tilt` leans the top back.
    static func behind(_ x: Float, _ y: Float, _ z: Float, tilt: Float = 0) -> Place {
        Place(origin: Float3(x, y, z), right: Float3(-1, 0, 0), up: Float3(0, 1, 0)).leaned(tilt)
    }

    /// Lying down, read from above with the nose at the top. `slope` raises the far edge.
    static func flat(_ x: Float, _ y: Float, _ z: Float, slope: Float = 0) -> Place {
        Place(origin: Float3(x, y, z), right: Float3(1, 0, 0), up: Float3(0, 0, -1)).leaned(-slope)
    }

    /// On the wall to the pilot's left (side -1) or right (side 1), facing inward. `lean` tips the face upward.
    static func wall(_ side: Float, _ x: Float, _ y: Float, _ z: Float, lean: Float = 0) -> Place {
        Place(origin: Float3(x, y, z), right: Float3(0, 0, side), up: Float3(0, 1, 0)).leaned(lean)
    }

    func point(_ x: Float, _ y: Float, _ z: Float = 0) -> Float3 { origin + right * x + up * y + out * z }

    func moved(_ x: Float, _ y: Float, _ z: Float = 0) -> Place { Place(origin: point(x, y, z), right: right, up: up) }

    /// Clockwise in its own plane, as the pilot sees it.
    func turned(_ degrees: Float) -> Place { rotated(-degrees, about: out) }
    func leaned(_ degrees: Float) -> Place { rotated(-degrees, about: right) }
    func swung(_ degrees: Float) -> Place { rotated(degrees, about: up) }

    private func rotated(_ degrees: Float, about axis: Float3) -> Place {
        let turn = simd_quatf(angle: degrees * .pi / 180, axis: axis)
        return Place(origin: origin, right: turn.act(right), up: turn.act(up))
    }

    /// From the surface into the cockpit.
    var matrix: simd_float4x4 { simd_float4x4(SIMD4(right, 0), SIMD4(up, 0), SIMD4(out, 0), SIMD4(origin, 1)) }
}
