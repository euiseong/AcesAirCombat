import Foundation
import simd

public extension GunMount {
    /// When the data does not say, jets have their guns in the nose, and so do propeller aircraft with
    /// one or two of a kind. Bigger batteries go in the wings.
    func resolvedPlacement(on spec: AircraftSpec) -> GunPlacement {
        if let placement { return placement }
        if case .jet = spec.engine { return .nose }
        return count <= 2 ? .nose : .wing
    }

    /// Below 20 mm a round is solid or merely incendiary. A cannon shell is about 8 % filler.
    var resolvedExplosiveMass: Double {
        explosiveMass ?? (caliber >= 20 ? 0.08 * projectileMass : 0)
    }

    /// Where a barrel ends, in the body frame. Barrels are numbered alternately left and right, working outward.
    func muzzle(_ barrel: Int, on spec: AircraftSpec) -> Vec3 {
        let side = barrel % 2 == 0 ? -1.0 : 1.0
        let pair = Double(barrel / 2)
        let halfSpan = spec.aero.span / 2
        let chord = spec.aero.wingArea / spec.aero.span
        let fuselageSide = 0.05 * spec.length
        // A lone gun, or the odd one out, sits on the centre line.
        let isCentred = barrel == count - 1 && count % 2 == 1
        switch resolvedPlacement(on: spec) {
        case .nose:
            let x = isCentred ? 0 : side * min(0.2 + 0.15 * pair, fuselageSide)
            return Vec3(x, -0.1, -spec.noseStation)
        case .wingRoot:
            return Vec3(side * (fuselageSide + 0.3 + 0.2 * pair), -0.1, -chord / 4)
        case .wing:
            return Vec3(side * halfSpan * min(0.34 + 0.045 * pair, 0.8), -0.1, -chord / 4)
        }
    }

    /// Unit vector along a barrel, in the body frame. All barrels cross the line of sight at the
    /// convergence range, and point up a little so that shells have fallen onto it by then.
    func bore(_ barrel: Int, on spec: AircraftSpec) -> Vec3 {
        let flightTime = convergence / muzzleVelocity
        let drop = standardGravity * flightTime * flightTime / 2
        return simd_normalize(Vec3(0, drop, -convergence) - muzzle(barrel, on: spec))
    }
}

/// How shells fly. Public so that gunsights and pilots can use the same figures.
public enum Ballistics {
    /// Shells are forgotten after this long: they have lost most of their speed.
    public static let shellLife = 4.0   // s

    /// Drag coefficient of a typical shell, on its frontal area.
    static let dragByMach = Curve([(0.8, 0.16), (1.0, 0.33), (1.2, 0.38), (2.0, 0.34), (3.0, 0.27)])

    /// Density and speed of sound every 100 m, because asking the atmosphere itself costs a `pow` per shell.
    private static let airByAltitude: [SIMD2<Double>] = (0...200).map {
        let air = Atmosphere.at(altitude: Double($0) * 100)
        return SIMD2(air.density, air.speedOfSound)
    }

    public static func acceleration(velocity: Vec3, caliber: Double, mass: Double, altitude: Double) -> Vec3 {
        let slot = (altitude / 100).clamped(0, 199.999)
        let below = Int(slot)
        let air = airByAltitude[below] + (airByAltitude[below + 1] - airByAltitude[below]) * (slot - Double(below))
        let speed = simd_length(velocity)
        let diameter = caliber / 1_000
        let area = Double.pi / 4 * diameter * diameter
        let drag = 0.5 * air.x * speed * dragByMach(speed / air.y) * area / mass
        return -velocity * drag - Vec3(0, standardGravity, 0)
    }
}

extension Battle {
    // MARK: Firing

