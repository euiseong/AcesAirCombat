import simd

typealias Float2 = SIMD2<Float>
typealias Float3 = SIMD3<Float>

/// A surface finish. Colors are sRGB 0xRRGGBB, as they would be picked from a paint chart.
struct Paint: Equatable {
    var rgb: UInt32
    /// 0 matt ... 1 polished; from about 0.7 upward the surface is treated as bare metal.
    var gloss: Float
    /// Outer skin: takes the camouflage, the panel lines and the national markings.
    var isSkin = false

    init(_ rgb: UInt32, gloss: Float = 0.2) {
        self.rgb = rgb
        self.gloss = gloss
    }

    /// Red in the low byte, gloss in the high one, as `unpack_unorm4x8_srgb_to_float` expects.
    var packed: UInt32 {
        let alpha = UInt32((min(max(gloss, 0), 1) * 255).rounded())
        return (rgb >> 16) & 0xFF | rgb & 0xFF00 | (rgb & 0xFF) << 16 | alpha << 24
    }

    /// Linear color with gloss in w, for shader constants.
    var linear: SIMD4<Float> {
        func channel(_ shift: UInt32) -> Float {
            let c = Float((rgb >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : powf((c + 0.055) / 1.055, 2.4)
        }
        return SIMD4(channel(16), channel(8), channel(0), gloss)
    }
}

/// 40 bytes; must match AirframeVertex in AircraftShaders.
///
/// Smaller than MeshVertex, and it carries what an airframe needs beyond position,
/// normal and color. `panel` counts skin panels, so a line is drawn wherever it crosses
/// a whole number. Moving parts keep the index of their hinge there instead.
struct AirframeVertex {
    var px, py, pz: Float
    var color: UInt32
    var nx, ny, nz: Float
    var skin: Float
    var panelU, panelV: Float

    var position: Float3 { Float3(px, py, pz) }
    var normal: Float3 { Float3(nx, ny, nz) }
}

/// Triangles in body axes, counter-clockwise seen from outside.
struct AirframeMesh {
    var vertices: [AirframeVertex] = []
    var indices: [UInt32] = []

    struct Report {
        var openEdges = 0            // edges with no neighbour: a hole, or a face turned round
        var insideOutParts = 0       // closed shells whose volume comes out negative
        var backwardFaces = 0        // shaded as if seen from behind
        var places: [Float3] = []    // a few examples, body axes
        var isSound: Bool { openEdges == 0 && insideOutParts == 0 && backwardFaces == 0 }
    }

    /// Welds vertices by position. Returns the welded number of each vertex, and for each of those numbers the
    /// shell it belongs to.
    private func weld() -> (points: [Int32], shells: [Int32]) {
        var ids: [SIMD3<Int32>: Int32] = [:]
        var welded = [Int32](repeating: 0, count: vertices.count)
        for (i, vertex) in vertices.enumerated() {
            let p = vertex.position * 5_000   // 0.2 mm
            let key = SIMD3<Int32>(Int32(p.x.rounded()), Int32(p.y.rounded()), Int32(p.z.rounded()))
            let id = ids[key] ?? Int32(ids.count)
            ids[key] = id
            welded[i] = id
        }

        var parent = Array(0..<Int32(ids.count))
        func root(_ start: Int32) -> Int32 {
            var node = start
            while parent[Int(node)] != node {
                parent[Int(node)] = parent[Int(parent[Int(node)])]
                node = parent[Int(node)]
            }
            return node
        }

        for t in stride(from: 0, to: indices.count, by: 3) {
            let w = (0..<3).map { welded[Int(indices[t + $0])] }
            if w[0] == w[1] || w[1] == w[2] || w[2] == w[0] { continue }
            parent[Int(root(w[0]))] = root(w[1])
            parent[Int(root(w[1]))] = root(w[2])
        }
        return (welded, parent.indices.map { root(Int32($0)) })
    }

    /// Every part is meant to be a closed shell. This checks that each edge is walked once in each
    /// direction, and that each shell encloses a positive volume.
    func inspect() -> Report {
        var report = Report()
        let (welded, shells) = weld()
        var edges: [SIMD2<Int32>: Int] = [:]
        var volumes: [(part: Int32, volume: Double)] = []
        for t in stride(from: 0, to: indices.count, by: 3) {
            let corner = [Int(indices[t]), Int(indices[t + 1]), Int(indices[t + 2])]
            let w = corner.map { welded[$0] }
            if w[0] == w[1] || w[1] == w[2] || w[2] == w[0] { continue }
            for k in 0..<3 {
                let from = w[k], to = w[(k + 1) % 3]
                edges[SIMD2(min(from, to), max(from, to)), default: 0] += from < to ? 1 : -1
            }
            let p = corner.map { SIMD3<Double>(vertices[$0].position) }
            volumes.append((w[0], simd_dot(p[0], simd_cross(p[1], p[2])) / 6))
            let face = simd_cross(p[1] - p[0], p[2] - p[0])
            let area = simd_length(face)
            guard area > 1e-6 else { continue }
            // At a sharp tip a single corner may lean over; a face is wrong when its corners do on average.
            let average = corner.reduce(SIMD3<Double>.zero) { $0 + SIMD3<Double>(vertices[$1].normal) }
            if simd_dot(average, face) < 0 {
                report.backwardFaces += 1
                if report.places.count < 4 { report.places.append(vertices[corner[0]].position) }
            }
        }
        report.openEdges = edges.values.reduce(0) { $0 + abs($1) }
        if report.openEdges > 0 {
            let ends = Set(edges.filter { $0.value != 0 }.keys.map(\.x))
            report.places += zip(welded, vertices).lazy.filter { ends.contains($0.0) }.prefix(4).map(\.1.position)
        }
        var byPart: [Int32: Double] = [:]
        for entry in volumes { byPart[shells[Int(entry.part)], default: 0] += entry.volume }
        report.insideOutParts = byPart.values.filter { $0 < -1e-7 }.count
        return report
    }

    static func + (a: AirframeMesh, b: AirframeMesh) -> AirframeMesh {
        AirframeMesh(vertices: a.vertices + b.vertices, indices: a.indices + b.indices.map { $0 + UInt32(a.vertices.count) })
    }

    /// Shells that hang in the air: not joined, directly or through others, to the largest one. Two shells are
    /// joined when an edge of one has a point inside the other. Returns the middle of each loose shell.
    func looseParts() -> [Float3] {
        struct Shell {
            var triangles: [(Float3, Float3, Float3)] = []
            var low = Float3(repeating: .infinity), high = Float3(repeating: -.infinity)

            /// Counts the faces above the point. The point is moved a hair so that it does not lie under an edge.
            func contains(_ point: Float3) -> Bool {
                guard all(point .>= low), all(point .<= high) else { return false }
                let x = point.x + 0.000_13, z = point.z + 0.000_17
                var above = 0
                for (a, b, c) in triangles {
                    if max(a.x, b.x, c.x) < x || min(a.x, b.x, c.x) > x || max(a.z, b.z, c.z) < z || min(a.z, b.z, c.z) > z { continue }
                    let area = (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
                    if area == 0 { continue }
                    let u = ((x - a.x) * (c.z - a.z) - (c.x - a.x) * (z - a.z)) / area
                    let v = ((b.x - a.x) * (z - a.z) - (x - a.x) * (b.z - a.z)) / area
                    if u >= 0, v >= 0, u + v <= 1, a.y + (b.y - a.y) * u + (c.y - a.y) * v > point.y { above += 1 }
                }
                return above % 2 == 1
            }

            func reaches(_ other: Shell) -> Bool {
                guard all(low .<= other.high), all(high .>= other.low) else { return false }
                return triangles.contains { a, b, c in
                    [a, (a + b) / 2, (b + c) / 2, (c + a) / 2, (a + b + c) / 3].contains(where: other.contains)
                }
            }
        }

        let (welded, numbers) = weld()
        var found: [Int32: Shell] = [:]
        for t in stride(from: 0, to: indices.count, by: 3) {
            let p = (0..<3).map { vertices[Int(indices[t + $0])].position }
            let number = numbers[Int(welded[Int(indices[t])])]
            var shell = found[number] ?? Shell()
            found[number] = nil   // so that the array is changed in place
            shell.triangles.append((p[0], p[1], p[2]))
            for corner in p {
                shell.low = simd_min(shell.low, corner)
                shell.high = simd_max(shell.high, corner)
            }
            found[number] = shell
        }
        var loose = Array(found.values)
        guard let main = loose.indices.max(by: { simd_length(loose[$0].high - loose[$0].low) < simd_length(loose[$1].high - loose[$1].low) }) else { return [] }
        var joined = [loose.remove(at: main)], next = 0
        while next < joined.count {
            let shell = joined[next]
            let split = loose.partition { shell.reaches($0) || $0.reaches(shell) }
            joined += loose[split...]
            loose.removeSubrange(split...)
            next += 1
        }
        return loose.map { ($0.low + $0.high) / 2 }
    }
}
