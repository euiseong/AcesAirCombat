/// Air over your own aircraft: wind that grows with airspeed, stall buffet, and loose metal after damage.
struct AirVoice {
    private var speed: Float = 0
    private var turbulence: Float = 0
    private var buffet: Float = 0
    private var damage: Float = 0
    private var gust: Float = 0
    private var shake = 0.0
    private var rattle = 0.0

    private var rushL = StateFilter(), rushR = StateFilter()
    private var hissL = StateFilter(), hissR = StateFilter()
    private var thump = StateFilter()
    private var whistle = StateFilter()
    private var level = Glide()
    private var hissLevel = Glide()
    private var thumpLevel = Glide()
    private var rattleLevel = Glide()

    mutating func render(_ frame: UnsafePointer<SoundFrame>, noise: inout Noise, paces: Paces,
                         sampleRate: Float, busL: Samples, busR: Samples) {
        speed += (max(0, frame.pointee.airspeed) - speed) * paces.smooth
        turbulence += (clamp(frame.pointee.turbulence, 0, 1) - turbulence) * paces.smooth
        buffet += (clamp(frame.pointee.buffet, 0, 1) - buffet) * paces.smooth
        damage += (clamp(frame.pointee.damage, 0, 1) - damage) * paces.smooth

        // 250 m/s is a fast dive for a propeller fighter. The power 1.5 is gentler than nature,
        // which would leave slow flight silent and drown everything in a dive.
        let rush = min(speed / 250, 1.5)
        let force = rush * rush.squareRoot()
        gust += (noise.unit() - 0.5 - gust) * 0.02
        let wind = level.ramp(to: 0.55 * force * (1 + 2.0 * gust) + 1.0 * turbulence * min(rush, 0.6), pace: paces.smooth)
        // The cockpit of a jet is under pressure and sealed: it lets the rush through, but less of the hiss.
        let sealed: Float = frame.pointee.engine.tone.kind == .jet ? mix(0.5, 1, clamp(frame.pointee.exterior, 0, 1)) : 1
        let hiss = hissLevel.ramp(to: 0.20 * force * rush * sealed, pace: paces.smooth)
        // The tail shakes a few times per second as the flow breaks away.
        let shaking = thumpLevel.ramp(to: 7.5 * buffet * (0.4 + 0.6 * min(rush * 2, 1)), pace: paces.smooth)
        let rattling = rattleLevel.ramp(to: 1.0 * damage * min(rush * 1.4, 1), pace: paces.smooth)
        guard level.value + hissLevel.value + thumpLevel.value + rattleLevel.value > 1e-6 || wind.start > 0 else { return }

        rushL.tune(cutoff: 160 + 420 * rush, resonance: 0.8, sampleRate: sampleRate)
        rushR.tune(cutoff: 170 + 410 * rush, resonance: 0.8, sampleRate: sampleRate)
        hissL.tune(cutoff: 900 + 1_700 * rush, resonance: 0.7, sampleRate: sampleRate)
        hissR.tune(cutoff: 950 + 1_650 * rush, resonance: 0.7, sampleRate: sampleRate)
        thump.tune(cutoff: 48, resonance: 1.6, sampleRate: sampleRate)
        whistle.tune(cutoff: 620 + 900 * rush, resonance: 6, sampleRate: sampleRate)

        let a = noise.block(), b = noise.block(), c = noise.block(), d = noise.block()
        let shakeStart = Float(shake), shakeStep = 11.5 / sampleRate
        let rattleStart = Float(rattle), rattleStep = 23 / sampleRate
        for i in 0..<blockFrames {
            let n = Float(i)
            let w = wind.at(i), h = hiss.at(i)
            let beat = 0.55 + 0.45 * sinTurn(shakeStart + shakeStep * n)
            let shudder = softClip(thump.bandPass(c[i]) * shaking.at(i) * beat)
            let flap = max(0, sinTurn(rattleStart + rattleStep * n))
            let loose = whistle.bandPass(d[i]) * rattling.at(i) * (0.25 + flap * flap)
            busL[i] += rushL.bandPass(a[i]) * w + hissL.bandPass(b[i]) * h + 0.8 * shudder + 0.8 * loose
            busR[i] += rushR.bandPass(b[i]) * w + hissR.bandPass(a[i]) * h + 0.8 * shudder + 0.6 * loose
        }
        shake += Double(shakeStep) * Double(blockFrames)
        shake -= shake.rounded(.down)
        rattle += Double(rattleStep) * Double(blockFrames)
        rattle -= rattle.rounded(.down)
    }
}
