import Foundation

public extension Mission {
    /// Why this fighter is a poor choice here, or nil. Told before the sortie: anybody may still fly it.
    func drawback(of fighter: AircraftSpec) -> String? { Roster.drawbacks[id]?[fighter.id]?.wrappedValue }

    /// Those of the player's side and theater that have no such drawback.
    var suitedFighters: [AircraftSpec] {
        Roster.fighters(era: theater.era, side: side).map(\.spec).filter { $0.theater == theater && drawback(of: $0) == nil }
    }
}

public extension Roster {
    /// By mission and fighter, with the reason. A pair belongs here if computer pilots, half of them beginners and half of
    /// ordinary skill, win less than a third of 30 sorties with it while another fighter wins at least twice as many:
    /// `CoreCheck balance 15` measures it. As the missions are now, that is true of none.
    static let drawbacks: [String: [String: Phrase]] = [:]
}
