import Foundation

/// How maximum lift fades with Mach number, by type of wing.
extension Curve {
    static let sweptLift = Curve([(0.60, 1), (0.70, 0.96), (0.80, 0.90), (0.90, 0.76), (1.0, 0.62)])
    /// The later Sabre wing with its longer leading edge, made to turn hard at high Mach numbers.
    static let sabreLift = Curve([(0.60, 1), (0.70, 1), (0.80, 0.97), (0.90, 0.86), (1.0, 0.68)])
    /// Shaking and wandering set in early on the MiG-15 and keep the pilot from using the whole wing.
    static let migLift = Curve([(0.60, 1), (0.70, 0.93), (0.80, 0.78), (0.88, 0.58), (1.0, 0.45)])
    static let straightJetLift = Curve([(0.45, 1), (0.60, 0.90), (0.70, 0.76), (0.80, 0.50)])
    static let pistonLift = Curve([(0.30, 1), (0.50, 0.90), (0.65, 0.72), (0.78, 0.45)])
}

/// Thrust in flight as a share of static thrust.
private extension Curve {
    static let axialRam = Curve([(0, 1), (0.35, 0.94), (0.70, 0.95), (0.95, 0.99), (1.4, 1.10)])
    static let centrifugalRam = Curve([(0, 1), (0.25, 0.91), (0.45, 0.86), (0.80, 0.87), (0.95, 0.90)])

    /// - Parameters:
    ///   - transonic: share of static thrust at Mach 0.9
    ///   - peak: share at Mach 2.1, where ram air does much of the compressor's work
    static func afterburnerRam(transonic: Double, peak: Double) -> Curve {
        Curve([
            (0, 1), (0.3, lerp(1, transonic, 0.1)), (0.9, transonic), (1.2, lerp(transonic, peak, 0.22)),
            (1.6, lerp(transonic, peak, 0.62)), (2.1, peak), (2.5, peak * 0.80),
        ])
    }
}

extension Powerplant {
    /// Share of the test-bench thrust left once the engine sits behind real intake ducts.
    /// Known for the MiG-15bis (2,500 of 2,700 kgf); assumed for the other jets.
    private static let installed = 0.93

    static func axialJet(_ thrust: Double, densityExponent: Double, spoolTime: Double) -> Powerplant {
        .jet(JetEngine(
            dryThrust: thrust, afterburnerThrust: thrust, densityExponent: densityExponent,
            dryThrustByMach: .axialRam, afterburnerThrustByMach: .axialRam,
            spoolTime: spoolTime, dryFuelPerNewton: 3.0e-5, afterburnerFuelPerNewton: 3.0e-5
        ))
    }

    /// The Nene family and its relatives. Their low compression loses more thrust to forward speed:
    /// the MiG-15bis keeps about 2,150 of 2,700 kgf near the ground.
    static func centrifugalJet(_ thrust: Double, afterburner: Double? = nil) -> Powerplant {
        .jet(JetEngine(
            dryThrust: thrust * installed, afterburnerThrust: (afterburner ?? thrust) * installed,
            densityExponent: afterburner == nil ? 0.88 : 0.75,
            dryThrustByMach: .centrifugalRam,
            afterburnerThrustByMach: afterburner == nil ? .centrifugalRam : Curve([(0, 1), (0.45, 0.88), (0.95, 0.93)]),
            spoolTime: 13, dryFuelPerNewton: 3.0e-5, afterburnerFuelPerNewton: 5.6e-5
        ))
    }

    /// Cold air at height lets these engines keep more of their thrust than density alone would suggest.
    static func afterburningJet(dry: Double, wet: Double, spoolTime: Double, transonic: Double, peak: Double) -> Powerplant {
        .jet(JetEngine(
            dryThrust: dry * installed, afterburnerThrust: wet * installed, densityExponent: 0.70,
            dryThrustByMach: .axialRam, afterburnerThrustByMach: .afterburnerRam(transonic: transonic, peak: peak),
            spoolTime: spoolTime, dryFuelPerNewton: 2.4e-5, afterburnerFuelPerNewton: 5.6e-5
        ))
    }
}
