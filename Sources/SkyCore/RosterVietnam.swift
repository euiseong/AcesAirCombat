import Foundation

public extension Roster {
    /// Vietnam, 1965-1972. Figures marked "estimate" had no measured source.
    static let vietnam: [HistoricalAircraft] = [f4e, f8e, f105d, mig17f, mig19, mig21].map { $0.calibrated() }
}

// Drag from lift is set above its low-lift value on every aircraft here, because it grows in hard turns.
// Afterburner thrust near Mach 2 was set from the top speed at height, so that figure is a fit, not a test.

// The hard wing of 1972; slats came too late for its fights with MiGs.
// Its limit fell from 8.4 g at low Mach numbers to 7.3 g at Mach 0.9; one value in between stands for both.
private let f4e = Figures(
    id: "f4e", name: "F-4E Phantom II", theater: .vietnam, side: .unitedStates,
    span: 11.71, length: 19.20, wingArea: 49.24, sweep: 45,
    loadedMass: 20_185, fuel: 5_879, testMass: 17_245,
    maxLift: 0.97, maxLiftByMach: Curve([(0.20, 1), (0.55, 0.88), (0.90, 0.82), (1.2, 0.70), (2.0, 0.45)]),
    oswald: 0.70, zeroLiftDrag: 0.0224, dragRiseMach: 0.90, isSupersonic: true, maxG: 7.8, minG: -3,
    rollRate: Curve([(0, 0), (130, 110), (200, 180), (272, 214), (340, 170), (400, 60)]),   // estimate
    pitchFrequency: 3.0, adverseYaw: 0.07, airbrakeDrag: 0.05,
    engine: .afterburningJet(dry: 105_600, wet: 159_200, spoolTime: 5, transonic: 1.12, peak: 2.0),
    guns: [.m61(rounds: 639)],
    missiles: [MissileLoad(missile: .aim7e2, count: 4), MissileLoad(missile: .aim9j, count: 4)],
    topSpeed: 408.6, topSpeedIsBoosted: true,
    published: [
        .speed(639, at: 10_973, boosted: true), .climb(210, boosted: true),
        .turn(14.8, at: 0, within: 0.2, boosted: true), .turn(8.3, at: 6_096, within: 0.15, boosted: true),
    ]
)

private let f8e = Figures(
    id: "f8e", name: "F-8E Crusader", theater: .vietnam, side: .unitedStates,
    span: 10.87, length: 16.61, wingArea: 34.84, sweep: 42,
    loadedMass: 13_287, fuel: 3_974, testMass: 11_300,
    maxLift: 0.96, maxLiftByMach: Curve([(0.30, 1), (0.60, 0.94), (0.90, 0.82), (1.2, 0.65), (1.8, 0.45)]),
    oswald: 0.50, zeroLiftDrag: 0.0133, dragRiseMach: 0.86, isSupersonic: true, maxG: 6.4, minG: -3,
    rollRate: Curve([(0, 0), (120, 90), (200, 170), (270, 185), (340, 130)]),   // estimate
    pitchFrequency: 3.3, adverseYaw: 0.08, airbrakeDrag: 0.05,
    engine: .afterburningJet(dry: 50_700, wet: 80_070, spoolTime: 7, transonic: 0.97, peak: 2.25),
    guns: [.coltMk12(count: 4, rounds: 125)],
    missiles: [MissileLoad(missile: .aim9d, count: 2)],
    topSpeed: 340, topSpeedIsBoosted: true,   // estimate: pilots could not reliably pass Mach 1 low down
    published: [
        .speed(506, at: 10_668, boosted: true), .climb(138, boosted: true),
        .turn(14.5, at: 0, within: 0.2, boosted: true), .turn(9.9, at: 4_572, within: 0.2, boosted: true),
    ]
)

private let f105d = Figures(
    id: "f105d", name: "F-105D Thunderchief", theater: .vietnam, side: .unitedStates,
    span: 10.65, length: 19.63, wingArea: 35.77, sweep: 45,
    loadedMass: 18_450, fuel: 4_570, testMass: 16_165,
    maxLift: 0.92, maxLiftByMach: Curve([(0.80, 1), (0.95, 0.92), (1.2, 0.78), (2.0, 0.50)]),
    oswald: 0.48, zeroLiftDrag: 0.0180, dragRiseMach: 0.90, isSupersonic: true, maxG: 8, minG: -3,
    rollRate: Curve([(0, 0), (130, 85), (204, 145), (272, 200), (350, 150), (400, 90)]),   // estimate
    pitchFrequency: 2.8, adverseYaw: 0.03, airbrakeDrag: 0.07,
    engine: .afterburningJet(dry: 71_600, wet: 109_000, spoolTime: 6, transonic: 1.12, peak: 2.1),
    guns: [.m61(rounds: 1_028)],
    missiles: [MissileLoad(missile: .aim9b, count: 2)],
    topSpeed: 373.7, topSpeedIsBoosted: true,
    published: [
        .speed(622, at: 10_670, boosted: true), .climb(175, within: 0.2, boosted: true),
        .turn(10.5, at: 0, within: 0.2, boosted: true), .turn(6.9, at: 4_572, within: 0.2, boosted: true),
    ]
)

