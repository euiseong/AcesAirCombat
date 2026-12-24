import Foundation

public enum Roster {
    public static var all: [HistoricalAircraft] { europe + pacific + korea + vietnam + bombers }
}

public extension Roster {
    /// Korea, 1950-1953. Figures marked "estimate" had no measured source.
    static let korea: [HistoricalAircraft] = [f86f, f80c, f9f2, mig15bis, la11, yak9p].map { $0.calibrated() }
}

// The solid "6-3" wing that reached Korea in September 1952, without slats.
// The Mach number where drag rises was set from the speed at 10,668 m, so that figure is a fit, not a test.
private let f86f = Figures(
    id: "f86f", name: "F-86F Sabre", theater: .korea, side: .unitedStates,
    span: 11.31, length: 11.43, wingArea: 28.1, sweep: 35,
    loadedMass: 6_858, fuel: 1_283, testMass: 6_446,
    maxLift: 0.95, maxLiftByMach: .sabreLift, zeroLiftDrag: 0.0132, dragRiseMach: 0.89, maxG: 7, minG: -3,
    rollRate: Curve([(0, 0), (129, 120), (150, 137), (250, 137), (310, 115)]),   // recorded on the F-86A
    pitchFrequency: 3.8, adverseYaw: 0.02, airbrakeDrag: 0.06,
    engine: .axialJet(26_300, densityExponent: 0.88, spoolTime: 11),
    guns: [.browningM3(count: 6, rounds: 267)],
    topSpeed: 310.7,
    published: [.speed(271.8, at: 10_668), .climb(45.7), .turn(18, at: 0, within: 0.2)]
)

private let f80c = Figures(
    id: "f80c", name: "F-80C Shooting Star", theater: .korea, side: .unitedStates,
    span: 11.81, length: 10.49, wingArea: 22.07,
    loadedMass: 5_534, fuel: 1_253, testMass: 5_534,
    maxLift: 1.10, maxLiftByMach: .straightJetLift, zeroLiftDrag: 0.0134, dragRiseMach: 0.70, maxG: 7.3, minG: -3,
    rollRate: Curve([(0, 0), (129, 113), (180, 135), (230, 130), (265, 105)]),
    pitchFrequency: 3.2, adverseYaw: 0.01, airbrakeDrag: 0.05,
    engine: .centrifugalJet(20_500),
    guns: [.browningM3(count: 6, rounds: 300)],
    topSpeed: 265.5,
    published: [.speed(242.7, at: 7_620), .climb(34.9), .turn(18.5, at: 0, within: 0.2)]
)

// Fixed tip tanks are part of the aircraft, so they and their fuel are always carried.
private let f9f2 = Figures(
    id: "f9f2", name: "F9F-2 Panther", theater: .korea, side: .unitedStates,
    span: 11.58, length: 11.41, wingArea: 23.2,
    loadedMass: 7_460, fuel: 2_515, testMass: 6_457,
    maxLift: 1.20, maxLiftByMach: .straightJetLift, zeroLiftDrag: 0.0155, dragRiseMach: 0.69, maxG: 7.5, minG: -3,
    rollRate: Curve([(0, 0), (129, 110), (220, 120), (257, 95)]),
    pitchFrequency: 3.1, adverseYaw: 0.01, airbrakeDrag: 0.05,
    engine: .centrifugalJet(22_200),
    guns: [.hispanoM3(count: 4, rounds: 190)],
    topSpeed: 257,
    published: [.climb(30.5, within: 0.2), .turn(16.5, at: 0, within: 0.2)]
)

