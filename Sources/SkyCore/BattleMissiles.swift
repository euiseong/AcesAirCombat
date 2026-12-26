import Foundation
import simd

private enum MissileTuning {
    static let launchInterval = 1.0          // s, so that a held button does not empty the rails
    static let clearLauncher = 0.4           // s of straight flight before it may steer
    static let navigationConstant = 4.0
    static let steeringLag = 0.2             // s
    static let fullSteeringPressure = 70_000.0   // Pa, about Mach 1 at sea level; less gives less lift
    static let blastPerKilogram = 500_000.0  // J that reach an aircraft touching the warhead
    static let fragments = 10
    static let life = 40.0                   // s
}

extension Battle {
    // MARK: Launch

    /// A missile can always be fired. If the shot is a bad one it leaves without a target, or misses.
    mutating func launchMissile(from id: CombatantID, index: Int, at target: CombatantID?) {
        guard combatants[id].launchDelay <= 0,
              combatants[id].missilesLeft.indices.contains(index), combatants[id].missilesLeft[index] > 0 else { return }
        let target = target.flatMap { combatants.indices.contains($0) ? $0 : nil }
        let shot = missileShot(by: id, index: index, at: target)
        let spec = combatants[id].flight.spec.missiles[index].missile

        // Out of range or too close, the seeker still sees its target. Anything else and it never does.
        let locks: Bool
        switch shot.refusal {
        case nil, .tooClose?: locks = true
        case .tooFar?: locks = shot.range < 2 * shot.maxRange
        default: locks = false
        }

        var fault: MissileFault?
        if random.nextFraction() >= spec.reliability {
            let faults: [MissileFault] = [.motor, .seeker, .fuze]
            fault = faults[min(Int(random.nextFraction() * 3), 2)]
        }

        let state = combatants[id].flight.state
        let isEndless = hasArcadeHelp(id)
        let side = (isEndless ? combatants[id].missilesFired : combatants[id].missilesLeft[index]) % 2 == 0 ? -1.0 : 1.0
        let rail = Vec3(side * 0.2 * combatants[id].flight.spec.aero.span, -0.8, 0)
        missiles.append(Missile(
            position: state.position + state.attitude.act(rail), velocity: state.velocity,
            spec: spec, shooter: id, target: locks && fault != .seeker ? target : nil, fault: fault,
            launchSpeed: simd_length(state.velocity)))
        combatants[id].missilesFired += 1
        combatants[id].launchDelay = MissileTuning.launchInterval
        if !isEndless {
            combatants[id].missilesLeft[index] -= 1
            combatants[id].flight.storesMass = max(0, combatants[id].flight.storesMass - spec.launchMass)
            combatants[id].flight.storesDragArea = max(0, combatants[id].flight.storesDragArea - spec.dragArea)
        }
        events.append(.missileLaunched(shooter: id, target: target))
    }

    // MARK: Flight

    mutating func moveMissiles(past bodies: [HitBody], dt: Double) {
        guard !missiles.isEmpty else { return }
        let flying = missiles
        missiles.removeAll(keepingCapacity: true)
        for var missile in flying {
            let start = missile.position
            guide(&missile, dt: dt)
            fly(&missile, dt: dt)

            if let burst = burstPoint(of: missile, from: start, among: bodies, dt: dt) {
                explode(missile, at: burst, among: bodies, dt: dt)
                continue
            }
            let place = missile.position
            let isSpent = missile.age > MissileTuning.life
                || (missile.age > missile.spec.motorBurnTime + 1 && simd_length(missile.velocity) < 150)
            if isSpent || place.y <= terrain.height(x: place.x, z: place.z) {
                events.append(.missileExploded(position: place))
                continue
            }
            missiles.append(missile)
        }
    }

