import Foundation
import simd
import SkyCore

/// Where the pilot looks and how his head gives way. It turns quickly but never jumps.
struct PilotHead {
    private static let farthest = 160.0.radians

    private var yaw = 0.0           // to the left
    private var pitch: Double?      // up
    private var sag = 0.0           // how far the load presses the head down, g
    private var bend = 1.0          // how far he is bent forward, 0...1

    private static let perGlance = SIMD2(1.15, 0.85)     // rad for a third of the view's height

    /// What `PilotInput.glance` has to be for a look so far to the right and up, rad.
    static func glance(right: Double, up: Double) -> SIMD2<Double> { SIMD2(right, -up) / perGlance }

    /// Where the eye is, in body axes from that of a pilot who sits upright, and which way it looks. `posture` is how he
    /// sits in the real cockpit; without one the view is the simple cockpit's, which has no panel.
    mutating func advance(
        glance: SIMD2<Double>, looksBack: Bool, looksDown: Bool, zoom: Double, posture: Posture?, load: Double, dt: Double
    ) -> (offset: Vec3, turn: Quat) {
        let hasPanel = posture != nil
        // Zoomed in, the sight or the middle of the panel moves to the middle of the picture.
        let ahead = posture.map { lerp($0.rest, -1.5.radians, zoom) } ?? 0
        var goal = SIMD2(0.0, ahead)
        if looksBack {
            goal = SIMD2(152.0.radians, -4.0.radians)
        } else if looksDown, hasPanel {
            goal.y = lerp(-37, -29, zoom).radians
        }
        if simd_length(glance) > 0.02 {
            goal.x = (goal.x - glance.x * Self.perGlance.x).clamped(-Self.farthest, Self.farthest)
            goal.y = (goal.y - glance.y * Self.perGlance.y).clamped(-78.0.radians, 82.0.radians)
        }
        let share = 1 - exp(-dt * 11)
        yaw += (goal.x - yaw) * share
        pitch = (pitch ?? goal.y) + (goal.y - (pitch ?? goal.y)) * share
        sag += ((load - 1).clamped(-3, 8) - sag) * (1 - exp(-dt * 7))
        bend += ((looksDown ? 0 : 1) - bend) * (1 - exp(-dt * 7))

        // The eyes sit ahead of the neck, and to look far back the whole body leans to that side.
        let reach = 0.085, lean = smoothstep(abs(yaw), edge0: 1.2, edge1: 2.5) * 0.085
        let offset = Vec3(-sin(yaw) * reach - (yaw < 0 ? -lean : lean), -0.0035 * sag, (1 - cos(yaw)) * reach)
        let nod = hasPanel ? -0.005 * sag : 0
        // He bends forward only to look ahead: the dials are read and the tail is watched from the back of the seat.
        let forward = (posture?.shift ?? .zero) * (bend * smoothstep(cos(yaw), edge0: 0.2, edge1: 0.85))
        return (hasPanel ? offset + forward : .zero, Quat(angle: yaw, axis: BodyAxis.up) * Quat(angle: (pitch ?? 0) + nod, axis: BodyAxis.right))
    }
}
