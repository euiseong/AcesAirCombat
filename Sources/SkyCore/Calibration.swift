import Foundation

/// A published figure that the finished flight model is compared with.
public struct Published: Sendable {
    public enum Quantity: String, Sendable {
        case levelSpeed = "level speed m/s"
        case climbRate = "climb m/s"
        case sustainedTurn = "sustained turn deg/s"
    }

    public let quantity: Quantity
    public let altitude: Double
    public let value: Double
    public let boosted: Bool
    /// Accepted error as a fraction. Wide where the source itself is an estimate.
    public let tolerance: Double

    static func speed(_ value: Double, at altitude: Double, within tolerance: Double = 0.06, boosted: Bool = false) -> Published {
        Published(quantity: .levelSpeed, altitude: altitude, value: value, boosted: boosted, tolerance: tolerance)
    }

    static func climb(_ value: Double, at altitude: Double = 0, within tolerance: Double = 0.15, boosted: Bool = false) -> Published {
        Published(quantity: .climbRate, altitude: altitude, value: value, boosted: boosted, tolerance: tolerance)
    }

    static func turn(_ value: Double, at altitude: Double, within tolerance: Double = 0.12, boosted: Bool = false) -> Published {
        Published(quantity: .sustainedTurn, altitude: altitude, value: value, boosted: boosted, tolerance: tolerance)
    }
}

public struct HistoricalAircraft: Sendable {
    public let spec: AircraftSpec
    /// Mass at which the published figures were measured.
    public let testMass: Double
    public let published: [Published]
}

/// Measured facts about an aircraft. The one drag number that is hardest to find
/// is not guessed: it is solved so that the aircraft reaches its real top speed.
struct Figures {
    var id: String
    var name: String
    var theater: Theater
    var side: Side

    var span: Double
    var length: Double
    var wingArea: Double
    var sweep = 0.0                  // deg, quarter chord

    var loadedMass: Double           // clean, with full internal fuel and ammunition
    var fuel: Double
    var testMass: Double

    var maxLift: Double
    var maxLiftByMach: Curve
    var oswald = 0.80
    /// Known low-speed value: wave drag is solved instead. Nil: this value is solved.
    var zeroLiftDrag: Double?
    var dragRiseMach: Double
    /// Drag peaks just above Mach 1 and then eases, instead of rising like a wall.
    var isSupersonic = false
    var maxG: Double
    var minG: Double

    var rollRate: Curve              // m/s indicated -> deg/s
    var pitchAuthority = Curve(constant: 1)
    var pitchFrequency = 3.4
    var adverseYaw = 0.02
    var airbrakeDrag = 0.0

    var engine: Powerplant
    var guns: [GunMount]
    var missiles: [MissileLoad] = []
    var turrets: [TurretSpec] = []

    /// The one figure that drag is solved from.
    var topSpeed: Double
    var topSpeedAltitude = 0.0
    var topSpeedIsBoosted = false
    var published: [Published]

    func calibrated() -> HistoricalAircraft {
        func reached(_ spec: AircraftSpec) -> Double {
            Performance(spec: spec, altitude: topSpeedAltitude, mass: testMass, boost: topSpeedIsBoosted).maxLevelSpeed
        }
        let spec: AircraftSpec
        if let zeroLiftDrag {
            spec = solve(from: 0, to: 12) { reached(makeSpec(zeroLiftDrag: zeroLiftDrag, waveScale: $0)) }
                .map { makeSpec(zeroLiftDrag: zeroLiftDrag, waveScale: $0) }
        } else {
            spec = solve(from: 0.008, to: 0.060) { reached(makeSpec(zeroLiftDrag: $0, waveScale: 1)) }
                .map { makeSpec(zeroLiftDrag: $0, waveScale: 1) }
        }
        return HistoricalAircraft(
            spec: spec, testMass: testMass,
            published: [.speed(topSpeed, at: topSpeedAltitude, within: 0.01, boosted: topSpeedIsBoosted)] + published
        )
    }

    /// Bisection on a drag parameter: more drag, less speed.
    private func solve(from low: Double, to high: Double, speed: (Double) -> Double) -> Solution {
        var low = low, high = high
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if speed(middle) > topSpeed { low = middle } else { high = middle }
        }
        return Solution(value: (low + high) / 2)
    }

    private struct Solution {
        let value: Double
        func map(_ build: (Double) -> AircraftSpec) -> AircraftSpec { build(value) }
    }

    private func makeSpec(zeroLiftDrag: Double, waveScale: Double) -> AircraftSpec {
        let aspectRatio = span * span / wingArea
        let tangent = tan(sweep.radians)
        // Lift-curve slope of a finite swept wing (Helmbold/Polhamus form).
        let slope = 2 * .pi * aspectRatio / (2 + (4 + aspectRatio * aspectRatio * (1 + tangent * tangent)).squareRoot())
        let rise = dragRiseMach
        let wave: [(Double, Double)] = isSupersonic
            ? [(rise, 0), (rise + 0.06, 0.004), (1.0, 0.016), (1.10, 0.022), (1.30, 0.022), (2.20, 0.016)]
            : [(rise, 0), (rise + 0.06, 0.006), (rise + 0.12, 0.022), (rise + 0.25, 0.060)]
        return AircraftSpec(
            id: id, name: name, theater: theater, side: side, length: length,
            mass: MassSpec(zeroFuel: loadedMass - fuel, fuelCapacity: fuel),
            aero: AeroSpec(
                wingArea: wingArea, span: span, liftSlope: slope, maxLift: maxLift, maxLiftByMach: maxLiftByMach,
                zeroLiftDrag: zeroLiftDrag,
                waveDragByMach: Curve(wave.map { ($0.0, $0.1 * waveScale) }),
                inducedDragFactor: 1 / (.pi * oswald * aspectRatio),
                maxG: maxG, minG: minG, rollRateByIAS: rollRate, pitchAuthorityByIAS: pitchAuthority,
                pitchFrequency: pitchFrequency, adverseYaw: adverseYaw,
                flapLift: 0.5, flapDrag: 0.05, gearDrag: 0.025, airbrakeDrag: airbrakeDrag
            ),
            engine: engine, guns: guns, missiles: missiles, turrets: turrets
        )
    }
}

extension Performance {
    public func value(of quantity: Published.Quantity) -> Double {
        switch quantity {
        case .levelSpeed: return maxLevelSpeed
        case .climbRate: return bestClimbRate
        case .sustainedTurn: return bestSustainedTurn.rate
        }
    }
}
