import Foundation

/// One running engine, piston or jet. Used for your own aircraft and for the others nearby.
struct EngineVoice {
    /// What the voice should sound like this block, after smoothing out the listener's position.
    struct Setting {
        var id: Int32
        var sound: EngineSound
        var level: Float          // from distance
        var pan: Float
        var doppler: Float
        var cutoff: Float         // Hz; muffled by the cockpit or by distance
    }

    private var id: Int32 = .min
    private var tone = EngineTone.silent

    private var level = Glide()
    private var left = Glide()
    private var right = Glide()
    private var power: Float = 0
    private var boost: Float = 0
    private var roughness: Float = 0
    private var doppler: Float = 1
    private var cutoff: Float = 1_000

    // Phases in turns.
    private var cycle = 0.0        // one engine cycle: every cylinder fires once
    private var twinCycle = 0.0
    private var blade = 0.0
    private var whine = 0.0
    private var twinWhine = 0.0
    private var shaft = 0.0
    private var sway = 0.0

    private var cylinder: Int32 = -1
    private var stroke: Float = 1
    private var nextStroke: Float = 1
    private var misfires: Float = 0
    private var drift: Float = 0

    private var body = StateFilter()
    private var gas = StateFilter()
    private var low = StateFilter()
    private var crackle: Float = 0

    mutating func render(_ setting: Setting, waves: EngineWaves, noise: inout Noise, paces: Paces,
                         sampleRate: Float, busL: Samples, busR: Samples) {
        if setting.id != id || setting.sound.tone != tone {
            // Fade out as the old engine, then become the new one while silent.
            guard level.value < 1e-3 else {
                sound(0, setting, waves, &noise, paces, sampleRate, busL, busR)
                return
            }
            id = setting.id
            tone = setting.sound.tone
            power = setting.sound.power
            boost = setting.sound.boost
            roughness = setting.sound.roughness
            doppler = setting.doppler
            cutoff = setting.cutoff
            let gains = panGains(setting.pan)
            left.value = gains.left
            right.value = gains.right
            level.value = 0
        }
        guard tone.kind != .none else { return }

        power = power + (setting.sound.power - power) * paces.smooth
        boost = boost + (setting.sound.boost - boost) * paces.smooth
        roughness = roughness + (setting.sound.roughness - roughness) * paces.smooth
        doppler = doppler + (setting.doppler - doppler) * paces.smooth
        cutoff = cutoff + (setting.cutoff - cutoff) * paces.smooth
        let target = setting.sound.isRunning ? setting.level : 0
        guard target > 0 || level.value > 0 else { return }
        sound(target, setting, waves, &noise, paces, sampleRate, busL, busR)
    }

    private mutating func sound(_ target: Float, _ setting: Setting, _ waves: EngineWaves, _ noise: inout Noise,
                                _ paces: Paces, _ sampleRate: Float, _ busL: Samples, _ busR: Samples) {
        let gains = panGains(setting.pan)
        let gain = level.ramp(to: target, pace: paces.quick)
        let l = left.ramp(to: gains.left, pace: paces.smooth)
        let r = right.ramp(to: gains.right, pace: paces.smooth)
        switch tone.kind {
        case .piston: piston(waves, &noise, sampleRate, gain, l, r, busL, busR)
        case .jet: jet(&noise, sampleRate, gain, l, r, busL, busR)
        case .none: break
        }
    }

    // MARK: - Piston

