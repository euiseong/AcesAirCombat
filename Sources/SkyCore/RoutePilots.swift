import Foundation
import simd

/// Flies bombers and transports along a route at a set speed. Each waypoint's height is the height to fly at.
/// It holds steady under attack: the gunners and the escort need a stable, predictable formation.
public struct RoutePilot: PilotBrain {
    public private(set) var waypoints: [Vec3]
    public private(set) var next = 0
    public let speed: Double
    /// Starts again at the first waypoint after the last. Otherwise it circles the last one.
    public let loops: Bool

    private var ground = GroundWatch()
    private var hands = Hands()
    private var tick = 0

    /// Added to every waypoint, for one of a formation that carries on alone.
    fileprivate var sidestep = Vec3.zero

    private static let maxBank = 25.0.radians

    public init(waypoints: [Vec3], speed: Double, loops: Bool = false) {
        self.waypoints = waypoints
        self.speed = speed
        self.loops = loops
    }

    public mutating func receive(_ order: MissionOrder) {
        guard case .goHome(let place) = order else { return }
        waypoints = [place]
        next = 0
    }

    public mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand {
        let me = OwnShip(view.combatants[id].flight)
        if (tick + id * 5) % 12 == 0 || tick == 0 {
            ground.look(me, spec: view.combatants[id].spec, terrain: view.terrain, time: view.time, margin: 100)
        }
        tick += 1

        var goal: FlightGoal
        if ground.isRecovering {
            goal = ground.recovery(me)
        } else {
            goal = follow(me)
        }
        // A crew bails out only when the aircraft can no longer be flown.
        var command = PilotCommand()
        command.flight = hands.move(toward: me.controls(for: goal), lag: 0.15, dt: dt)
        command.ejects = view.combatants[id].damage.isBreakingUp
        return command
    }

    private mutating func follow(_ me: OwnShip) -> FlightGoal {
        advance(from: me.position - sidestep, velocity: me.velocity)
        let place = waypoints.isEmpty ? me.position + me.heading * 10_000 : waypoints[next] + sidestep
        return me.navigate(to: place, over: ground, speed: speed, maxBank: Self.maxBank)
    }

    /// Turns to the next waypoint when the present one is reached, or lies inside the turning circle:
    /// such a place could only be orbited.
    fileprivate mutating func advance(from position: Vec3, velocity: Vec3) {
        guard !waypoints.isEmpty, next + 1 < waypoints.count || loops else { return }
        let offset = (waypoints[next] - position) * Vec3(1, 0, 1)
        let speed = simd_length(velocity), reach = max(300, speed * 4)
        let radius = speed * speed / (standardGravity * tan(Self.maxBank))
        let toCentre = Bearing.right(of: velocity.horizontal ?? BodyAxis.forward) * radius
        let isInsideTurn = min(simd_length(offset - toCentre), simd_length(offset + toCentre)) < radius - reach
        if simd_length(offset) < reach || isInsideTurn { next = (next + 1) % waypoints.count }
    }
}

/// Holds a place in formation on a leader, whatever happens around it. Takes over the route when the leader is lost.
public struct FormationPilot: PilotBrain {
    public let leader: CombatantID
    /// Metres from the leader: x right, y up, z behind.
    public let slot: Vec3
    private var route: RoutePilot
    private var station = StationKeeper()
    private var elbowRoom = Vec3.zero
    private var ground = GroundWatch()
    private var hands = Hands()
    private var tick = 0
    private var topSpeed = 0.0
    private var leaderCourse: Vec3?

    public init(leader: CombatantID, slot: Vec3, route: RoutePilot) {
        self.leader = leader
        self.slot = slot
        self.route = route
    }

    public mutating func receive(_ order: MissionOrder) { route.receive(order) }

    public mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand {
        guard view.combatants.indices.contains(leader), view.combatants[leader].status == .flying else {
            if let course = leaderCourse {
                // Keep to the side on which it flew, so that those who are left do not all steer for the same spot.
                route.sidestep = Bearing.right(of: course) * slot.x + Bearing.up * slot.y - course * slot.z
                leaderCourse = nil
            }
            return route.command(for: id, in: view, dt: dt)
        }
        leaderCourse = view.combatants[leader].velocity.horizontal ?? leaderCourse
        route.advance(from: view.combatants[leader].position, velocity: view.combatants[leader].velocity)
        let me = OwnShip(view.combatants[id].flight)
        if tick == 0 {
            topSpeed = Performance(spec: view.combatants[id].spec, altitude: me.position.y).maxLevelSpeed
        }
        if (tick + id * 5) % 12 == 0 || tick == 0 {
            ground.look(me, spec: view.combatants[id].spec, terrain: view.terrain, time: view.time, margin: 60)
            elbowRoom = view.elbowRoom(for: id, me)
        }
        tick += 1

        var goal = station.goal(
            me, leaderPosition: view.combatants[leader].position, leaderVelocity: view.combatants[leader].velocity,
            slot: slot, topSpeed: topSpeed, dt: dt
        )
        goal.turn += elbowRoom
        if ground.isRecovering { goal = ground.recovery(me) }
        var command = PilotCommand()
        command.flight = hands.move(toward: me.controls(for: goal), lag: 0.12, dt: dt)
        command.ejects = view.combatants[id].damage.isBreakingUp
        return command
    }
}
