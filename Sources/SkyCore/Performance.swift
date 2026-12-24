import Foundation

/// Closed-form performance read straight from a spec, without flying it.
/// Used to calibrate each aircraft against its historical figures.
public struct Performance: Sendable {
    public let spec: AircraftSpec
    public let altitude: Double
    public let mass: Double
    public let boost: Double
    private let air: Air

    public init(spec: AircraftSpec, altitude: Double, mass: Double? = nil, boost: Bool = false) {
        self.spec = spec
        self.altitude = altitude
        self.mass = mass ?? spec.mass.combat
        self.boost = boost ? 1 : 0
        air = Atmosphere.at(altitude: altitude)
    }

    private var weight: Double { mass * standardGravity }

    private func pressureArea(_ speed: Double) -> Double {
        0.5 * air.density * speed * speed * spec.aero.wingArea
    }

    private func thrust(_ speed: Double) -> Double {
        spec.engine.thrust(air: air, speed: speed, power: 1, boost: boost)
    }

    /// Thrust left over in level flight, or nil when the wing cannot carry 1 g.
    private func excessThrust(_ speed: Double) -> Double? {
        let mach = speed / air.speedOfSound
        let lift = weight / pressureArea(speed)
        guard lift <= spec.aero.usableLift(mach: mach, flaps: 0) else { return nil }
        return thrust(speed) - spec.aero.drag(lift: lift, mach: mach) * pressureArea(speed)
    }

    private var speeds: StrideThrough<Double> { stride(from: 30, through: 900, by: 0.5) }

    /// 1 g stall speed, clean, m/s.
    public var stallSpeed: Double {
        speeds.first { excessThrust($0) != nil } ?? .nan
    }

    /// Fastest level speed, m/s.
    public var maxLevelSpeed: Double {
        speeds.reversed().first { (excessThrust($0) ?? -1) >= 0 } ?? .nan
    }

    /// Best steady climb, m/s.
    public var bestClimbRate: Double {
        speeds.compactMap { v in excessThrust(v).map { $0 * v / weight } }.max() ?? .nan
    }

    /// True airspeed of that climb, m/s.
    public var bestClimbSpeed: Double {
        func rate(_ v: Double) -> Double { (excessThrust(v) ?? -.infinity) * v }
        return speeds.max { rate($0) < rate($1) } ?? .nan
    }

    /// Best turn that holds both speed and height: rate in deg/s, and the speed for it in m/s.
    public var bestSustainedTurn: (rate: Double, speed: Double) {
        var best = (rate: 0.0, speed: 0.0)
        for speed in speeds {
            let mach = speed / air.speedOfSound
            let spare = thrust(speed) / pressureArea(speed) - spec.aero.drag(lift: 0, mach: mach)
            guard spare > 0 else { continue }
            let lift = min((spare / spec.aero.inducedDragFactor).squareRoot(), spec.aero.usableLift(mach: mach, flaps: 0))
            let rate = turnRate(loadFactor: lift * pressureArea(speed) / weight, speed: speed)
            if rate > best.rate { best = (rate, speed) }
        }
        return best
    }

    /// Hardest turn at a given speed regardless of energy loss, deg/s.
    public func instantaneousTurnRate(speed: Double) -> Double {
        let lift = spec.aero.usableLift(mach: speed / air.speedOfSound, flaps: 0)
        return turnRate(loadFactor: lift * pressureArea(speed) / weight, speed: speed)
    }

    private func turnRate(loadFactor: Double, speed: Double) -> Double {
        let n = min(loadFactor, spec.aero.maxG)
        guard n > 1 else { return 0 }
        return (standardGravity * (n * n - 1).squareRoot() / speed).degrees
    }
}
