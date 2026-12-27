import Foundation
import simd
import SkyCore

/// Part of `ThreeWars --aircraft-check`: can the pilot see out, and do the mirrors hang where they can be of use?
enum CockpitCheck {
    static func run(_ models: [AircraftModel]) -> Bool {
        var isGood = true
        print("\nid        eye right, up, back m    nose below eye   mirrors: view behind, across x up")
        for shape in AircraftShapes.fighters {
            var builder = AirframeBuilder(livery: shape.livery, isFine: false)
            shape.describe(&builder)
            guard let model = models.first(where: { $0.id == shape.id }), let seat = model.seat, let hood = builder.hood else {
                print("\(shape.id) HAS NO COCKPIT")
                isGood = false
                continue
            }
            var faults: [String] = []
            /// Half the height left above `place` under the glass, m. Negative outside.
            func room(_ place: SIMD3<Float>) -> Float {
                let at = hood.shape(at: place.z + builder.origin)
                let side = 1 - pow(min(abs(place.x) / max(at[2] / 2, 0.01), 1), 2)
                return at[3] + (at[0] - at[3]) * side.squareRoot() - place.y
            }

            if room(seat.eye) < 0.06 { faults.append("the head is through the canopy") }
            if seat.eye.y < seat.sill + 0.2 { faults.append("the eye is too low") }
            let drop = -highest(model.layers[AirframeBuilder.Layer.solid.rawValue], ahead: seat.eye) * 180 / .pi
            // The pitot boom of the MiG-21 may stand in the way, the nose may not.
            if drop < 1.5 { faults.append("the nose hides the sight line") }

            // The mirrors of the simple cockpit hang before the eye of a pilot who sits upright, those of the real one before
            // the eye of one who is bent forward. The simple one has a canopy of its own.
            let near = seat.eye + SIMD3<Float>(Posture.of(shape.id).shift), mirrors = CockpitMirror.hung(in: shape.id)
            if room(near) < 0.04 { faults.append("bent forward, the head is through the windscreen") }
            for style in CockpitStyle.allCases {
                let camera = RearCamera.of(shape.id, style), eye = seat.eye + SIMD3<Float>(Posture.of(shape.id, style).shift)
                for mirror in CockpitMirror.of(shape.id, style) {
                    let toEye = simd_normalize(-mirror.center), above = room(eye + mirror.center)
                    if mirror.center.z > -0.15 { faults.append("a mirror is not in front of the eye") }
                    if simd_dot(mirror.normal, toEye) < 0.75 { faults.append("a mirror is turned away from the pilot") }
                    // The window of a periscope belongs to a housing that goes through the roof.
                    let tightest = mirror.outline().map { room(eye + mirror.point($0)) }.min()!
                    if style == .simple {
                        let top = simd_length(SIMD2(mirror.center.x, mirror.center.y)) + mirror.size.min() / 2
                        if top > SimpleCockpit.roof || abs(mirror.center.x) + mirror.size.min() / 2 > SimpleCockpit.of(shape.id)?.half ?? 0 { faults.append("a mirror sticks out of the simple cockpit") }
                    } else if mirror.isOutside ? above > 0 || above < -0.30 : tightest < (mirror.isPeriscope ? -0.05 : 0) {
                        faults.append(String(format: "a mirror is %.2f m %@ the glass", abs(mirror.isOutside ? above : tightest), mirror.isOutside && above > 0 ? "within" : "beyond"))
                    }
                    for spot in mirror.outline() {
                        let way = mirror.way(spot), place = camera?.spot(way) ?? SIMD2(-1, -1)
                        if way.z < 0.3 { faults.append("a mirror does not look back") }
                        if any(place .< 0) || any(place .> 1) { faults.append("a mirror shows more than the picture behind") }
                    }
                    // What is on the right behind shows on the right of the glass.
                    if mirror.way(SIMD2(0.8, 0)).x <= mirror.way(SIMD2(-0.8, 0)).x || mirror.way(SIMD2(0, 0.8)).y <= mirror.way(SIMD2(0, -0.8)).y {
                        faults.append("a mirror shows the world the wrong way round")
                    }
                }
            }
            let views = mirrors.map { mirror -> String in
                func angle(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { acos(min(simd_dot(mirror.way(a), mirror.way(b)), 1)) * 180 / .pi }
                return String(format: "%.0f x %.0f°", angle(SIMD2(-1, 0), SIMD2(1, 0)), angle(SIMD2(0, -1), SIMD2(0, 1)))
            }
            print(shape.id.padding(toLength: 10, withPad: " ", startingAt: 0)
                + String(format: "%5.2f %5.2f %5.2f        %5.1f°           ", seat.eye.x, seat.eye.y, seat.eye.z, drop)
                + (views.isEmpty ? "none" : views.joined(separator: ", ")) + Set(faults).sorted().map { "  \($0.uppercased())" }.joined())
            if !faults.isEmpty { isGood = false }
        }
        return isGood
    }

    /// The angle above the level at which the airframe reaches highest straight ahead of the eye.
    private static func highest(_ mesh: AirframeMesh, ahead eye: SIMD3<Float>) -> Float {
        var highest = -Float.pi / 2
        for t in stride(from: 0, to: mesh.indices.count, by: 3) {
            let corners = (0..<3).map { mesh.vertices[Int(mesh.indices[t + $0])].position - eye }
            guard corners.contains(where: { $0.z < -0.5 }), corners.map(\.x).min()! < 0.1, corners.map(\.x).max()! > -0.1 else { continue }
            for (a, b) in [(0, 1), (1, 2), (2, 0)] {
                for i in 0...8 {
                    let place = simd_mix(corners[a], corners[b], SIMD3(repeating: Float(i) / 8))
                    if place.z < -0.5, abs(place.x) < 0.1 { highest = max(highest, atan2(place.y, -place.z)) }
                }
            }
        }
        return highest
    }
}
