import Foundation
import simd

/// Flies the player's aircraft along the route. It has the stick, the rudder and the throttle, and opens the airbrake when it
/// has to pull out of a dive; gear, flaps, wheel brakes and weapons stay with the player.
public struct Autopilot: Sendable {
    /// Why it cannot be on.
    public enum Objection: Sendable {
        case noRoute, tooLow, tooSteep, hillsAhead, gearDown, engineOut, fire, enemyNear, missile, hit

        /// Said when the player asks for it in vain.
        public var refusal: String {
            switch self {
            case .noRoute: return tr("자동 조종 불가: 경유점이 없습니다", "No autopilot: there is no waypoint")
            case .tooLow: return tr("자동 조종 불가: 땅에서 100m 위로 올라가십시오", "No autopilot: climb 100 m above the ground")
            case .tooSteep: return tr("자동 조종 불가: 너무 가파르게 내려가고 있습니다", "No autopilot: you are diving too steeply")
            case .hillsAhead: return tr("자동 조종 불가: 앞의 산이 너무 가깝습니다", "No autopilot: the hills ahead are too close")
            case .gearDown: return tr("자동 조종 불가: 착륙장치를 올리십시오", "No autopilot: raise the landing gear")
            case .engineOut: return tr("자동 조종 불가: 엔진이 멈췄습니다", "No autopilot: the engine is out")
            case .fire: return tr("자동 조종 불가: 불이 났습니다", "No autopilot: you are on fire")
            case .enemyNear: return tr("자동 조종 불가: 적기가 가깝습니다", "No autopilot: the enemy is close")
            case .missile, .hit: return tr("자동 조종 불가: 공격받고 있습니다", "No autopilot: you are under attack")
            }
        }

        /// Said when it gives the aircraft back.
        public var farewell: String {
            switch self {
            case .noRoute, .tooLow, .tooSteep, .hillsAhead: return tr("자동 조종 해제", "Autopilot off")
            case .gearDown: return tr("착륙장치가 내려와 자동 조종 해제", "Gear is down: autopilot off")
            case .engineOut: return tr("엔진 정지! 자동 조종 해제", "Engine out! Autopilot off")
            case .fire: return tr("화재! 자동 조종 해제", "Fire! Autopilot off")
            case .enemyNear: return tr("적기 접근! 자동 조종 해제", "Enemy close! Autopilot off")
            case .missile: return tr("미사일 접근! 자동 조종 해제", "Missile! Autopilot off")
            case .hit: return tr("피격! 자동 조종 해제", "Hit! Autopilot off")
            }
        }
    }

    private static let maxBank = 40.0.radians
    /// Steeper than this a clean aircraft runs away downhill.
    private static let descent = 4.5.radians
    /// It is not switched on where it would come closer to the ground than this, m.
    private static let closest = 15.0

    // By height, m/s true airspeed.
    private let cruiseSpeed: Curve
    private let climbSpeed: Curve
    private let healthAtStart: Double
    private var ground = GroundWatch()
    private var watch = EscapeWatch()
    private var hands = Hands()
    private var tick = 0
    /// Slope that clears everything on the straight way to the next point, rad.
    private var slopeOverHills = -Double.pi / 2

    public init(for craft: Combatant) {
        let table = stride(from: 0.0, through: 14_000, by: 2_000).map { altitude -> (Double, cruise: Double, climb: Double) in
            let performance = Performance(spec: craft.spec, altitude: altitude, mass: craft.flight.mass)
            guard performance.maxLevelSpeed.isFinite else { return (altitude, .nan, .nan) }
            let cruise = max(0.78 * performance.maxLevelSpeed, 1.35 * performance.stallSpeed)
            // A little faster than the best climb: more of the way for hardly less height.
            return (altitude, cruise, lerp(max(performance.bestClimbSpeed, 1.3 * performance.stallSpeed), cruise, 0.3))
        }.filter { $0.cruise.isFinite }
        cruiseSpeed = Curve(table.isEmpty ? [(0, 150)] : table.map { ($0.0, $0.cruise) })
        climbSpeed = Curve(table.isEmpty ? [(0, 120)] : table.map { ($0.0, $0.climb) })
        healthAtStart = Self.health(craft.damage)
    }

    private static func health(_ damage: Damage) -> Double {
        damage.structure + damage.engine + damage.controls + damage.leftWing + damage.rightWing + damage.pilot
    }

    /// Distance to the nearest enemy in the air, m.
    public static func nearestEnemy(in sortie: Sortie) -> Double {
        let me = sortie.player
        return sortie.battle.combatants.reduce(.infinity) { nearest, craft in
            craft.side != me.side && craft.status == .flying ? min(nearest, simd_distance(craft.position, me.position)) : nearest
        }
    }

    /// What keeps it from being switched on.
    public static func objection(in sortie: Sortie) -> Objection? {
        // The lever is locked there, so the wheels are not what to complain of.
        if sortie.player.flight.undercarriage?.isOnGround == true { return .tooLow }
        return plainObjection(in: sortie) ?? danger(to: sortie.player, over: sortie.battle.terrain)
    }

    /// Whether even its hardest pull and its best turn come too late.
    public static func danger(to craft: Combatant, over terrain: any TerrainSource) -> Objection? {
        let me = OwnShip(craft.flight)
        guard !EscapeWatch.isHigh(me, over: terrain),
              EscapeWatch.best(me, craft.flight, hands: Hands(), terrain: terrain).clearance < closest else { return nil }
        return me.climbAngle < -10.0.radians ? .tooSteep : .hillsAhead
    }

