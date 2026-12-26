import Foundation
import simd

/// Index into `Battle.combatants`. Combatants are never removed, so it stays valid for the whole battle.
public typealias CombatantID = Int

/// Health of each system, 1 intact ... 0 gone.
public struct Damage: Sendable {
    public var structure = 1.0
    public var engine = 1.0
    public var controls = 1.0
    public var leftWing = 1.0
    public var rightWing = 1.0
    public var pilot = 1.0
    public var fuelLeak = 0.0   // kg/s
    public var onFire = false

    public init() {}
}

public enum CombatantStatus: Sendable {
    case flying
    case abandoned   // the crew is out, or gone, and the aircraft is falling
    case destroyed   // exploded or hit the ground
}

public struct PilotCommand: Sendable {
    public var flight = ControlInput()
    public var firesGuns = false
    public var launchesMissile = false
    public var missileIndex = 0          // into spec.missiles
    public var target: CombatantID?
    public var ejects = false

    public init() {}
}

public struct Combatant: Sendable {
    public let id: CombatantID
    public let callsign: String
    public let side: Side
    public var flight: FlightModel
    public var damage = Damage()
    public var status = CombatantStatus.flying
    public var roundsLeft: [Int]         // per entry in spec.guns, all barrels together
    public var missilesLeft: [Int]       // per entry in spec.missiles
    public var gunHeat: [Double]         // per entry in spec.guns, fraction of the next round
    public var victories = 0
    public internal(set) var roundsFired: [Int]      // per entry in spec.guns
    public internal(set) var missilesFired = 0
    var gunners: [GunnerState] = []      // per entry in spec.turrets
    /// The last one to do meaningful damage, who gets the victory if this aircraft is lost.
    public internal(set) var lastAttacker: CombatantID?
    var harmBy: [CombatantID: Double] = [:]   // looked up by key only, never iterated, so replays match
    var isLossSettled = false
    var launchDelay = 0.0                // s until the next missile can go

    public var spec: AircraftSpec { flight.spec }
    public var position: Vec3 { flight.state.position }
    public var velocity: Vec3 { flight.state.velocity }
    public var attitude: Quat { flight.state.attitude }
}

public enum BattleEvent: Sendable {
    case gunFired(shooter: CombatantID, mount: Int)
    case shellHit(target: CombatantID, shooter: CombatantID, position: Vec3, caliber: Double)
    case shellHitGround(position: Vec3)
    case missileLaunched(shooter: CombatantID, target: CombatantID?)
    case missileExploded(position: Vec3)
    case flakBurst(position: Vec3)
    case crewEjected(CombatantID)
    case destroyed(CombatantID, by: CombatantID?)
    case groundImpact(CombatantID, position: Vec3)
    case touchedDown(CombatantID, Undercarriage.Touchdown)
    case gearCollapsed(CombatantID)
    case dragChute(CombatantID, isOpen: Bool)
}

/// What a pilot may look at while deciding. Read-only.
public struct BattleView: Sendable {
    public let time: Double
    public let combatants: [Combatant]
    public let missiles: [Missile]
    public let terrain: any TerrainSource
    public var sunDirection = Battle.defaultSun
}

public extension Battle {
    /// What every pilot sees of it.
    var view: BattleView { BattleView(time: time, combatants: combatants, missiles: missiles, terrain: terrain, sunDirection: sunDirection) }
}

public protocol PilotBrain: Sendable {
    mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand
    /// Brains that take no orders can leave this out.
    mutating func receive(_ order: MissionOrder)
}

public extension PilotBrain {
    mutating func receive(_ order: MissionOrder) {}
}

/// Everything in the air at once, advanced in fixed steps and repeatable from its seed.
public struct Battle: Sendable {
    public private(set) var time = 0.0
    public let terrain: any TerrainSource
    public var combatants: [Combatant] = []
    public var shells: [Shell] = []
    public var missiles: [Missile] = []
    /// What happened during the latest step only.
    public var events: [BattleEvent] = []
    public var player: CombatantID?
    /// Below 1 the player's aircraft takes hits better than the same aircraft flown by the computer.
    public var playerDamageScale = 1.0
    /// See `Arcade`: the player never runs out of anything, and hits more easily.
    public var isArcade = false
    public internal(set) var batteries: [GroundBattery] = []
    var flak: [FlakRound] = []
    var tick = 0
    /// Unit vector toward the sun. Set it to the sun that is drawn: early heat seekers chase it.
    public var sunDirection = Battle.defaultSun
    public static let defaultSun = simd_normalize(Vec3(0.4, 0.75, 0.55))
    var random: SeededRandom
    private var brains: [CombatantID: any PilotBrain] = [:]

    public init(terrain: any TerrainSource, seed: UInt64) {
        self.terrain = terrain
        random = SeededRandom(seed: seed)
    }

    @discardableResult
    public mutating func add(
        _ spec: AircraftSpec, callsign: String, side: Side, position: Vec3, heading: Double,
        speed: Double, fuelFraction: Double = 0.6, brain: (any PilotBrain)? = nil
    ) -> CombatantID {
        let id = combatants.count
        combatants.append(Combatant(
            id: id, callsign: callsign, side: side,
            flight: FlightModel(spec: spec, position: position, heading: heading, speed: speed, fuelFraction: fuelFraction),
            roundsLeft: spec.guns.map { $0.count * $0.roundsPerGun },
            missilesLeft: spec.missiles.map(\.count),
            gunHeat: spec.guns.map { _ in 0 },
            roundsFired: spec.guns.map { _ in 0 }
        ))
        combatants[id].gunners = spec.turrets.map { GunnerState(roundsLeft: $0.gun.count * $0.gun.roundsPerGun) }
        combatants[id].flight.storesMass = spec.missiles.reduce(0) { $0 + Double($1.count) * $1.missile.launchMass }
        combatants[id].flight.storesDragArea = spec.missiles.reduce(0) { $0 + Double($1.count) * $1.missile.dragArea }
        brains[id] = brain
        return id
    }

    /// Passes an order to a computer pilot.
    public mutating func order(_ order: MissionOrder, to id: CombatantID) {
        brains[id]?.receive(order)
    }

    public mutating func setBrain(_ brain: any PilotBrain, of id: CombatantID) { brains[id] = brain }

    /// A copy, for showing what a computer pilot is up to.
    public func brain(of id: CombatantID) -> (any PilotBrain)? { brains[id] }

    public mutating func step(player playerCommand: PilotCommand, dt: Double) {
        events.removeAll(keepingCapacity: true)
        let view = self.view

        var commands = [PilotCommand](repeating: PilotCommand(), count: combatants.count)
        for id in combatants.indices where combatants[id].status == .flying {
            if id == player {
                commands[id] = playerCommand
            } else if var brain = brains[id] {
                commands[id] = brain.command(for: id, in: view, dt: dt)
                brains[id] = brain
            }
        }

        for id in combatants.indices where combatants[id].status != .destroyed {
            let hasWheels = combatants[id].flight.undercarriage != nil
            if hasWheels { layGround(under: id) }
            combatants[id].flight.burnsFuel = !hasArcadeHelp(id)
            combatants[id].flight.step(commands[id].flight, dt: dt)
            let place = combatants[id].position
            if hasWheels ? settleOnGround(id) : place.y <= terrain.height(x: place.x, z: place.z) + 1 {
                combatants[id].status = .destroyed
                events.append(.groundImpact(id, position: place))
            }
        }

        stepWeapons(commands, dt: dt)
        time += dt
    }
}
