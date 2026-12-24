import Foundation

/// One gun mount. Every round strikes a set of filters: a blast of noise, a low thump and the
/// clatter of the breech. Because the filters are linear, rounds overlap by themselves,
/// however fast the gun is, and nothing ever has to be cut short.
struct GunVoice {
    private static var maxBarrels: Int { 8 }

    /// The filters for one side of the aircraft. Guns alternate between left and right.
    private struct Side {
        var blast: Float = 0        // decaying loudness of the noise
        var rise: Float = 0         // same with a softened attack
        var filter = StateFilter()
        var thump = Resonator()
        var breech = Resonator()

        @inline(__always) mutating func next(_ strike: Float, noise: Float, decay: Float, attack: Float,
                                             thumpLevel: Float, breechLevel: Float) -> Float {
            blast = blast * decay + strike
            rise += (blast - rise) * attack
            return filter.lowPass(noise) * rise + thump.next(strike) * thumpLevel + breech.next(strike) * breechLevel
        }

        var energy: Float { abs(blast) + abs(rise) }
    }

    private var gun = GunSound()
    private var port = Side()
    private var starboard = Side()
    private var strikesL: Samples
    private var strikesR: Samples
    /// Samples until each barrel may fire again.
    private var waits: UnsafeMutablePointer<Float>
    private var wasFiring = false
    private var spin: Float = 0       // rotary cannon only, 0...1
    private var tail = 0              // blocks until the last echo has faded
    private var decay: Float = 0
    private var attack: Float = 0
    private var level: Float = 0
    private var boom: Float = 0
    private var muffle = StateFilter()
    private var gainL = Glide()
    private var gainR = Glide()
    private(set) var roundsFired = 0

    init(in memory: AudioMemory) {
        strikesL = memory.floats(blockFrames)
        strikesR = memory.floats(blockFrames)
        waits = memory.floats(Self.maxBarrels)
    }

    /// Forgets everything except its buffers.
    mutating func reset() {
        gun = GunSound()
        port = Side()
        starboard = Side()
        for barrel in 0..<Self.maxBarrels { waits[barrel] = 0 }
        wasFiring = false
        spin = 0
        tail = 0
        muffle = StateFilter()
    }

    private mutating func adopt(_ new: GunSound, sampleRate: Float) {
        gun = new
        let caliber = clamp(new.caliber, 5, 60)
        let interval = 60 / max(new.roundsPerMinute, 1)
        let size = powf(caliber / 20, 0.6)
        // Rounds from one barrel must stay separate, or a fast gun turns into a hiss.
        let fullBlast = 0.028 * powf(caliber / 20, 1.1)
        let blastTime = min(fullBlast, interval * 0.35)
        decay = expf(-1 / (blastTime * sampleRate))
        attack = 1 - expf(-1 / (0.00025 * sampleRate))
        // More guns are louder, but not in proportion.
        level = 0.55 * powf(caliber / 20, 0.5) / powf(Float(max(new.barrels, 1)), 0.15)
        // What a fast gun loses in the length of each round it makes up for in punch.
        level *= powf(fullBlast / blastTime, 0.3)
        for barrel in 0..<Self.maxBarrels { waits[barrel] = 0 }
        spin = 0
        // Rounds that follow within a few hundredths of a second leave no room for a boom of their
        // own. Without this, a battery of machine guns would hum instead of rattle.
        let gap = interval / Float(max(new.barrels, 1))
        boom = 0.55 * min(1, 0.15 + gap / 0.05)

        func tune(_ side: inout Side, spread: Float) {
            side.filter.tune(cutoff: 3_400 / size * spread, resonance: 0.9, sampleRate: sampleRate)
            side.thump.tune(hertz: 82 / size * spread, decay: min(0.045 * size, 0.010 + gap * 0.6), sampleRate: sampleRate)
            side.breech.tune(hertz: 1_150 / size * spread, decay: min(0.012, interval * 0.3), sampleRate: sampleRate)
        }
        tune(&port, spread: 0.97)
        tune(&starboard, spread: 1.03)
    }

