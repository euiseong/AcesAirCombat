import Foundation
import simd
import SkyCore

/// Smoke, fire and explosions. Only for the eye: nothing here feeds back into the battle.
struct Effects {
    private struct Particle {
        var position: Vec3
        var velocity: Vec3
        var life: Double
        var age = 0.0
        var radius: ClosedRange<Double>
        var color: SIMD4<Float>
        var glow: Float = 0
        var drag = 0.0
        var ground = -Double.infinity   // height of what the puff lies on, so that it never sinks in
        var seed: Float
    }

    enum Trail: Hashable {
        case fire(Int), smoke(Int), vapor(Int), exhaust(Int), contrail(Int), scrape(Int), leftWheel(Int), rightWheel(Int)
    }

    private static let limit = 5_500
    private static let sight = 14_000.0     // m, farther trails are not worth their puffs

    private var particles: [Particle] = []
    private var lastPuff: [Trail: Vec3] = [:]
    private var random = SeededRandom(seed: 11)

    // MARK: Things that happen

    /// `cockpit` is the aircraft the camera sits in, whose own muzzle flashes would only fog the view.
    mutating func note(_ events: [BattleEvent], in battle: Battle, watcher: Vec3, cockpit: CombatantID?) {
        for event in events {
            switch event {
            case .shellHit(target: let target, shooter: _, position: let place, caliber: let caliber):
                let velocity = battle.combatants[target].velocity
                let size = caliber / 20
                add(place, velocity: velocity, life: 0.12, radius: 0.5 * size...1.6 * size, color: SIMD4(1, 0.72, 0.35, 1), glow: 1)
                add(place, velocity: velocity * 0.7, life: 1.1, radius: 0.4 * size...2.6 * size, color: SIMD4(0.10, 0.10, 0.10, 0.5), drag: 1.5)
            case .shellHitGround(position: let place):
                guard simd_distance(place, watcher) < 4_000 else { continue }
                let isWater = battle.terrain.surface(x: place.x, z: place.z) == .water
                add(place, velocity: Vec3(0, 7, 0), life: 0.9, radius: 0.5...2.6,
                    color: isWater ? SIMD4(0.80, 0.86, 0.90, 0.7) : SIMD4(0.30, 0.25, 0.18, 0.6), drag: 1.5)
            case .missileExploded(position: let place):
                explosion(at: place, velocity: .zero, size: 0.55)
            case .flakBurst(position: let place):
                add(place, velocity: .zero, life: 0.14, radius: 3...9, color: SIMD4(1, 0.6, 0.25, 1), glow: 1)
                for _ in 0..<4 {
                    add(place + scatter(3), velocity: scatter(3), life: 9, radius: 4...13, color: SIMD4(0.035, 0.032, 0.035, 0.75), drag: 0.8)
                }
            case .destroyed(let id, by: _):
                let craft = battle.combatants[id]
                explosion(at: craft.position, velocity: craft.velocity * 0.5, size: min(craft.spec.length / 10, 3))
            case .groundImpact(let id, position: let place):
                impact(at: place, size: min(battle.combatants[id].spec.length / 10, 3),
                       onWater: battle.terrain.surface(x: place.x, z: place.z) == .water)
            case .gunFired(shooter: let id, mount: let mount):
                let craft = battle.combatants[id]
                guard id != cockpit, craft.spec.guns.indices.contains(mount), simd_distance(craft.position, watcher) < 1_500 else { continue }
                let gun = craft.spec.guns[mount]
                for barrel in 0..<min(gun.count, 8) where between(0, 1) < 0.4 {
                    let size = gun.caliber / 20
                    add(craft.position + craft.attitude.act(gun.muzzle(barrel, on: craft.spec) + Vec3(0, 0, -0.5)), velocity: craft.velocity,
                        life: 0.03, radius: 0.22 * size...0.5 * size, color: SIMD4(1, 0.78, 0.40, 0.9), glow: 1)
                }
            case .touchedDown(let id, let touch): touchDown(battle.combatants[id], touch)
            case .missileLaunched, .crewEjected, .gearCollapsed, .dragChute: break
            }
        }
    }

