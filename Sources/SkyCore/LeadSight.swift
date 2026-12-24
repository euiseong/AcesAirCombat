import Foundation
import simd

/// Works out where to point the guns so that shells and target meet.
public struct LeadSight: Sendable {
    public let muzzleVelocity: Double     // m/s
    /// Share of its speed a shell loses per metre at sea level: Cd * area * density / (2 * mass).
    public let dragPerMetre: Double

    /// How far the barrels point above the nose, rad.
    public let boreRise: Double

    /// Drag coefficient assumed for every shell.
    public static let shellDragCoefficient = 0.3

    /// Averages the mounts by weight of fire. Nil for an aircraft without guns.
    public init?(guns: [GunMount]) {
        var weight = 0.0, velocity = 0.0, drag = 0.0, rise = 0.0
        for gun in guns {
            let fire = Double(gun.count) * gun.roundsPerMinute * gun.projectileMass
            let radius = gun.caliber / 2_000
            weight += fire
            velocity += fire * gun.muzzleVelocity
            // Tilted up so that shells have fallen onto the line of the nose at the convergence range.
            rise += fire * 0.5 * standardGravity * gun.convergence / (gun.muzzleVelocity * gun.muzzleVelocity)
            drag += fire * Self.shellDragCoefficient * .pi * radius * radius * Atmosphere.seaLevel.density / (2 * gun.projectileMass)
        }
        guard weight > 0 else { return nil }
        muzzleVelocity = velocity / weight
        dragPerMetre = drag / weight
        boreRise = rise / weight
    }

    /// Direction for the nose, and the shells' time of flight. Nil when no shell can get there.
    /// - Parameter up: the way the shooter's canopy faces
    public func aim(
        from shooter: Vec3, velocity shooterVelocity: Vec3, up: Vec3,
        at target: Vec3, velocity targetVelocity: Vec3, acceleration: Vec3 = .zero
    ) -> (direction: Vec3, time: Double)? {
        let drag = dragPerMetre * Atmosphere.at(altitude: shooter.y).sigma
        var time = simd_distance(target, shooter) / muzzleVelocity
        var direction = Vec3.zero
        for _ in 0..<4 {
            // Where the shell has to get to, with its drop added.
            let drop = Vec3(0, 0.5 * standardGravity * time * time, 0)
            let path = target + targetVelocity * time + acceleration * (0.5 * time * time) + drop - shooter
            let length = simd_length(path)
            guard length > 1 else { return nil }
            let line = path / length
            // The shell leaves with the shooter's speed added to its own.
            let along = simd_dot(line, shooterVelocity)
            let rest = along * along - simd_length_squared(shooterVelocity) + muzzleVelocity * muzzleVelocity
            guard rest > 0 else { return nil }
            let start = along + rest.squareRoot()
            guard start > 1, drag * length < 3 else { return nil }
            time = drag > 1e-9 ? (exp(drag * length) - 1) / (drag * start) : length / start
            direction = (line * start - shooterVelocity) / muzzleVelocity
        }
        return (simd_normalize(simd_normalize(direction) - up * boreRise), time)
    }
}
