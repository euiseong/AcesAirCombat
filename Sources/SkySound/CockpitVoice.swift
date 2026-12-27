/// Motors and warning tones in the cockpit: gear, flaps, missile seeker, radar warning.
struct CockpitVoice {
    // Motors.
    private var gearLevel = Glide(), flapLevel = Glide()
    private var gearSpeed: Float = 0, flapSpeed: Float = 0
    private var gearPhase = 0.0, flapPhase = 0.0
    private var motorFilter = StateFilter()

    // Seeker.
    private var seekerLevel = Glide()
    private var seekerPitch: Float = 140
    private var seekerEdge: Float = 0        // 0 searching ... 1 locked
    private var seekerPhase = 0.0
    private var throb = 0.0
    private var seekerFilter = StateFilter()
    private var lockAge: Float = 0           // s since it locked

    // Radar warning.
    private var warningClock = 0.0           // s since the state changed
    private var warningState = RadarWarningState.silent
    private var warningPhase = 0.0
    private var warningLevel = Glide()
    private var warningPitch: Float = 1_200

    mutating func render(_ frame: UnsafePointer<SoundFrame>, noise: inout Noise, paces: Paces,
                         sampleRate: Float, busL: Samples, busR: Samples) {
        motors(gear: frame.pointee.gearMoving, flaps: frame.pointee.flapsMoving, &noise, paces, sampleRate, busL, busR)
        seeker(frame.pointee.seeker, &noise, paces, sampleRate, busL, busR)
        radarWarning(frame.pointee.radarWarning, paces, sampleRate, busL, busR)
    }

    private mutating func motors(gear: Bool, flaps: Bool, _ noise: inout Noise, _ paces: Paces,
                                 _ sampleRate: Float, _ busL: Samples, _ busR: Samples) {
        let gearGain = gearLevel.ramp(to: gear ? 0.17 : 0, pace: paces.quick)
        let flapGain = flapLevel.ramp(to: flaps ? 0.12 : 0, pace: paces.quick)
        // The motors run up and coast down.
        gearSpeed += ((gear ? 1 : 0) - gearSpeed) * paces.smooth
        flapSpeed += ((flaps ? 1 : 0) - flapSpeed) * paces.smooth
        guard gearLevel.value > 0 || flapLevel.value > 0 || gearGain.start > 0 || flapGain.start > 0 else { return }

        motorFilter.tune(cutoff: 700, resonance: 0.8, sampleRate: sampleRate)
        let hiss = noise.block()
        let gearStep = (58 + 100 * gearSpeed) / sampleRate
        let flapStep = (90 + 215 * flapSpeed) / sampleRate
        let g0 = Float(gearPhase), f0 = Float(flapPhase)
        for i in 0..<blockFrames {
            let n = Float(i)
            let g = g0 + gearStep * n, f = f0 + flapStep * n
            // Hydraulic pump: a hollow buzz. Flap motor: higher and thinner.
            let pump = sinTurn(g) + 0.55 * sinTurn(3 * g) + 0.3 * sinTurn(7 * g)
            let motor = sinTurn(f) + 0.4 * sinTurn(2 * f) + 0.25 * sinTurn(5 * f)
            let oil = motorFilter.bandPass(hiss[i])
            let x = (pump * 0.62 + oil * 0.8) * gearGain.at(i) + (motor * 0.6 + oil * 0.3) * flapGain.at(i)
            busL[i] += x * 0.7
            busR[i] += x * 0.7
        }
        advance(&gearPhase, gearStep)
        advance(&flapPhase, flapStep)
    }

