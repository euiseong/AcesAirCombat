import Foundation

public struct Air: Sendable {
    public let altitude: Double      // m
    public let temperature: Double   // K
    public let pressure: Double      // Pa
    public let density: Double       // kg/m^3
    public let speedOfSound: Double  // m/s

    /// Density relative to sea level.
    public var sigma: Double { density / 1.225 }
}

/// International Standard Atmosphere up to 20 km.
public enum Atmosphere {
    public static let seaLevel = at(altitude: 0)

    public static func at(altitude: Double) -> Air {
        let gasConstant = 287.05287
        let h = altitude.clamped(-500, 20_000)
        let temperature: Double
        let pressure: Double
        if h <= 11_000 {
            temperature = 288.15 - 0.0065 * h
            pressure = 101_325 * pow(temperature / 288.15, 5.25588)
        } else {
            temperature = 216.65
            pressure = 22_632.06 * exp(-standardGravity * (h - 11_000) / (gasConstant * temperature))
        }
        return Air(
            altitude: altitude,
            temperature: temperature,
            pressure: pressure,
            density: pressure / (gasConstant * temperature),
            speedOfSound: (1.4 * gasConstant * temperature).squareRoot()
        )
    }
}
