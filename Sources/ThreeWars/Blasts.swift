import SkyCore
import simd

/// What goes up in fire, and what is left of it: blasts, pieces that fall burning, and wrecks that go on burning.
extension Effects {
    /// Part of an aircraft on its way down. It leaves a trail of its own.
    struct Piece {
        var position: Vec3
        var velocity: Vec3
        var life: Double
        var age = 0.0
        var size: Double            // m
        var burns: Double           // s
        var laid: Vec3              // where the latest puff of the trail is
    }

    /// A tank or ammunition that goes up a moment after the rest.
    struct Blast {
        var wait: Double
        var position: Vec3
        var velocity: Vec3
        var size: Double
    }

    struct GroundFire {
        var position: Vec3
        var size: Double
        var age = 0.0
        var flame = 0.0             // s until the next puff of each
        var smoke = 0.0
    }

    private static let soot = SIMD4<Float>(0.045, 0.040, 0.037, 0.85)
    private static let glare = SIMD4<Float>(1, 0.62, 0.25, 1)
    private static let metal = SIMD4<Float>(0.13, 0.13, 0.14, 1)
    /// How long the smoke of a wreck shows where it lies, s.
    static let burningTime = 70.0
    /// How fast burning gas is held up by the air, 1/s.
    private static let holdUp = 1.7

    private mutating func between(_ low: Double, _ high: Double, up: Bool) -> Vec3 {
        var way = scatter(1)
        while simd_length(way) > 1 || simd_length(way) < 0.1 { way = scatter(1) }
        way = simd_normalize(way)
        if up { way.y = abs(way.y) }
        return way * between(low, high)
    }

    private mutating func flash(at place: Vec3, velocity: Vec3 = .zero, size: Double) {
        add(place, velocity: velocity, life: 0.17, radius: 16 * size...30 * size, color: Self.glare, kind: .flash)
        add(place, velocity: velocity, life: 0.5, radius: 20 * size...34 * size, color: Self.glare * SIMD4(1, 0.8, 0.6, 0.55), kind: .flash)
    }

    private mutating func sparks(_ count: Int, at place: Vec3, velocity: Vec3, speed: Double, size: Double, life: Double, up: Bool = false) {
        for _ in 0..<count {
            add(place, velocity: velocity + between(0.25 * speed, speed, up: up), life: between(0.35 * life, life), radius: 0.05 * size...0.07 * size,
                color: SIMD4(1, Float(between(0.42, 0.75)), 0.16, 1), drag: 1.1, kind: .spark, fall: standardGravity)
        }
    }

    private mutating func shards(_ count: Int, at place: Vec3, velocity: Vec3, speed: Double, size: Double, up: Bool = false) {
        for _ in 0..<count {
            let reach = between(0.25, 0.9) * size
            add(place + scatter(size), velocity: velocity + between(0.2 * speed, speed, up: up), life: between(2.5, 5.5), radius: reach...reach * 1.01,
                color: Self.metal, drag: 0.35, kind: .shard, fall: standardGravity)
        }
    }

    /// Burning gas that turns to smoke. The hottest of it shines longest.
    private mutating func fireball(_ count: Int, at place: Vec3, velocity: Vec3, speed: Double, size: Double, life: ClosedRange<Double>, up: Bool = false) {
        for _ in 0..<count {
            add(place + scatter(1.6 * size), velocity: velocity + between(0.15 * speed, speed, up: up), life: between(life.lowerBound, life.upperBound),
                radius: 1.8 * size...between(8, 14) * size, color: Self.soot, drag: Self.holdUp, heat: Float(between(0.75, 1.35)),
                cooling: between(0.30, 0.85) * size.squareRoot(), fall: -1.6)
        }
    }

    // MARK: Kinds of blasts