private let mig15bis = Figures(
    id: "mig15bis", name: "MiG-15bis", theater: .korea, side: .opponent,
    span: 10.085, length: 10.10, wingArea: 20.6, sweep: 35,
    loadedMass: 5_000, fuel: 1_170, testMass: 4_960,
    maxLift: 1.05, maxLiftByMach: .migLift, oswald: 0.70, zeroLiftDrag: 0.015, dragRiseMach: 0.80,
    maxG: 6.5, minG: -3.5,   // the airframe took 8, but its pilots flew without g-suits
    rollRate: Curve([(0, 0), (129, 95), (257, 80), (300, 45)]),
    // Unpowered elevators: heavy at high speed, where the Sabre's flying tail keeps working.
    pitchAuthority: Curve([(200, 1), (260, 0.75), (300, 0.50)]),
    pitchFrequency: 3.4, adverseYaw: 0.06, airbrakeDrag: 0.04,
    engine: .centrifugalJet(26_500),
    guns: [.n37(rounds: 40), .nr23(count: 2, rounds: 80)],
    topSpeed: 298.9,
    published: [
        .speed(290.3, at: 5_000), .speed(274.2, at: 10_000),
        .climb(50.0), .climb(35.2, at: 5_000), .climb(20.8, at: 10_000),
        // These two do not fit one wing: thinner air alone explains only half of the drop. The model stays between them.
        .turn(17.4, at: 2_000, within: 0.18), .turn(10.6, at: 5_000, within: 0.18),
    ]
)

private let la11 = Figures(
    id: "la11", name: "La-11", theater: .korea, side: .opponent,
    span: 9.80, length: 8.62, wingArea: 17.6,
    loadedMass: 3_730, fuel: 846, testMass: 3_730,
    maxLift: 1.33, maxLiftByMach: .pistonLift, dragRiseMach: 0.66, maxG: 7.5, minG: -3.5,
    rollRate: Curve([(0, 0), (60, 55), (111, 95), (167, 85), (210, 45)]),
    pitchAuthority: Curve([(150, 1), (210, 0.65)]),
    pitchFrequency: 3.7, adverseYaw: 0.05,
    // Critical altitudes are raised a little from the bench figures by ram air.
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 1_074_000), (1_800, 1_214_000), (3_400, 1_040_000), (6_200, 1_052_000), (10_000, 640_000)]),
        emergencyPower: Curve([(0, 1_361_000), (1_000, 1_361_000), (2_000, 1_214_000), (3_400, 1_040_000), (6_200, 1_052_000), (10_000, 640_000)]),
        emergencyLimit: 600, propDiameter: 3.1, propEfficiency: 0.82
    )),
    guns: [.ns23(count: 3, rounds: 75).placed(.nose)],
    topSpeed: 156.1,
    published: [.speed(187.2, at: 6_200), .climb(17.5, within: 0.2, boosted: true), .turn(14.7, at: 1_000)]
)

// The postwar all-metal aircraft with the VK-107A, not the 1944 prototype of the same name.
private let yak9p = Figures(
    id: "yak9p", name: "Yak-9P", theater: .korea, side: .opponent,
    span: 9.74, length: 8.55, wingArea: 17.15,
    loadedMass: 3_550, fuel: 495, testMass: 3_550,
    maxLift: 1.35, maxLiftByMach: .pistonLift, dragRiseMach: 0.66, maxG: 7.5, minG: -3.5,
    rollRate: Curve([(0, 0), (60, 60), (111, 100), (167, 85), (205, 45)]),
    pitchAuthority: Curve([(150, 1), (205, 0.65)]),
    pitchFrequency: 4.0, adverseYaw: 0.04,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 1_103_000), (1_400, 1_140_000), (2_700, 1_010_000), (5_000, 1_066_000), (10_000, 560_000)]),
        emergencyPower: Curve([(0, 1_214_000), (1_000, 1_214_000), (1_600, 1_140_000), (2_700, 1_010_000), (5_000, 1_066_000), (10_000, 560_000)]),
        emergencyLimit: 300, propDiameter: 3.0, propEfficiency: 0.82
    )),
    guns: [.b20(count: 1, rounds: 115, synchronized: false), .b20(count: 2, rounds: 120, synchronized: true)],
    topSpeed: 163.9,
    published: [.speed(183.3, at: 5_000), .climb(18.5, within: 0.2, boosted: true), .turn(17.1, at: 1_000)]
)