    /// - Parameters:
    ///   - level: from distance; 1 for your own guns
    ///   - cutoff: Hz, muffled by distance
    mutating func render(_ wanted: GunSound, level distanceLevel: Float, pan: Float, cutoff: Float,
                         noise: inout Noise, paces: Paces, sampleRate: Float, busL: Samples, busR: Samples) {
        let sameGun = wanted.caliber == gun.caliber && wanted.roundsPerMinute == gun.roundsPerMinute && wanted.barrels == gun.barrels
        // A new gun waits until the old one has died away.
        if !sameGun && tail == 0 { adopt(wanted, sampleRate: sampleRate) }
        let firing = wanted.isFiring && (sameGun || tail == 0) && gun.barrels > 0 && gun.roundsPerMinute > 0

        if gun.isRotary {
            let step = Float(blockFrames) / sampleRate
            spin = firing ? min(1, spin + step / 0.35) : max(0, spin - step / 0.6)
        } else {
            spin = 1
        }
        let barrels = min(Int(gun.barrels), Self.maxBarrels)
        let gains = panGains(pan)
        guard firing || tail > 0 else {
            for barrel in 0..<barrels { waits[barrel] = max(0, waits[barrel] - Float(blockFrames)) }
            gainL.value = gains.left * distanceLevel
            gainR.value = gains.right * distanceLevel
            wasFiring = false
            return
        }

        for i in 0..<blockFrames { strikesL[i] = 0; strikesR[i] = 0 }
        if gun.barrels > 0 { schedule(firing: firing, barrels: barrels, noise: &noise, sampleRate: sampleRate) }
        wasFiring = firing

        muffle.tune(cutoff: cutoff, resonance: 0.7, sampleRate: sampleRate)
        let hiss = noise.block(), other = noise.block()
        let l = gainL.ramp(to: gains.left * distanceLevel, pace: paces.smooth)
        let r = gainR.ramp(to: gains.right * distanceLevel, pace: paces.smooth)
        let near = cutoff > 11_000
        for i in 0..<blockFrames {
            var a = port.next(strikesL[i], noise: hiss[i], decay: decay, attack: attack, thumpLevel: boom, breechLevel: 0.16)
            var b = starboard.next(strikesR[i], noise: other[i], decay: decay, attack: attack, thumpLevel: boom, breechLevel: 0.16)
            a = softClip(a * level * 1.25)
            b = softClip(b * level * 1.25)
            if near {
                // Your own guns: wide, one side against the other.
                busL[i] += (0.95 * a + 0.45 * b) * l.at(i) * 1.1
                busR[i] += (0.45 * a + 0.95 * b) * r.at(i) * 1.1
            } else {
                let x = muffle.lowPass(a + b)
                busL[i] += x * l.at(i)
                busR[i] += x * r.at(i)
            }
        }
        // Half a second is long enough for the slowest thump to vanish.
        tail = firing ? Int(0.5 * sampleRate) / blockFrames : max(0, tail - 1)
        if tail == 0 {
            port.blast = 0; port.rise = 0
            starboard.blast = 0; starboard.rise = 0
        }
    }

    /// Finds every round that leaves a barrel during this block, to the sample.
    private mutating func schedule(firing: Bool, barrels: Int, noise: inout Noise, sampleRate: Float) {
        let interval = 60 / gun.roundsPerMinute * sampleRate
        if firing && !wasFiring {
            // The first gun answers the trigger at once; the others follow unevenly.
            for barrel in 1..<max(barrels, 1) {
                let stagger = interval * (Float(barrel) + 0.5 * (noise.unit() - 0.5)) / Float(barrels)
                waits[barrel] = max(waits[barrel], stagger)
            }
        }
        for barrel in 0..<barrels {
            guard firing else { waits[barrel] = max(0, waits[barrel] - Float(blockFrames)); continue }
            // No two guns run at quite the same rate. The differences cancel out over the mount.
            let offset = barrels > 1 ? (Float(barrel) / Float(barrels - 1) - 0.5) * 0.03 : 0
            let pace = interval * (1 + offset) / (gun.isRotary ? 0.45 + 0.55 * spin : 1)
            while waits[barrel] < Float(blockFrames) {
                let frame = min(max(Int(waits[barrel]), 0), blockFrames - 1)
                let strength = 0.88 + 0.24 * noise.unit()
                if barrels == 1 {
                    strikesL[frame] += strength * 0.75
                    strikesR[frame] += strength * 0.75
                } else if barrel % 2 == 0 {
                    strikesL[frame] += strength
                } else {
                    strikesR[frame] += strength
                }
                roundsFired += 1
                waits[barrel] += pace
            }
            waits[barrel] -= Float(blockFrames)
        }
    }
}
