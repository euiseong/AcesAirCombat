import Foundation
import simd
import SkyCore

/// Points the way to the next place of the route without the map: on the compass and on the horizon.
struct RouteMarks {
    static let color = SIMD4<Float>(1.0, 0.70, 0.26, 0.95)

    let point: RoutePoint
    let position: Vec3              // the player's

    private var away: Vec3 { point.position - position }

    /// A mark over the tape, or at its end when the place lies further round. The tape runs through 45 degrees each way.
    func paintCompass(heading: Double, on hud: inout HUDCanvas) {
        let off = (atan2(away.x, -away.z) - heading).remainder(dividingBy: 2 * .pi).degrees
        let tape: Float = 34
        if abs(off) <= 45 {
            let tip = SIMD2(hud.center.x + Float(off) * 4, tape - 19)
            hud.rimmed { $0.fill([tip, tip + SIMD2(-6, -10), tip + SIMD2(6, -10)], color: Self.color) }
        } else {
            let way: Float = off > 0 ? 1 : -1, tip = SIMD2(hud.center.x + way * 202, tape + 4)
            hud.rimmed { $0.fill([tip, tip - SIMD2(way * 10, 6), tip - SIMD2(way * 10, -6)], color: Self.color) }
        }
    }

    /// A small flag where the place lies beyond the horizon. Its name and distance stand below it, or above it, or over
    /// `glass`, that of the gunsight: wherever they touch neither that nor other words nor the areas in `taken`.
    /// The flag itself stays out of the places in `closed`: mirrors, and lines that are painted later.
    func paintHorizon(_ combat: CombatHUD, glass: Area?, taken: [Area], closed: [Area], on hud: inout HUDCanvas) {
        let distance = hypot(away.x, away.z)
        // Close to the field the advice for landing says more than a flag.
        guard distance > (point.kind == .home ? 1_500 : 500), let spot = combat.screen(combat.camera.position + Vec3(away.x, 0, away.z) * (60_000 / distance), on: hud),
              spot.x > 40, spot.x < hud.size.x - 40, spot.y > 100, spot.y < hud.size.y - 160 else { return }
        let flag = Area(spot.x - 5, spot.y - 26, 10, 26)
        guard !closed.contains(where: flag.meets) else { return }
        let quiet = Self.color * SIMD4(1, 1, 1, 0.8)
        hud.rimmed { hud in
            hud.line(spot, spot - SIMD2(0, 16), width: 1.5, color: quiet)
            hud.fill([spot - SIMD2(0, 26), spot - SIMD2(5, 21), spot - SIMD2(0, 16), spot - SIMD2(-5, 21)], color: quiet)
        }
        let text = "\(point.name)  \(CombatHUD.range(distance))", width = Typesetter.width(text, size: 12)
        let taken = taken + closed + (glass.map { [$0] } ?? [])
        func isFree(_ y: Float) -> Bool {
            let place = Area(spot.x - width / 2, y - 14, width, 18)
            return !hud.hasText(in: place) && !taken.contains { $0.meets(place) }
        }
        guard let y = ([spot.y + 16, spot.y - 32] + (glass.map { [$0.origin.y - 5] } ?? [])).first(where: isFree) else { return }
        hud.text(text, at: SIMD2(spot.x, y), size: 12, color: quiet, align: .center)
    }
}
