import Foundation
import simd

extension CockpitBuilder {
    /// Where the arm of a mirror stands: the nearest of these places on the frame that lies behind its glass, so that
    /// the arm does not come down in front of it. `eye` is the one the mirror is measured from.
    static func foot(of mirror: CockpitMirror, from eye: Float3, on frame: [Float3]) -> Float3 {
        let middle = eye + mirror.center, back = middle - mirror.normal * 0.016
        let behind = frame.filter { simd_dot($0 - middle, mirror.normal) < -0.004 }
        return (behind.isEmpty ? frame : behind).min { simd_distance($0, back) < simd_distance($1, back) } ?? back
    }

    /// A rear-view mirror as `CockpitMirror` describes it, with its housing and a short stalk to the frame. The glass
    /// takes its image from the rear view, bent the way the real glass bent it. `eye` is the one the mirror is measured
    /// from, in the axes of the cockpit.
    mutating func mirror(_ mirror: CockpitMirror, from eye: Float3 = .zero, housing: Finish = Finish(.paint, 0x1D1E1F, gloss: 0.35, wear: 0.4)) {
        let out = mirror.normal, height = min(mirror.size.x, mirror.size.y), rim: Float = 0.005
        /// The edge of the glass, grown by so much and moved out of the glass by `z`.
        func ring(_ grow: Float, _ z: Float) -> [Float3] {
            var flat = mirror
            flat.bulge = .infinity
            flat.size += 2 * grow
            return flat.outline().reversed().map { eye + flat.point($0) + out * z }
        }
        // A shell that narrows toward the back, and a rim that stands a little proud of the glass.
        let depth = height * 0.32
        let shell: [(grow: Float, z: Float)] = mirror.isPeriscope ? [(0.010, -0.030), (0.010, 0)] : [(-height * 0.30, -depth), (-height * 0.12, -depth * 0.85), (rim * 0.4, -depth * 0.30)]
        let cuts = shell + [(mirror.isPeriscope ? 0.010 : rim, 0), (mirror.isPeriscope ? 0.010 : rim, 0.003), (rim * 0.4, 0.0038), (0, 0.003), (0, 0)]
        skin(cuts.map { ring($0.grow, $0.z) }, housing, wraps: true, crease: 45, edges: [shell.count + 1, shell.count + 2])
        solid.flat(ring(cuts[0].grow, cuts[0].z).reversed(), normal: -out, housing, part: 0)

        let rings = 5, edge = Array(mirror.outline().reversed()), rise = mirror.sag + 0.0008
        var corners: [CockpitVertex] = [], triangles: [UInt32] = []
        for ring in 0...rings {
            for spot in edge {
                let spot = spot * Float(ring) / Float(rings)
                corners.append(CockpitVertex(eye + mirror.point(spot) + out * rise, mirror.facing(spot), Finish(.mirror, 0xFFFFFF, gloss: 1, wear: 0), part: 0))
            }
        }
        let n = edge.count
        for ring in 0..<rings {
            for i in 0..<n {
                let a = UInt32(ring * n + i), b = UInt32(ring * n + (i + 1) % n), c = b + UInt32(n), d = a + UInt32(n)
                triangles += [a, d, c, a, c, b]
            }
        }
        solid.add(corners, triangles)

        let back = eye + mirror.center - out * depth * 0.9
        if mirror.isPeriscope {
            // The housing goes up into the roof.
            let half = mirror.size / 2 + 0.010, foot = eye + mirror.center + Float3(0, half.y - 0.004, -0.016)
            let neck = [(Float(0), Float(1)), (0.012, 0.72), (0.050, 0.62)].map { rise, share in
                [Float2(-1, -1), Float2(1, -1), Float2(1, 1), Float2(-1, 1)].map { foot + Float3($0.x * half.x * share, rise, $0.y * 0.014) }
            }
            skin(neck.reversed(), housing, wraps: true, crease: 30)
            return
        }
        let side: Float = mirror.center.x == 0 ? 0 : mirror.center.x > 0 ? -1 : 1
        let stands = mirror.isOutside && !mirror.hangsFromFrame
        let end = stands ? back + Float3(side * 0.03, -mirror.size.y * 0.66, -0.01) : back + Float3(-side * 0.03, height * 0.55, -0.045)
        tube([back, simd_mix(back, end, Float3(repeating: 0.5)) + Float3(0, 0, -0.008), end], radius: 0.006, bends: true, housing)
    }
}
