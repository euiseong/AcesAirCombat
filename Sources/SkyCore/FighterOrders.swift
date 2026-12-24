import Foundation
import simd

/// What a fighter pilot does with nobody to fight: keeps station on the leader, or carries out the order.
extension FighterPilot {
    private var cruiseSpeed: Double { 0.72 * (mine?.topSpeed ?? 160) }
    private static let maxBank = 50.0.radians

    mutating func cruise(_ me: OwnShip, _ craft: Combatant, _ view: BattleView, dt: Double) -> FlightGoal {
        var goal = followOrders(me, craft, view, dt: dt)
        goal.turn += elbowRoom
        return goal
    }

    private mutating func followOrders(_ me: OwnShip, _ craft: Combatant, _ view: BattleView, dt: Double) -> FlightGoal {
        if let leader = presentLeader(view) {
            return station.goal(
                me, leaderPosition: view.combatants[leader].position, leaderVelocity: view.combatants[leader].velocity,
                slot: slot, topSpeed: mine?.topSpeed ?? 160, dt: dt
            )
        }

        switch order {
        case .goHome(let place):
            return go(to: place, me, circling: 1_000)
        case .patrol(let center, let radius):
            return go(to: center, me, circling: min(0.5 * radius, 3_000))
        case .escort(let ids):
            if let ward = ids.first(where: { isAlive($0, view) }) {
                return weave(over: view.combatants[ward], me, view)
            }
        case .intercept(let ids):
            // Radio and radar on the ground know roughly where the enemy is, though the pilot has not seen it.
            let listed = ids.filter { isAlive($0, view) }
            if !listed.isEmpty { return follow(updatedFix(listed, me, view), me, view) }
        case .attackAnything:
            break
        }
        // Free to hunt, or nobody is left to escort or intercept.
        let enemies = view.combatants.indices.filter { isAlive($0, view) && view.combatants[$0].side != craft.side }
        return enemies.isEmpty ? search(me, view) : follow(updatedFix(enemies, me, view), me, view)
    }

    private func go(to place: Vec3, _ me: OwnShip, circling radius: Double) -> FlightGoal {
        var goalPlace = place
        let offset = (place - me.position) * Vec3(1, 0, 1)
        let distance = simd_length(offset)
        if distance < 2 * radius, let inward = offset.horizontal {
            // On the circle, fly across the line to the centre, bending in or out to keep the distance.
            let across = Bearing.right(of: inward) * (simd_dot(Bearing.right(of: inward), me.heading) >= 0 ? 1 : -1)
            let correction = ((distance - radius) / radius).clamped(-1, 1)
            let direction = simd_normalize(across + inward * correction)
            goalPlace = me.position + direction * 2_000 + Vec3(0, place.y - me.position.y, 0)
        }
        return navigate(to: goalPlace, speed: cruiseSpeed, me)
    }

    private func navigate(to place: Vec3, speed: Double, _ me: OwnShip) -> FlightGoal {
        let climb = (mine?.climbRate ?? 8) * 0.8
        return me.navigate(to: place, over: ground, speed: speed, maxBank: Self.maxBank, climbLimit: asin((climb / me.speed).clamped(0.03, 0.4)))
    }

    /// Bombers are slower than fighters, so the escort weaves above them to stay close without stalling.
    private func weave(over ward: Combatant, _ me: OwnShip, _ view: BattleView) -> FlightGoal {
        let course = ward.velocity.horizontal ?? me.heading
        let right = Bearing.right(of: course)
        let speed = max(1.15 * simd_length(ward.velocity), 1.7 * me.stallSpeed)
        let ahead = simd_dot(me.position - ward.position, course)
        // Zigzag wide enough that the way flown is longer than the way made good.
        let wide = ahead > 800 ? 1_600.0 : 500
        let side = sin(view.time * 0.12 + Double(slot.x)) * wide
        let place = ward.position + course * (ahead > 800 ? 300 : 900) + right * side + Bearing.up * 350
        return navigate(to: place, speed: ahead < -1_500 ? 1.3 * cruiseSpeed : speed, me)
    }

    /// A new word from the controller every 15 s, good to about a kilometre.
    private mutating func updatedFix(_ enemies: [CombatantID], _ me: OwnShip, _ view: BattleView) -> RadioFix? {
        if let fix, view.time - fix.time < 15 { return fix }
        let nearest = enemies.min {
            simd_distance_squared(view.combatants[$0].position, me.position) < simd_distance_squared(view.combatants[$1].position, me.position)
        }
        guard let nearest else { return nil }
        let error = Vec3(
            Double.random(in: -800...800, using: &random), Double.random(in: -300...300, using: &random),
            Double.random(in: -800...800, using: &random)
        )
        fix = RadioFix(place: view.combatants[nearest].position + error, velocity: view.combatants[nearest].velocity, time: view.time)
        return fix
    }

    private func follow(_ fix: RadioFix?, _ me: OwnShip, _ view: BattleView) -> FlightGoal {
        guard let fix else { return search(me, view) }
        let now = fix.place + fix.velocity * (view.time - fix.time)
        let lead = min(simd_distance(now, me.position) / (me.speed + simd_length(fix.velocity) * 0.3), 120)
        // Arrive above.
        return navigate(to: now + fix.velocity * lead + Bearing.up * 300, speed: 1.2 * cruiseSpeed, me)
    }

    /// Gentle S-turns, so that the tail comes into view now and then.
    private func search(_ me: OwnShip, _ view: BattleView) -> FlightGoal {
        let swing = 0.35 * sin(view.time * 0.25)
        let direction = me.heading * cos(swing) + Bearing.right(of: me.heading) * sin(swing)
        return navigate(to: me.position + direction * 3_000, speed: cruiseSpeed, me)
    }
}
