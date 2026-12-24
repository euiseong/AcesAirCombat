import Foundation

/// Invented aircraft with round numbers. They check the flight model itself,
/// independently of the historical data, and never appear in the game.
public extension AircraftSpec {
    static let testProp = AircraftSpec(
        id: "test-prop", name: "Test Prop", theater: .europe, side: .unitedStates, length: 10,
        mass: MassSpec(zeroFuel: 3_200, fuelCapacity: 500),
        aero: AeroSpec(
            wingArea: 22, span: 11.3, liftSlope: 4.8, maxLift: 1.45,
            maxLiftByMach: Curve([(0.3, 1), (0.7, 0.72)]),
            zeroLiftDrag: 0.020,
            waveDragByMach: Curve([(0.66, 0), (0.75, 0.012), (0.85, 0.060)]),
            inducedDragFactor: 0.069, maxG: 8, minG: -4,
            rollRateByIAS: Curve([(0, 0), (60, 45), (120, 90), (200, 50)]),
            pitchAuthorityByIAS: Curve([(150, 1), (220, 0.6)]),
            pitchFrequency: 3.6, adverseYaw: 0.02,
            flapLift: 0.5, flapDrag: 0.05, gearDrag: 0.025, airbrakeDrag: 0
        ),
        engine: .piston(PistonEngine(
            militaryPower: Curve([(0, 1_200_000), (5_000, 1_200_000), (8_000, 850_000), (11_000, 520_000)]),
            emergencyPower: Curve([(0, 1_350_000), (5_000, 1_300_000), (8_000, 850_000), (11_000, 520_000)]),
            emergencyLimit: 300, propDiameter: 3.3, propEfficiency: 0.84
        )),
        guns: [], missiles: []
    )

    static let testJet = AircraftSpec(
        id: "test-jet", name: "Test Jet", theater: .korea, side: .unitedStates, length: 10,
        mass: MassSpec(zeroFuel: 4_800, fuelCapacity: 1_000),
        aero: AeroSpec(
            wingArea: 25, span: 11, liftSlope: 4.0, maxLift: 1.2,
            maxLiftByMach: Curve([(0.4, 1), (0.9, 0.75)]),
            zeroLiftDrag: 0.013,
            waveDragByMach: Curve([(0.84, 0), (0.92, 0.012), (1.0, 0.040)]),
            inducedDragFactor: 0.080, maxG: 7.5, minG: -3,
            rollRateByIAS: Curve([(0, 0), (80, 50), (200, 130), (300, 90)]),
            pitchAuthorityByIAS: Curve(constant: 1),
            pitchFrequency: 3.2, adverseYaw: 0.03,
            flapLift: 0.4, flapDrag: 0.05, gearDrag: 0.025, airbrakeDrag: 0.05
        ),
        engine: .jet(JetEngine(
            dryThrust: 25_000, afterburnerThrust: 25_000, densityExponent: 0.85,
            dryThrustByMach: Curve([(0, 1), (0.4, 0.92), (0.9, 0.95)]),
            afterburnerThrustByMach: Curve(constant: 1),
            spoolTime: 8, dryFuelPerNewton: 3.0e-5, afterburnerFuelPerNewton: 3.0e-5
        )),
        guns: [], missiles: []
    )
}
