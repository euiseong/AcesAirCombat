import simd

/// Things that stand on the ground near the camera. The raw value is the index into the mesh table.
enum PropKind: Int, CaseIterable {
    case broadleaf, conifer, palm, jungle, bush, house, hut, hangar, tower
}

/// Low-polygon trees and buildings. In a vertex colour, alpha 1 means "tinted by the instance", 0 means "as is".
/// Trees are one unit tall; buildings are in metres.
enum PropMeshes {
    static func mesh(_ kind: PropKind) -> Mesh {
        switch kind {
        case .broadleaf:
            return tree(trunk: 0.22, trunkRadius: 0.022, rings: [(0.15, 0.24), (0.40, 0.42), (0.66, 0.37), (0.88, 0.19)], top: 0.99, sides: 7, seed: 3)
        case .jungle:
            return tree(trunk: 0.48, trunkRadius: 0.020, rings: [(0.46, 0.28), (0.66, 0.39), (0.87, 0.27)], top: 1.0, sides: 7, seed: 8)
        case .bush:
            return tree(trunk: 0, trunkRadius: 0, rings: [(0.02, 0.44), (0.52, 0.50)], top: 1.0, seed: 5)
        case .conifer:
            return tree(trunk: 0.18, trunkRadius: 0.020, rings: [(0.14, 0.26), (0.46, 0.15), (0.48, 0.19), (0.78, 0.09)], top: 1.08, seed: 6)
        case .palm: return palm()
        case .house: return building(length: 13, width: 9.5, wall: 5.2, ridge: 9.0, overhang: 0.4, wallColor: SIMD3(0.38, 0.33, 0.26), chimney: true)
        case .hut: return building(length: 9.5, width: 6.5, wall: 2.6, ridge: 5.0, overhang: 0.9, wallColor: SIMD3(0.26, 0.20, 0.13), chimney: false)
        case .hangar: return hangar()
        case .tower: return tower()
        }
    }

