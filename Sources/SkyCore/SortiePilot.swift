import simd

/// Flies a whole sortie that begins on the ground or on the approach, with the stick and keys a player has: out to the assembly
/// point, through the fight, home, and down. For checks and test pictures.
public struct SortiePilot: Sendable {
    private enum Leg: Sendable { case field, outward, fight }

    private var leg = Leg.field
    private var field: FieldPilot
    private var pilot: (any PilotBrain)?
    private var isGoingHome: Bool
    /// Forgets the wheels on the way down.
    public var landsOnBelly = false

    public var phase: FieldPilot.Phase? { leg == .field ? field.phase : nil }

    public init?(_ sortie: Sortie) {
        let terrain = sortie.battle.terrain, spec = sortie.player.spec, isLanding = sortie.start == .approach
        guard let end = isLanding ? sortie.mission.approachEnd(in: terrain) : sortie.mission.departureEnd(in: terrain),
              let first = FieldPilot(spec, runway: end, begins: isLanding ? .final : .run, terrain: terrain) else { return nil }
        field = first
        field.leaves = true
        isGoingHome = isLanding
    }

    public mutating func command(for sortie: Sortie, dt: Double) -> PilotCommand {
        let flight = sortie.player.flight, battle = sortie.battle
        let view = BattleView(time: battle.time, combatants: battle.combatants, missiles: battle.missiles, terrain: battle.terrain,
                              sunDirection: battle.sunDirection)
        switch leg {
        case .field:
            var command = PilotCommand()
            command.flight = field.command(for: flight, dt: dt)
            if isGoingHome, landsOnBelly { command.flight.gearDown = false }
            if !isGoingHome, field.phase == .climb, flight.state.position.y > field.runway.field.center.y + 300 {
                let assembly = sortie.mission.flights[0].start.position
                let speed = 0.72 * Performance(spec: flight.spec, altitude: assembly.y).maxLevelSpeed
                pilot = RoutePilot(waypoints: [assembly], speed: speed)
                leg = .outward
            }
            return command
        case .outward:
            if sortie.hasOpened {
                pilot = FighterPilot(skill: .veteran, seed: 1, order: sortie.ordersForPlayer)
                leg = .fight
            }
        case .fight:
            if sortie.report.goals.allSatisfy({ $0.status != .open }), let end = sortie.mission.approachEnd(in: battle.terrain),
               let back = FieldPilot(flight.spec, runway: end, begins: .circuit, terrain: battle.terrain) {
                field = back
                isGoingHome = true
                leg = .field
            }
        }
        return pilot?.command(for: sortie.playerID, in: view, dt: dt) ?? PilotCommand()
    }
}