    mutating func fireGuns(of id: CombatantID, trigger: Bool, dt: Double) {
        let isEndless = hasArcadeHelp(id)
        for index in combatants[id].gunHeat.indices {
            let mount = combatants[id].flight.spec.guns[index]
            let roundsPerStep = Double(mount.count) * mount.roundsPerMinute / 60 * dt
            let waiting = combatants[id].gunHeat[index]
            let ready = waiting + roundsPerStep + 1e-9   // so that a sum of thirds still reaches a whole round
            let fired = trigger ? min(Int(ready), isEndless ? .max : combatants[id].roundsLeft[index]) : 0
            // At rest, or empty, at most one round waits in the chamber.
            combatants[id].gunHeat[index] = min(ready - Double(fired), 1)
            guard fired > 0 else { continue }

            for round in 1...fired {
                // The moment within this step when the round goes off.
                let moment = ((Double(round) - waiting) / roundsPerStep).clamped(0, 1) * dt
                // The number goes on changing even where the rounds do not: it picks the barrel and the tracers.
                let number = isEndless ? combatants[id].roundsFired[index] : combatants[id].roundsLeft[index]
                fireRound(from: id, mount: mount, number: number, moment: moment, dt: dt)
                combatants[id].roundsFired[index] += 1
                if !isEndless { combatants[id].roundsLeft[index] -= 1 }
            }
            events.append(.gunFired(shooter: id, mount: index))
        }
    }

    private mutating func fireRound(from id: CombatantID, mount: GunMount, number: Int, moment: Double, dt: Double) {
        let spec = combatants[id].flight.spec
        let state = combatants[id].flight.state
        let barrel = number % mount.count
        let scatter = random.nextNormalPair()
        let spread = Vec3(scatter.0, scatter.1, 0) * (mount.dispersion / 1_000)
        let direction = simd_normalize(mount.bore(barrel, on: spec) + spread)
        let muzzle = state.position - state.velocity * (dt - moment) + state.attitude.act(mount.muzzle(barrel, on: spec))
        shells.append(Shell(
            position: muzzle,
            velocity: state.velocity + state.attitude.act(direction * mount.muzzleVelocity),
            // Not fired until `moment`, so it flies for only the rest of this step.
            age: -moment,
            caliber: mount.caliber, mass: mount.projectileMass, shooter: id,
            isTracer: number % 5 == 0,
            explosiveMass: mount.resolvedExplosiveMass
        ))
    }

    // MARK: Flight and hits

    private struct ShellHit {
        let shell: Shell            // as it was on arrival
        let body: Int               // into the list of bodies
        let part: Airframe.Part
        let point: Vec3             // body frame
        let place: Vec3             // world frame
    }

    mutating func moveShells(past bodies: [HitBody], dt: Double) {
        guard !shells.isEmpty else { return }
        // Taken out of the battle meanwhile, so that they can be changed in place.
        var flying: [Shell] = []
        swap(&flying, &shells)
        // Nearly every shell is nowhere near any aircraft. Finding that out needs only these, kept apart
        // from the much larger `HitBody`.
        let places = bodies.map(\.position)
        let help = isArcade ? player.map { (shooter: $0, side: combatants[$0].side) } : nil
        let widest = (bodies.map { $0.airframe.radius + $0.speed * dt }.max() ?? 0) + (help == nil ? 0 : 2 * Arcade.margin)
        var hits: [ShellHit] = []
        var kept = 0

        for index in flying.indices {
            var shell = flying[index]
            let flightTime = min(dt, shell.age + dt)
            let start = shell.position
            let launchVelocity = shell.velocity
            let acceleration = Ballistics.acceleration(
                velocity: launchVelocity, caliber: shell.caliber, mass: shell.mass, altitude: start.y)
            shell.velocity += acceleration * flightTime
            shell.position += (launchVelocity + shell.velocity) * (flightTime / 2)
            shell.age += dt

            let reach = widest + simd_distance(shell.position, start)
            if Self.isAnyone(among: places, within: reach, of: shell.position),
               let hit = Self.firstHit(by: shell, from: start, flightTime: flightTime, among: bodies, help: help) {
                hits.append(hit)
                continue
            }
            if shell.age >= shell.groundCheckAge, let ground = groundHit(&shell, from: start) {
                events.append(.shellHitGround(position: ground))
                continue
            }
            if shell.age > Ballistics.shellLife { continue }
            flying[kept] = shell
            kept += 1
        }

        flying.removeLast(flying.count - kept)
        swap(&flying, &shells)
        for hit in hits { land(hit, on: bodies[hit.body]) }
    }

