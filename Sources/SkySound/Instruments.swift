import Foundation

/// The players of the small synthesized orchestra.
@_spi(Checks) public enum InstrumentID: UInt8, CaseIterable, Sendable {
    case strings, lowStrings, horn, reed, bell, organ, guitar, mutedGuitar, bass, electricBass, timpani, snare, brush, tick
}

/// A sound for notes: one source, a filter and an envelope.
struct Instrument {
    enum Source: UInt8 { case saws, square, drawbars, bell, sine, drum, noise }

    var source = Source.saws
    var gain: Float = 0.1
    var attack: Float = 0.01        // s
    var decay: Float = 0.5          // s, time constant toward `sustain`
    var sustain: Float = 0.7
    var release: Float = 0.2        // s, time constant
    var cutoff: Float = 1_000       // Hz above which it gets duller
    var keyFollow: Float = 1        // cutoff added per hertz of pitch
    var bite: Float = 0             // extra cutoff at the start of a note, as a multiple
    var biteDecay: Float = 0.15
    var detune: Float = 0.002       // between the two saws
    var vibrato: Float = 0          // depth as a fraction of pitch
    var vibratoHertz: Float = 5
    var tremolo: Float = 0
    var tremoloHertz: Float = 5
    var pan: Float = 0
    var reverb: Float = 0.3

    init(_ id: InstrumentID) {
        switch id {
        case .strings:
            gain = 0.050; attack = 0.35; decay = 1; sustain = 0.85; release = 0.45
            cutoff = 900; keyFollow = 1.5; detune = 0.0035; vibrato = 0.0022; vibratoHertz = 5.3; reverb = 0.5; pan = -0.2
        case .lowStrings:
            gain = 0.105; attack = 0.012; decay = 0.16; sustain = 0.35; release = 0.08
            cutoff = 420; keyFollow = 2; bite = 2.0; biteDecay = 0.07; detune = 0.003; reverb = 0.25; pan = 0.2
        case .horn:
            gain = 0.120; attack = 0.07; decay = 0.6; sustain = 0.75; release = 0.18
            cutoff = 420; keyFollow = 1.6; bite = 0.9; biteDecay = 0.25; detune = 0.0012; vibrato = 0.0015; vibratoHertz = 4.6
            reverb = 0.5; pan = -0.3
        case .reed:
            source = .square
            gain = 0.095; attack = 0.05; decay = 0.8; sustain = 0.8; release = 0.12
            cutoff = 900; keyFollow = 1.4; vibrato = 0.003; vibratoHertz = 5.0; reverb = 0.45; pan = 0.25
        case .bell:
            source = .bell
            gain = 0.100; attack = 0.002; decay = 1.3; sustain = 0; release = 0.5
            cutoff = 6_000; tremolo = 0.25; tremoloHertz = 4.2; reverb = 0.55; pan = 0.35
        case .organ:
            source = .drawbars
            gain = 0.050; attack = 0.06; decay = 1; sustain = 0.9; release = 0.10
            cutoff = 1_500; keyFollow = 1; tremolo = 0.35; tremoloHertz = 6.1; vibrato = 0.002; vibratoHertz = 6.1; reverb = 0.25; pan = -0.35
        case .guitar:
            gain = 0.165; attack = 0.003; decay = 0.75; sustain = 0; release = 0.18
            cutoff = 500; keyFollow = 1.8; bite = 4.0; biteDecay = 0.12; detune = 0.0009
            tremolo = 0.45; tremoloHertz = 4.8; reverb = 0.45; pan = 0.3
        case .mutedGuitar:
            gain = 0.150; attack = 0.002; decay = 0.055; sustain = 0; release = 0.03
            cutoff = 450; keyFollow = 1.5; bite = 3; biteDecay = 0.03; detune = 0.0009; reverb = 0.2; pan = 0.4
        case .bass:
            source = .sine
            gain = 0.200; attack = 0.012; decay = 0.55; sustain = 0.12; release = 0.12
            cutoff = 700; reverb = 0.15
        case .electricBass:
            gain = 0.150; attack = 0.005; decay = 0.5; sustain = 0.35; release = 0.07
            cutoff = 230; keyFollow = 2; bite = 2.2; biteDecay = 0.08; detune = 0.0005; reverb = 0.05
        case .timpani:
            source = .drum
            gain = 0.260; attack = 0.002; decay = 0.55; sustain = 0; release = 0.4
            cutoff = 900; reverb = 0.5; pan = -0.1
        case .snare:
            source = .noise
            gain = 0.110; attack = 0.001; decay = 0.055; sustain = 0; release = 0.05
            cutoff = 1_900; keyFollow = 0; reverb = 0.35; pan = 0.1
        case .brush:
            source = .noise
            gain = 0.075; attack = 0.018; decay = 0.10; sustain = 0; release = 0.08
            cutoff = 3_400; keyFollow = 0; reverb = 0.2; pan = 0.15
        case .tick:
            source = .noise
            gain = 0.060; attack = 0.0008; decay = 0.014; sustain = 0; release = 0.02
            cutoff = 6_500; keyFollow = 0; reverb = 0.15; pan = -0.4
        }
    }
}