    /// An aircraft that blows up in the air. The burning cloud goes on with it for a moment, and stays behind its pieces.
    mutating func explosion(at place: Vec3, velocity: Vec3, size: Double) {
        burst(at: place, velocity: velocity, size: size)
        for _ in 0..<Int((6 + 2 * size).rounded()) {
            pieces.append(Piece(position: place, velocity: velocity * between(0.7, 1.4) + between(12, 42, up: false), life: between(4, 9),
                                size: between(0.4, 1) * size.squareRoot(), burns: between(0.8, 3.2), laid: place))
        }
        if pieces.count > 60 { pieces.removeFirst(pieces.count - 60) }
        shards(12, at: place, velocity: velocity, speed: 38, size: size.squareRoot())
        for wait in [between(0.13, 0.28), between(0.38, 0.68)] {
            // Where the cloud has got to by then.
            let way = velocity * (1 - exp(-Self.holdUp * wait)) / Self.holdUp
            blasts.append(Blast(wait: wait, position: place + way + scatter(6 * size), velocity: velocity * exp(-Self.holdUp * wait), size: 0.55 * size))
        }
    }

    private mutating func burst(at place: Vec3, velocity: Vec3, size: Double) {
        flash(at: place, velocity: velocity, size: size)
        fireball(22, at: place, velocity: velocity, speed: 32 * size, size: size, life: 3...6.5)
        for _ in 0..<7 {
            add(place + scatter(2 * size), velocity: velocity + between(2, 14, up: false) * size, life: between(5, 9), radius: 3 * size...14 * size,
                color: Self.soot * SIMD4(1, 1, 1, 0.75), drag: Self.holdUp, heat: 0.4, cooling: 0.2, fall: -0.8)
        }
        sparks(26, at: place, velocity: velocity, speed: 85, size: 2.2 * size.squareRoot(), life: 1.3)
    }

    /// The warhead of a missile: little to burn, much to tear.
    mutating func warhead(at place: Vec3, size: Double) {
        flash(at: place, size: 1.1 * size)
        fireball(7, at: place, velocity: .zero, speed: 24 * size, size: 0.8 * size, life: 1.2...2.2)
        for _ in 0..<9 {
            add(place + scatter(1.5 * size), velocity: between(3, 20, up: false) * size, life: between(3, 6), radius: 2 * size...11 * size,
                color: SIMD4(0.13, 0.125, 0.12, 0.6), drag: 1.6, heat: 0.5, cooling: 0.09)
        }
        sparks(34, at: place, velocity: .zero, speed: 150, size: 1.4, life: 0.55)
    }

    mutating func flak(at place: Vec3) {
        add(place, velocity: .zero, life: 0.12, radius: 10...17, color: Self.glare, kind: .flash)
        for _ in 0..<6 {
            add(place + scatter(1.5), velocity: between(3, 16, up: false), life: between(7, 11), radius: 2.5...between(9, 14), color: SIMD4(0.030, 0.027, 0.030, 0.8),
                drag: 2.2, heat: 0.9, cooling: 0.07)
        }
        sparks(10, at: place, velocity: .zero, speed: 130, size: 1.2, life: 0.35)
    }

    /// A round that strikes an aircraft: a glint for a bullet, a burst for a shell.
    mutating func shellBurst(at place: Vec3, velocity: Vec3, size: Double) {
        add(place, velocity: velocity, life: 0.09, radius: 2.2 * size...3.4 * size, color: Self.glare, kind: .flash)
        add(place, velocity: velocity * 0.7, life: between(0.8, 1.5), radius: 0.4 * size...3.0 * size, color: SIMD4(0.09, 0.09, 0.09, 0.55), drag: 1.5,
            heat: 0.9, cooling: 0.06)
        sparks(size < 0.9 ? 3 : 7, at: place, velocity: velocity * 0.9, speed: 32, size: 0.8, life: 0.5)
        if size >= 0.9 { shards(2, at: place, velocity: velocity * 0.8, speed: 14, size: 0.4) }
    }

    // MARK: On the ground

