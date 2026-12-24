import Foundation
import SkyCore
import simd

/// Whole missions flown from the runway by the computer: `CoreCheck runway [mission or aircraft] [opening]`.
enum RunwayLab {
    struct Flight {
        var openedAt = 0.0
        /// Of the closest opponent when the mission opened, m.
        var nearest = Double.infinity
        /// Nobody appeared ahead of the player or close to the ground.
        var isTidy = true
        /// Goals were left alone until then.
        var isPatient = true
        var sortie: Sortie
        var calls: [String] = []
        var seconds = 0.0        // of computing
    }

    static func run(only filter: String, stopsAtOpening: Bool) {
        setvbuf(stdout, nil, _IOLBF, 0)
        for mission in Mission.all {
            let terrain = TheaterTerrain(theater: mission.theater)
            for spec in Roster.fighters(era: mission.theater.era, side: mission.side).map(\.spec)
            where spec.theater == mission.theater && (filter.isEmpty || mission.id.contains(filter) || spec.id == filter) {
                let flight = fly(mission, spec, on: terrain, stopsAtOpening: stopsAtOpening), report = flight.sortie.report
                print(String(format: "%@ %@ from %@: opened after %.0f s, opponents %.0f km away%@, %@ after %.0f s, %@%@  %.1f s",
                             mission.id, spec.id, flight.sortie.homeBase?.name ?? "nowhere", flight.openedAt, flight.nearest / 1_000,
                             flight.isTidy && flight.isPatient ? "" : " NOT TIDY", "\(report.fate)", report.duration,
                             report.succeeded ? "won" : report.failed ? "lost" : "open",
                             report.landing.map { String(format: ", %@ landing, sink %.1f", "\($0.grade)", $0.sink) } ?? "", flight.seconds))
                if flight.openedAt == 0 { print("    " + flight.calls.joined(separator: "\n    ")) }
            }
        }
    }

    static func fly(_ mission: Mission, _ spec: AircraftSpec, on terrain: any TerrainSource, seed: UInt64 = 3, stopsAtOpening: Bool = false) -> Flight {
        let began = DispatchTime.now().uptimeNanoseconds
        var flight = Flight(sortie: Sortie(mission, fighter: spec, terrain: terrain, start: .runway, seed: seed))
        guard var pilot = SortiePilot(flight.sortie) else { return flight }
        flight.calls = flight.sortie.calls.map(\.text)
        for _ in 0..<Int(2_700 / Sortie.tick) {
            let wasOpen = flight.sortie.hasOpened
            flight.sortie.step(player: pilot.command(for: flight.sortie, dt: Sortie.tick))
            flight.calls += flight.sortie.calls.map { String(format: "%.0f s ", flight.sortie.battle.time) + $0.text }
            if !wasOpen {
                if flight.sortie.hasOpened { note(&flight, in: mission) }
                flight.isPatient = flight.isPatient && flight.sortie.report.goals.allSatisfy { $0.status == .open }
            }
            if flight.sortie.isComplete || !flight.sortie.playerIsFlying || stopsAtOpening && wasOpen { break }
        }
        flight.seconds = Double(DispatchTime.now().uptimeNanoseconds - began) / 1e9
        return flight
    }

    private static func note(_ flight: inout Flight, in mission: Mission) {
        let battle = flight.sortie.battle, me = flight.sortie.player, ahead = simd_normalize(me.velocity)
        flight.openedAt = battle.time
        for craft in battle.combatants where craft.id != me.id {
            let offset = craft.position - me.position
            if craft.side != mission.side { flight.nearest = min(flight.nearest, simd_length(offset)) }
            let height = craft.position.y - battle.terrain.height(x: craft.position.x, z: craft.position.z)
            if height < 100 || flight.sortie.wingmen.contains(craft.id) && simd_dot(offset, ahead) > 0 { flight.isTidy = false }
        }
    }
}
