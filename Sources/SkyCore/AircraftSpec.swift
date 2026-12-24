import Foundation

public enum Era: String, CaseIterable, Sendable {
    case ww2, korea, vietnam
}

public enum Theater: String, CaseIterable, Sendable {
    case europe, pacific, korea, vietnam

    public var era: Era {
        switch self {
        case .europe, .pacific: return .ww2
        case .korea: return .korea
        case .vietnam: return .vietnam
        }
    }
}

public enum Side: String, CaseIterable, Sendable {
    case unitedStates, opponent
}

public struct MassSpec: Sendable {
    /// Everything except fuel and external stores: airframe, pilot, oil, ammunition.
    public let zeroFuel: Double
    public let fuelCapacity: Double

    public var combat: Double { zeroFuel + fuelCapacity / 2 }
}

public struct AeroSpec: Sendable {
    public let wingArea: Double              // m^2
    public let span: Double                  // m
    public let liftSlope: Double             // per radian
    public let maxLift: Double               // clean CLmax at low Mach
    public let maxLiftByMach: Curve          // multiplier on maxLift
    public let zeroLiftDrag: Double
    public let waveDragByMach: Curve         // added to zeroLiftDrag
    public let inducedDragFactor: Double     // k in CD = CD0 + k CL^2
    public let maxG: Double
    public let minG: Double
    public let rollRateByIAS: Curve          // m/s -> deg/s at full stick
    public let pitchAuthorityByIAS: Curve    // m/s -> 0...1, stiffening or lost tail power
    public let pitchFrequency: Double        // rad/s at 150 m/s IAS, how briskly the nose answers
    public let adverseYaw: Double            // rad of sideslip from full roll input at the stall
    public let flapLift: Double              // added to maxLift at full flap
    public let flapDrag: Double
    public let gearDrag: Double
    public let airbrakeDrag: Double
}

public struct PistonEngine: Sendable {
    public let militaryPower: Curve          // m -> W
    public let emergencyPower: Curve         // m -> W
    public let emergencyLimit: Double        // s
    public let propDiameter: Double          // m
    public let propEfficiency: Double
}

public struct JetEngine: Sendable {
    public let dryThrust: Double             // N, all engines, static at sea level
    public let afterburnerThrust: Double     // equal to dryThrust when there is no afterburner
    public let densityExponent: Double
    public let dryThrustByMach: Curve
    public let afterburnerThrustByMach: Curve
    public let spoolTime: Double             // s from idle to full
    public let dryFuelPerNewton: Double      // kg/(N s)
    public let afterburnerFuelPerNewton: Double
}

public enum Powerplant: Sendable {
    case piston(PistonEngine)
    case jet(JetEngine)

    /// - Parameters:
    ///   - power: engine output after spool-up, 0...1
    ///   - boost: emergency power or afterburner, 0...1
    public func thrust(air: Air, speed: Double, power: Double, boost: Double) -> Double {
        let mach = speed / air.speedOfSound
        switch self {
        case .piston(let engine):
            let shaft = power * lerp(engine.militaryPower(air.altitude), engine.emergencyPower(air.altitude), boost)
            // Blade tips run into compressibility well before the airframe does.
            let useful = shaft * engine.propEfficiency * Curve.propMachLoss(mach)
            guard useful > 1 else { return 0 }
            let disc = Double.pi * engine.propDiameter * engine.propDiameter / 4
            let staticThrust = 0.8 * pow(2 * air.density * disc * useful * useful, 1.0 / 3.0)
            let staticSpeed = useful / staticThrust
            return useful / (speed * speed + staticSpeed * staticSpeed).squareRoot()
        case .jet(let engine):
            let lapse = pow(air.sigma, engine.densityExponent)
            let dry = engine.dryThrust * engine.dryThrustByMach(mach) * lerp(0.05, 1, power)
            let wet = engine.afterburnerThrust * engine.afterburnerThrustByMach(mach)
            return lapse * lerp(dry, wet, boost)
        }
    }

    /// kg/s
    public func fuelFlow(air: Air, thrust: Double, power: Double, boost: Double) -> Double {
        switch self {
        case .piston(let engine):
            let shaft = power * lerp(engine.militaryPower(air.altitude), engine.emergencyPower(air.altitude), boost)
            return 8.5e-8 * lerp(1, 1.25, boost) * shaft + 0.004
        case .jet(let engine):
            return thrust * lerp(engine.dryFuelPerNewton, engine.afterburnerFuelPerNewton, boost)
        }
    }

    var spoolTime: Double {
        switch self {
        case .piston: return 1.2
        case .jet(let engine): return engine.spoolTime
        }
    }

    var emergencyLimit: Double {
        switch self {
        case .piston(let engine): return engine.emergencyLimit
        case .jet(let engine): return engine.afterburnerThrust > engine.dryThrust ? .infinity : 0
        }
    }
}

extension Curve {
    static let propMachLoss = Curve([(0.55, 1), (0.70, 0.90), (0.80, 0.68), (0.90, 0.40)])
}

/// Where a set of guns sits, which decides how far its barrels are from the line of sight.
public enum GunPlacement: Sendable {
    case nose, wingRoot, wing
}

public struct GunMount: Sendable {
    public let name: String
    public let caliber: Double           // mm
    public let count: Int
    public let roundsPerGun: Int
    public let roundsPerMinute: Double   // per gun
    public let muzzleVelocity: Double    // m/s
    public let projectileMass: Double    // kg
    /// Nil: worked out from the engine type and the number of guns, see `resolvedPlacement`.
    public var placement: GunPlacement? = nil
    public var convergence = 300.0       // m ahead, where all barrels cross the line of sight
    public var dispersion = 1.5          // milliradians, one standard deviation
    /// kg of filler in each shell. Nil: a typical share for the caliber, see `resolvedExplosiveMass`.
    public var explosiveMass: Double? = nil
}

public struct AircraftSpec: Sendable, Identifiable {
    public let id: String
    public let name: String
    public let theater: Theater
    public let side: Side
    public let length: Double            // m
    public let mass: MassSpec
    public let aero: AeroSpec
    public let engine: Powerplant
    public let guns: [GunMount]
    public let missiles: [MissileLoad]
    /// Aimed by their own gunners, unlike `guns`.
    public var turrets: [TurretSpec] = []
}

/// A gun position on a bomber.
public struct TurretSpec: Sendable {
    public let place: Vec3               // m, body frame
    public let facing: Vec3              // middle of the arc it covers, body frame
    public let halfAngle: Double         // deg either side of `facing`
    public let gun: GunMount
    /// How far off a typical gunner aims, milliradians, one standard deviation.
    public let aimError: Double
}