/// One note being played.
struct NoteVoice {
    private(set) var isActive = false
    private var instrument = Instrument(.strings)
    private var hertz: Float = 440
    private var velocity: Float = 0
    private var delay: Int32 = 0          // samples into the block before it starts
    private var held: Int32 = 0           // samples until the key is released
    private var age: Int32 = 0
    private var isReleased = false
    private var releaseFall: Float = 0
    private var decayFall: Float = 0
    private var biteFall: Float = 0
    private(set) var envelope: Float = 0
    private var bite: Float = 1
    private var gainL: Float = 0
    private var gainR: Float = 0
    private var phaseA = 0.0
    private var phaseB = 0.0
    private var wobble: Float = 0
    private var filter = StateFilter()
    private(set) var lastL: Float = 0
    private(set) var lastR: Float = 0

    mutating func start(_ note: Note, with instrument: Instrument, delay: Int32, sampleRate: Float) {
        self = NoteVoice()
        self.instrument = instrument
        isActive = true
        hertz = note.hertz
        velocity = note.velocity
        self.delay = delay
        held = max(1, note.frames)
        releaseFall = expf(-1 / (instrument.release * sampleRate))
        decayFall = expf(-1 / (instrument.decay * sampleRate))
        biteFall = expf(-Float(blockFrames) / (instrument.biteDecay * sampleRate))
        let gains = panGains(instrument.pan + note.pan)
        gainL = gains.left * instrument.gain * velocity * 1.4
        gainR = gains.right * instrument.gain * velocity * 1.4
        // Different start phases keep chords from piling up into one peak.
        phaseA = Double(note.hertz * 0.618).truncatingRemainder(dividingBy: 1)
        phaseB = Double(note.hertz * 0.377).truncatingRemainder(dividingBy: 1)
        if instrument.source == .drum || instrument.source == .sine || instrument.source == .bell { phaseA = 0; phaseB = 0 }
    }

    /// Lets go of the note early, for example when the music changes.
    mutating func release(within seconds: Float, sampleRate: Float) {
        guard isActive else { return }
        if delay > 0 && age == 0 { isActive = false; return }
        isReleased = true
        releaseFall = min(releaseFall, expf(-1 / (seconds * sampleRate)))
        if instrument.sustain == 0 { decayFall = min(decayFall, releaseFall) }
    }

    mutating func render(noise: inout Noise, scratch: Samples, sampleRate: Float, busL: Samples, busR: Samples, send: Samples) {
        guard isActive else { return }
        let first = Int(delay)
        delay = 0

        // Vibrato sets in only on held notes.
        let seconds = Float(age) / sampleRate
        let depth = instrument.vibrato * clamp((seconds - 0.25) * 3, 0, 1)
        let pitch = hertz * (1 + depth * sinTurn(seconds * instrument.vibratoHertz))
        source(pitch, first: first, noise: &noise, scratch: scratch, sampleRate: sampleRate)

        let cutoff = (instrument.cutoff + instrument.keyFollow * pitch) * (1 + instrument.bite * bite) * (0.6 + 0.4 * velocity)
        bite *= biteFall
        filter.tune(cutoff: min(cutoff, sampleRate * 0.4), resonance: instrument.source == .noise ? 1.1 : 0.75, sampleRate: sampleRate)
        let isNoise = instrument.source == .noise
        let rise = 1 / (instrument.attack * sampleRate)
        let tremoloStep = instrument.tremoloHertz / sampleRate

        for i in first..<blockFrames {
            if !isReleased {
                held -= 1
                if held <= 0 { isReleased = true }
            }
            if isReleased {
                envelope *= releaseFall
            } else if age < Int32(instrument.attack * sampleRate) {
                envelope = min(1, envelope + rise)
            } else {
                envelope = instrument.sustain + (envelope - instrument.sustain) * decayFall
            }
            wobble += tremoloStep
            if wobble >= 1 { wobble -= 1 }
            let shimmer = 1 - instrument.tremolo * (0.5 + 0.5 * sinTurn(wobble))
            let x = (isNoise ? filter.bandPass(scratch[i]) : filter.lowPass(scratch[i])) * envelope * shimmer
            lastL = x * gainL
            lastR = x * gainR
            busL[i] += lastL
            busR[i] += lastR
            send[i] += (lastL + lastR) * instrument.reverb
            age += 1
        }
        if envelope < 1e-4 && age > Int32(instrument.attack * sampleRate) {
            isActive = false
            lastL = 0
            lastR = 0
        }
    }

