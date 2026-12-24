import Foundation
import simd

/// World frame: x east, y up, z south (north is -z). Metres.
/// Body frame: x right wing, y canopy, -z nose.
public typealias Vec3 = SIMD3<Double>
public typealias Quat = simd_quatd

public enum BodyAxis {
    public static let right = Vec3(1, 0, 0)
    public static let up = Vec3(0, 1, 0)
    public static let forward = Vec3(0, 0, -1)
}

public let standardGravity = 9.80665

public extension Double {
    var radians: Double { self * .pi / 180 }
    var degrees: Double { self * 180 / .pi }

    func clamped(_ low: Double, _ high: Double) -> Double {
        Swift.min(Swift.max(self, low), high)
    }
}

public func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + (b - a) * t
}

/// Moves `value` toward `target` by at most `step`.
public func approach(_ value: Double, _ target: Double, step: Double) -> Double {
    value < target ? Swift.min(value + step, target) : Swift.max(value - step, target)
}

public extension simd_quatd {
    /// Advances the attitude by body-frame angular rates (rad/s).
    func rotated(byBodyRates rates: Vec3, dt: Double) -> simd_quatd {
        let rate = simd_length(rates)
        guard rate > 1e-9 else { return self }
        return simd_normalize(self * simd_quatd(angle: rate * dt, axis: rates / rate))
    }
}

/// Piecewise-linear table, held flat beyond both ends.
public struct Curve: Sendable {
    private let xs: [Double]
    private let ys: [Double]

    public init(_ points: [(Double, Double)]) {
        precondition(!points.isEmpty, "a curve needs at least one point")
        let sorted = points.sorted { $0.0 < $1.0 }
        xs = sorted.map(\.0)
        ys = sorted.map(\.1)
    }

    public init(constant value: Double) {
        self.init([(0, value)])
    }

    public func callAsFunction(_ x: Double) -> Double {
        guard x > xs[0] else { return ys[0] }
        for i in 1..<max(xs.count, 1) where x <= xs[i] {
            return lerp(ys[i - 1], ys[i], (x - xs[i - 1]) / (xs[i] - xs[i - 1]))
        }
        return ys[ys.count - 1]
    }
}

/// Small seeded generator, so that a mission replays the same way from the same seed.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Smooth 0...1 ramp between two edges. simd offers this for Double vectors but not for a single Double.
public func smoothstep(_ x: Double, edge0: Double, edge1: Double) -> Double {
    let t = ((x - edge0) / (edge1 - edge0)).clamped(0, 1)
    return t * t * (3 - 2 * t)
}
