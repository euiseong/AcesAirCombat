import Foundation
import simd
import SkyCore

/// Where the player looks from.
struct CameraRig {
    /// How much each cockpit shows from top to bottom, degrees.
    static func field(of style: CockpitStyle) -> Double { style == .real ? 70 : 60 }

    /// `cockpit` is the real one; `simple` has slimmer frames and one row of large instruments, and keeps the view open.
    enum Mode: String { case cockpit, simple, chase, target, flyby }

    var mode = Mode.cockpit { didSet { if mode != oldValue { spot = nil } } }
    private var follow: Quat?       // attitude of the chase camera, a little behind the aircraft's
    private var spot: Vec3?         // where the fly-by camera stands
    private var zoom = 0.0
    private var head = PilotHead()

    /// The cockpit the pilot sees round him in this view, or nil from outside.
    var style: CockpitStyle? { mode == .cockpit ? .real : mode == .simple ? .simple : nil }
    var isInside: Bool { style != nil }

    /// `eye` is where the eyes of a pilot are who sits upright, in body axes, and `posture` how he sits in the cockpit that
    /// is drawn round him; nil for an aircraft without one. `shake` is 0...1.
    /// `target` is where the chosen enemy is. `footing` is 1 for an aircraft on its wheels, which the chase camera follows on
    /// the level, however high the nose stands.
    mutating func pose(
        position: Vec3, attitude: Quat, velocity: Vec3, length: Double, eye: Vec3, posture: Posture?, target: Vec3?,
        looksBack: Bool, zooms: Bool, looksDown: Bool, glance: SIMD2<Double>, load: Double, shake: Double, clock: Double,
        ground: (Double, Double) -> Double, footing: Double = 0, dt: Double
    ) -> CameraPose {
        zoom = approach(zoom, zooms ? 1 : 0, step: dt * 5)
        let up = attitude.act(BodyAxis.up)
        var pose: CameraPose
        switch mode {
        case .cockpit, .simple:
            let (offset, turn) = head.advance(glance: glance, looksBack: looksBack, looksDown: looksDown, zoom: zoom, posture: posture, load: load, dt: dt)
            pose = CameraPose(position: position + attitude.act(eye + offset), attitude: attitude * turn)
        case .chase:
            var wanted = attitude
            let level = attitude.act(BodyAxis.forward) * Vec3(1, 0, 1)
            if footing > 0, simd_length(level) > 0.1 {
                wanted = simd_slerp(attitude, Self.look(along: simd_normalize(level), up: Vec3(0, 1, 0)), footing)
            }
            let smooth = follow.map { simd_slerp($0, wanted, 1 - exp(-6 * dt)) } ?? wanted
            follow = smooth
            let view = looksBack ? smooth * Quat(angle: .pi, axis: BodyAxis.up) : smooth
            let place = position + view.act(Vec3(0, 0.30 * length, 1.55 * length + 4))
            pose = CameraPose(position: place, attitude: view * Quat(angle: -0.07, axis: BodyAxis.right))
        case .target:
            // Own aircraft in front, the enemy beyond it.
            let line = (target ?? position + velocity) - position
            let direction = simd_length(line) > 1 ? simd_normalize(line) : attitude.act(BodyAxis.forward)
            let view = Self.look(along: direction, up: Vec3(0, 1, 0))
            pose = CameraPose(position: position + view.act(Vec3(0, 0.35 * length, 1.6 * length + 4)), attitude: view)
        case .flyby:
            if spot == nil || simd_distance(spot!, position) > 900 {
                let speed = max(simd_length(velocity), 60)
                spot = position + velocity / speed * min(speed * 2.2, 500) + attitude.act(BodyAxis.right) * 25 + up * 6
            }
            pose = CameraPose(position: spot!, attitude: Self.look(along: simd_normalize(position - spot!), up: Vec3(0, 1, 0)))
        }
        if mode != .chase { follow = nil }
        if shake > 0.001 {
            let wobble = Vec3(sin(clock * 61), sin(clock * 73 + 1), sin(clock * 47 + 2)) * 0.007 * shake
            pose.attitude = pose.attitude * Quat(angle: simd_length(wobble), axis: simd_normalize(wobble + Vec3(1e-9, 0, 0)))
        }
        if !isInside { pose.position.y = max(pose.position.y, ground(pose.position.x, pose.position.z) + 1.5) }
        let base = mode == .flyby ? 40.0 : style.map { posture == nil ? 60 : Self.field(of: $0) } ?? 60
        pose.verticalFieldOfView = lerp(base, 24, zoom).radians
        return pose
    }

    static func look(along direction: Vec3, up: Vec3) -> Quat {
        let back = -direction
        var right = simd_cross(up, back)
        if simd_length(right) < 1e-3 { right = Vec3(1, 0, 0) }
        right = simd_normalize(right)
        return Quat(simd_double3x3(right, simd_cross(back, right), back))
    }
}