    /// Fills `scratch` with the raw wave.
    private mutating func source(_ pitch: Float, first: Int, noise: inout Noise, scratch: Samples, sampleRate: Float) {
        let frames = blockFrames - first
        let step = pitch / sampleRate
        let a = Float(phaseA), b = Float(phaseB)
        var stepB = step
        switch instrument.source {
        case .saws:
            let stepA = step * (1 - instrument.detune)
            stepB = step * (1 + instrument.detune)
            for i in 0..<frames {
                scratch[first + i] = 0.5 * (saw(a + stepA * Float(i), stepA) + saw(b + stepB * Float(i), stepB))
            }
            wrap(&phaseA, stepA, frames)
            wrap(&phaseB, stepB, frames)
            return
        case .square:
            // Two saws half a turn apart: only odd harmonics, like a clarinet.
            for i in 0..<frames {
                let p = a + step * Float(i)
                scratch[first + i] = 0.6 * (saw(p, step) - saw(p + 0.5, step))
            }
        case .drawbars:
            for i in 0..<frames {
                let p = a + step * Float(i)
                scratch[first + i] = 0.55 * sinTurn(p) + 0.40 * sinTurn(2 * p) + 0.28 * sinTurn(3 * p) + 0.16 * sinTurn(4 * p) + 0.07 * sinTurn(6 * p)
            }
        case .bell:
            // Frequency modulation at an inharmonic ratio; the strike is bright and the tail nearly pure.
            stepB = step * 3.51
            let depth = 0.20 * envelope * envelope
            for i in 0..<frames {
                let n = Float(i)
                scratch[first + i] = sinTurn(a + step * n + depth * sinTurn(b + stepB * n)) + 0.12 * sinTurn(2 * (a + step * n))
            }
        case .sine:
            for i in 0..<frames {
                let p = a + step * Float(i)
                scratch[first + i] = sinTurn(p) + 0.22 * sinTurn(2 * p) + 0.10 * sinTurn(3 * p)
            }
        case .drum:
            // A kettledrum: the head starts a little sharp, with an overtone at a fifth.
            let tight = step * (1 + 0.12 * expf(-Float(age) / (0.03 * sampleRate)))
            stepB = tight * 1.504
            let hiss = noise.block()
            let knock = expf(-Float(age) / (0.012 * sampleRate))
            for i in 0..<frames {
                let n = Float(i)
                scratch[first + i] = sinTurn(a + tight * n) + 0.42 * sinTurn(b + stepB * n) * envelope + 0.5 * hiss[i] * knock
            }
            wrap(&phaseA, tight, frames)
            wrap(&phaseB, stepB, frames)
            return
        case .noise:
            let hiss = noise.block()
            for i in 0..<frames { scratch[first + i] = hiss[i] * 1.6 }
        }
        wrap(&phaseA, step, frames)
        wrap(&phaseB, stepB, frames)
    }

    /// Sawtooth with rounded corners (polyBLEP), which removes nearly all aliasing.
    @inline(__always) private func saw(_ phase: Float, _ step: Float) -> Float {
        let p = phase - phase.rounded(.down)
        var y = 2 * p - 1
        if p < step {
            let t = p / step
            y -= t + t - t * t - 1
        } else if p > 1 - step {
            let t = (p - 1) / step
            y -= t * t + t + t + 1
        }
        return y
    }

    @inline(__always) private func wrap(_ phase: inout Double, _ step: Float, _ frames: Int) {
        phase += Double(step) * Double(frames)
        phase -= phase.rounded(.down)
    }
}
