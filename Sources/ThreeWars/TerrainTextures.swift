import Foundation
import Metal
import simd

/// Two small repeating textures computed at launch. Reading noise from a texture with mipmaps is both cheaper than
/// computing it per pixel and free of shimmer in the distance.
struct TerrainTextures {
    /// Red: soft blotches, eight across. Green: tree crowns, 52 across. Blue: fine grain. Alpha: smaller blotches.
    let noise: MTLTexture
    /// Red and green: slope of the water surface, root mean square 0.25 (stored so that 1 means 1). Blue: its height.
    let waves: MTLTexture

    init(device: MTLDevice) throws {
        noise = try Self.make(device, side: 512, format: .rgba8Unorm, texels: Self.noiseTexels(side: 512))
        waves = try Self.make(device, side: 256, format: .rgba8Snorm, texels: Self.waveTexels(side: 256))
    }

    private static func make(_ device: MTLDevice, side: Int, format: MTLPixelFormat, texels: [UInt32]) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: side, height: side, mipmapped: true)
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor), let queue = device.makeCommandQueue(),
              let buffer = queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder()
        else { throw RenderError.resourceCreationFailed }
        texture.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: texels, bytesPerRow: side * 4)
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        buffer.commit()
        buffer.waitUntilCompleted()
        return texture
    }

    private static func fill(side: Int, _ texel: @escaping (Int, Int) -> UInt32) -> [UInt32] {
        [UInt32](unsafeUninitializedCapacity: side * side) { out, count in
            let base = UncheckedPointer(out.baseAddress!)
            DispatchQueue.concurrentPerform(iterations: side) { row in
                for column in 0..<side { (base.pointer + row * side + column).initialize(to: texel(column, row)) }
            }
            count = side * side
        }
    }

    /// Lets the rows of one array be filled from several threads.
    private struct UncheckedPointer: @unchecked Sendable {
        let pointer: UnsafeMutablePointer<UInt32>
        init(_ pointer: UnsafeMutablePointer<UInt32>) { self.pointer = pointer }
    }

    private static func random(_ x: Int, _ y: Int, _ period: Int, _ seed: UInt32) -> Float {
        let wrappedX = UInt32(((x % period) + period) % period), wrappedY = UInt32(((y % period) + period) % period)
        var h = wrappedX &* 0x9E37_79B1 ^ (wrappedY &* 0x85EB_CA77 &+ seed &* 0x27D4_EB2F)
        h = (h ^ (h >> 15)) &* 0x2C1B_3C6D
        h = (h ^ (h >> 12)) &* 0x297A_2D39
        return Float((h ^ (h >> 15)) >> 8) / 16_777_216
    }

    /// Value noise that repeats after `period` cells.
    private static func smooth(_ u: Float, _ v: Float, _ period: Int, _ seed: UInt32) -> Float {
        let x = u * Float(period), y = v * Float(period)
        let cx = Int(x), cy = Int(y)
        var fx = x - Float(cx), fy = y - Float(cy)
        fx = fx * fx * (3 - 2 * fx)
        fy = fy * fy * (3 - 2 * fy)
        let top = simd_mix(random(cx, cy, period, seed), random(cx + 1, cy, period, seed), fx)
        let bottom = simd_mix(random(cx, cy + 1, period, seed), random(cx + 1, cy + 1, period, seed), fx)
        return simd_mix(top, bottom, fy)
    }

    private static func layered(_ u: Float, _ v: Float, _ period: Int, octaves: Int, seed: UInt32) -> Float {
        var sum: Float = 0, weight: Float = 0.5, total: Float = 0
        for octave in 0..<octaves {
            sum += weight * smooth(u, v, period << octave, seed &+ UInt32(octave))
            total += weight
            weight *= 0.55
        }
        // Noise of several layers bunches up around the middle; spread it out again.
        return simd_clamp((sum / total - 0.5) * 1.7 + 0.5, 0, 1)
    }

    /// Rounded tops with dark gaps between them, like a wood from above.
    private static func crowns(_ u: Float, _ v: Float, _ period: Int) -> Float {
        let x = u * Float(period), y = v * Float(period)
        let cx = Int(x), cy = Int(y)
        var best: Float = 0
        for dy in -1...1 {
            for dx in -1...1 {
                let px = Float(cx + dx) + 0.15 + 0.7 * random(cx + dx, cy + dy, period, 90)
                let py = Float(cy + dy) + 0.15 + 0.7 * random(cx + dx, cy + dy, period, 91)
                let size = 0.62 + 0.36 * random(cx + dx, cy + dy, period, 92)
                let height = 0.60 + 0.40 * random(cx + dx, cy + dy, period, 93)
                let d2 = ((px - x) * (px - x) + (py - y) * (py - y)) / (size * size)
                best = max(best, height * max(1 - d2, 0).squareRoot())
            }
        }
        return best
    }

    private static func noiseTexels(side: Int) -> [UInt32] {
        fill(side: side) { column, row in
            let u = (Float(column) + 0.5) / Float(side), v = (Float(row) + 0.5) / Float(side)
            let grain = 0.6 * smooth(u, v, 128, 31) + 0.4 * smooth(u, v, 256, 32)
            let values = SIMD4<Float>(
                layered(u, v, 8, octaves: 5, seed: 1), crowns(u, v, 52), grain, layered(u, v, 19, octaves: 4, seed: 57)
            )
            let bytes = simd_uint(simd_clamp(values, SIMD4(repeating: 0), SIMD4(repeating: 1)) * 255 + 0.5)
            return bytes.x | bytes.y << 8 | bytes.z << 16 | bytes.w << 24
        }
    }

    /// A sum of sine waves whose lengths divide the tile, so that it repeats without a seam.
    private static func waveTexels(side: Int) -> [UInt32] {
        struct Wave { var k: SIMD2<Float>; var phase: Float; var slope: Float }
        var waves: [Wave] = []
        for index in 0..<34 {
            // Mostly along the wind, some across it.
            let turn = (random(index, 0, 997, 5) - 0.5) * 2.4 + 0.6
            let length = 2.5 * pow(1.095, Float(index))
            let k = SIMD2<Float>((cos(turn) * length).rounded(), (sin(turn) * length).rounded())
            guard simd_length(k) > 0.5 else { continue }
            waves.append(Wave(k: k * 2 * .pi, phase: random(index, 1, 997, 5) * 2 * .pi, slope: 1))
        }
        let scale = 0.25 / (Float(waves.count) / 2).squareRoot()
        let fixed = waves
        return fill(side: side) { column, row in
            let place = SIMD2<Float>(Float(column), Float(row)) / Float(side)
            var slope = SIMD2<Float>.zero, height: Float = 0
            for wave in fixed {
                let angle = simd_dot(wave.k, place) + wave.phase
                slope += simd_normalize(wave.k) * cos(angle) * wave.slope
                height += sin(angle)
            }
            slope *= scale * Float(2).squareRoot()
            let values = SIMD4<Float>(slope.x, slope.y, height * scale * 1.5, 0)
            let bytes = simd_int(simd_clamp(values, SIMD4(repeating: -1), SIMD4(repeating: 1)) * 127)
            let packed = unsafeBitCast(bytes, to: SIMD4<UInt32>.self) & 0xFF
            return packed.x | packed.y << 8 | packed.z << 16 | packed.w << 24
        }
    }
}