    mutating func impact(at place: Vec3, velocity: Vec3, size: Double, onWater: Bool) {
        let along = velocity * Vec3(0.12, 0, 0.12)
        if onWater { return splash(at: place, along: along, size: size) }
        flash(at: place + Vec3(0, 3 * size, 0), size: 1.5 * size)
        add(place + Vec3(0, 1, 0), velocity: .zero, life: 0.7, radius: 60 * size...90 * size, color: SIMD4(0.9, 0.45, 0.14, 0.5), kind: .pool)
        fireball(26, at: place + Vec3(0, 2 * size, 0), velocity: along + Vec3(0, 10, 0), speed: 32 * size, size: 1.35 * size, life: 3.5...8, up: true)
        // Earth thrown up in clods, and dust that runs away along the ground.
        for _ in 0..<12 {
            // Each clod breaks up on its way, and draws a line in the air.
            let way = along + Vec3(between(-20, 20), between(20, 44), between(-20, 20)) * size.squareRoot(), life = between(1.5, 2.6)
            for part in 0..<4 {
                let share = 1 - 0.17 * Double(part)
                add(place + scatter(0.8 * size), velocity: way * share, life: life * share, radius: 0.5 * size...between(1.6, 3.4) * size,
                    color: SIMD4(0.15, 0.115, 0.075, 0.85), drag: 0.5, fall: standardGravity)
            }
        }
        for step in 0..<32 {
            let angle = (Double(step) + between(0, 1)) / 32 * 2 * .pi
            add(place, velocity: Vec3(cos(angle), 0, sin(angle)) * between(18, 62) * size + along, life: between(4, 8), radius: 2 * size...between(8, 14) * size,
                color: SIMD4(0.42, 0.36, 0.27, 0.62), drag: 1.7, ground: place.y - 3 * size)
        }
        sparks(40, at: place, velocity: along, speed: 80, size: 2.5, life: 1.8, up: true)
        shards(16, at: place, velocity: along, speed: 44, size: 1.2 * size.squareRoot(), up: true)
        for _ in 0..<6 {
            pieces.append(Piece(position: place + Vec3(0, 1, 0), velocity: along + between(18, 46, up: true), life: 9, size: between(0.4, 1) * size.squareRoot(),
                                burns: between(1, 4), laid: place))
        }
        blasts.append(Blast(wait: between(0.15, 0.4), position: place + Vec3(0, 6 * size, 0) + scatter(5 * size), velocity: Vec3(0, 8, 0), size: 0.7 * size))
        fires.append(GroundFire(position: place, size: size))
        if fires.count > 12 { fires.removeFirst() }
    }

    private mutating func splash(at place: Vec3, along: Vec3, size: Double) {
        let foam = SIMD4<Float>(0.82, 0.88, 0.92, 0.8)
        flash(at: place + Vec3(0, 2, 0), size: 0.6 * size)
        fireball(6, at: place + Vec3(0, 2, 0), velocity: along + Vec3(0, 6, 0), speed: 14 * size, size: 0.8 * size, life: 1.5...3, up: true)
        for step in 0..<54 {
            // The middle of the column goes highest.
            let out = Double(step % 9) / 8
            add(place + scatter(2 * size) * Vec3(1, 0, 1), velocity: along + Vec3(between(-1, 1) * 13 * out, between(16, 50) * (1 - 0.6 * out), between(-1, 1) * 13 * out) * size.squareRoot(),
                life: between(2.6, 4.6), radius: 1.0 * size...between(2.5, 6.5) * size, color: foam, drag: 0.35, fall: standardGravity)
        }
        for _ in 0..<16 {
            add(place + scatter(8 * size) * Vec3(1, 0, 1), velocity: along + scatter(6) * Vec3(1, 0.2, 1), life: between(4, 7), radius: 3 * size...13 * size,
                color: foam * SIMD4(1, 1, 1, 0.6), drag: 0.8, ground: place.y)
        }
        add(place + Vec3(0, 0.6, 0), velocity: .zero, life: 9, radius: 4 * size...32 * size, color: foam, kind: .ring)
        add(place + Vec3(0, 0.5, 0), velocity: .zero, life: 20, radius: 8 * size...22 * size, color: foam * SIMD4(1, 1, 1, 0.9), kind: .ring)
    }

    // MARK: Things that go on

    mutating func burn(_ battle: Battle, watcher: Vec3, dt: Double) {
        for index in blasts.indices { blasts[index].wait -= dt }
        for blast in blasts where blast.wait <= 0 { burst(at: blast.position, velocity: blast.velocity, size: blast.size) }
        blasts.removeAll { $0.wait <= 0 }
        fall(battle.terrain, dt: dt)
        smoulder(watcher: watcher, dt: dt)
    }