    private func fly(_ missile: inout Missile, dt: Double) {
        let spec = missile.spec
        let speed = max(simd_length(missile.velocity), 1)
        let heading = missile.velocity / speed
        let pressure = 0.5 * Atmosphere.at(altitude: missile.position.y).density * speed * speed
        let burnt = (missile.age / spec.motorBurnTime).clamped(0, 1)
        let hasMotor = missile.fault != .motor
        let mass = hasMotor ? lerp(spec.launchMass, spec.burnoutMass, burnt) : spec.launchMass
        let thrust = hasMotor && burnt < 1 ? spec.motorThrust : 0

        // Turning costs speed: at full deflection the drag is two and a half times as large.
        let effort = simd_length(missile.steering) / (spec.maxG * standardGravity)
        let drag = pressure * spec.dragArea * (1 + 1.5 * effort * effort)
        let acceleration = heading * ((thrust - drag) / mass) + missile.steering - Vec3(0, standardGravity, 0)

        let before = missile.velocity
        missile.velocity += acceleration * dt
        missile.position += (before + missile.velocity) * (dt / 2)
        missile.age += dt
        missile.lead += max(0, speed - missile.launchSpeed) * dt
    }

    // MARK: Guidance

    private mutating func guide(_ missile: inout Missile, dt: Double) {
        let speed = max(simd_length(missile.velocity), 1)
        let heading = missile.velocity / speed
        var wanted = Vec3.zero

        if let target = missile.target {
            let toTarget = combatants[target].position + missile.trackingError - missile.position
            let range = max(simd_length(toTarget), 1)
            let sight = toTarget / range
            let relative = combatants[target].velocity - missile.velocity
            let sightRate = simd_cross(toTarget, relative) / (range * range)

            if let lure = distraction(of: missile, by: sight, target: target, dt: dt) {
                missile.lure = lure
                missile.target = nil
            } else if !holds(missile, target: target, sight: sight, sightRate: sightRate, heading: heading) {
                missile.target = nil
            } else {
                // Proportional navigation: turn so that the line of sight stops rotating.
                let closing = max(-simd_dot(relative, sight), 0.3 * speed)
                wanted = MissileTuning.navigationConstant * closing * simd_cross(sightRate, sight)
            }
        }
        if let lure = missile.lure { wanted = 2 * speed * lure }
        if missile.age < MissileTuning.clearLauncher { wanted = .zero }

        // Fins push sideways only, and need airflow to push against.
        wanted -= heading * simd_dot(wanted, heading)
        let pressure = 0.5 * Atmosphere.at(altitude: missile.position.y).density * speed * speed
        let limit = missile.spec.maxG * standardGravity * min(1, pressure / MissileTuning.fullSteeringPressure)
        let size = simd_length(wanted)
        if size > limit { wanted *= limit / size }
        missile.steering += (wanted - missile.steering) * min(1, dt / MissileTuning.steeringLag)
    }

    /// Whether the seeker can still follow its target.
    private func holds(_ missile: Missile, target: CombatantID, sight: Vec3, sightRate: Vec3, heading: Vec3) -> Bool {
        let spec = missile.spec
        guard combatants[target].status != .destroyed,
              Seeker.degrees(between: sight, heading) <= spec.gimbalLimit,
              simd_length(sightRate).degrees <= spec.trackingRate else { return false }
        switch spec.guidance {
        case .infrared:
            return !spec.rearAspectOnly
                || Seeker.aspect(of: combatants[target], from: missile.position) <= Seeker.rearAspectToHold
        case .semiActiveRadar:
            let launcher = combatants[missile.shooter]
            return launcher.status == .flying && Seeker.degrees(
                between: launcher.attitude.act(BodyAxis.forward), combatants[target].position - launcher.position
            ) <= Seeker.illuminatorHalfAngle
        case .command:
            return !Seeker.isBelowRadar(combatants[target], terrain: terrain)
        }
    }

    /// The sun and the ground pull a seeker away at random, the more surely the longer they are in view.
    private mutating func distraction(of missile: Missile, by sight: Vec3, target: CombatantID, dt: Double) -> Vec3? {
        let guidance = missile.spec.guidance
        if guidance == .infrared, Seeker.isNearSun(sight, sun: sunDirection), random.nextFraction() < 4 * dt {
            return sunDirection
        }
        if Seeker.isLostInGround(combatants[target], sight: sight, guidance: guidance, terrain: terrain),
           random.nextFraction() < 1.5 * dt {
            return simd_normalize(sight - Vec3(0, 0.3, 0))
        }
        return nil
    }