    /// Searching, the seeker mutters low and unevenly, and no louder than it must. Locked, it jumps to a steady tone,
    /// which steps back once it has been heard: it may last for minutes.
    private mutating func seeker(_ state: SeekerState, _ noise: inout Noise, _ paces: Paces,
                                 _ sampleRate: Float, _ busL: Samples, _ busR: Samples) {
        lockAge = state == .locked ? lockAge + Float(blockFrames) / sampleRate : 0
        let wanted: Float = state == .off ? 0 : (state == .locked ? mix(0.15, 0.075, clamp((lockAge - 1.2) / 0.8, 0, 1)) : 0.045)
        let gain = seekerLevel.ramp(to: wanted, pace: paces.quick)
        guard seekerLevel.value > 0 || gain.start > 0 else { return }
        if state != .off {
            let locked: Float = state == .locked ? 1 : 0
            seekerEdge += (locked - seekerEdge) * paces.smooth
            seekerPitch += ((state == .locked ? 590 : 135) - seekerPitch) * paces.smooth
        }
        let wander = (1 - seekerEdge) * 0.12 * sinTurn(Float(throb) * 0.5)
        let step = seekerPitch * (1 + wander) / sampleRate
        let throbStep = mix(5, 24, seekerEdge) / sampleRate
        seekerFilter.tune(cutoff: mix(420, 1_700, seekerEdge), resonance: 1.4, sampleRate: sampleRate)
        let hiss = noise.block()
        let p0 = Float(seekerPhase), t0 = Float(throb)
        for i in 0..<blockFrames {
            let n = Float(i)
            let p = p0 + step * n
            let buzz = sinTurn(p) + 0.5 * sinTurn(2 * p + 0.1) + 0.33 * sinTurn(3 * p) + 0.2 * sinTurn(5 * p)
            let throbbing = 1 - mix(0.45, 0.16, seekerEdge) * (0.5 + 0.5 * sinTurn(t0 + throbStep * n))
            let x = softClip(seekerFilter.lowPass(buzz + hiss[i] * mix(1.1, 0.35, seekerEdge)) * 1.1) * throbbing * gain.at(i)
            busL[i] += x * 0.62
            busR[i] += x * 0.78
        }
        advance(&seekerPhase, step)
        // Kept over two turns, because the wander runs at half this rate.
        throb += Double(throbStep) * Double(blockFrames)
        if throb >= 2 { throb -= 2 }
    }

    /// Search: a single chirp every 1.5 s. Tracking: five beeps a second. Launch: a two-tone alarm, without pause until
    /// nobody can have missed it, and then a short reminder every 0.9 s for as long as the missile flies.
    private mutating func radarWarning(_ state: RadarWarningState, _ paces: Paces,
                                       _ sampleRate: Float, _ busL: Samples, _ busR: Samples) {
        if state != warningState {
            warningState = state
            warningClock = 0
        }
        let clock = Float(warningClock)
        warningClock += Double(blockFrames) / Double(sampleRate)
        var isOn = false
        var level: Float = 0.12
        switch state {
        case .silent: warningClock = 0
        case .search:
            isOn = clock.truncatingRemainder(dividingBy: 1.5) < 0.09
            warningPitch = 1_150
        case .tracking:
            isOn = clock.truncatingRemainder(dividingBy: 0.2) < 0.10
            warningPitch = 1_480
        case .launch:
            let isFresh = clock < 1.35
            isOn = isFresh || clock.truncatingRemainder(dividingBy: 0.9) < 0.18
            if !isFresh { level = 0.085 }
            warningPitch = clock.truncatingRemainder(dividingBy: 0.18) < 0.09 ? 1_320 : 990
        }
        if warningClock > 602 { warningClock -= 600 }     // a whole number of the periods, near enough, and never fresh again
        let gain = warningLevel.ramp(to: isOn ? level : 0, pace: 0.30)
        guard warningLevel.value > 0 || gain.start > 0 else { return }
        let step = warningPitch / sampleRate
        let p0 = Float(warningPhase)
        for i in 0..<blockFrames {
            let p = p0 + step * Float(i)
            let x = (sinTurn(p) + 0.3 * sinTurn(3 * p)) * gain.at(i)
            busL[i] += x * 0.78
            busR[i] += x * 0.62
        }
        advance(&warningPhase, step)
    }

    @inline(__always) private func advance(_ phase: inout Double, _ step: Float) {
        phase += Double(step) * Double(blockFrames)
        phase -= phase.rounded(.down)
    }
}
