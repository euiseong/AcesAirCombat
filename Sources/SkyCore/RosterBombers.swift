import Foundation

public extension Roster {
    /// Flown by the computer only. Propeller size is one disc with the area of all of them.
    /// How badly their gunners aim is set so that about as many fighters are lost to each bomber as were in the records:
    /// in October 1943 some 0.6 for each B-17, over Korea fewer than one for each B-29, over Hanoi two in the whole campaign.
    static let bombers: [HistoricalAircraft] = [b17g, g4m, b29, b52d].map { $0.calibrated() }
}

private func turret(
    _ gun: GunMount, at place: Vec3, facing: Vec3, halfAngle: Double, aimError: Double = 40
) -> TurretSpec {
    TurretSpec(place: place, facing: facing, halfAngle: halfAngle, gun: gun, aimError: aimError)
}

private let ahead = Vec3(0, 0, -1), astern = Vec3(0, 0, 1), above = Vec3(0, 1, 0), below = Vec3(0, -1, 0)
private let leftward = Vec3(-1, 0, 0), rightward = Vec3(1, 0, 0)

private let bomberRoll = Curve([(0, 0), (80, 18), (130, 22), (240, 25)])

private let b17g = Figures(
    id: "b17g", name: "B-17G Flying Fortress", theater: .europe, side: .unitedStates,
    span: 31.62, length: 22.66, wingArea: 131.9,
    loadedMass: 26_150, fuel: 6_000, testMass: 23_723,
    maxLift: 1.55, maxLiftByMach: .pistonLift, dragRiseMach: 0.60, maxG: 3.5, minG: -1.5,
    rollRate: bomberRoll, pitchFrequency: 1.4,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 3_640_000), (7_620, 3_640_000), (11_000, 2_300_000)]),
        emergencyPower: Curve([(0, 3_640_000), (7_620, 3_640_000), (11_000, 2_300_000)]),
        emergencyLimit: 0, propDiameter: 7.06, propEfficiency: 0.80
    )),
    guns: [],
    turrets: [
        turret(.browningM2(count: 2, rounds: 365), at: Vec3(0, -1.0, -9.5), facing: ahead, halfAngle: 70, aimError: 54),
        turret(.browningM2(count: 2, rounds: 375), at: Vec3(0, 1.4, -5.5), facing: above, halfAngle: 88, aimError: 54),
        turret(.browningM2(count: 2, rounds: 500), at: Vec3(0, -1.5, 1.5), facing: below, halfAngle: 88, aimError: 54),
        turret(.browningM2(count: 1, rounds: 600), at: Vec3(-1.1, 0.2, 3.5), facing: leftward, halfAngle: 55, aimError: 66),
        turret(.browningM2(count: 1, rounds: 600), at: Vec3(1.1, 0.2, 3.5), facing: rightward, halfAngle: 55, aimError: 66),
        turret(.browningM2(count: 2, rounds: 500), at: Vec3(0, 0.3, 11.5), facing: astern, halfAngle: 45, aimError: 54),
    ],
    topSpeed: 132, topSpeedAltitude: 7_620,
    published: [.speed(100, at: 0, within: 0.08)]
)

private let g4m = Figures(
    id: "g4m", name: "G4M", theater: .pacific, side: .opponent,
    span: 24.89, length: 19.97, wingArea: 78.125,
    loadedMass: 9_500, fuel: 1_800, testMass: 9_500,
    maxLift: 1.50, maxLiftByMach: .pistonLift, dragRiseMach: 0.60, maxG: 4, minG: -1.5,
    rollRate: bomberRoll, pitchFrequency: 1.8,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 2_050_000), (2_000, 2_070_000), (4_200, 1_970_000), (9_000, 1_050_000)]),
        emergencyPower: Curve([(0, 2_280_000), (2_000, 2_070_000), (4_200, 1_970_000), (9_000, 1_050_000)]),
        emergencyLimit: 120, propDiameter: 4.8, propEfficiency: 0.80
    )),
    guns: [],
    turrets: [
        turret(.type97(count: 1, rounds: 700), at: Vec3(0, 0, -8.5), facing: ahead, halfAngle: 45, aimError: 30),
        turret(.type99(count: 1, rounds: 300), at: Vec3(0, 1.3, -1.0), facing: above, halfAngle: 85),
        turret(.type97(count: 2, rounds: 700), at: Vec3(0, 0.3, 3.5), facing: above, halfAngle: 88, aimError: 32),
        turret(.type99(count: 1, rounds: 480), at: Vec3(0, 0.2, 10.5), facing: astern, halfAngle: 40),
    ],
    topSpeed: 118.9, topSpeedAltitude: 4_200,
    published: []
)

private let b29 = Figures(
    id: "b29", name: "B-29 Superfortress", theater: .korea, side: .unitedStates,
    span: 43.05, length: 30.18, wingArea: 160.5,
    loadedMass: 54_000, fuel: 17_280, testMass: 45_359,
    maxLift: 1.60, maxLiftByMach: .pistonLift, dragRiseMach: 0.64, maxG: 3, minG: -1,
    rollRate: bomberRoll, pitchFrequency: 1.2,
    engine: .piston(PistonEngine(
        militaryPower: Curve([(0, 6_560_000), (7_620, 6_560_000), (11_500, 4_200_000)]),
        emergencyPower: Curve([(0, 6_560_000), (7_620, 6_560_000), (11_500, 4_200_000)]),
        emergencyLimit: 0, propDiameter: 10.1, propEfficiency: 0.80
    )),
    guns: [],
    // Remote sights that worked out the lead made these the best-aimed guns of their day, but against jets that was little.
    turrets: [
        turret(.browningM2(count: 4, rounds: 500), at: Vec3(0, 1.5, -9.0), facing: above, halfAngle: 88, aimError: 30),
        turret(.browningM2(count: 2, rounds: 500), at: Vec3(0, -1.5, -8.0), facing: below, halfAngle: 88, aimError: 30),
        turret(.browningM2(count: 2, rounds: 500), at: Vec3(0, 1.5, 6.0), facing: above, halfAngle: 88, aimError: 30),
        turret(.browningM2(count: 2, rounds: 500), at: Vec3(0, -1.5, 7.0), facing: below, halfAngle: 88, aimError: 30),
        turret(.browningM2(count: 2, rounds: 500), at: Vec3(0, 0.3, 15.5), facing: astern, halfAngle: 40, aimError: 30),
    ],
    topSpeed: 170.3, topSpeedAltitude: 7_620,
    published: []
)

private let b52d = Figures(
    id: "b52d", name: "B-52D Stratofortress", theater: .vietnam, side: .unitedStates,
    span: 56.39, length: 47.7, wingArea: 371.6, sweep: 35,
    loadedMass: 180_000, fuel: 94_000, testMass: 132_948,
    maxLift: 1.20, maxLiftByMach: .sweptLift, zeroLiftDrag: 0.0140, dragRiseMach: 0.80, maxG: 2, minG: -0.5,
    rollRate: Curve([(0, 0), (120, 12), (250, 16)]), pitchFrequency: 0.9, airbrakeDrag: 0.03,
    engine: .axialJet(373_600, densityExponent: 0.80, spoolTime: 10),
    guns: [],
    turrets: [turret(.browningM3(count: 4, rounds: 600), at: Vec3(0, 0.5, 25.0), facing: astern, halfAngle: 45, aimError: 45)],
    topSpeed: 285, topSpeedAltitude: 6_096,
    published: []
)
