import Foundation
import simd
import SkyCore

/// The camera behind all mirrors of one aircraft: it stands in their middle and takes in just what they show.
struct RearCamera {
    /// From the pilot's eye, m.
    let place: SIMD3<Float>
    /// Off straight back: to the pilot's right, and up. Radians.
    let turn: SIMD2<Float>
    let verticalFieldOfView: Float

    /// Nil for an aircraft without mirrors.
    init?(for mirrors: [CockpitMirror]) {
        guard !mirrors.isEmpty else { return nil }
        place = mirrors.reduce(SIMD3<Float>.zero) { $0 + $1.center + SIMD3(0, $1.lift, 0) } / Float(mirrors.count)
        // Moving the head brings other parts of the sky into the glass.
        let heads = [SIMD3<Float>(0.05, 0, 0), SIMD3(-0.05, 0, 0), SIMD3(0, 0.025, 0), SIMD3(0, -0.025, 0)]
        let ways = mirrors.flatMap { mirror in heads.flatMap { head in mirror.outline().map { mirror.way($0, from: head) } } }
        let angles = ways.map { SIMD2(atan2($0.x, $0.z), atan2($0.y, simd_length(SIMD2($0.x, $0.z)))) }
        let low = angles.reduce(angles[0], simd_min), high = angles.reduce(angles[0], simd_max)
        turn = (low + high) / 2
        let (right, up, forward) = Self.axes(turn)
        let edge = ways.reduce(Float(0)) { edge, way in
            let ahead = max(simd_dot(way, forward), 0.2)
            return max(edge, abs(simd_dot(way, right)) / ahead / Float(RearView.aspect), abs(simd_dot(way, up)) / ahead)
        }
        verticalFieldOfView = 2 * atan(edge)
    }

    /// Body axes of the aircraft.
    private static func axes(_ turn: SIMD2<Float>) -> (right: SIMD3<Float>, up: SIMD3<Float>, forward: SIMD3<Float>) {
        let forward = SIMD3(sin(turn.x) * cos(turn.y), sin(turn.y), cos(turn.x) * cos(turn.y))
        let right = simd_normalize(simd_cross(forward, SIMD3(0, 1, 0)))
        return (right, simd_cross(right, forward), forward)
    }

    /// `eye` is the pilot's, in body axes.
    func pose(position: Vec3, attitude: Quat, eye: Vec3) -> CameraPose {
        let (right, up, forward) = Self.axes(turn)
        let turned = Quat(simd_double3x3(Vec3(right), Vec3(up), Vec3(-forward)))
        return CameraPose(position: position + attitude.act(eye + Vec3(place)), attitude: attitude * turned,
                          verticalFieldOfView: Double(verticalFieldOfView))
    }

    /// Where the picture shows what lies in direction `way`, 0...1 from its top left. The shaders have the same in `rearSample`.
    func spot(_ way: SIMD3<Float>) -> SIMD2<Float> {
        let (right, up, forward) = Self.axes(turn)
        let edge = tan(verticalFieldOfView / 2) * max(simd_dot(way, forward), 1e-3)
        return SIMD2(0.5 + 0.5 * simd_dot(way, right) / (edge * Float(RearView.aspect)), 0.5 - 0.5 * simd_dot(way, up) / edge)
    }

    /// One for each type, worked out once: for the mirrors of the simple cockpit, and for those of the real one.
    static func fitted(to id: String) -> RearCamera? { all[id] }
    static func hung(in id: String) -> RearCamera? { allHung[id] }

    private static let all: [String: RearCamera] = AircraftShapes.fighters.reduce(into: [:]) { all, shape in
        all[shape.id] = RearCamera(for: CockpitMirror.fitted(to: shape.id))
    }
    private static let allHung: [String: RearCamera] = AircraftShapes.fighters.reduce(into: [:]) { all, shape in
        all[shape.id] = RearCamera(for: CockpitMirror.hung(in: shape.id))
    }
}
