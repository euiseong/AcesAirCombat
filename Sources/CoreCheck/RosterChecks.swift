import Foundation
import SkyCore

/// Compares each aircraft with its published figures. Only the sea-level speed was
/// used to build the model, so every other line is a genuine test of it.
func rosterChecks() {
    let clock = ContinuousClock()
    var roster: [HistoricalAircraft] = []
    let elapsed = clock.measure { roster = Roster.all }
    print("      roster of \(roster.count) calibrated in \(elapsed)")
    check("roster: ids are unique", Set(roster.map(\.spec.id)).count == roster.count)

    for aircraft in roster {
        let spec = aircraft.spec
        for figure in aircraft.published {
            let model = Performance(spec: spec, altitude: figure.altitude, mass: aircraft.testMass, boost: figure.boosted)
                .value(of: figure.quantity)
            let error = (model / figure.value - 1) * 100
            check("\(spec.name): \(figure.quantity.rawValue) at \(Int(figure.altitude)) m",
                  abs(error) <= figure.tolerance * 100,
                  String(format: "model %.1f, published %.1f, %+.1f%% (limit %.0f%%)", model, figure.value, error, figure.tolerance * 100))
        }
        let sea = Performance(spec: spec, altitude: 0, mass: aircraft.testMass)
        print(String(format: "      drag %.4f, stall %.0f m/s, best turn at %.0f m/s", spec.aero.zeroLiftDrag, sea.stallSpeed, sea.bestSustainedTurn.speed))
    }
}
