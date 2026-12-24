import Foundation

/// Invented weapons with round numbers. They check guns, missiles and damage independently of the
/// historical data, and never appear in the game.
public extension GunMount {
    static let testMachineGuns = GunMount(
        name: "Test Machine Guns", caliber: 12.7, count: 6, roundsPerGun: 400, roundsPerMinute: 800,
        muzzleVelocity: 880, projectileMass: 0.045, placement: .wing)

    static let testCannon = GunMount(
        name: "Test Cannon", caliber: 20, count: 2, roundsPerGun: 200, roundsPerMinute: 600,
        muzzleVelocity: 850, projectileMass: 0.125, placement: .nose)

    static let testHeavyCannon = GunMount(
        name: "Test Heavy Cannon", caliber: 37, count: 1, roundsPerGun: 40, roundsPerMinute: 400,
        muzzleVelocity: 700, projectileMass: 0.7, placement: .nose)

    /// 2.5 rounds in every step.
    static let testRotary = GunMount(
        name: "Test Rotary", caliber: 20, count: 1, roundsPerGun: 4_000, roundsPerMinute: 18_000,
        muzzleVelocity: 1_000, projectileMass: 0.1, placement: .nose)

    /// So heavy that drag hardly matters, and it goes exactly where it is aimed.
    static let testIronBall = GunMount(
        name: "Test Iron Ball", caliber: 20, count: 1, roundsPerGun: 10, roundsPerMinute: 60,
        muzzleVelocity: 800, projectileMass: 10, placement: .nose, dispersion: 0, explosiveMass: 0)

    /// Exactly aimed 12.7 mm rounds, one at a time.
    static let testMarksman = GunMount(
        name: "Test Marksman", caliber: 12.7, count: 1, roundsPerGun: 100, roundsPerMinute: 60,
        muzzleVelocity: 880, projectileMass: 0.045, placement: .nose, dispersion: 0)
}

public extension MissileSpec {
    static let testHeatSeeker = MissileSpec(
        id: "test-heat-seeker", name: "Test Heat Seeker", guidance: .infrared, rearAspectOnly: true,
        launchMass: 75, burnoutMass: 50, motorThrust: 16_000, motorBurnTime: 2.5, dragArea: 0.008,
        maxG: 11, maxLaunchG: 2, trackingRate: 12, seekerHalfAngle: 5, gimbalLimit: 25,
        minRange: 800, maxRange: 2_500, fuzeRadius: 8, warheadMass: 5, reliability: 1)

    static let testRadarMissile = MissileSpec(
        id: "test-radar-missile", name: "Test Radar Missile", guidance: .semiActiveRadar, rearAspectOnly: false,
        launchMass: 200, burnoutMass: 140, motorThrust: 34_000, motorBurnTime: 3, dragArea: 0.02,
        maxG: 20, maxLaunchG: 4, trackingRate: 20, seekerHalfAngle: 15, gimbalLimit: 45,
        minRange: 1_500, maxRange: 5_000, fuzeRadius: 12, warheadMass: 30, reliability: 1)

    /// The same missile with some of its limits changed.
    func with(reliability: Double? = nil, maxG: Double? = nil, trackingRate: Double? = nil, gimbalLimit: Double? = nil) -> MissileSpec {
        MissileSpec(
            id: id, name: name, guidance: guidance, rearAspectOnly: rearAspectOnly, launchMass: launchMass,
            burnoutMass: burnoutMass, motorThrust: motorThrust, motorBurnTime: motorBurnTime, dragArea: dragArea,
            maxG: maxG ?? self.maxG, maxLaunchG: maxLaunchG, trackingRate: trackingRate ?? self.trackingRate,
            seekerHalfAngle: seekerHalfAngle, gimbalLimit: gimbalLimit ?? self.gimbalLimit, minRange: minRange, maxRange: maxRange, fuzeRadius: fuzeRadius,
            warheadMass: warheadMass, reliability: reliability ?? self.reliability)
    }
}

public extension AircraftSpec {
    /// The same aircraft with other weapons.
    func carrying(guns: [GunMount] = [], missiles: [(MissileSpec, Int)] = []) -> AircraftSpec {
        AircraftSpec(
            id: id, name: name, theater: theater, side: side, length: length, mass: mass, aero: aero, engine: engine,
            guns: guns, missiles: missiles.map { MissileLoad(missile: $0.0, count: $0.1) })
    }

    /// Four engines, 22.5 tonnes in combat trim.
    static let testBomber = AircraftSpec(
        id: "test-bomber", name: "Test Bomber", theater: .europe, side: .opponent, length: 22,
        mass: MassSpec(zeroFuel: 20_000, fuelCapacity: 5_000),
        aero: AeroSpec(
            wingArea: 130, span: 32, liftSlope: 5, maxLift: 1.5, maxLiftByMach: Curve(constant: 1),
            zeroLiftDrag: 0.026, waveDragByMach: Curve([(0.6, 0), (0.75, 0.03)]), inducedDragFactor: 0.05,
            maxG: 3, minG: -1, rollRateByIAS: Curve([(0, 0), (100, 20)]), pitchAuthorityByIAS: Curve(constant: 1),
            pitchFrequency: 1.5, adverseYaw: 0.02, flapLift: 0.6, flapDrag: 0.05, gearDrag: 0.02, airbrakeDrag: 0
        ),
        engine: .piston(PistonEngine(
            militaryPower: Curve([(0, 3_600_000), (7_000, 3_600_000), (10_000, 2_200_000)]),
            emergencyPower: Curve([(0, 3_600_000), (7_000, 3_600_000), (10_000, 2_200_000)]),
            emergencyLimit: 0, propDiameter: 7, propEfficiency: 0.82
        )),
        guns: [], missiles: []
    )
}