private let mig17f = Figures(
    id: "mig17f", name: "MiG-17F", theater: .vietnam, side: .opponent,
    span: 9.628, length: 11.26, wingArea: 22.6, sweep: 45,
    loadedMass: 5_340, fuel: 1_170, testMass: 4_967,
    maxLift: 1.10, maxLiftByMach: Curve([(0.40, 1), (0.75, 0.85), (0.90, 0.70), (1.0, 0.55)]),
    oswald: 0.80, zeroLiftDrag: 0.016, dragRiseMach: 0.88, isSupersonic: true, maxG: 8, minG: -3.5,
    // Only the ailerons are powered. Above 230 m/s both hands are needed.
    rollRate: Curve([(0, 0), (110, 90), (165, 130), (231, 50), (300, 18)]),
    pitchAuthority: Curve([(180, 1), (231, 0.70), (290, 0.42)]),
    pitchFrequency: 3.6, adverseYaw: 0.05, airbrakeDrag: 0.06,
    engine: .centrifugalJet(25_500, afterburner: 33_150),
    guns: [.n37(rounds: 40), .nr23(count: 2, rounds: 80)],
    // Near the ground wing drop, not thrust, set its limit, so drag is solved from the speed at 3,000 m.
    topSpeed: 318, topSpeedAltitude: 3_000, topSpeedIsBoosted: true,
    published: [
        .speed(305.6, at: 0, boosted: true), .speed(297.5, at: 10_000, boosted: true), .climb(65, within: 0.2, boosted: true),   // weight not stated
        .turn(11.9, at: 6_096, boosted: true), .turn(19, at: 0, within: 0.2, boosted: true),
    ]
)

// The Chinese-built J-6 that North Vietnam flew from 1969.
private let mig19 = Figures(
    id: "mig19", name: "MiG-19 (J-6)", theater: .vietnam, side: .opponent,
    span: 9.0, length: 12.54, wingArea: 25.0, sweep: 55,
    loadedMass: 7_560, fuel: 1_800, testMass: 6_660,
    maxLift: 1.0, maxLiftByMach: Curve([(0.40, 1), (0.80, 0.88), (1.0, 0.70), (1.35, 0.50)]),
    oswald: 0.66, zeroLiftDrag: 0.017, dragRiseMach: 0.88, isSupersonic: true, maxG: 8, minG: -3.5,
    rollRate: Curve([(0, 0), (130, 110), (200, 160), (280, 110), (330, 60)]),   // estimate
    pitchFrequency: 3.4, adverseYaw: 0.05, airbrakeDrag: 0.05,
    engine: .afterburningJet(dry: 51_000, wet: 63_600, spoolTime: 8, transonic: 1.02, peak: 1.8),
    guns: [.nr30(count: 2, rounds: 70).placed(.wingRoot), .nr30(count: 1, rounds: 55)],
    topSpeed: 403, topSpeedAltitude: 10_000, topSpeedIsBoosted: true,   // the sea-level speed is an estimate
    published: [
        .speed(320, at: 0, within: 0.1, boosted: true), .climb(178, boosted: true),
        .turn(19.5, at: 0, within: 0.2, boosted: true), .turn(11.5, at: 6_096, within: 0.2, boosted: true),
    ]
)

// The MF, which joined the 921st Regiment in 1972 with a built-in gun.
// Climb is not checked: published rates run from 107 to 204 m/s, for loads that are not stated.
private let mig21 = Figures(
    id: "mig21", name: "MiG-21MF", theater: .vietnam, side: .opponent,
    span: 7.154, length: 14.10, wingArea: 23.0, sweep: 49,
    loadedMass: 8_200, fuel: 2_200, testMass: 7_100,
    maxLift: 1.28, maxLiftByMach: Curve([(0.20, 1), (0.72, 0.85), (0.95, 0.74), (1.2, 0.60), (2.0, 0.35)]),
    oswald: 0.62, zeroLiftDrag: 0.019, dragRiseMach: 0.90, isSupersonic: true, maxG: 8, minG: -3.5,
    // An American pilot who flew against one judged its roll rate about half that of his F-8.
    rollRate: Curve([(0, 0), (120, 60), (200, 95), (270, 95), (340, 65)]),
    // At low level it cannot be pitched quickly above about 260 m/s.
    pitchAuthority: Curve([(230, 1), (300, 0.60)]),
    pitchFrequency: 3.2, adverseYaw: 0.04, airbrakeDrag: 0.05,
    engine: .afterburningJet(dry: 39_900, wet: 63_700, spoolTime: 9, transonic: 1.10, peak: 2.0),
    guns: [.gsh23(rounds: 200)],
    missiles: [MissileLoad(missile: .r3s, count: 2)],
    topSpeed: 361, topSpeedIsBoosted: true,
    published: [
        .speed(619, at: 13_000, boosted: true),
        .turn(14.6, at: 0, within: 0.2, boosted: true), .turn(9.7, at: 4_572, within: 0.2, boosted: true),
    ]
)