    // MARK: Fuze and warhead

    private struct Burst {
        let position: Vec3      // world
        let moment: Double      // 0 start ... 1 end of the step
        let directHit: CombatantID?
        let armed: Bool
    }

    /// The fuze fires at the closest point of the pass, or on contact. It arms once the missile is well clear.
    private func burstPoint(of missile: Missile, from start: Vec3, among bodies: [HitBody], dt: Double) -> Burst? {
        let isArmed = missile.lead > 0.5 * missile.spec.minRange && missile.fault != .fuze
        var best: Burst?
        for body in bodies where body.id != missile.shooter {
            let from = start - (body.position - body.velocity * dt)
            let to = missile.position - body.position
            let path = to - from
            let reach = body.airframe.radius + missile.spec.fuzeRadius + simd_length(path)
            guard simd_length_squared(to) < reach * reach else { continue }

            let localFrom = body.toBody.act(from)
            let localTo = body.toBody.act(to)
            if let hit = body.airframe.firstHit(from: localFrom, to: localTo) {
                if hit.fraction < best?.moment ?? .infinity {
                    best = Burst(position: start + (missile.position - start) * hit.fraction, moment: hit.fraction,
                                 directHit: body.id, armed: isArmed)
                }
                continue
            }
            // Beyond 1 it is still getting nearer, so wait. Below 0 it is going away already: it turned aside
            // just between two steps, or has only now armed. Then this is as near as it will get.
            let closest = max(0, -simd_dot(from, path) / max(simd_length_squared(path), 1e-9))
            guard isArmed, closest < 1, closest < best?.moment ?? .infinity,
                  body.airframe.distance(to: localFrom + (localTo - localFrom) * closest) <= missile.spec.fuzeRadius else { continue }
            best = Burst(position: start + (missile.position - start) * closest, moment: closest, directHit: nil, armed: true)
        }
        return best
    }

    private mutating func explode(_ missile: Missile, at burst: Burst, among bodies: [HitBody], dt: Double) {
        if !burst.armed {
            // It strikes without going off, and breaks up like a very heavy solid shot.
            if let id = burst.directHit, let body = bodies.first(where: { $0.id == id }) {
                scatterFragments(energy: 100_000, count: 1, over: body, by: missile.shooter)
            }
            return
        }
        events.append(.missileExploded(position: burst.position))
        let falloff = (missile.spec.fuzeRadius / 3).clamped(0.5, 6)
        for body in bodies {
            // Both have moved on since the burst, by the same part of a step.
            let place = body.toBody.act(burst.position - body.position + body.velocity * ((1 - burst.moment) * dt))
            let distance = body.airframe.distance(to: place)
            guard distance <= 1.5 * missile.spec.fuzeRadius else { continue }
            let share = 1 / (1 + (distance / falloff) * (distance / falloff))
            scatterFragments(energy: missile.spec.warheadMass * MissileTuning.blastPerKilogram * share,
                             count: MissileTuning.fragments, over: body, by: missile.shooter)
        }
    }

    /// Spreads a blast over random places on the airframe.
    mutating func scatterFragments(energy: Double, count: Int, over body: HitBody, by shooter: CombatantID) {
        for _ in 0..<count where combatants[body.id].status != .destroyed {
            let chance = random.nextFraction()
            let part: Airframe.Part = chance < 0.45 ? .fuselage : chance < 0.85 ? .wing : chance < 0.95 ? .tailplane : .fin
            let place = Vec3(random.nextFraction(), random.nextFraction(), random.nextFraction())
            apply(Strike(part: part, point: body.airframe.box(part).point(place), direction: .zero,
                         kineticEnergy: energy / Double(count), explosiveEnergy: 0), to: body.id, by: shooter)
        }
    }
}