    private mutating func fall(_ ground: any TerrainSource, dt: Double) {
        for index in pieces.indices {
            var piece = pieces[index]
            piece.age += dt
            piece.velocity *= exp(-0.22 * dt)
            piece.velocity.y -= standardGravity * dt
            piece.position += piece.velocity * dt
            let isAlight = piece.age < piece.burns
            // Evenly spaced along the way, whatever the frame rate.
            let gap = isAlight ? 1.5 : 2.6
            var steps = 0
            while simd_distance(piece.laid, piece.position) > gap, steps < 16 {
                piece.laid += simd_normalize(piece.position - piece.laid) * gap
                steps += 1
                let left = 1 - 0.6 * piece.age / piece.life
                add(piece.laid + scatter(0.25), velocity: piece.velocity * 0.06, life: between(1.6, 3.2) * left, radius: 0.9 * piece.size...between(2.4, 4) * piece.size,
                    color: Self.soot * SIMD4(1.4, 1.4, 1.4, Float(isAlight ? 0.75 : 0.4 * left)), drag: 1, heat: isAlight ? Float(between(0.55, 1.05)) : 0, cooling: 0.15, fall: -0.6)
            }
            if isAlight {
                add(piece.position, velocity: piece.velocity, life: 0.05, radius: 0.5 * piece.size...0.7 * piece.size, color: Self.soot, heat: 1.05, cooling: 1)
            }
            let floor = ground.height(x: piece.position.x, z: piece.position.z)
            if piece.position.y <= floor {
                let isWater = ground.surface(x: piece.position.x, z: piece.position.z) == .water
                for _ in 0..<3 {
                    add(Vec3(piece.position.x, floor, piece.position.z), velocity: Vec3(between(-2, 2), between(3, 9), between(-2, 2)), life: between(1, 2.2),
                        radius: 0.5...3 * piece.size + 1, color: isWater ? SIMD4(0.80, 0.86, 0.90, 0.7) : SIMD4(0.28, 0.23, 0.16, 0.6), drag: 1.2, ground: floor)
                }
                piece.age = piece.life
            }
            pieces[index] = piece
        }
        pieces.removeAll { $0.age >= $0.life }
    }

    /// Flames over a wreck, and a column of smoke that can be seen from far away.
    private mutating func smoulder(watcher: Vec3, dt: Double) {
        for index in fires.indices {
            fires[index].age += dt
            let fire = fires[index], left = 1 - fire.age / Self.burningTime
            guard left > 0, simd_distance(fire.position, watcher) < 16_000 else { continue }
            let size = fire.size * (0.45 + 0.55 * left)
            fires[index].flame -= dt
            fires[index].smoke -= dt
            if fires[index].flame <= 0, fire.age < 0.75 * Self.burningTime {
                fires[index].flame = between(0.05, 0.10)
                add(fire.position + scatter(3.2 * size) * Vec3(1, 0, 1), velocity: Vec3(between(-1, 1), between(4, 9), between(-1, 1)), life: between(0.7, 1.5),
                    radius: 0.9 * size...3.6 * size, color: Self.soot * SIMD4(1, 1, 1, 0.5), drag: 0.4, ground: fire.position.y, heat: Float(between(0.9, 1.4)), cooling: 0.55)
            }
            if fires[index].smoke <= 0 {
                fires[index].smoke = between(0.24, 0.36)
                // The wind takes it to one side as it rises.
                add(fire.position + scatter(2.5 * size) * Vec3(1, 0, 1) + Vec3(0, 2, 0), velocity: Vec3(2.4, between(6, 10), 1.2) * (0.7 + 0.3 * size), life: between(13, 22),
                    radius: 2.2 * size...between(14, 20) * size, color: SIMD4(0.030, 0.027, 0.026, Float(0.35 + 0.4 * left)), drag: 0.05, ground: fire.position.y,
                    heat: 0.45, cooling: 0.5)
            }
        }
        fires.removeAll { $0.age >= Self.burningTime }
    }
}
