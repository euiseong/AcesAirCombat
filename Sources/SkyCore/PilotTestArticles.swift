import Foundation

/// Invented, armed aircraft for checking the computer pilots. They never appear in the game.
public extension AircraftSpec {
    private static let drillGun = GunMount(
        name: "Drill Gun", caliber: 12.7, count: 4, roundsPerGun: 300, roundsPerMinute: 750,
        muzzleVelocity: 850, projectileMass: 0.045
    )

    /// The ordinary test propeller fighter with four guns.
    static let drillProp = testProp.fitted(id: "drill-prop", name: "Drill Prop", guns: [drillGun])

    /// The ordinary test jet with four guns.
    static let drillJet = testJet.fitted(id: "drill-jet", name: "Drill Jet", guns: [drillGun])

    /// The test jet with two missiles that only see hot engines.
    static let drillMissileJet = testJet.fitted(
        id: "drill-missile-jet", name: "Drill Missile Jet", guns: [drillGun],
        missiles: [MissileLoad(missile: .drillHeatSeeker, count: 2)]
    )

    /// Light and slow, with a low wing loading.
    static let drillNimble = testProp.fitted(
        id: "drill-nimble", name: "Drill Nimble", guns: [drillGun],
        mass: MassSpec(zeroFuel: 2_100, fuelCapacity: 350),
        power: Curve([(0, 800_000), (5_000, 800_000), (8_000, 560_000), (11_000, 340_000)]), zeroLiftDrag: 0.023
    )

    /// Heavy and powerful: much faster than the nimble one, and a poor turner.
    static let drillHeavy = testProp.fitted(
        id: "drill-heavy", name: "Drill Heavy", guns: [drillGun],
        mass: MassSpec(zeroFuel: 5_000, fuelCapacity: 900),
        power: Curve([(0, 1_700_000), (5_000, 1_750_000), (8_000, 1_400_000), (11_000, 900_000)]), zeroLiftDrag: 0.020
    )

    /// A twin-engined bomber.
    static let drillBomber = AircraftSpec(
        id: "drill-bomber", name: "Drill Bomber", theater: .europe, side: .unitedStates, length: 20,
        mass: MassSpec(zeroFuel: 11_000, fuelCapacity: 2_500),
        aero: AeroSpec(
            wingArea: 60, span: 21, liftSlope: 4.8, maxLift: 1.45,
            maxLiftByMach: Curve([(0.3, 1), (0.7, 0.75)]),
            zeroLiftDrag: 0.026, waveDragByMach: Curve([(0.60, 0), (0.75, 0.03)]),
            inducedDragFactor: 0.055, maxG: 4, minG: -1.5,
            rollRateByIAS: Curve([(0, 0), (60, 15), (110, 25), (180, 15)]),
            pitchAuthorityByIAS: Curve([(120, 1), (180, 0.6)]),
            pitchFrequency: 2.0, adverseYaw: 0.02,
            flapLift: 0.6, flapDrag: 0.06, gearDrag: 0.03, airbrakeDrag: 0
        ),
        engine: .piston(PistonEngine(
            militaryPower: Curve([(0, 2_500_000), (5_000, 2_300_000), (8_000, 1_500_000)]),
            emergencyPower: Curve([(0, 2_700_000), (5_000, 2_400_000), (8_000, 1_500_000)]),
            emergencyLimit: 300, propDiameter: 4.6, propEfficiency: 0.82
        )),
        guns: [], missiles: []
    )

    private func fitted(
        id: String, name: String, guns: [GunMount], missiles: [MissileLoad] = [],
        mass: MassSpec? = nil, power: Curve? = nil, zeroLiftDrag: Double? = nil
    ) -> AircraftSpec {
        var engine = self.engine
        if let power, case .piston(let old) = engine {
            engine = .piston(PistonEngine(
                militaryPower: power, emergencyPower: power, emergencyLimit: 0,
                propDiameter: old.propDiameter, propEfficiency: old.propEfficiency
            ))
        }
        let aero = AeroSpec(
            wingArea: self.aero.wingArea, span: self.aero.span, liftSlope: self.aero.liftSlope, maxLift: self.aero.maxLift,
            maxLiftByMach: self.aero.maxLiftByMach, zeroLiftDrag: zeroLiftDrag ?? self.aero.zeroLiftDrag,
            waveDragByMach: self.aero.waveDragByMach, inducedDragFactor: self.aero.inducedDragFactor,
            maxG: self.aero.maxG, minG: self.aero.minG, rollRateByIAS: self.aero.rollRateByIAS,
            pitchAuthorityByIAS: self.aero.pitchAuthorityByIAS, pitchFrequency: self.aero.pitchFrequency,
            adverseYaw: self.aero.adverseYaw, flapLift: self.aero.flapLift, flapDrag: self.aero.flapDrag,
            gearDrag: self.aero.gearDrag, airbrakeDrag: self.aero.airbrakeDrag
        )
        return AircraftSpec(
            id: id, name: name, theater: theater, side: side, length: length,
            mass: mass ?? self.mass, aero: aero, engine: engine, guns: guns, missiles: missiles
        )
    }
}

public extension MissileSpec {
    static let drillHeatSeeker = MissileSpec(
        id: "drill-ir", name: "Drill Heat Seeker", guidance: .infrared, rearAspectOnly: true,
        launchMass: 75, burnoutMass: 55, motorThrust: 17_000, motorBurnTime: 2.2, dragArea: 0.02,
        maxG: 12, maxLaunchG: 2.5, trackingRate: 12, seekerHalfAngle: 12, gimbalLimit: 25,
        minRange: 900, maxRange: 3_000, fuzeRadius: 9, warheadMass: 4.5, reliability: 0.8
    )
}

public extension Missile {
    /// A missile already in the air, for checks that place one by hand.
    static func drill(position: Vec3, velocity: Vec3, shooter: CombatantID, target: CombatantID) -> Missile {
        Missile(position: position, velocity: velocity, spec: .drillHeatSeeker, shooter: shooter, target: target)
    }
}