    private static func isAnyone(among places: [Vec3], within reach: Double, of point: Vec3) -> Bool {
        let limit = reach * reach
        var nearest = Double.infinity
        for place in places { nearest = min(nearest, simd_distance_squared(place, point)) }
        return nearest < limit
    }

    /// Follows the shell's path through each aircraft's own frame, so neither its speed nor the
    /// aircraft's can carry it through between two steps.
    /// `help` names the one whose shells hit the other side when they only come close.
    private static func firstHit(
        by shell: Shell, from start: Vec3, flightTime: Double, among bodies: [HitBody], help: (shooter: CombatantID, side: Side)?
    ) -> ShellHit? {
        var best: ShellHit?
        var fraction = Double.infinity
        for (index, body) in bodies.enumerated() where body.id != shell.shooter {
            let from = body.toBody.act(start - (body.position - body.velocity * flightTime))
            let to = body.toBody.act(shell.position - body.position)
            guard let struck = body.airframe.firstHit(from: from, to: to) else {
                guard let help, help.shooter == shell.shooter, help.side != body.side,
                      let near = body.airframe.nearMiss(from: from, to: to, margin: Arcade.margin), near.fraction < fraction else { continue }
                fraction = near.fraction
                best = ShellHit(
                    shell: shell, body: index, part: near.part, point: near.point,
                    place: body.position - body.velocity * (flightTime * (1 - fraction)) + body.toBody.inverse.act(near.point))
                continue
            }
            guard struck.fraction < fraction else { continue }
            fraction = struck.fraction
            best = ShellHit(
                shell: shell, body: index, part: struck.part,
                point: from + (to - from) * fraction,
                place: start + (shell.position - start) * fraction)
        }
        return best
    }

    /// Where the shell entered the ground, or nil. Asking the terrain is slow, so a shell that is
    /// high up notes the earliest age at which it could possibly get there.
    private func groundHit(_ shell: inout Shell, from start: Vec3) -> Vec3? {
        let clearance = shell.position.y - terrain.height(x: shell.position.x, z: shell.position.z)
        if clearance > 0 {
            let velocity = shell.velocity
            // Slopes of up to 56 degrees rising toward it, and a little for gravity.
            let approach = max(0, -velocity.y) + 1.5 * (velocity.x * velocity.x + velocity.z * velocity.z).squareRoot() + 20
            shell.groundCheckAge = shell.age + clearance / approach
            return nil
        }
        let before = max(0, start.y - terrain.height(x: start.x, z: start.z))
        return start + (shell.position - start) * (before / (before - clearance + 1e-9))
    }

    private mutating func land(_ hit: ShellHit, on body: HitBody) {
        // Another shell may have finished it off a moment ago.
        guard combatants[body.id].status != .destroyed else { return }
        let shell = hit.shell
        let relative = shell.velocity - body.velocity
        let speed = simd_length(relative)
        events.append(.shellHit(target: body.id, shooter: shell.shooter, position: hit.place, caliber: shell.caliber))
        apply(Strike(
            part: hit.part, point: hit.point,
            direction: body.toBody.act(relative / max(speed, 1)),
            kineticEnergy: 0.5 * shell.mass * speed * speed,
            explosiveEnergy: shell.explosiveMass * Battle.explosiveEnergy
        ), to: body.id, by: shell.shooter)
    }

    static let explosiveEnergy = 4_500_000.0   // J/kg, typical military filler
}