    private mutating func piston(_ waves: EngineWaves, _ noise: inout Noise, _ sampleRate: Float,
                                 _ gain: Ramp, _ l: Ramp, _ r: Ramp, _ busL: Samples, _ busR: Samples) {
        // A damaged engine also hunts up and down.
        sway += Double(Float(blockFrames) / sampleRate * 1.7)
        let hunting = 1 + roughness * 0.02 * (sinTurn(Float(sway.truncatingRemainder(dividingBy: 1))) + 0.6 * sinTurn(Float((sway * 2.3).truncatingRemainder(dividingBy: 1))))
        // The governor of a healthy one is never perfectly still either.
        drift += (noise.unit() - 0.5 - drift) * 0.01
        let rpm = tone.rpm(power: power, boost: boost) * hunting * (1 + 0.02 * drift)
        let cylinders = Float(tone.cylinders)
        let cycleStep = rpm / 120 * doppler / sampleRate
        // Two engines are never quite in step, which gives a slow beat.
        let twinStep = cycleStep * 0.9935
        let twinLevel: Float = tone.engines > 1 ? 0.75 : 0
        let bladeStep = tone.bladeRate(rpm: rpm) * doppler / sampleRate
        let whineStep = min(rpm / 60 * 58 * doppler / sampleRate, 0.4)

        let load = 0.40 + 0.60 * power + 0.18 * boost
        let hardness = clamp(0.15 + 0.45 * power + 0.40 * boost, 0, 1)
        let strain = 0.9 * boost
        let whineLevel = 0.035 * tone.supercharger * (0.3 + 0.7 * power) * (1 + boost)
        misfires = roughness * 0.5

        body.tune(cutoff: cutoff * (0.7 + 0.5 * power + 0.3 * boost), resonance: 0.8, sampleRate: sampleRate)
        gas.tune(cutoff: 420 + 500 * power, resonance: 0.9, sampleRate: sampleRate)
        let hiss = noise.block()

        let cycleStart = Float(cycle), twinStart = Float(twinCycle)
        let bladeStart = Float(blade), whineStart = Float(whine), shaftStart = Float(shaft)
        for i in 0..<blockFrames {
            let n = Float(i)
            var place = cycleStart + cycleStep * n
            if place >= 1 { place -= 1 }
            let position = place * cylinders
            let index = min(Int32(position), tone.cylinders - 1)
            let t = position - Float(index)
            if index != cylinder {
                cylinder = index
                stroke = nextStroke
                nextStroke = strokeStrength(index, &noise)
            }
            let strength = mix(stroke, nextStroke, t * t * (3 - 2 * t))
            var exhaust = waves.exhaust(t, hardness: hardness) * strength
            if twinLevel > 0 {
                let other = (twinStart + twinStep * n) * cylinders
                exhaust += twinLevel * waves.exhaust(other - other.rounded(.down), hardness: hardness)
            }

            // Emergency power: the exhaust overloads, and growls once per crankshaft turn.
            let growl = 1 + 0.30 * boost * sinTurn(place * 2)
            exhaust = mix(exhaust, softClip(exhaust * 2.2) * 0.9, strain * 0.6) * growl

            let b = bladeStart + bladeStep * n
            let prop = sinTurn(b) + 0.45 * sinTurn(2 * b + 0.13) + 0.22 * sinTurn(3 * b + 0.31)
            // Gas rushes out behind each stroke, and the propeller chops the air.
            let wash = gas.bandPass(hiss[i]) * (0.45 + 0.35 * sinTurn(b + 0.2) + 0.7 * (1 - t) * (1 - t) * strength) * (0.25 + 0.5 * power)
            let blower = sinTurn(whineStart + whineStep * n + 0.02 * sinTurn(shaftStart + rpm / 60 / sampleRate * n))

            let raw = 0.72 * exhaust + 0.16 * prop + 0.9 * wash
            let x = (body.lowPass(raw) + whineLevel * blower) * load * gain.at(i)
            busL[i] += x * l.at(i)
            busR[i] += x * r.at(i)
        }
        advance(&cycle, cycleStep)
        advance(&twinCycle, twinStep)
        advance(&blade, bladeStep)
        advance(&whine, whineStep)
        advance(&shaft, rpm / 60 / sampleRate)
    }

    /// Cylinders never burn exactly alike, and a damaged engine misses some strokes altogether.
    private mutating func strokeStrength(_ index: Int32, _ noise: inout Noise) -> Float {
        let habit = 0.90 + 0.10 * sinTurn(Float(index) * 0.381_966) + 0.22 * (noise.unit() - 0.5)
        guard misfires > 0.01 else { return habit }
        let chance = noise.unit()
        if chance < misfires { return habit * 0.15 }
        return habit * (chance > 1 - misfires * 0.2 ? 1.7 : 1)    // backfire
    }

    // MARK: - Jet

