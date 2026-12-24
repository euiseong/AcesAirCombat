import Foundation
import SkyCore

// Building blocks of the synthesizer. Everything here is plain data working on
// preallocated memory, because it runs on the audio thread.

/// The synthesizer always works in blocks of this many frames, whatever the audio device asks for.
/// Computed rather than stored: a stored global could be initialized lazily, behind a lock.
@inline(__always) var blockFrames: Int { 64 }

typealias Samples = UnsafeMutablePointer<Float>

/// sin(2 pi x) for x in turns. Good to about 4e-6, and much cheaper than sinf.
@inline(__always) func sinTurn(_ x: Float) -> Float {
    let wrapped = x - x.rounded()                       // -0.5 ... 0.5
    let size = abs(wrapped)
    let folded = (size > 0.25 ? 0.5 - size : size) * (2 * .pi)
    let square = folded * folded
    let sine = folded * (1 + square * (-1.0 / 6 + square * (1.0 / 120 + square * (-1.0 / 5_040 + square / 362_880))))
    return wrapped < 0 ? -sine : sine
}

@inline(__always) func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }

@inline(__always) func clamp(_ x: Float, _ low: Float, _ high: Float) -> Float { min(max(x, low), high) }

/// Leaves quiet signals alone and rounds off loud ones, never beyond +-1.
@inline(__always) func softClip(_ x: Float) -> Float { x / (1 + x * x).squareRoot() }

/// A value that moves in a straight line across one block.
struct Ramp {
    let start: Float
    let step: Float
    @inline(__always) func at(_ frame: Int) -> Float { start + step * Float(frame) }
}

/// Follows a target with a lag, so that a sudden change of a parameter never clicks.
struct Glide {
    var value: Float = 0

    /// - Parameter pace: share of the remaining distance covered per block.
    @inline(__always) mutating func ramp(to target: Float, pace: Float) -> Ramp {
        let old = value
        value = abs(target - old) < 1e-4 ? target : old + (target - old) * pace
        return Ramp(start: old, step: (value - old) / Float(blockFrames))
    }

    @inline(__always) mutating func follow(_ target: Float, pace: Float) -> Float {
        value += (target - value) * pace
        return value
    }
}

/// Opens and closes in a fixed time, so that "fully closed" is reached exactly.
struct Gate {
    var value: Float = 0

    @inline(__always) mutating func ramp(open: Bool, blocks: Float) -> Ramp {
        let old = value
        value = open ? min(1, old + 1 / blocks) : max(0, old - 1 / blocks)
        return Ramp(start: old, step: (value - old) / Float(blockFrames))
    }
}

/// How fast a `Glide` moves, for a few useful time constants.
struct Paces {
    let quick: Float      // 8 ms: on and off
    let smooth: Float     // 40 ms: levels and positions
    let slow: Float       // 250 ms: spool, wind

    init(sampleRate: Float) {
        func pace(_ seconds: Float) -> Float { 1 - expf(-Float(blockFrames) / (sampleRate * seconds)) }
        quick = pace(0.008)
        smooth = pace(0.040)
        slow = pace(0.250)
    }
}

/// White noise from a table that was filled from the seeded generator. Every block starts
/// at a new random place in it, so the table is never heard to repeat.
struct Noise {
    private static var size: Int { 1 << 16 }
    private let table: UnsafeMutablePointer<Float>
    private var random: SeededRandom

    init(seed: UInt64, in memory: AudioMemory) {
        random = SeededRandom(seed: seed)
        table = memory.floats(Self.size + blockFrames)
        for i in 0..<(Self.size + blockFrames) { table[i] = unit() * 2 - 1 }
    }

    /// 0 ..< 1
    mutating func unit() -> Float { Float(random.next() >> 40) / Float(1 << 24) }

    /// `blockFrames` samples in -1 ... 1.
    mutating func block() -> UnsafePointer<Float> {
        UnsafePointer(table + Int(random.next() & UInt64(Self.size - 1)))
    }
}

/// Second-order state-variable filter (trapezoidal), stable while its cutoff moves.
struct StateFilter {
    private var s1: Float = 0
    private var s2: Float = 0
    private var a1: Float = 1
    private var a2: Float = 0
    private var a3: Float = 0
    private var damping: Float = 1

    /// - Parameter resonance: 0.7 is flat; higher values ring at the cutoff.
    @inline(__always) mutating func tune(cutoff: Float, resonance: Float, sampleRate: Float) {
        let g = tanf(.pi * clamp(cutoff / sampleRate, 0.0002, 0.45))
        damping = 1 / resonance
        a1 = 1 / (1 + g * (g + damping))
        a2 = g * a1
        a3 = g * a2
    }

    @inline(__always) private mutating func advance(_ x: Float) -> (band: Float, low: Float) {
        let v3 = x - s2
        let band = a1 * s1 + a2 * v3
        let low = s2 + a2 * s1 + a3 * v3
        s1 = 2 * band - s1
        s2 = 2 * low - s2
        return (band, low)
    }

    @inline(__always) mutating func lowPass(_ x: Float) -> Float { advance(x).low }

    /// Unity gain at the center frequency.
    @inline(__always) mutating func bandPass(_ x: Float) -> Float { advance(x).band * damping }

    @inline(__always) mutating func highPass(_ x: Float) -> Float {
        let (band, low) = advance(x)
        return x - damping * band - low
    }
}

/// A decaying sine that is struck with impulses. It starts from zero, so a strike never clicks.
struct Resonator {
    private var x: Float = 0
    private var y: Float = 0
    private var c: Float = 1
    private var s: Float = 0

    mutating func tune(hertz: Float, decay seconds: Float, sampleRate: Float) {
        let radius = expf(-1 / (seconds * sampleRate))
        let angle = 2 * Float.pi * min(hertz / sampleRate, 0.45)
        c = radius * cosf(angle)
        s = radius * sinf(angle)
    }

    @inline(__always) mutating func next(_ strike: Float) -> Float {
        let driven = x + strike
        x = driven * c - y * s
        y = driven * s + y * c
        return y
    }
}

/// Where a sound sits between the ears, at constant loudness.
@inline(__always) func panGains(_ pan: Float) -> (left: Float, right: Float) {
    let turn = (clamp(pan, -1, 1) + 1) / 8
    return (sinTurn(turn + 0.25), sinTurn(turn))
}

/// Hides the cut when a voice is taken over by a new sound: the last value
/// of the old one fades out instead of jumping to zero.
struct CutSmoother {
    var left: Float = 0
    var right: Float = 0

    mutating func add(left l: Float, right r: Float) {
        left += l
        right += r
    }

    /// Falls to a tenth in about 2 ms.
    mutating func render(_ busL: Samples, _ busR: Samples) {
        guard abs(left) + abs(right) > 1e-6 else { left = 0; right = 0; return }
        for i in 0..<blockFrames {
            busL[i] += left
            busR[i] += right
            left *= 0.976
            right *= 0.976
        }
    }
}
