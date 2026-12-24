import Foundation

/// A small room: eight delay lines that feed each other. Sound goes in mono and comes out wide.
struct Reverb {
    private static var lines: Int { 8 }
    private let buffers: Samples
    private let size: Int                          // of each line's buffer, a power of two
    private let lengths: UnsafeMutablePointer<Int>
    private let gains: Samples
    private let dull: Samples                      // low-pass memory of each line
    private let taps: Samples
    private var write = 0

    init(sampleRate: Double, seconds: Double, in memory: AudioMemory) {
        // Mutually prime lengths, so that echoes never line up into a pitch.
        let primes = [1_481, 1_783, 2_083, 2_377, 2_713, 3_011, 3_323, 3_631]
        let scale = sampleRate / 48_000
        var needed = 1
        while needed < Int(3_631 * scale) + 2 { needed *= 2 }
        size = needed
        buffers = memory.floats(size * Self.lines)
        lengths = memory.items(Self.lines, 0)
        gains = memory.floats(Self.lines)
        dull = memory.floats(Self.lines)
        taps = memory.floats(Self.lines)
        for i in 0..<Self.lines {
            lengths[i] = Int(Double(primes[i]) * scale)
            // Each line loses 60 dB in `seconds`; the last factor keeps the feedback matrix lossless.
            gains[i] = Float(pow(10, -3 * Double(lengths[i]) / (sampleRate * seconds)) / 8.0.squareRoot())
        }
    }

    /// For the check of the fault recovery: NaN here would go round forever.
    func poison() { for i in 0..<size { buffers[i] = .nan } }

    func clear() {
        for i in 0..<(size * Self.lines) { buffers[i] = 0 }
        for i in 0..<Self.lines { dull[i] = 0 }
    }

    mutating func render(_ input: UnsafePointer<Float>, _ busL: Samples, _ busR: Samples) {
        let mask = size - 1
        for i in 0..<blockFrames {
            for line in 0..<Self.lines {
                let out = buffers[line * size + ((write - lengths[line]) & mask)]
                dull[line] += (out - dull[line]) * 0.42
                taps[line] = dull[line]
            }
            busL[i] += (taps[0] - taps[2] + taps[4] - taps[6]) * 0.42
            busR[i] += (taps[1] - taps[3] + taps[5] - taps[7]) * 0.42
            for line in 0..<Self.lines { taps[line] *= gains[line] }
            // Hadamard matrix: every line feeds all the others.
            var span = 1
            while span < Self.lines {
                var base = 0
                while base < Self.lines {
                    for k in base..<(base + span) {
                        let a = taps[k], b = taps[k + span]
                        taps[k] = a + b
                        taps[k + span] = a - b
                    }
                    base += span * 2
                }
                span *= 2
            }
            for line in 0..<Self.lines {
                buffers[line * size + (write & mask)] = taps[line] + (line % 2 == 0 ? input[i] : -input[i]) * 0.5
            }
            write = (write + 1) & mask
        }
    }
}

/// Keeps the final mix below full scale. Each block is held back until the next one is known, so
/// that the volume can already be down when a loud moment arrives. The output cannot exceed `ceiling`.
struct Limiter {
    static var ceiling: Float { 0.97 }

    private let heldL: Samples
    private let heldR: Samples
    private var heldPeak: Float = 0
    private(set) var gain: Float = 1
    private let recovery: Float

    init(sampleRate: Float, in memory: AudioMemory) {
        heldL = memory.floats(blockFrames)
        heldR = memory.floats(blockFrames)
        recovery = 1 - expf(-Float(blockFrames) / (sampleRate * 0.25))
    }

    /// Takes the new block out of `left` and `right`, and leaves the previous one there.
    mutating func render(_ left: Samples, _ right: Samples, newPeak: Float) {
        // The gain moves in a straight line across the outgoing block. It started low enough for that
        // block, and it ends low enough for both blocks, so it is low enough all the way.
        let start = gain
        let allowed = min(1, Self.ceiling / max(heldPeak, newPeak, 1e-6))
        gain = min(allowed, start + (1 - start) * recovery)
        let step = (gain - start) / Float(blockFrames)
        for i in 0..<blockFrames {
            let g = start + step * Float(i)
            let l = left[i], r = right[i]
            left[i] = heldL[i] * g
            right[i] = heldR[i] * g
            heldL[i] = l
            heldR[i] = r
        }
        heldPeak = newPeak
    }

    mutating func reset() {
        for i in 0..<blockFrames { heldL[i] = 0; heldR[i] = 0 }
        heldPeak = 0
        gain = 1
    }
}

/// Removes any constant offset, which would only eat headroom.
struct OffsetFilter {
    private var x: Float = 0
    private var y: Float = 0

    /// - Parameter keep: close to 1; 0.998 cuts below about 15 Hz at 48 kHz.
    @inline(__always) mutating func next(_ input: Float, keep: Float) -> Float {
        y = input - x + keep * y
        x = input
        return y
    }
}