    private mutating func jet(_ noise: inout Noise, _ sampleRate: Float,
                              _ gain: Ramp, _ l: Ramp, _ r: Ramp, _ busL: Samples, _ busR: Samples) {
        let spool = tone.spool(power: power)
        let whineStep = min(tone.whineHertz * spool * doppler / sampleRate, 0.4)
        let twinStep = tone.engines > 1 ? whineStep * 1.0045 : whineStep * 0.737
        let twinLevel: Float = tone.engines > 1 ? 0.8 : 0.35
        let shaftStep = min(110 * spool * doppler / sampleRate, 0.1)

        // The whine leads at idle and is buried in the roar at full thrust.
        let whineLevel = tone.whineLevel * 0.26 * (1 - 0.55 * power)
        let roarLevel = 0.10 + 1.15 * power * power.squareRoot()
        let burner = boost
        body.tune(cutoff: min(tone.roarHertz * (0.8 + 1.4 * power) * doppler, cutoff * 1.5), resonance: 0.75, sampleRate: sampleRate)
        gas.tune(cutoff: 2_400 * (0.6 + 0.5 * power), resonance: 0.8, sampleRate: sampleRate)
        low.tune(cutoff: 75 + 25 * power, resonance: 1.2, sampleRate: sampleRate)
        let openness = clamp(cutoff / 5_000, 0.05, 1)
        let roar = noise.block(), hiss = noise.block(), rumble = noise.block(), pops = noise.block()

        let whineStart = Float(whine), twinStart = Float(twinWhine), shaftStart = Float(shaft)
        for i in 0..<blockFrames {
            let n = Float(i)
            // Damaged blades grind once per turn.
            let grind = 1 + roughness * 0.9 * sinTurn(shaftStart + shaftStep * n)
            let p = whineStart + whineStep * n
            let whistle = (sinTurn(p) + 0.18 * sinTurn(2 * p) + twinLevel * sinTurn(twinStart + twinStep * n)) * grind

            // Afterburner: a deep, uneven rumble with a sharp edge on its peaks.
            crackle += (abs(pops[i]) - 0.5 - crackle) * 0.004
            let deep = low.bandPass(rumble[i])
            let burning = deep * (3.2 + 40 * max(0, crackle)) * burner
            let jet = body.lowPass(roar[i]) * roarLevel * (1 + 0.45 * burner) + 0.9 * deep * roarLevel
                + gas.bandPass(hiss[i]) * 0.16 * roarLevel * openness
            let rough = roughness * 0.8 * deep * max(0, grind)
            let x = (whineLevel * whistle + 0.75 * softClip(1.9 * (jet + burning + rough))) * gain.at(i)
            busL[i] += x * l.at(i)
            busR[i] += x * r.at(i)
        }
        advance(&whine, whineStep)
        advance(&twinWhine, twinStep)
        advance(&shaft, shaftStep)
    }

    /// Phases are kept in double precision and wrapped, so that pitch stays exact for hours.
    @inline(__always) private func advance(_ phase: inout Double, _ step: Float) {
        phase += Double(step) * Double(blockFrames)
        phase -= phase.rounded(.down)
    }
}

/// The pressure wave of one exhaust stroke, soft at low power and sharp at high power.
/// Built from a limited number of harmonics, so that it never aliases.
struct EngineWaves {
    private static var size: Int { 1_024 }
    private let soft: Samples
    private let hard: Samples

    init(in memory: AudioMemory) {
        soft = memory.floats(Self.size + 1)
        hard = memory.floats(Self.size + 1)
        fill(soft, harmonics: 7, falloff: 1.7)
        fill(hard, harmonics: 12, falloff: 1.2)
    }

    private func fill(_ table: Samples, harmonics: Int, falloff: Float) {
        var peak: Float = 0
        for i in 0...Self.size {
            var sum: Float = 0
            for h in 1...harmonics {
                // Phases near a cosine make a pulse; a slight spread keeps it from being spiky.
                let turns = Float(i * h % Self.size) / Float(Self.size) + 0.25 + 0.035 * Float(h * h % 7)
                sum += sinTurn(turns) * powf(Float(h), -falloff)
            }
            table[i] = sum
            peak = max(peak, abs(sum))
        }
        for i in 0...Self.size { table[i] /= peak }
    }

    @inline(__always) func exhaust(_ t: Float, hardness: Float) -> Float {
        let place = clamp(t, 0, 0.999_999) * Float(Self.size)
        let index = Int(place)
        let part = place - Float(index)
        return mix(mix(soft[index], soft[index + 1], part), mix(hard[index], hard[index + 1], part), hardness)
    }
}
