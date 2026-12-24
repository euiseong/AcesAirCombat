import simd
import SkyCore

/// The windscreen bars and the coaming around the panel, as seen from the pilot's seat.
struct CockpitFrame {
    private enum Canopy { case framed, bubble }

    private let canopy: Canopy
    private let paint: SIMD3<Float>

    init(_ spec: AircraftSpec) {
        switch spec.id {
        case "bf109g", "a6m5", "ki84", "f4u1d", "la11", "f105d", "mig21", "f4e": canopy = .framed
        default: canopy = .bubble
        }
        switch (spec.side, spec.theater.era) {
        case (.unitedStates, .ww2): paint = SIMD3(0.030, 0.036, 0.018)      // green primer
        case (.unitedStates, _): paint = SIMD3(0.022, 0.024, 0.027)
        case (.opponent, .ww2): paint = SIMD3(0.024, 0.027, 0.030)
        case (.opponent, _): paint = SIMD3(0.018, 0.045, 0.046)             // the blue-green of Soviet cockpits
        }
    }

    /// `load` in g pushes the pilot's head down, and the frame with it seems to rise.
    func draw(load: Double, darkness: Double, on hud: inout HUDCanvas) {
        let unit = hud.size.y / 800
        let nod = Float((load - 1).clamped(-3, 8)) * -1.6 * unit
        let shade = Float(1 - 0.75 * darkness)
        let dark = SIMD4(paint * shade, 1), edge = SIMD4(paint * 2.4 * shade, 1)
        let c = SIMD2(hud.center.x, hud.center.y + nod)
        func at(_ x: Float, _ y: Float) -> SIMD2<Float> { c + SIMD2(x, y) * unit }

        func bar(_ path: [SIMD2<Float>], width: Float) {
            // Square to the path at every point, so that the pieces of a curve meet without gaps.
            let sides = path.indices.map { i -> SIMD2<Float> in
                let way = simd_normalize(path[min(i + 1, path.count - 1)] - path[max(i - 1, 0)])
                return SIMD2(-way.y, way.x) * width / 2 * unit
            }
            for i in path.indices.dropLast() {
                hud.fill([path[i] - sides[i], path[i + 1] - sides[i + 1], path[i + 1] + sides[i + 1], path[i] + sides[i]], color: dark)
                hud.line(path[i] + sides[i] * 0.85, path[i + 1] + sides[i + 1] * 0.85, width: 1.2, color: edge)
            }
        }
        func arch(halfWidth: Float, top: Float, foot: Float) -> [SIMD2<Float>] {
            (0...48).map { i in
                let a = Float.pi * Float(i) / 48
                return at(-cos(a) * halfWidth, foot - pow(max(sin(a), 0), 0.72) * (foot - top))
            }
        }

        switch canopy {
        case .bubble:
            bar(arch(halfWidth: 520, top: -372, foot: 330), width: 13)
        case .framed:
            bar([at(-300, 300), at(-205, -330)], width: 13)
            bar([at(300, 300), at(205, -330)], width: 13)
            bar([at(-205, -330), at(205, -330)], width: 13)
            bar([at(-205, -330), at(-330, -460)], width: 11)
            bar([at(205, -330), at(330, -460)], width: 11)
        }

        // The top of the panel: a low hump in front of the pilot that falls away to the sides.
        let half = hud.size.x / 2 / unit + 20
        let rim: [SIMD2<Float>] = (0...48).map { i in
            let x = -half + 2 * half * Float(i) / 48
            let hump = exp(-pow(x / 330, 4))
            let rise = 34 * hump - 26 * pow(abs(x) / half, 3)
            return at(x, 246 - rise)
        }
        let floor = hud.size.y + 40
        for (a, b) in zip(rim, rim.dropFirst()) {
            hud.fill([a, b, SIMD2(b.x, floor), SIMD2(a.x, floor)], color: dark)
        }
        // The panel itself lies in the shadow of the coaming.
        let drop = SIMD2<Float>(0, 34 * unit), shadow = SIMD4(paint * 0.45 * shade, 1)
        for (a, b) in zip(rim, rim.dropFirst()) {
            hud.fill([a + drop, b + drop, SIMD2(b.x, floor), SIMD2(a.x, floor)], color: shadow)
            hud.line(a, b, width: 3 * unit, color: edge)
        }
    }
}
