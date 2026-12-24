import Foundation

public extension Roster {
    /// The Pacific, 1944-1945. Figures marked "estimate" had no measured source.
    static let pacific: [HistoricalAircraft] = [f6f5, f4u1d, a6m5, ki84].map { $0.calibrated() }
}

// The Navy's chart speeds are for an aircraft with bomb racks. These are for a clean one, about 5% faster.
private let f6f5 = Figures(
    id: "f6f5", name: "F6F-5 Hellcat", theater: .pacific, side: .unitedStates,
    span: 13.06, length: 10.24, wingArea: 31.03,
    loadedMass: 5_779, fuel: 680, testMass: 5_779,
    maxLift: 1.50, maxLiftByMach: .pistonLift, dragRiseMach: 0.67, maxG: 6.6, minG: -3,
    rollRate: Curve([(0, 0), (85, 56), (123, 69), (165, 56), (197, 30)]),
    pitchAuthority: Curve([(170, 1), (211, 0.75)]),
    pitchFrequency: 3.4, adverseYaw: 0.02,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 1_480_000), (1_000, 1_470_000), (5_500, 1_372_000), (7_100, 1_245_000), (11_500, 700_000)]),
        emergencyPower: Curve([(0, 1_514_000), (4_000, 1_573_000), (5_500, 1_447_000), (7_100, 1_245_000), (11_500, 700_000)]),
        emergencyLimit: 300, propDiameter: 3.99, propEfficiency: 0.82
    )),
    guns: [.browningM2(count: 6, rounds: 400)],
    topSpeed: 149.0, topSpeedIsBoosted: true,
    published: [
        .speed(147.0, at: 0), .speed(171.6, at: 4_572, boosted: true), .speed(178.0, at: 7_132),
        .climb(15.1, boosted: true), .climb(14.5), .turn(16.5, at: 0, within: 0.2, boosted: true),
    ]
)

private let f4u1d = Figures(
    id: "f4u1d", name: "F4U-1D Corsair", theater: .pacific, side: .unitedStates,
    span: 12.50, length: 10.16, wingArea: 29.17,
    loadedMass: 5_522, fuel: 645, testMass: 5_522,
    maxLift: 1.40, maxLiftByMach: .pistonLift, dragRiseMach: 0.69, maxG: 7.4, minG: -3.5,
    rollRate: Curve([(0, 0), (77, 72), (103, 80), (154, 84), (180, 70), (206, 25)]),
    pitchAuthority: Curve([(165, 1), (206, 0.60)]),
    pitchFrequency: 3.5, adverseYaw: 0.03,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 1_491_000), (600, 1_491_000), (4_900, 1_342_000), (7_285, 1_230_000), (11_500, 700_000)]),
        emergencyPower: Curve([(0, 1_678_000), (3_800, 1_592_000), (5_200, 1_473_000), (6_100, 1_450_000), (7_285, 1_230_000), (11_500, 700_000)]),
        emergencyLimit: 300, propDiameter: 3.99, propEfficiency: 0.82
    )),
    guns: [.browningM2(count: 6, rounds: 400)],
    topSpeed: 160.0, topSpeedIsBoosted: true,
    published: [
        .speed(153.3, at: 0), .speed(182.8, at: 6_066, boosted: true), .speed(177.0, at: 7_285),
        .climb(17.1, boosted: true), .climb(15.2), .turn(17, at: 0, within: 0.2, boosted: true),
    ]
)

// The base Model 52. Short bursts of take-off power stand in for an emergency rating it did not have.
private let a6m5 = Figures(
    id: "a6m5", name: "A6M5 Zero", theater: .pacific, side: .opponent,
    span: 11.0, length: 9.12, wingArea: 21.30,
    loadedMass: 2_733, fuel: 418, testMass: 2_733,
    maxLift: 1.55, maxLiftByMach: .pistonLift, dragRiseMach: 0.64, maxG: 7, minG: -3.5,
    // From Australian tests of the short wing. The ailerons are close to immovable in a fast dive.
    rollRate: Curve([(0, 0), (77, 80), (90, 80), (103, 73), (112, 63), (123, 54), (134, 44), (156, 35), (180, 15)]),
    pitchAuthority: Curve([(125, 1), (185, 0.60)]),
    pitchFrequency: 4.0, adverseYaw: 0.02,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 770_000), (2_850, 809_000), (4_300, 740_000), (6_000, 721_000), (11_000, 360_000)]),
        emergencyPower: Curve([(0, 831_000), (2_850, 809_000), (4_300, 740_000), (6_000, 721_000), (11_000, 360_000)]),
        emergencyLimit: 180, propDiameter: 3.05, propEfficiency: 0.80
    )),
    guns: [.type99(count: 2, rounds: 100).placed(.wing), .type97(count: 2, rounds: 700)],
    topSpeed: 130, topSpeedIsBoosted: true,
    published: [
        .speed(153.4, at: 6_000),   // midway between the Japanese figure (156.9) and the US test (149.8)
        .climb(16.0, boosted: true), .turn(22, at: 0, within: 0.2, boosted: true),
    ]
)

// Wartime Japanese figures for service aircraft. The much faster American numbers were estimates.
private let ki84 = Figures(
    id: "ki84", name: "Ki-84 Hayate", theater: .pacific, side: .opponent,
    span: 11.24, length: 9.92, wingArea: 21.0,
    loadedMass: 3_750, fuel: 504, testMass: 3_750,
    maxLift: 1.35, maxLiftByMach: .pistonLift, dragRiseMach: 0.67, maxG: 7, minG: -3.5,
    // Estimate: a test pilot found it a little slower to roll than the Zero.
    rollRate: Curve([(0, 0), (90, 74), (112, 60), (134, 46), (180, 26)]),
    // The elevator was made heavy on purpose.
    pitchAuthority: Curve([(130, 1), (190, 0.60)]),
    pitchFrequency: 3.2, adverseYaw: 0.02,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 1_190_000), (2_300, 1_236_000), (4_200, 1_090_000), (6_500, 1_103_000), (11_000, 610_000)]),
        emergencyPower: Curve([(0, 1_361_000), (1_500, 1_320_000), (2_300, 1_236_000), (4_200, 1_090_000), (6_500, 1_103_000), (11_000, 610_000)]),
        emergencyLimit: 600, propDiameter: 3.05, propEfficiency: 0.80
    )),
    guns: [.ho5(count: 2, rounds: 150).placed(.wing), .ho103(count: 2, rounds: 350)],
    topSpeed: 145.3, topSpeedIsBoosted: true,
    published: [
        .speed(173.3, at: 6_500), .climb(13, at: 2_500, within: 0.25, boosted: true),   // average up to 5,000 m
        .turn(19, at: 0, within: 0.2, boosted: true),
    ]
)
