import SkyCore
import simd

/// What wheels and bare metal throw up from the ground.
extension Effects {
    private static let tyreSmoke = SIMD4<Float>(0.70, 0.70, 0.71, 0.5)

    private static func dust(_ surface: Surface) -> SIMD4<Float> {
        switch surface {
        case .snow: return SIMD4(0.82, 0.86, 0.90, 0.6)
        case .beach: return SIMD4(0.55, 0.47, 0.34, 0.6)
        default: return SIMD4(0.33, 0.28, 0.19, 0.55)
        }
    }

    /// Tyres that stood still a moment ago are dragged up to speed.
    mutating func touchDown(_ craft: Combatant, _ touch: Undercarriage.Touchdown) {
        guard touch.onWheels, let plan = craft.flight.undercarriage?.plan else { return scrape(craft, at: touch.position, on: touch.surface) }
        let strength = (touch.sink / 2).clamped(0.7, 2)
        for side in [-1.0, 1] {
            let wheel = craft.position + craft.attitude.act(plan.main * Vec3(side, 1, 1))
            for _ in 0..<7 {
                add(wheel + scatter(0.25), velocity: craft.velocity * between(0.15, 0.5) + Vec3(0, between(0.5, 1.8), 0), life: between(0.9, 1.9),
                    radius: 0.25...2.0 * strength, color: touch.surface == .runway ? Self.tyreSmoke : Self.dust(touch.surface), drag: 1.6, ground: touch.position.y)
            }
        }
    }

    /// Follows an aircraft over the ground.
    mutating func roll(_ craft: Combatant) {
        guard let gear = craft.flight.undercarriage, gear.isOnGround, let ground = gear.ground else { return }
        let speed = simd_length(craft.velocity)
        let belly = craft.position + craft.attitude.act(Vec3(0, -0.8, 1))
        if gear.isScraping, speed > 3 {
            let surface = ground.surface(at: belly)
            lay(.scrape(craft.id), to: Vec3(belly.x, ground.height(x: belly.x, z: belly.z), belly.z), every: 1.6) { effects, place in
                effects.scrape(craft, at: place, on: surface)
            }
        } else if speed > 9, ground.surface(at: craft.position) != .runway {
            let color = Self.dust(ground.surface) * SIMD4(1, 1, 1, Float((speed / 45).clamped(0.25, 0.8)))
            for side in [-1.0, 1] {
                let wheel = craft.position + craft.attitude.act(gear.plan.main * Vec3(side, 1, 1))
                lay(side < 0 ? .leftWheel(craft.id) : .rightWheel(craft.id), to: wheel, every: 3) { effects, place in
                    effects.add(place, velocity: craft.velocity * 0.12 + effects.scatter(0.6) + Vec3(0, 1, 0), life: effects.between(1.2, 2.4),
                                radius: 0.3...2.4, color: color, drag: 1, ground: place.y)
                }
            }
        }
    }

    private mutating func scrape(_ craft: Combatant, at place: Vec3, on surface: Surface) {
        let isHard = surface == .runway
        if isHard {
            for _ in 0..<5 {
                add(place + scatter(0.8) * Vec3(1, 0, 1) + Vec3(0, 0.1, 0), velocity: craft.velocity * between(0.3, 0.8) + Vec3(between(-3, 3), between(0.5, 4), between(-3, 3)),
                    life: between(0.15, 0.55), radius: 0.03...0.09, color: SIMD4(1, 0.66, 0.26, 1), glow: 1)
            }
        }
        add(place + scatter(0.7), velocity: craft.velocity * 0.15 + Vec3(0, between(0.6, 1.8), 0), life: between(1.5, 3),
            radius: 0.5...(isHard ? 2.6 : 3.8), color: isHard ? SIMD4(0.50, 0.50, 0.50, 0.35) : Self.dust(surface), drag: 0.9, ground: place.y)
    }
}
