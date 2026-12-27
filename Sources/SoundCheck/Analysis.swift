import Foundation

/// A piece of rendered stereo sound and ways to measure it.
struct Clip {
    static let rate = 48_000.0
    var left: [Float]
    var right: [Float]

    var count: Int { left.count }
    var mono: [Float] { zip(left, right).map { ($0 + $1) / 2 } }

    subscript(from: Double, to: Double) -> Clip {
        let a = min(max(0, Int(from * Self.rate)), count), b = min(max(a, Int(to * Self.rate)), count)
        return Clip(left: Array(left[a..<b]), right: Array(right[a..<b]))
    }

    var isFinite: Bool { left.allSatisfy(\.isFinite) && right.allSatisfy(\.isFinite) }
    var peak: Double { Double(max(left.map(abs).max() ?? 0, right.map(abs).max() ?? 0)) }
    var rms: Double { max(Self.rms(left), Self.rms(right)) }

    static func rms(_ x: [Float]) -> Double {
        (x.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(max(x.count, 1))).squareRoot()
    }

    /// Largest step from one sample to the next, in either channel.
    var largestJump: Double {
        func jump(_ x: [Float]) -> Float { zip(x, x.dropFirst()).map { abs($1 - $0) }.max() ?? 0 }
        return Double(max(jump(left), jump(right)))
    }
}

/// Power spectrum of a signal, from a windowed FFT of the largest power of two that fits.
struct Spectrum {
    let power: [Double]
    let step: Double         // Hz per bin

    init(_ signal: [Float], rate: Double = Clip.rate) {
        var size = 1
        while size * 2 <= signal.count { size *= 2 }
        let mean = signal.prefix(size).reduce(0.0) { $0 + Double($1) } / Double(size)
        var re = (0..<size).map { i in
            (Double(signal[i]) - mean) * (0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(size)))
        }
        var im = [Double](repeating: 0, count: size)
        Self.fft(&re, &im)
        power = (0..<(size / 2)).map { re[$0] * re[$0] + im[$0] * im[$0] }
        step = rate / Double(size)
    }

    /// Frequency of the strongest peak within a band, interpolated between bins.
    func peak(from low: Double, to high: Double) -> Double {
        let a = max(1, Int(low / step)), b = min(power.count - 2, Int(high / step))
        guard a < b, let top = (a...b).max(by: { power[$0] < power[$1] }), power[top] > 0 else { return 0 }
        let l = log(power[top - 1] + 1e-30), m = log(power[top] + 1e-30), r = log(power[top + 1] + 1e-30)
        let bend = l - 2 * m + r
        let shift = abs(bend) > 1e-12 ? 0.5 * (l - r) / bend : 0
        return (Double(top) + min(max(shift, -0.5), 0.5)) * step
    }

    func energy(from low: Double, to high: Double) -> Double {
        let a = max(0, Int(low / step)), b = min(power.count - 1, Int(high / step))
        return a <= b ? power[a...b].reduce(0, +) : 0
    }

    /// The middle of the energy: higher means brighter.
    var center: Double {
        let total = power.reduce(0, +)
        guard total > 0 else { return 0 }
        return power.enumerated().reduce(0.0) { $0 + Double($1.offset) * $1.element } * step / total
    }

    private static func fft(_ re: inout [Double], _ im: inout [Double]) {
        let n = re.count
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j |= bit
            if i < j { re.swapAt(i, j); im.swapAt(i, j) }
        }
        var length = 2
        while length <= n {
            let half = length / 2
            let turns = (0..<half).map { k -> (Double, Double) in
                let angle = -2 * Double.pi * Double(k) / Double(length)
                return (cos(angle), sin(angle))
            }
            var start = 0
            while start < n {
                for k in 0..<half {
                    let (c, s) = turns[k]
                    let a = start + k, b = a + half
                    let x = re[b] * c - im[b] * s, y = re[b] * s + im[b] * c
                    re[b] = re[a] - x; im[b] = im[a] - y
                    re[a] += x; im[a] += y
                }
                start += length
            }
            length *= 2
        }
    }
}

/// Loudness over time, 1,000 values per second.
func envelope(_ signal: [Float]) -> [Float] {
    let hop = Int(Clip.rate / 1_000)
    return stride(from: 0, to: signal.count - hop, by: hop).map { start in
        Float(Clip.rms(Array(signal[start..<(start + hop)])))
    }
}

/// How strongly loudness beats between 8 and 70 times a second, as a share of it: the growl of an engine.
func throb(_ clip: Clip) -> Double {
    let levels = envelope(zip(clip.left, clip.right).map { 0.5 * ($0 + $1) })
    let mean = Double(levels.reduce(0, +)) / Double(levels.count)
    // Slower changes are taken out with a running mean, faster ones by averaging over 7 ms.
    func smooth(_ span: Int) -> [Double] { (0..<(levels.count - 125)).map { start in Double(levels[start..<(start + span)].reduce(0, +)) / Double(span) } }
    let quick = smooth(7), slow = smooth(125)
    return (zip(quick, slow).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) } / Double(quick.count)).squareRoot() * 2.0.squareRoot() / mean
}

/// How far the noise between 1.2 and 8 kHz lies below the whole sound, in dB. Clean tones in that range do not count.
func hissBelowAll(_ clip: Clip) -> Double {
    let spectrum = Spectrum(zip(clip.left, clip.right).map { 0.5 * ($0 + $1) })
    let width = max(1, Int(80 / spectrum.step))
    var hiss = 0.0
    for start in stride(from: Int(1_200 / spectrum.step), to: Int(8_000 / spectrum.step), by: width) {
        // The middle one of many random bins is lower than their mean by the logarithm of 2.
        hiss += spectrum.power[start..<(start + width)].sorted()[width / 2] * Double(width) / log(2)
    }
    return 10 * log10(spectrum.energy(from: 0, to: 24_000) / max(hiss, 1e-30))
}

/// How many times a signal starts up, seen in its envelope: it has to fall to a third of its usual peak in between.
/// The envelope is averaged over 20 ms, so that neither noise nor a low tone counts as several bursts.
func countBursts(_ signal: [Float]) -> Int {
    let squares = envelope(signal).map { $0 * $0 }
    let levels = (0..<(squares.count - 20)).map { (squares[$0..<($0 + 20)].reduce(0, +) / 20).squareRoot() }
    let top = levels.sorted()[levels.count * 98 / 100]
    var count = 0
    var isUp = false
    for level in levels {
        if !isUp && level > top * 0.6 { count += 1; isUp = true }
        if isUp && level < top * 0.33 { isUp = false }
    }
    return count
}

/// Writes 16-bit stereo, for listening to the results by hand.
func writeWAV(_ clip: Clip, to url: URL) throws {
    var data = Data()
    func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    let bytes = UInt32(clip.count * 4), rate = UInt32(Clip.rate)
    data.append(contentsOf: Array("RIFF".utf8)); put(36 + bytes)
    data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(2))
    put(rate); put(rate * 4); put(UInt16(4)); put(UInt16(16))
    data.append(contentsOf: Array("data".utf8)); put(bytes)
    for i in 0..<clip.count {
        put(Int16(max(-1, min(1, clip.left[i])) * 32_767))
        put(Int16(max(-1, min(1, clip.right[i])) * 32_767))
    }
    try data.write(to: url)
}
