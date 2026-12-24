import Foundation
import simd

/// Small repeating pictures from which the shader takes the irregularities of paint, metal and leather.
enum CockpitGrain {
    static let side = 256

    /// Red: noise of all sizes. Green: broad patches. Blue: wrinkles. Alpha: single grains.
    static func values() -> [UInt8] {
        let wrinkles = wrinkles()
        return pixels { x, y in
            let u = Float(x) / Float(side), v = Float(y) / Float(side)
            let all = noise(u, v, 4, 1) * 0.35 + noise(u, v, 9, 2) * 0.28 + noise(u, v, 21, 3) * 0.22 + noise(u, v, 60, 4) * 0.15
            let broad = noise(u, v, 5, 5) * 0.55 + noise(u, v, 13, 6) * 0.30 + noise(u, v, 40, 7) * 0.15
            return SIMD4(spread(all), spread(broad), wrinkles[y * side + x], random(x, y, 8))
        }
    }

    /// How surfaces slope, 0.5 being flat: crackle paint in red and green, leather in blue and alpha.
    static func slopes() -> [UInt8] {
        let crackle = wrinkles(), leather = cells(count: 26)
        func slope(_ heights: [Float], _ x: Int, _ y: Int, _ strength: Float) -> Float2 {
            func at(_ x: Int, _ y: Int) -> Float { heights[(y & (side - 1)) * side + (x & (side - 1))] }
            return simd_clamp(Float2(at(x - 1, y) - at(x + 1, y), at(x, y - 1) - at(x, y + 1)) * strength + 0.5, Float2(0, 0), Float2(1, 1))
        }
        return pixels { x, y in
            let a = slope(crackle, x, y, 0.9), b = slope(leather, x, y, 1.0)
            return SIMD4(a.x, a.y, b.x, b.y)
        }
    }

    private static func pixels(_ color: (Int, Int) -> SIMD4<Float>) -> [UInt8] {
        var bytes = [UInt8]()
        bytes.reserveCapacity(side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let c = simd_clamp(color(x, y), .zero, SIMD4(repeating: 1)) * 255
                bytes += [UInt8(c.x), UInt8(c.y), UInt8(c.z), UInt8(c.w)]
            }
        }
        return bytes
    }

    private static func spread(_ x: Float) -> Float { min(max((x - 0.5) * 1.7 + 0.5, 0), 1) }

    /// Narrow crests that wander, as wrinkle paint dries.
    private static func wrinkles() -> [Float] {
        (0..<(side * side)).map { i in
            let u = Float(i % side) / Float(side), v = Float(i / side) / Float(side)
            let a = abs(noise(u, v, 24, 11) - 0.5) * 2, b = abs(noise(u, v, 41, 12) - 0.5) * 2
            return 1 - min(a, b * 1.2)
        }
    }

    /// Rounded pebbles with creases between them.
    private static func cells(count: Int) -> [Float] {
        (0..<(side * side)).map { i in
            let p = Float2(Float(i % side), Float(i / side)) / Float(side) * Float(count)
            let cell = SIMD2(Int(p.x), Int(p.y))
            var near: Float = 9, next: Float = 9
            for dy in -1...1 {
                for dx in -1...1 {
                    let c = SIMD2(cell.x + dx, cell.y + dy)
                    let w = SIMD2((c.x + count) % count, (c.y + count) % count)
                    let spot = Float2(Float(c.x) + random(w.x, w.y, 21), Float(c.y) + random(w.x, w.y, 22))
                    let d = simd_distance(p, spot)
                    if d < near { (near, next) = (d, near) } else if d < next { next = d }
                }
            }
            return min((next - near) * 2.2, 1).squareRoot()
        }
    }

    /// Smooth noise that repeats after `cells`.
    private static func noise(_ u: Float, _ v: Float, _ cells: Int, _ seed: Int) -> Float {
        let x = u * Float(cells), y = v * Float(cells), i = Int(x), j = Int(y)
        func soft(_ t: Float) -> Float { t * t * (3 - 2 * t) }
        let fx = soft(x - Float(i)), fy = soft(y - Float(j))
        func at(_ a: Int, _ b: Int) -> Float { random(a % cells, b % cells, seed) }
        let low = at(i, j) + (at(i + 1, j) - at(i, j)) * fx, high = at(i, j + 1) + (at(i + 1, j + 1) - at(i, j + 1)) * fx
        return low + (high - low) * fy
    }

    private static func random(_ x: Int, _ y: Int, _ seed: Int) -> Float {
        var n = UInt32(truncatingIfNeeded: x) &* 1_597_334_677 ^ UInt32(truncatingIfNeeded: y) &* 3_812_015_801 ^ UInt32(truncatingIfNeeded: seed) &* 2_654_435_761
        n = (n ^ (n >> 15)) &* 2_246_822_519
        n = (n ^ (n >> 13)) &* 3_266_489_917
        return Float((n ^ (n >> 16)) >> 8) / 16_777_215
    }
}