    private static func plainObjection(in sortie: Sortie) -> Objection? {
        let place = sortie.player.position
        if sortie.route.isEmpty { return .noRoute }
        if let objection = objection(to: sortie.player) { return objection }
        if place.y < sortie.battle.terrain.height(x: place.x, z: place.z) + 100 { return .tooLow }
        if sortie.battle.missiles.contains(where: { $0.target == sortie.playerID }) { return .missile }
        return nearestEnemy(in: sortie) < 8_000 ? .enemyNear : nil
    }

    /// What is wrong with the aircraft itself.
    public static func objection(to craft: Combatant) -> Objection? {
        if craft.flight.state.gear > 0.01 { return .gearDown }
        // It would hold its height until the speed is gone. Where to glide to is for the pilot to choose.
        if craft.flight.state.fuel <= 0 || craft.damage.engine <= 0 { return .engineOut }
        return craft.damage.onFire ? .fire : nil
    }

    /// What makes it give up. Near the ground it stays on: that is where the player needs it least to let go.
    public func objection(in sortie: Sortie) -> Objection? {
        if Self.health(sortie.player.damage) < healthAtStart { return .hit }
        let objection = Self.plainObjection(in: sortie)
        return objection == .tooLow ? nil : objection
    }

    /// Stick, rudder and throttle that take the aircraft to a point, or round it. One that moves is followed, at its own
    /// speed if this aircraft can fly so slowly, and round about it otherwise.
    public mutating func fly(_ craft: Combatant, to point: Vec3, moving: Vec3 = .zero, circles: Bool, in battle: Battle, dt: Double) -> ControlInput {
        let me = OwnShip(craft.flight), terrain = battle.terrain
        if tick % 12 == 0 {
            ground.look(me, spec: craft.spec, terrain: terrain, time: battle.time, margin: 100)
            if tick % 24 == 0 { watch.look(me, craft.flight, hands: hands, terrain: terrain, time: battle.time) }
            if tick % 120 == 0 { slopeOverHills = Self.slope(from: me.position, over: terrain, to: point) }
        }
        tick += 1

        let goal = watch.escape?.goal(me) ?? follow(me, to: point, moving: moving, circles: circles)
        return hands.move(toward: me.controls(for: goal), lag: 0.15, dt: dt)
    }

    private func follow(_ me: OwnShip, to point: Vec3, moving: Vec3, circles: Bool) -> FlightGoal {
        let height = me.position.y
        let climb = climbSpeed(height), cruise = cruiseSpeed(height), loiter = max(0.7 * cruise, 1.6 * me.stallSpeed)
        if let course = moving.horizontal, simd_length(moving) > min(1.7 * me.stallSpeed, loiter) {
            // Beside them: towards a place ahead of them, faster the further behind.
            let behind = simd_dot((point - me.position) * Vec3(1, 0, 1), course), ahead = point + moving * 15
            let wanted = (simd_length(moving) + behind / 25).clamped(1.5 * me.stallSpeed, max(cruise, simd_length(moving) + 30))
            return me.navigate(to: ahead, over: ground, speed: wanted, maxBank: Self.maxBank,
                               climbLimit: point.y > height ? (0.9 * me.steadyClimb + 0.25 * (me.speed / climb - 1)).clamped(0.3.radians, 16.0.radians) : Self.descent)
        }
        let away = (point - me.position) * Vec3(1, 0, 1), distance = simd_length(away)
        // Slowly round a place, but not while there is still height to gain: at that speed it would take half an hour.
        let circling = point.y - height > 300 ? max(climb, loiter) : loiter
        let radius = 1.3 * circling * circling / (standardGravity * tan(Self.maxBank))

        let slope = max(atan2(point.y - height, max(distance, 20 * me.speed)), slopeOverHills)
        var direction = away.horizontal ?? me.heading
        var wanted = lerp(cruise, climb, smoothstep(slope, edge0: 0.5.radians, edge1: 3.0.radians))
        if circles, distance < 4 * radius { wanted = min(wanted, circling) }
        if circles, distance < 2 * radius {
            // Round the point, bending in or out to keep the distance.
            let right = Bearing.right(of: direction)
            let across = simd_dot(right, me.heading) >= 0 ? right : -right
            direction = simd_normalize(across + direction * ((distance - radius) / radius).clamped(-1, 1))
        } else if isInsideTurn(me, away) {
            direction = me.heading      // it could only be orbited, so get away from it first
        }

        let run = 60 * me.speed
        let place = me.position + direction * run + Vec3(0, tan(slope.clamped(-0.5, 0.5)) * run, 0)
        // The climb is what the engine can hold, and a little more while there is speed to spare.
        let climbLimit = (0.9 * me.steadyClimb + 0.25 * (me.speed / climb - 1)).clamped(0.3.radians, 16.0.radians)
        return me.navigate(to: place, over: ground, speed: wanted, maxBank: Self.maxBank,
                           climbLimit: max(slope, ground.safeSlope) > 0 ? climbLimit : Self.descent)
    }

    private func isInsideTurn(_ me: OwnShip, _ away: Vec3) -> Bool {
        let radius = me.speed * me.speed / (standardGravity * tan(Self.maxBank))
        let toCentre = Bearing.right(of: me.heading) * radius
        return min(simd_length(away - toCentre), simd_length(away + toCentre)) < 0.95 * radius
    }

    private static func slope(from start: Vec3, over terrain: any TerrainSource, to end: Vec3) -> Double {
        let way = (end - start) * Vec3(1, 0, 1), length = simd_length(way)
        guard length > 3_000 else { return -.pi / 2 }
        return stride(from: 1_500, through: min(length - 1_500, 100_000), by: 750).reduce(-.pi / 2) { steepest, distance in
            let place = start + way * (distance / length)
            return max(steepest, atan2(terrain.height(x: place.x, z: place.z) + 2 * GroundWatch.cruiseClearance - start.y, distance))
        }
    }
}
