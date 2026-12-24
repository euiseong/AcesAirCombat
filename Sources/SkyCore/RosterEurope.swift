import Foundation

public extension Roster {
    /// Western Europe, 1944-1945. Figures marked "estimate" had no measured source.
    static let europe: [HistoricalAircraft] = [p51d, p47d, bf109g, fw190d9].map { $0.calibrated() }
}

// Full wing tanks and part of the fuselage tank, as flown in the June 1945 performance test.
// The often quoted 8 g holds for a much lighter aircraft.
private let p51d = Figures(
    id: "p51d", name: "P-51D Mustang", theater: .europe, side: .unitedStates,
    span: 11.28, length: 9.83, wingArea: 21.83,
    loadedMass: 4_427, fuel: 570, testMass: 4_427,
    maxLift: 1.50, maxLiftByMach: .pistonLift, dragRiseMach: 0.70, maxG: 6.6, minG: -3.3,
    rollRate: Curve([(0, 0), (83, 65), (140, 93), (179, 78), (226, 50)]),
    pitchAuthority: Curve([(170, 1), (226, 0.75)]),
    pitchFrequency: 3.6, adverseYaw: 0.02,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 1_111_000), (4_000, 1_140_000), (5_200, 960_000), (8_500, 960_000), (12_000, 600_000)]),
        emergencyPower: Curve([(0, 1_283_000), (3_050, 1_290_000), (4_900, 1_080_000), (7_900, 1_051_000), (12_000, 600_000)]),
        emergencyLimit: 300, propDiameter: 3.40, propEfficiency: 0.82
    )),
    guns: [.browningM2(count: 2, rounds: 400), .browningM2(count: 4, rounds: 270)],
    topSpeed: 167.6, topSpeedIsBoosted: true,
    published: [
        .speed(162.7, at: 0), .speed(186.4, at: 3_048, boosted: true), .speed(197.6, at: 7_925, boosted: true),
        .climb(18.3, boosted: true), .climb(14.9, at: 3_048, boosted: true), .turn(17.5, at: 500, within: 0.2, boosted: true),
    ]
)

// The turbosupercharger holds sea-level power to about 7,600 m.
private let p47d = Figures(
    id: "p47d", name: "P-47D Thunderbolt", theater: .europe, side: .unitedStates,
    span: 12.43, length: 11.02, wingArea: 27.87,
    loadedMass: 5_988, fuel: 1_007, testMass: 5_988,
    maxLift: 1.45, maxLiftByMach: .pistonLift, dragRiseMach: 0.68, maxG: 8, minG: -4,
    rollRate: Curve([(0, 0), (83, 66), (116, 83), (145, 72), (179, 63), (224, 45)]),
    pitchAuthority: Curve([(170, 1), (224, 0.70)]),
    pitchFrequency: 3.1, adverseYaw: 0.03,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 1_491_000), (9_000, 1_491_000), (12_500, 920_000)]),
        emergencyPower: Curve([(0, 1_939_000), (7_600, 1_939_000), (9_500, 1_520_000), (12_500, 920_000)]),
        emergencyLimit: 300, propDiameter: 3.96, propEfficiency: 0.82
    )),
    guns: [.browningM2(count: 8, rounds: 425)],
    topSpeed: 152, topSpeedIsBoosted: true,   // estimate for 65 inHg from a test at 70
    published: [
        .speed(196.3, at: 7_681, boosted: true), .speed(186.9, at: 9_022),
        .climb(16.0, boosted: true), .climb(16.6, at: 3_048, boosted: true), .climb(11.0, at: 3_048),
        .turn(16.5, at: 500, within: 0.2, boosted: true),
    ]
)

// G-6 with the DB 605A, the best documented version.
private let bf109g = Figures(
    id: "bf109g", name: "Bf 109G-6", theater: .europe, side: .opponent,
    span: 9.92, length: 8.95, wingArea: 16.05,
    loadedMass: 3_200, fuel: 296, testMass: 3_150,
    maxLift: 1.50, maxLiftByMach: .pistonLift, oswald: 0.78, dragRiseMach: 0.67, maxG: 6.7, minG: -3.5,
    rollRate: Curve([(0, 0), (90, 70), (135, 83), (156, 75), (208, 35)]),
    // Elevator and ailerons grow very heavy in a fast dive.
    pitchAuthority: Curve([(140, 1), (180, 0.70), (208, 0.45)]),
    pitchFrequency: 3.8, adverseYaw: 0.03,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 964_000), (2_100, 1_000_000), (6_500, 905_000), (12_000, 420_000)]),
        emergencyPower: Curve([(0, 1_085_000), (2_100, 1_140_000), (6_400, 997_000), (12_000, 440_000)]),
        emergencyLimit: 180, propDiameter: 3.0, propEfficiency: 0.82
    )),
    guns: [.mg151(count: 1, rounds: 200, synchronized: false), .mg131(count: 2, rounds: 300)],
    topSpeed: 147, topSpeedIsBoosted: true,
    published: [
        .speed(178, at: 6_450, boosted: true),
        .climb(17.5),   // from a slightly lighter G, so the G-6 should fall short of it
        .climb(21, within: 0.2, boosted: true), .turn(16.7, at: 1_000, boosted: true),
    ]
)

private let fw190d9 = Figures(
    id: "fw190d9", name: "Fw 190D-9", theater: .europe, side: .opponent,
    span: 10.51, length: 10.19, wingArea: 18.3,
    loadedMass: 4_300, fuel: 474, testMass: 4_300,
    maxLift: 1.40, maxLiftByMach: .pistonLift, dragRiseMach: 0.67, maxG: 7, minG: -3.5,
    rollRate: Curve([(0, 0), (83, 110), (114, 137), (159, 80), (210, 45)]),
    pitchAuthority: Curve([(168, 1), (210, 0.65)]),
    pitchFrequency: 3.7, adverseYaw: 0.05,
    // Emergency power uses water-methanol injection.
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 1_287_000), (3_300, 1_250_000), (4_200, 1_130_000), (6_300, 1_150_000), (12_000, 520_000)]),
        emergencyPower: Curve([(0, 1_508_000), (2_500, 1_510_000), (3_700, 1_330_000), (5_700, 1_300_000), (6_500, 1_150_000), (12_000, 520_000)]),
        emergencyLimit: 600, propDiameter: 3.50, propEfficiency: 0.82
    )),
    guns: [.mg151(count: 2, rounds: 250, synchronized: true).placed(.wingRoot), .mg131(count: 2, rounds: 475)],
    topSpeed: 164.2, topSpeedIsBoosted: true,
    published: [
        .speed(152.5, at: 0), .speed(182, at: 6_300),   // measured; the faster factory figures were calculated
        .climb(16.9), .turn(16.4, at: 1_000, boosted: true),
    ]
)
