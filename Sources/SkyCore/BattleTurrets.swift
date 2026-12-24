import Foundation
import simd

/// What one bomber gunner is doing.
struct GunnerState: Sendable {
    var roundsLeft: Int
    var target: CombatantID?
    var error = SIMD2<Double>.zero   // rad, how far off the aim is at the moment
    var triggerTime = 0.0            // s left in this burst, or below 0 in the pause after it
    var waiting = 0.0                // fraction of the next round
}

extension Battle {
    private static let gunnerRange = 650.0   // m
    private static let lookEvery = 12        // steps

    /// Bomber crews look after themselves: each gunner picks a near enemy inside the arc of the gun.
    mutating func fireTurrets(of id: CombatantID, step: Int, dt: Double) {
        let turrets = combatants[id].flight.spec.turrets
        for index in turrets.indices where combatants[id].gunners[index].roundsLeft > 0 {
            let turret = turrets[index]
            if (step + id * 5 + index * 3) % Self.lookEvery == 0 {
                combatants[id].gunners[index].target = chooseTarget(for: turret, number: index, on: id)
                let drift = random.nextNormalPair()
                // The aim wanders toward a new error instead of jumping to it.
                let wander = SIMD2(drift.0, drift.1) * (turret.aimError / 1_000 * trackingTrouble(of: id, at: combatants[id].gunners[index].target))
                combatants[id].gunners[index].error = 0.7 * combatants[id].gunners[index].error + 0.71 * wander
            }
            guard let target = combatants[id].gunners[index].target else {
                combatants[id].gunners[index].triggerTime = 0
                continue
            }
            combatants[id].gunners[index].triggerTime -= dt
            if combatants[id].gunners[index].triggerTime < -1.2 {
                combatants[id].gunners[index].triggerTime = 0.6 + 0.8 * random.nextFraction()
            }
            guard combatants[id].gunners[index].triggerTime > 0 else { continue }

            let gun = turret.gun
            let ready = combatants[id].gunners[index].waiting + Double(gun.count) * gun.roundsPerMinute / 60 * dt
            combatants[id].gunners[index].waiting = ready - ready.rounded(.down)
            for _ in 0..<Int(ready) {
                shoot(turret, from: id, index: index, at: target)
            }
        }
    }

    /// How much worse a gunner aims at something that crosses quickly than at something that sits behind the bomber.
    private func trackingTrouble(of id: CombatantID, at target: CombatantID?) -> Double {
        guard let target else { return 1 }
        let line = combatants[target].position - combatants[id].position
        let drift = combatants[target].velocity - combatants[id].velocity
        let distance = max(simd_length(line), 50)
        let turning = simd_length(simd_cross(line, drift)) / (distance * distance)   // rad/s
        let closing = -simd_dot(line, drift) / distance
        return 1.3 + 5 * min(turning, 0.6) + min(max(closing, 0) / 150, 2)
    }

    /// The nearest enemy in the arc, but with a taste of its own for each gunner,
    /// so that a whole formation does not fire at the same aircraft.
    private func chooseTarget(for turret: TurretSpec, number: Int, on id: CombatantID) -> CombatantID? {
        let craft = combatants[id]
        let place = craft.position + craft.attitude.act(turret.place)
        let facing = craft.attitude.act(turret.facing)
        let arc = cos(turret.halfAngle.radians)
        var best: (id: CombatantID, cost: Double)?
        for other in combatants where other.side != craft.side && other.status == .flying {
            let line = other.position - place
            let distance = simd_length(line)
            let taste = 1 + Double((id * 7 + number * 3 + other.id * 5) % 8) / 4
            guard distance < Self.gunnerRange, distance > 1, simd_dot(line, facing) > arc * distance,
                  distance * taste < best?.cost ?? .infinity else { continue }
            best = (other.id, distance * taste)
        }
        return best?.id
    }

    private mutating func shoot(_ turret: TurretSpec, from id: CombatantID, index: Int, at target: CombatantID) {
        let craft = combatants[id]
        let gun = turret.gun
        let muzzle = craft.position + craft.attitude.act(turret.place)
        // Where the target will be when the shell gets there, seen from the moving bomber.
        let line = combatants[target].position - muzzle
        let drift = combatants[target].velocity - craft.velocity
        let time = simd_length(line) / (gun.muzzleVelocity * 0.92)
        let aim = simd_normalize(line + drift * time + Vec3(0, standardGravity * time * time / 2, 0))
        let right = simd_normalize(simd_cross(aim, abs(aim.y) < 0.9 ? Vec3(0, 1, 0) : Vec3(1, 0, 0)))
        let up = simd_cross(right, aim)
        let scatter = random.nextNormalPair()
        let error = combatants[id].gunners[index].error + SIMD2(scatter.0, scatter.1) * 0.003
        let direction = simd_normalize(aim + right * error.x + up * error.y)

        let number = combatants[id].gunners[index].roundsLeft
        shells.append(Shell(
            position: muzzle, velocity: craft.velocity + direction * gun.muzzleVelocity,
            caliber: gun.caliber, mass: gun.projectileMass, shooter: id, isTracer: number % 5 == 0,
            explosiveMass: gun.resolvedExplosiveMass
        ))
        combatants[id].gunners[index].roundsLeft -= 1
    }
}
