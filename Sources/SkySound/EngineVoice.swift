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
        var width: Float = 0      // 0 a point in the distance ... 1 all round you
        var labor: Float = 0      // how hard the turn bears on propeller and intake, 0...1
    }

    /// What reaches one ear. The banks of an engine, or the engines of a pair, do not reach both alike.
    private struct Ear {
        // Every stroke strikes a critically damped filter, which answers with one puff of gas.
        private var rise: Float = 0
        private var puff: Float = 0
        private var carried: Float = 0       // what of a stroke belongs to the next sample
        private var offset: Float = 0
        private var edge: Float = 0
        private var pipe = StateFilter()     // the exhaust stubs or collector ring
        private var cowl = StateFilter()
        private var spit = StateFilter()
        private var frame = StateFilter()    // the airframe that shakes along
        private var body = StateFilter()

        mutating func tunePiston(pipe hertz: Float, cowl hollow: Float, spit gas: Float, cutoff: Float, sampleRate: Float) {
            pipe.tune(cutoff: hertz, resonance: 1.5, sampleRate: sampleRate)
            cowl.tune(cutoff: hollow, resonance: 1.2, sampleRate: sampleRate)
            spit.tune(cutoff: gas, resonance: 0.8, sampleRate: sampleRate)
            frame.tune(cutoff: 62, resonance: 1.1, sampleRate: sampleRate)
            body.tune(cutoff: cutoff, resonance: 0.75, sampleRate: sampleRate)
        }

        /// A stroke `late` samples ago, a fraction of one.
        @inline(__always) mutating func strike(_ strength: Float, late: Float) {
            rise += strength * late
            carried += strength * (1 - late)
        }

        /// - Parameters:
        ///   - decay, unit: length of a puff, and what makes its peak 1
        @inline(__always) mutating func piston(decay: Float, unit: Float, hiss: Float, spitLevel: Float, rasp: Float, deep: Float, rumble: Float, beat: Float, drive: Float) -> Float {
            let gust = rise
            puff = puff * decay + rise * unit
            rise = rise * decay + carried
            carried = 0
            offset += (puff - offset) * 0.004
            let wave = puff - offset
            // The front of each puff is steep: it gives the engine its rasp.
            edge += (gust - edge) * 0.03
            let x = 0.70 * wave + 1.25 * pipe.bandPass(wave) + 1.5 * cowl.bandPass(wave + 0.6 * rasp * (gust - edge)) + rasp * (gust - edge)
                + spit.bandPass(hiss) * spitLevel * (0.15 + gust) + frame.bandPass(deep) * rumble + beat
            return body.lowPass(softClip(x * drive))
        }

        mutating func tuneJet(roar: Float, deep: Float, tear: Float, cutoff: Float, sampleRate: Float) {
            pipe.tune(cutoff: roar, resonance: 0.75, sampleRate: sampleRate)
            cowl.tune(cutoff: roar * 0.38, resonance: 1.3, sampleRate: sampleRate)
            spit.tune(cutoff: tear, resonance: 0.8, sampleRate: sampleRate)
            frame.tune(cutoff: deep, resonance: 1.2, sampleRate: sampleRate)
            body.tune(cutoff: cutoff, resonance: 0.7, sampleRate: sampleRate)
        }

        /// `steep`: how far the pressure has steep peaks and shallow troughs, 0...1. That is what tears at the ear.
        @inline(__always) mutating func jet(_ noise: Float, hiss: Float, deep: Float, roarLevel: Float, tearLevel: Float, deepLevel: Float, steep: Float) -> Float {
            let rumble = frame.bandPass(deep) * deepLevel
            let x = pipe.lowPass(noise) * roarLevel + cowl.bandPass(noise) * roarLevel * 1.2
                + spit.bandPass(hiss) * tearLevel + rumble * steep
            let skewed = softClip(1.5 * x + steep * (0.9 * x * abs(x) + 0.5 * x * x))
            offset += (skewed - offset) * 0.004
            // Unless the jet crackles, the rumble must not choke the roar in the bend of the clipping: that would rattle.
            return body.lowPass(skewed - offset + 1.25 * softClip(0.8 * rumble) * (1 - steep) * (1 - steep))
        }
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
    private var labor: Float = 0

    // Phases in turns.
    private var cycle = 0.0        // one engine cycle: every cylinder fires once
    private var twinCycle = 0.0
    private var propeller = 0.0
    private var whine = 0.0
    private var twinWhine = 0.0
    private var shaft = 0.0
    private var sway = 0.0

    private var cylinder: Int32 = -1
    private var twinCylinder: Int32 = -1
    private var misfires: Float = 0
    // An engine is never quite steady. These two wander about zero, usually within -1 ... 1.
    private var surge: Float = 0
    private var breath: Float = 0

    private var port = Ear(), starboard = Ear()
    private var tear: Float = 0
    private var flutter: Float = 0
    private var wasLit = false
    private var light: Float = 0        // the bang of an afterburner that has just been lit

    mutating func render(_ setting: Setting, noise: inout Noise, paces: Paces,
                         sampleRate: Float, busL: Samples, busR: Samples) {
        if setting.id != id || setting.sound.tone != tone {
            // Fade out as the old engine, then become the new one while silent.
            guard level.value < 1e-3 else {
                sound(0, setting, &noise, paces, sampleRate, busL, busR)
                return
            }
            id = setting.id
            tone = setting.sound.tone
            power = setting.sound.power
            boost = setting.sound.boost
            roughness = setting.sound.roughness
            doppler = setting.doppler
            cutoff = setting.cutoff
            labor = setting.labor
            wasLit = boost > 0.05
            light = 0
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
        labor = labor + (setting.labor - labor) * paces.slow
        let target = setting.sound.isRunning ? setting.level : 0
        guard target > 0 || level.value > 0 else { return }
        sound(target, setting, &noise, paces, sampleRate, busL, busR)
    }

    private mutating func sound(_ target: Float, _ setting: Setting, _ noise: inout Noise,
                                _ paces: Paces, _ sampleRate: Float, _ busL: Samples, _ busR: Samples) {
        let gains = panGains(setting.pan)
        let gain = level.ramp(to: target, pace: paces.quick)
        let l = left.ramp(to: gains.left, pace: paces.smooth)
        let r = right.ramp(to: gains.right, pace: paces.smooth)
        let seconds = Float(blockFrames) / sampleRate
        surge = wander(surge, over: 0.8, seconds, &noise)
        breath = wander(breath, over: 0.18, seconds, &noise)
        switch tone.kind {
        case .piston: piston(setting.width, &noise, sampleRate, gain, l, r, busL, busR)
        case .jet: jet(setting.width, &noise, sampleRate, gain, l, r, busL, busR)
        case .none: break
        }
    }

    /// Noise that takes about `time` to change its mind, at the same strength whatever that time is.
    private func wander(_ value: Float, over time: Float, _ seconds: Float, _ noise: inout Noise) -> Float {
        let pace = seconds / time
        return value * (1 - pace) + (noise.unit() - 0.5) * (6 * pace).squareRoot()
    }

    // MARK: - Piston

    private mutating func piston(_ width: Float, _ noise: inout Noise, _ sampleRate: Float,
                                 _ gain: Ramp, _ l: Ramp, _ r: Ramp, _ busL: Samples, _ busR: Samples) {
        // A damaged engine also hunts up and down.
        sway += Double(Float(blockFrames) / sampleRate * 1.7)
        let hunting = 1 + roughness * 0.02 * (sinTurn(Float(sway.truncatingRemainder(dividingBy: 1))) + 0.6 * sinTurn(Float((sway * 2.3).truncatingRemainder(dividingBy: 1))))
        // The governor of a healthy one is never perfectly still either, and a hard turn drags at the propeller.
        let rpm = tone.rpm(power: power, boost: boost) * hunting * (1 + 0.0012 * surge - 0.02 * labor)
        let cylinders = Float(tone.cylinders)
        let firing = tone.firingRate(rpm: rpm)
        let cycleStep = rpm / 120 * doppler / sampleRate
        // Two engines are never quite in step, which gives a slow beat.
        let twinStep = cycleStep * 0.9935
        let isTwin = tone.engines > 1
        let propellerStep = rpm / 60 * tone.propGearing * doppler / sampleRate
        let blades = Float(tone.blades)
        let whineStep = min(rpm / 60 * 58 * doppler / sampleRate, 0.4)

        // A puff of gas lasts one or two milliseconds, the shorter the higher the pressure behind it.
        let hardness = clamp(0.15 + 0.60 * power + 0.25 * boost, 0, 1)
        let length = min(mix(0.0018, 0.0007, hardness) * (tone.isRadial ? 1.25 : 1), 0.32 / firing)
        let decay = expf(-1 / (length * sampleRate)), unit = (1 - decay) * 2.72
        let isRadial = tone.isRadial
        misfires = roughness * 0.5

        let pipe: Float = isRadial ? 118 : 165, cowl: Float = isRadial ? 840 : 730
        let muffle = cutoff * (0.75 + 0.5 * power + 0.3 * boost)
        port.tunePiston(pipe: pipe, cowl: cowl, spit: 700 + 900 * power, cutoff: muffle, sampleRate: sampleRate)
        starboard.tunePiston(pipe: pipe * 1.06, cowl: cowl * 0.95, spit: 760 + 870 * power, cutoff: muffle, sampleRate: sampleRate)

        let load = (0.42 + 0.32 * power + 0.06 * boost + 0.04 * labor) * (1 + 0.05 * surge + 0.04 * breath)
        let drive = 1.0 + 0.60 * power + 0.10 * boost + 0.35 * labor
        let spitLevel = 0.5 + 1.7 * power + 0.8 * boost
        let rasp = 0.12 + 0.55 * power + 0.20 * boost
        let rumble = (0.35 + 0.65 * power + 0.3 * boost) * (1 + 0.8 * labor + 0.25 * breath)
        // The blades bite harder when the disc meets the air at an angle.
        let chop = 0.30 * (0.35 + 0.65 * power) * (1 + 1.1 * labor + 0.10 * breath)
        let whineLevel = 0.030 * tone.supercharger * (0.3 + 0.7 * power) * (1 + boost)
        let hissL = noise.block(), hissR = noise.block(), deepL = noise.block(), deepR = noise.block()

        let cycleStart = Float(cycle), twinStart = Float(twinCycle)
        let propellerStart = Float(propeller), whineStart = Float(whine), shaftStart = Float(shaft)
        for i in 0..<blockFrames {
            let n = Float(i)
            var place = cycleStart + cycleStep * n
            if place >= 1 { place -= 1 }
            // Emergency power: the engine growls once per crankshaft turn.
            let growl = 1 + (0.10 + 0.40 * boost) * sinTurn(place * 2)
            let index = min(Int32(place * cylinders), tone.cylinders - 1)
            if index != cylinder {
                cylinder = index
                let late = clamp((place * cylinders - Float(index)) / (cycleStep * cylinders), 0, 1)
                fire(index, late: late, growl: growl, isRadial: isRadial, engine: isTwin ? -1 : 0, &noise)
            }
            if isTwin {
                var other = twinStart + twinStep * n
                if other >= 1 { other -= 1 }
                let twin = min(Int32(other * cylinders), tone.cylinders - 1)
                if twin != twinCylinder {
                    twinCylinder = twin
                    let late = clamp((other * cylinders - Float(twin)) / (twinStep * cylinders), 0, 1)
                    fire(twin, late: late, growl: growl, isRadial: isRadial, engine: 1, &noise)
                }
            }

            // Blades pass one side and then the other, and no two are set quite alike.
            let turn = propellerStart + propellerStep * n
            let uneven = 1 + 0.14 * sinTurn(turn)
            let beatL = blade(turn * blades) * uneven * chop, beatR = blade(turn * blades + 0.12) * uneven * chop
            let blower = whineLevel * sinTurn(whineStart + whineStep * n + 0.02 * sinTurn(shaftStart + rpm / 60 / sampleRate * n))

            let a = port.piston(decay: decay, unit: unit, hiss: hissL[i], spitLevel: spitLevel, rasp: rasp, deep: deepL[i], rumble: rumble, beat: beatL, drive: drive)
            let b = starboard.piston(decay: decay, unit: unit, hiss: hissR[i], spitLevel: spitLevel, rasp: rasp, deep: deepR[i], rumble: rumble, beat: beatR, drive: drive)
            let middle = 0.5 * (a + b), side = 0.5 * (a - b) * width
            let volume = load * gain.at(i)
            busL[i] += (middle + side + blower) * volume * l.at(i)
            busR[i] += (middle - side + blower) * volume * r.at(i)
        }
        advance(&cycle, cycleStep)
        advance(&twinCycle, twinStep)
        advance(&propeller, propellerStep)
        advance(&whine, whineStep)
        advance(&shaft, rpm / 60 / sampleRate)
    }

    /// The pressure as a blade goes by, `turn` of the way to the next one.
    @inline(__always) private func blade(_ turn: Float) -> Float {
        sinTurn(turn) + 0.62 * sinTurn(2 * turn + 0.13) + 0.45 * sinTurn(3 * turn + 0.31) + 0.30 * sinTurn(4 * turn + 0.42) + 0.18 * sinTurn(5 * turn + 0.6)
    }

    /// One cylinder fires. `engine` is -1 for the left one of a pair and 1 for the right one.
    private mutating func fire(_ index: Int32, late: Float, growl: Float, isRadial: Bool, engine: Float, _ noise: inout Noise) {
        let strength = strokeStrength(index, isRadial: isRadial, &noise) * growl
        // The banks of a V-12 fire by turns. The cylinders of a radial share a ring, and which outlet is nearer
        // follows no such order, so that it sounds rougher and lower.
        let isPort = isRadial ? sinTurn(Float(index) * 0.381_966 + 0.1) > 0 : index % 2 == 0
        var (near, far): (Float, Float) = isRadial ? (1.0, 0.62) : (1.0, 0.60)
        // One bank is always a little louder than the other: hence the drone at half the firing rate.
        if isPort { near *= 1.24; far *= 1.24 } else { near *= 0.68; far *= 0.68 }
        if engine != 0 { (near, far) = (near * 0.8, far * 0.8) }
        let toPort = (isPort ? near : far) * (engine > 0 ? 0.45 : 1), toStarboard = (isPort ? far : near) * (engine < 0 ? 0.45 : 1)
        port.strike(strength * toPort, late: late)
        starboard.strike(strength * toStarboard, late: late)
    }

    /// Cylinders never burn exactly alike, and a damaged engine misses some strokes altogether.
    private mutating func strokeStrength(_ index: Int32, isRadial: Bool, _ noise: inout Noise) -> Float {
        let habit = 0.90 + (isRadial ? 0.50 : 0.26) * sinTurn(Float(index) * 0.381_966 + 0.3) + 0.44 * (noise.unit() - 0.5)
        guard misfires > 0.01 else { return habit }
        let chance = noise.unit()
        if chance < misfires { return habit * 0.15 }
        return habit * (chance > 1 - misfires * 0.2 ? 2.2 : 1)    // backfire
    }

    // MARK: - Jet

    private mutating func jet(_ width: Float, _ noise: inout Noise, _ sampleRate: Float,
                              _ gain: Ramp, _ l: Ramp, _ r: Ramp, _ busL: Samples, _ busR: Samples) {
        let spool = tone.spool(power: power) * (1 + 0.0010 * surge)
        let whineStep = min(tone.whineHertz * spool * doppler / sampleRate, 0.4)
        let isTwin = tone.engines > 1
        let twinStep = isTwin ? whineStep * 1.0045 : whineStep * 0.737
        let twinLevel: Float = isTwin ? 0.8 : 0.35
        // A bigger engine turns more slowly.
        let shaftStep = min(tone.roarHertz * 0.29 * spool * doppler / sampleRate, 0.1)

        // The whine leads at idle and is buried in the roar at full thrust.
        let thrust = power * power.squareRoot()
        let whineLevel = tone.whineLevel * 0.24 * (1 - 0.55 * power)
        let roarLevel = (0.13 + 1.15 * thrust + 0.20 * boost) * (1 + 0.10 * surge + 0.12 * breath + 0.25 * labor)
        let deepLevel = (0.40 + 5.4 * thrust + 3.8 * boost) * (1 + 0.12 * breath + 0.9 * labor)
        let buzzLevel = (0.03 + 0.085 * power + 0.03 * boost) * (1 + 0.5 * labor)
        let steep = tone.crackle * (0.15 * thrust + 0.65 * boost)
        let tearing = 0.03 * thrust + 0.70 * steep
        // An even roar is dull. Its upper end would only be a hiss.
        let cut = min(cutoff * mix(0.75, 1.7, min(1, 2 * steep)), 9_000)
        let pitch = (0.75 + 0.70 * power + 0.45 * steep) * doppler
        port.tuneJet(roar: tone.roarHertz * pitch, deep: 62 + 26 * power, tear: 1_500 + 900 * power, cutoff: cut, sampleRate: sampleRate)
        starboard.tuneJet(roar: tone.roarHertz * pitch * 1.05, deep: 66 + 25 * power, tear: 1_600 + 860 * power, cutoff: cut, sampleRate: sampleRate)

        // An afterburner lights with a bang.
        let isLit = boost > 0.05
        if isLit && !wasLit { light = 1 }
        wasLit = isLit
        light *= expf(-Float(blockFrames) / (0.16 * sampleRate))
        let bang = 1 + 2.2 * light

        let roarL = noise.block(), roarR = noise.block(), deepL = noise.block(), deepR = noise.block()
        let hissL = noise.block(), hissR = noise.block(), gusts = noise.block()
        let whineStart = Float(whine), twinStart = Float(twinWhine), shaftStart = Float(shaft)
        let tearPace = 90 / sampleRate, flutterPace = 60 / sampleRate
        let tearGain = 1 / tearPace.squareRoot(), flutterGain = 1 / flutterPace.squareRoot()
        for i in 0..<blockFrames {
            let n = Float(i)
            let s = shaftStart + shaftStep * n
            // Damaged blades grind once per turn.
            let grind = 1 + roughness * 0.9 * sinTurn(s)
            let p = whineStart + whineStep * n
            // Several stages sing at once, each with blades of its own number.
            let whistle = (sinTurn(p) * (1 + 0.12 * sinTurn(s)) + 0.18 * sinTurn(2 * p) + twinLevel * sinTurn(twinStart + twinStep * n)) * grind
            let hum = sinTurn(s) + 0.60 * sinTurn(2 * s + 0.2) + 0.35 * sinTurn(3 * s + 0.45) + 0.12 * sinTurn(5 * s + 0.1)

            // The jet does not roar evenly: it tears in short gusts, and a burning one flutters.
            tear += (gusts[i] - tear) * tearPace
            flutter += (gusts[blockFrames - 1 - i] - flutter) * flutterPace
            let gust = max(0, 1 + 0.9 * steep * tear * tearGain)
            let beat = max(0, 1 + (0.20 + 0.80 * boost) * flutter * flutterGain) * bang
            let turning = hum * buzzLevel * grind + roughness * 0.12 * (grind - 1)

            let a = port.jet(roarL[i], hiss: hissL[i], deep: deepL[i], roarLevel: roarLevel * (0.6 + 0.4 * gust), tearLevel: tearing * gust * gust, deepLevel: deepLevel * beat, steep: steep)
            let b = starboard.jet(roarR[i], hiss: hissR[i], deep: deepR[i], roarLevel: roarLevel * (0.6 + 0.4 * gust), tearLevel: tearing * gust * gust, deepLevel: deepLevel * beat, steep: steep)
            let middle = 0.5 * (a + b), side = 0.40 * (a - b) * width
            let volume = gain.at(i)
            // Clean tones stay out of the distortion of the roar, which would turn them into a rasp.
            let tones = whineLevel * whistle + turning
            busL[i] += (1.5 * (middle + side) + tones) * volume * l.at(i)
            busR[i] += (1.5 * (middle - side) + tones) * volume * r.at(i)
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
