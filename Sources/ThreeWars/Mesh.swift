import simd

/// Matches `float3, float3, float4` in Metal: 48 bytes.
struct MeshVertex {
    var position: SIMD3<Float>
    var normal: SIMD3<Float>
    var color: SIMD4<Float>     // linear RGB; alpha is gloss, 0 matt ... 1 polished metal
}

/// Triangles in body axes (x right, y up, -z nose), metres, counter-clockwise seen from outside.
struct Mesh {
    var vertices: [MeshVertex] = []
    var indices: [UInt32] = []

    mutating func append(_ other: Mesh) {
        let base = UInt32(vertices.count)
        vertices += other.vertices
        indices += other.indices.map { $0 + base }
    }

    /// A flat-shaded quad, corners counter-clockwise seen from outside.
    mutating func addQuad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, color: SIMD4<Float>) {
        let cross = simd_cross(c - a, d - b)
        let length = simd_length(cross)
        let normal = length > 0 ? cross / length : SIMD3(0, 1, 0)
        let base = UInt32(vertices.count)
        vertices += [a, b, c, d].map { MeshVertex(position: $0, normal: normal, color: color) }
        indices += [0, 1, 2, 0, 2, 3].map { base + $0 }
    }
}