    private mutating func explosion(at place: Vec3, velocity: Vec3, size: Double) {
        for _ in 0..<14 {
            add(place + scatter(3 * size), velocity: velocity + scatter(16 * size), life: between(0.5, 1.1), radius: 2 * size...8 * size,
                color: SIMD4(1, 0.45, 0.10, 0.9), glow: 1, drag: 1.4)
        }
        for _ in 0..<16 {
            add(place + scatter(4 * size), velocity: velocity * 0.6 + scatter(9 * size) + Vec3(0, 2, 0), life: between(4, 8), radius: 3 * size...16 * size,
                color: SIMD4(0.05, 0.045, 0.04, 0.7), drag: 0.9)
        }
        // Burning pieces that fall away.
        for _ in 0..<7 {
            add(place, velocity: velocity + scatter(45), life: between(1.2, 2.6), radius: 0.4...0.7,
                color: SIMD4(1, 0.5, 0.15, 1), glow: 1)
        }
    }

    private mutating func impact(at place: Vec3, size: Double, onWater: Bool) {
        if onWater {
            for _ in 0..<26 {
                add(place + scatter(4 * size) * Vec3(1, 0, 1), velocity: Vec3(between(-8, 8), between(18, 42), between(-8, 8)) * size.squareRoot(),
                    life: between(1.6, 3), radius: 2 * size...9 * size, color: SIMD4(0.82, 0.88, 0.92, 0.75), drag: 0.9)
            }
            return
        }
        explosion(at: place, velocity: Vec3(0, 10, 0), size: 1.5 * size)
        for step in 0..<30 {
            add(place + scatter(5 * size), velocity: Vec3(between(-3, 3), between(5, 13), between(-3, 3)), life: between(12, 30),
                radius: 4 * size...(14 + Double(step % 5) * 3) * size, color: SIMD4(0.04, 0.035, 0.03, 0.7), drag: 0.25)
        }
    }

    // MARK: Things that go on

    mutating func advance(_ battle: Battle, watcher: Vec3, dt: Double) {
        for index in particles.indices {
            particles[index].age += dt
            particles[index].velocity *= exp(-particles[index].drag * dt)
            particles[index].position += particles[index].velocity * dt
        }
        particles.removeAll { $0.age >= $0.life }
        for craft in battle.combatants where craft.status != .destroyed && simd_distance(craft.position, watcher) < Self.sight {
            trail(behind: craft, watcher: watcher)
            roll(craft)
        }
        for missile in battle.missiles { trail(behind: missile) }
        if lastPuff.count > 400 { lastPuff.removeAll() }
        if particles.count > Self.limit { particles.removeFirst(particles.count - Self.limit) }
    }

    private mutating func trail(behind craft: Combatant, watcher: Vec3) {
        let tail = craft.position - craft.attitude.act(BodyAxis.forward) * (0.3 * craft.spec.length)
        let damage = craft.damage
        let size = (craft.spec.length / 10).squareRoot()
        let ground = craft.flight.undercarriage?.ground?.place.y ?? -.infinity
        if damage.onFire {
            lay(.fire(craft.id), to: tail, every: 5) { effects, place in
                effects.add(place + effects.scatter(0.4), velocity: craft.velocity * 0.35, life: 0.35, radius: 1.0 * size...2.4 * size,
                            color: SIMD4(1, 0.42, 0.08, 0.9), glow: 1, drag: 2)
                effects.add(place + effects.scatter(0.6), velocity: craft.velocity * 0.05 + Vec3(0, 1.5, 0), life: effects.between(4, 7),
                            radius: 1.4 * size...8 * size, color: SIMD4(0.025, 0.025, 0.028, 0.75), ground: ground)
            }
        } else if damage.engine < 0.6 || damage.structure < 0.35 {
            let weight = Float(0.25 + 0.5 * (1 - min(damage.engine, damage.structure)))
            lay(.smoke(craft.id), to: tail, every: 5) { effects, place in
                effects.add(place, velocity: craft.velocity * 0.04, life: 3.5, radius: 1.8 * size...6 * size, color: SIMD4(0.10, 0.10, 0.105, weight * 0.8),
                            ground: ground)
            }
        }
        if damage.fuelLeak > 0.25, craft.flight.state.fuel > 0 {
            lay(.vapor(craft.id), to: tail, every: 12) { effects, place in
                effects.add(place, velocity: .zero, life: 1.8, radius: 0.5...2.4, color: SIMD4(0.85, 0.88, 0.90, 0.35))
            }
        }
        let state = craft.flight.state
        // The J79 smoked at full dry power, and that gave Phantoms away.
        if craft.spec.id == "f4e" || craft.spec.id == "b52d", state.power > 0.7, state.boost < 0.3 {
            lay(.exhaust(craft.id), to: tail, every: 16) { effects, place in
                effects.add(place, velocity: .zero, life: 3.5, radius: 0.8 * size...3 * size, color: SIMD4(0.09, 0.085, 0.08, 0.22))
            }
        }
        if craft.position.y > 7_600, simd_distance(craft.position, watcher) > 60 {
            lay(.contrail(craft.id), to: tail - craft.attitude.act(BodyAxis.forward) * 25, every: 9) { effects, place in
                effects.add(place, velocity: .zero, life: 10, radius: 5 * size...11 * size, color: SIMD4(0.92, 0.95, 1, 0.24))
            }
        }
    }