    private static func jitter(_ index: Int, _ seed: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: index &* 7_919 &+ seed &* 104_729) &* 0x9E37_79B1
        h = (h ^ (h >> 15)) &* 0x2C1B_3C6D
        return Float((h ^ (h >> 13)) >> 8) / 16_777_216 - 0.5
    }

    /// A lumpy crown turned on a lathe with six or seven sides, over a three-sided trunk.
    private static func tree(trunk: Float, trunkRadius: Float, rings: [(height: Float, radius: Float)], top: Float, sides: Int = 6, seed: Int) -> Mesh {
        var mesh = Mesh()
        let middle = (rings.first!.height + top) / 2
        func add(_ p: SIMD3<Float>) {
            // Darker underneath, where the crown shades itself.
            let shade = 0.70 + 0.45 * (p.y - rings[0].height) / (top - rings[0].height)
            let normal = simd_normalize(SIMD3(p.x, (p.y - middle) * 0.8 + 0.06, p.z))
            mesh.vertices.append(MeshVertex(position: p, normal: normal, color: SIMD4(shade, shade, shade, 1)))
        }
        for (r, ring) in rings.enumerated() {
            for side in 0..<sides {
                let angle = (Float(side) + 0.5 * Float(r & 1) + 0.35 * jitter(r * 7 + side, seed)) / Float(sides) * 2 * .pi
                let radius = ring.radius * (1 + 0.42 * jitter(r * 11 + side + 40, seed))
                add(SIMD3(cos(angle) * radius, ring.height + 0.10 * jitter(r * 13 + side + 80, seed) * (r == 0 ? 0.3 : 1), sin(angle) * radius))
            }
        }
        add(SIMD3(0.03, top, -0.02))
        let tip = UInt32(rings.count * sides)
        for r in 0..<rings.count {
            for side in 0..<sides {
                let a = UInt32(r * sides + side), b = UInt32(r * sides + (side + 1) % sides)
                if r + 1 < rings.count {
                    let c = a + UInt32(sides), d = b + UInt32(sides)
                    mesh.indices += [a, c, b, b, c, d]
                } else {
                    mesh.indices += [a, tip, b]
                }
            }
        }
        if trunk > 0 { addPole(&mesh, from: .zero, to: SIMD3(0, trunk + 0.04, 0), radius: trunkRadius, color: SIMD3(0.075, 0.055, 0.038)) }
        return mesh
    }

    private static func addPole(_ mesh: inout Mesh, from: SIMD3<Float>, to: SIMD3<Float>, radius: Float, color: SIMD3<Float>) {
        let base = UInt32(mesh.vertices.count)
        for end in [from, to] {
            for side in 0..<3 {
                let angle = Float(side) / 3 * 2 * .pi
                let out = SIMD3(cos(angle), 0, sin(angle))
                mesh.vertices.append(MeshVertex(position: end + out * radius, normal: out, color: SIMD4(color, 0)))
            }
        }
        for side in 0..<UInt32(3) {
            let a = base + side, b = base + (side + 1) % 3
            mesh.indices += [a, a + 3, b, b, a + 3, b + 3]
        }
    }

    private static func palm() -> Mesh {
        var mesh = Mesh()
        let crown = SIMD3<Float>(0.07, 0.86, 0.02)
        addPole(&mesh, from: .zero, to: crown, radius: 0.016, color: SIMD3(0.17, 0.14, 0.10))
        // Each leaf is a bent strip, widest in the middle.
        for leaf in 0..<8 {
            let angle = (Float(leaf) + 0.6 * jitter(leaf, 2)) / 8 * 2 * .pi
            let out = SIMD3<Float>(cos(angle), 0, sin(angle)), side = SIMD3<Float>(-out.z, 0, out.x)
            let lift: Float = leaf & 1 == 0 ? 0.13 : 0.04
            let middle = crown + out * 0.17 + SIMD3(0, lift, 0), end = crown + out * 0.33 + SIMD3(0, lift - 0.16, 0)
            let base = UInt32(mesh.vertices.count)
            let up = simd_normalize(SIMD3<Float>(0, 1, 0) + out * 0.35)
            for (point, shade) in [(crown, Float(0.55)), (middle + side * 0.052, 1.05), (middle - side * 0.052, 0.85), (end, 1.1)] {
                mesh.vertices.append(MeshVertex(position: point, normal: up, color: SIMD4(shade, shade, shade, 1)))
            }
            mesh.indices += [base, base + 1, base + 2, base + 2, base + 1, base + 3]
        }
        return mesh
    }

    private static func building(length: Float, width: Float, wall: Float, ridge: Float, overhang: Float, wallColor: SIMD3<Float>, chimney: Bool) -> Mesh {
        var mesh = Mesh()
        let x = length / 2, z = width / 2, sunk: Float = -1.5
        let walls = SIMD4(wallColor, 0), dark = SIMD4(wallColor * 0.85, 0)
        mesh.addQuad(SIMD3(-x, sunk, z), SIMD3(x, sunk, z), SIMD3(x, wall, z), SIMD3(-x, wall, z), color: walls)
        mesh.addQuad(SIMD3(x, sunk, -z), SIMD3(-x, sunk, -z), SIMD3(-x, wall, -z), SIMD3(x, wall, -z), color: walls)
        mesh.addQuad(SIMD3(x, sunk, z), SIMD3(x, sunk, -z), SIMD3(x, wall, -z), SIMD3(x, wall, z), color: dark)
        mesh.addQuad(SIMD3(-x, sunk, -z), SIMD3(-x, sunk, z), SIMD3(-x, wall, z), SIMD3(-x, wall, -z), color: dark)
        // Gables: a quad with two corners in one place.
        mesh.addQuad(SIMD3(x, wall, z), SIMD3(x, wall, -z), SIMD3(x, ridge, 0), SIMD3(x, ridge, 0), color: dark)
        mesh.addQuad(SIMD3(-x, wall, -z), SIMD3(-x, wall, z), SIMD3(-x, ridge, 0), SIMD3(-x, ridge, 0), color: dark)
        let ex = x + overhang, ez = z + overhang, eave = wall - (ridge - wall) / z * overhang
        let roof = SIMD4<Float>(1, 1, 1, 1)
        mesh.addQuad(SIMD3(-ex, eave, ez), SIMD3(ex, eave, ez), SIMD3(ex, ridge, 0), SIMD3(-ex, ridge, 0), color: roof)
        mesh.addQuad(SIMD3(ex, eave, -ez), SIMD3(-ex, eave, -ez), SIMD3(-ex, ridge, 0), SIMD3(ex, ridge, 0), color: roof)
        if chimney {
            let c = SIMD4<Float>(0.20, 0.10, 0.075, 0), h = ridge + 1.1, cx = x * 0.55, w: Float = 0.5
            mesh.addQuad(SIMD3(cx - w, wall, w), SIMD3(cx + w, wall, w), SIMD3(cx + w, h, w), SIMD3(cx - w, h, w), color: c)
            mesh.addQuad(SIMD3(cx + w, wall, -w), SIMD3(cx - w, wall, -w), SIMD3(cx - w, h, -w), SIMD3(cx + w, h, -w), color: c)
            mesh.addQuad(SIMD3(cx + w, wall, w), SIMD3(cx + w, wall, -w), SIMD3(cx + w, h, -w), SIMD3(cx + w, h, w), color: c)
            mesh.addQuad(SIMD3(cx - w, wall, -w), SIMD3(cx - w, wall, w), SIMD3(cx - w, h, w), SIMD3(cx - w, h, -w), color: c)
        }
        return mesh
    }

    /// An arched shed, 38 m wide and 44 m deep, open toward +z.
    private static func hangar() -> Mesh {
        var mesh = Mesh()
        let halfWidth: Float = 19, height: Float = 11.5, depth: Float = 22, steps = 10
        func arch(_ i: Int) -> SIMD2<Float> {
            let angle = Float(i) / Float(steps) * .pi
            return SIMD2(cos(angle) * halfWidth, sin(angle) * height)
        }
        let skin = SIMD4<Float>(1, 1, 1, 1), end = SIMD4<Float>(0.13, 0.14, 0.12, 0), inside = SIMD4<Float>(0.016, 0.017, 0.018, 0)
        for i in 0..<steps {
            let a = arch(i), b = arch(i + 1)
            mesh.addQuad(SIMD3(a.x, a.y, depth), SIMD3(a.x, a.y, -depth), SIMD3(b.x, b.y, -depth), SIMD3(b.x, b.y, depth), color: skin)
            mesh.addQuad(SIMD3(a.x, 0, -depth), SIMD3(b.x, 0, -depth), SIMD3(b.x, b.y, -depth), SIMD3(a.x, a.y, -depth), color: end)
            // The open door is just a dark surface a little way in.
            let c = a * SIMD2(0.90, 0.88), d = b * SIMD2(0.90, 0.88)
            mesh.addQuad(SIMD3(d.x, 0, depth - 1), SIMD3(c.x, 0, depth - 1), SIMD3(c.x, c.y, depth - 1), SIMD3(d.x, d.y, depth - 1), color: inside)
            mesh.addQuad(SIMD3(c.x, c.y, depth), SIMD3(a.x, a.y, depth), SIMD3(b.x, b.y, depth), SIMD3(d.x, d.y, depth), color: end)
        }
        return mesh
    }

    private static func tower() -> Mesh {
        var mesh = Mesh()
        func box(_ half: SIMD2<Float>, _ low: Float, _ high: Float, _ color: SIMD3<Float>) {
            let c = SIMD4(color, 0), x = half.x, z = half.y
            mesh.addQuad(SIMD3(-x, low, z), SIMD3(x, low, z), SIMD3(x, high, z), SIMD3(-x, high, z), color: c)
            mesh.addQuad(SIMD3(x, low, -z), SIMD3(-x, low, -z), SIMD3(-x, high, -z), SIMD3(x, high, -z), color: c)
            mesh.addQuad(SIMD3(x, low, z), SIMD3(x, low, -z), SIMD3(x, high, -z), SIMD3(x, high, z), color: c)
            mesh.addQuad(SIMD3(-x, low, -z), SIMD3(-x, low, z), SIMD3(-x, high, z), SIMD3(-x, high, -z), color: c)
            mesh.addQuad(SIMD3(-x, high, z), SIMD3(x, high, z), SIMD3(x, high, -z), SIMD3(-x, high, -z), color: c)
        }
        box(SIMD2(7, 5), 0, 6.5, SIMD3(0.40, 0.39, 0.35))
        box(SIMD2(3.4, 3.4), 6.5, 10.5, SIMD3(0.40, 0.39, 0.35))
        box(SIMD2(3.9, 3.9), 10.5, 12.8, SIMD3(0.030, 0.045, 0.050))
        box(SIMD2(4.3, 4.3), 12.8, 13.3, SIMD3(0.45, 0.44, 0.40))
        return mesh
    }
}
