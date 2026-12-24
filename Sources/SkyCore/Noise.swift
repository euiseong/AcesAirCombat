import simd

/// Value and world-space slope of four noise layers at one point.
struct NoiseSample {
    var value: SIMD4<Float>      // about -0.6...0.6
    var slopeX: SIMD4<Float>     // per metre
    var slopeZ: SIMD4<Float>
}

/// Four layers of gradient noise computed side by side, which costs little more than one.
/// Each layer has its own wavelength and is turned a little, so that their grids never line up.
struct NoiseBank: Sendable {
    private let along: SIMD4<Double>
    private let across: SIMD4<Double>
    private let seed: SIMD4<UInt32>

    init(_ wavelengths: SIMD4<Double>, seed: UInt32) {
        let turn = SIMD4<Double>(0.35, 1.12, 1.97, 2.71)
        along = SIMD4(cos(turn[0]), cos(turn[1]), cos(turn[2]), cos(turn[3])) / wavelengths
        across = SIMD4(sin(turn[0]), sin(turn[1]), sin(turn[2]), sin(turn[3])) / wavelengths
        self.seed = SIMD4(seed, seed &+ 7_919, seed &+ 15_485, seed &+ 32_452) &* 0x27D4_EB2F
    }

    @inline(__always)
    func callAsFunction(_ x: Double, _ z: Double) -> NoiseSample {
        let u = along * x - across * z
        let v = across * x + along * z
        let cellU = floor(u), cellV = floor(v)
        let fu = simd_float(u - cellU), fv = simd_float(v - cellV)

        let hashU = unsafeBitCast(simd_int(cellU), to: SIMD4<UInt32>.self) &* 0x9E37_79B1
        let hashV = unsafeBitCast(simd_int(cellV), to: SIMD4<UInt32>.self) &* 0x85EB_CA77 &+ seed
        let nextU = hashU &+ 0x9E37_79B1
        let nextV = hashV &+ 0x85EB_CA77
        let (ax, az) = Self.gradient(hashU ^ hashV)
        let (bx, bz) = Self.gradient(nextU ^ hashV)
        let (cx, cz) = Self.gradient(hashU ^ nextV)
        let (dx, dz) = Self.gradient(nextU ^ nextV)

        let fu1 = fu - 1, fv1 = fv - 1
        let a = ax * fu + az * fv
        let b = bx * fu1 + bz * fv
        let c = cx * fu + cz * fv1
        let d = dx * fu1 + dz * fv1

        let blendU = fu * fu * fu * (fu * (fu * 6 - 15) + 10)
        let blendV = fv * fv * fv * (fv * (fv * 6 - 15) + 10)
        let steepU = 30 * fu * fu * (fu * (fu - 2) + 1)
        let steepV = 30 * fv * fv * (fv * (fv - 2) + 1)
        let ab = b - a, ac = c - a, abcd = a - b - c + d
        let both = blendU * blendV

        let slopeU = ax + blendU * (bx - ax) + blendV * (cx - ax) + both * (ax - bx - cx + dx) + steepU * (ab + blendV * abcd)
        let slopeV = az + blendU * (bz - az) + blendV * (cz - az) + both * (az - bz - cz + dz) + steepV * (ac + blendU * abcd)
        let alongF = simd_float(along), acrossF = simd_float(across)
        return NoiseSample(
            value: a + blendU * ab + blendV * ac + both * abcd,
            slopeX: slopeU * alongF + slopeV * acrossF,
            slopeZ: slopeV * alongF - slopeU * acrossF
        )
    }

    @inline(__always)
    private static func gradient(_ mixed: SIMD4<UInt32>) -> (SIMD4<Float>, SIMD4<Float>) {
        let h = scramble(mixed)
        return (simd_float(h & 0xFFFF) * (1 / 32768) - 1, simd_float(h &>> 16) * (1 / 32768) - 1)
    }
}

@inline(__always)
func scramble(_ value: SIMD4<UInt32>) -> SIMD4<UInt32> {
    var h = value
    h = (h ^ (h &>> 15)) &* 0x2C1B_3C6D
    h = (h ^ (h &>> 12)) &* 0x297A_2D39
    return h ^ (h &>> 15)
}

/// Four independent numbers in 0..<1 for a grid cell.
@inline(__always)
func cellRandom(_ x: Int32, _ z: Int32, seed: UInt32) -> SIMD4<Double> {
    let base = UInt32(bitPattern: x) &* 0x9E37_79B1 ^ (UInt32(bitPattern: z) &* 0x85EB_CA77 &+ seed &* 0x27D4_EB2F)
    let h = scramble(SIMD4(base, base &+ 0x6C07_8965, base &+ 0xB504_F32D, base &+ 0x1F12_3BB5))
    return simd_double(h) * (1 / 4_294_967_296)
}

/// Like max, but rounds the corner over a band about `soft` wide.
@inline(__always)
func softMax(_ a: Double, _ b: Double, soft: Double) -> Double {
    let d = a - b
    return 0.5 * (a + b + (d * d + soft * soft).squareRoot())
}