    private mutating func trail(behind missile: Missile) {
        guard missile.age < missile.spec.motorBurnTime else { return }
        let size = (missile.spec.launchMass / 90).squareRoot().clamped(0.8, 3.5)
        let tail = missile.position - simd_normalize(missile.velocity) * 2
        let reach = simd_length(missile.velocity) / 60
        for step in 0..<3 {
            let place = tail - simd_normalize(missile.velocity) * (reach * Double(step) / 3)
            add(place, velocity: scatter(0.6), life: between(3.5, 5), radius: 0.35 * size...2.4 * size, color: SIMD4(0.80, 0.80, 0.80, 0.55))
        }
        add(tail, velocity: missile.velocity, life: 0.03, radius: 0.7 * size...0.9 * size, color: SIMD4(1, 0.75, 0.4, 1), glow: 1)
    }

    /// Lays puffs along the way flown since the last one, evenly spaced whatever the frame rate.
    mutating func lay(_ trail: Trail, to place: Vec3, every gap: Double, _ puff: (inout Effects, Vec3) -> Void) {
        guard let last = lastPuff[trail], simd_distance(last, place) < 400 else {
            lastPuff[trail] = place
            return
        }
        let way = place - last
        let length = simd_length(way)
        guard length >= gap else { return }
        let count = Int(length / gap)
        for step in 1...count { puff(&self, last + way * (Double(step) * gap / length)) }
        lastPuff[trail] = last + way * (Double(count) * gap / length)
    }

    mutating func add(
        _ place: Vec3, velocity: Vec3, life: Double, radius: ClosedRange<Double>, color: SIMD4<Float>, glow: Float = 0, drag: Double = 0,
        ground: Double = -.infinity
    ) {
        particles.append(Particle(position: place, velocity: velocity, life: life, radius: radius, color: color, glow: glow, drag: drag,
                                  ground: ground, seed: Float(between(0, 1))))
    }

    mutating func between(_ low: Double, _ high: Double) -> Double { .random(in: low...high, using: &random) }
    mutating func scatter(_ size: Double) -> Vec3 { Vec3(between(-size, size), between(-size, size), between(-size, size)) }

    // MARK: Picture

    /// `darkness` is 0 by day and 1 at night, when only fire still shines.
    func puffs(darkness: Double) -> [Puff] {
        let daylight = Float(1 - 0.93 * darkness)
        return particles.map { particle in
            let t = particle.age / particle.life
            var color = particle.color
            color.w *= Float(pow(1 - t, 1.3))
            let light = particle.glow > 0 ? 1 : daylight
            color *= SIMD4(light, light, light, 1)
            let radius = lerp(particle.radius.lowerBound, particle.radius.upperBound, t.squareRoot())
            var position = particle.position
            position.y = max(position.y, particle.ground + 0.85 * radius)
            return Puff(
                position: position, radius: radius,
                color: color, glow: particle.glow * Float(1 - 0.5 * t), seed: particle.seed
            )
        }
    }
}
