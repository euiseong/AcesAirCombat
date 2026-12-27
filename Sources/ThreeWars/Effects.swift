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
        var kind = Puff.Kind.cloud
        var heat: Float = 0             // of gas that burns, see Puff
        var cooling = 1.0               // s until little more than a third of the heat is left
        var fall = 0.0                  // m/s^2, below zero for what rises
        var turning: Float = 0          // rad/s
    }

    enum Trail: Hashable {
        case fire(Int), smoke(Int), vapor(Int), exhaust(Int), contrail(Int), scrape(Int), leftWheel(Int), rightWheel(Int)
    }

    static let limit = 5_500
    private static let sight = 14_000.0     // m, farther trails are not worth their puffs

    private var particles: [Particle] = []
    private var lastPuff: [Trail: Vec3] = [:]
    var pieces: [Piece] = []        // see Blasts.swift
    var blasts: [Blast] = []
    var fires: [GroundFire] = []
    var count: Int { particles.count }
    private var random = SeededRandom(seed: 11)

    // MARK: Things that happen

    /// `cockpit` is the aircraft the camera sits in, whose own muzzle flashes would only fog the view.
    mutating func note(_ events: [BattleEvent], in battle: Battle, watcher: Vec3, cockpit: CombatantID?) {
        for event in events {
            switch event {
            case .shellHit(target: let target, shooter: _, position: let place, caliber: let caliber):
                let velocity = battle.combatants[target].velocity
                shellBurst(at: place, velocity: velocity, size: caliber / 20)
            case .shellHitGround(position: let place):
                guard simd_distance(place, watcher) < 4_000 else { continue }
                let isWater = battle.terrain.surface(x: place.x, z: place.z) == .water
                add(place, velocity: Vec3(0, 7, 0), life: 0.9, radius: 0.5...2.6,
                    color: isWater ? SIMD4(0.80, 0.86, 0.90, 0.7) : SIMD4(0.30, 0.25, 0.18, 0.6), drag: 1.5)
            case .missileExploded(position: let place):
                warhead(at: place, size: 0.55)
            case .flakBurst(position: let place):
                flak(at: place)
            case .destroyed(let id, by: _):
                let craft = battle.combatants[id]
                // One that has hit the ground is reported there as well, and leaves nothing in the air.
                let hasCrashed = events.contains { if case .groundImpact(id, _) = $0 { true } else { false } }
                if !hasCrashed { explosion(at: craft.position, velocity: craft.velocity * 0.6, size: min(craft.spec.length / 10, 3)) }
            case .groundImpact(let id, position: let place):
                impact(at: place, velocity: battle.combatants[id].velocity, size: min(battle.combatants[id].spec.length / 10, 3),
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

    // MARK: Things that go on

    mutating func advance(_ battle: Battle, watcher: Vec3, dt: Double) {
        for index in particles.indices {
            particles[index].age += dt
            particles[index].velocity *= exp(-particles[index].drag * dt)
            particles[index].velocity.y -= particles[index].fall * dt
            particles[index].position += particles[index].velocity * dt
        }
        particles.removeAll { $0.age >= $0.life }
        burn(battle, watcher: watcher, dt: dt)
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
                effects.add(place + effects.scatter(0.4), velocity: craft.velocity * 0.35, life: effects.between(0.25, 0.5), radius: 0.9 * size...2.6 * size,
                            color: SIMD4(0.05, 0.04, 0.035, 0.6), drag: 2, heat: 1.15, cooling: 0.35)
                // Still alight as it leaves the aircraft, and smoke a moment later.
                effects.add(place + effects.scatter(0.6), velocity: craft.velocity * 0.05 + Vec3(0, 1.5, 0), life: effects.between(4, 7),
                            radius: 1.4 * size...8 * size, color: SIMD4(0.025, 0.025, 0.028, 0.75), ground: ground,
                            heat: Float(effects.between(0.5, 1.0)), cooling: 0.16)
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
        ground: Double = -.infinity, kind: Puff.Kind = .cloud, heat: Float = 0, cooling: Double = 1, fall: Double = 0
    ) {
        particles.append(Particle(position: place, velocity: velocity, life: life, radius: radius, color: color, glow: glow, drag: drag,
                                  ground: ground, seed: Float(between(0, 1)), kind: kind, heat: heat, cooling: cooling, fall: fall,
                                  turning: Float(kind == .shard ? between(-14, 14) : kind == .cloud ? between(-0.4, 0.4) : 0)))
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
            // Metal stays what it is until it is gone.
            color.w *= particle.kind == .shard ? Float(min(1, (1 - t) * 5)) : Float(pow(1 - t, 1.3))
            let shines = particle.glow > 0 || particle.kind == .flash || particle.kind == .spark || particle.kind == .pool
            let light = shines ? 1 : daylight
            color *= SIMD4(light, light, light, 1)
            // Burning gas has nearly all its size at once, and only drifts apart after that.
            let growth = particle.heat > 0 ? 0.6 * (1 - exp(-particle.age / 0.13)) + 0.4 * t.squareRoot() : t.squareRoot()
            let radius = lerp(particle.radius.lowerBound, particle.radius.upperBound, growth)
            var position = particle.position
            if particle.kind == .cloud { position.y = max(position.y, particle.ground + 0.85 * radius) }
            return Puff(
                position: position, radius: radius,
                color: color, glow: particle.glow * Float(1 - 0.5 * t), seed: particle.seed, kind: particle.kind,
                heat: particle.heat > 0 ? particle.heat * Float(exp(-particle.age / particle.cooling)) : 0,
                spin: particle.seed * 6.283 + particle.turning * Float(particle.age),
                streak: particle.kind == .spark ? particle.velocity * 0.035 : .zero
            )
        }
    }
}
