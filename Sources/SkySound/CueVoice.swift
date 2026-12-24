import Foundation

/// How to build a one-time sound out of five simple layers.
struct CueRecipe {
    var seconds: Float = 0.5                 // everything is over by then

    // Filtered noise whose cutoff slides: blasts, whooshes.
    var noise: Float = 0
    var noiseAttack: Float = 0.001
    var noiseDecay: Float = 0.1
    var cutoffStart: Float = 4_000
    var cutoffEnd: Float = 400
    var cutoffTime: Float = 0.1
    var bandPass = false

    // Low noise that swells and rolls away.
    var rumble: Float = 0
    var rumbleAttack: Float = 0.05
    var rumbleDecay: Float = 1
    var rumbleCutoff: Float = 110

    // A falling low tone: the punch.
    var thump: Float = 0
    var thumpStart: Float = 120
    var thumpEnd: Float = 45
    var thumpTime: Float = 0.05
    var thumpDecay: Float = 0.15

    // Struck metal.
    var ring: Float = 0
    var ringHertz: Float = 900
    var ringDecay: Float = 0.08

    // One or two short tones: menus.
    var blip: Float = 0
    var blipFirst: Float = 880
    var blipSecond: Float = 880
    var blipSwitch: Float = 0.05
    var blipDecay: Float = 0.05

    var reverb: Float = 0

    init() {}

    init(_ cue: Cue) {
        switch cue {
        case .hit(let caliber):
            let size = powf(clamp(caliber, 5, 60) / 20, 0.5)
            seconds = 0.6
            noise = 0.43 * size; noiseDecay = 0.022 * size
            cutoffStart = 5_000 / size; cutoffEnd = 700; cutoffTime = 0.02
            thump = 0.47 * size; thumpStart = 170 / size; thumpEnd = 60 / size; thumpTime = 0.03; thumpDecay = 0.07 * size
            ring = 0.15; ringHertz = 760 / size; ringDecay = 0.10
            reverb = 0.05
        case .explosion(let size):
            let s = clamp(size, 0.05, 2)
            seconds = 1.2 + 2.4 * s
            noise = 0.51 * powf(s, 0.35); noiseAttack = 0.0015; noiseDecay = 0.12 + 0.22 * s
            cutoffStart = 5_500; cutoffEnd = 240; cutoffTime = 0.10 + 0.10 * s
            rumble = 0.82 * s.squareRoot(); rumbleAttack = 0.03; rumbleDecay = 0.35 + 0.75 * s; rumbleCutoff = 130
            thump = 0.47 * s.squareRoot(); thumpStart = 95; thumpEnd = 32; thumpTime = 0.12; thumpDecay = 0.22 + 0.2 * s
            reverb = 0.25
        case .flakBurst:
            // A short, hard crump, without the rolling of a burning aircraft.
            seconds = 1.3
            noise = 0.50; noiseAttack = 0.001; noiseDecay = 0.07
            cutoffStart = 4_200; cutoffEnd = 300; cutoffTime = 0.06
            rumble = 0.45; rumbleAttack = 0.02; rumbleDecay = 0.28; rumbleCutoff = 170
            thump = 0.45; thumpStart = 130; thumpEnd = 48; thumpTime = 0.07; thumpDecay = 0.13
            reverb = 0.2
        case .missileLaunch:
            seconds = 2.8
            noise = 0.85; noiseAttack = 0.03; noiseDecay = 0.75
            cutoffStart = 2_600; cutoffEnd = 420; cutoffTime = 0.8; bandPass = true
            rumble = 0.6; rumbleAttack = 0.02; rumbleDecay = 0.6; rumbleCutoff = 160
            thump = 0.4; thumpStart = 110; thumpEnd = 50; thumpDecay = 0.12
            reverb = 0.08
        case .ejection:
            seconds = 2
            noise = 0.67; noiseAttack = 0.001; noiseDecay = 0.18
            cutoffStart = 5_000; cutoffEnd = 900; cutoffTime = 0.15
            rumble = 0.67; rumbleAttack = 0.12; rumbleDecay = 0.5; rumbleCutoff = 420
            thump = 0.5; thumpStart = 150; thumpEnd = 60; thumpDecay = 0.1
            ring = 0.12; ringHertz = 420; ringDecay = 0.15
        case .gearLocked:
            seconds = 0.5
            noise = 0.16; noiseDecay = 0.015; cutoffStart = 1_800; cutoffEnd = 500; cutoffTime = 0.02
            thump = 0.50; thumpStart = 105; thumpEnd = 62; thumpTime = 0.02; thumpDecay = 0.06
            ring = 0.10; ringHertz = 310; ringDecay = 0.07
        case .flapsStopped:
            seconds = 0.35
            noise = 0.10; noiseDecay = 0.01; cutoffStart = 1_500; cutoffEnd = 600; cutoffTime = 0.02
            thump = 0.28; thumpStart = 150; thumpEnd = 90; thumpTime = 0.02; thumpDecay = 0.04
        case .touchdown(let force, let chirps):
            let s = clamp(force, 0.3, 3).squareRoot()
            seconds = 0.9
            thump = 0.42 * s; thumpStart = 92; thumpEnd = 42; thumpTime = 0.03; thumpDecay = 0.09 + 0.04 * s
            rumble = 0.30 * s; rumbleAttack = 0.01; rumbleDecay = 0.16; rumbleCutoff = 150
            if chirps {
                noise = 0.55; noiseAttack = 0.012; noiseDecay = 0.055
                cutoffStart = 1_500; cutoffEnd = 950; cutoffTime = 0.08; bandPass = true
                ring = 0.10; ringHertz = 1_150; ringDecay = 0.05
            }
        case .chuteOpens:
            seconds = 1.0
            noise = 0.30; noiseAttack = 0.02; noiseDecay = 0.12; cutoffStart = 1_400; cutoffEnd = 350; cutoffTime = 0.1
            thump = 0.38; thumpStart = 80; thumpEnd = 45; thumpTime = 0.05; thumpDecay = 0.12
        case .menuMove:
            seconds = 0.12
            blip = 0.17; blipFirst = 1_050; blipSecond = 1_050; blipDecay = 0.016
            noise = 0.05; noiseDecay = 0.004; cutoffStart = 5_000; cutoffEnd = 3_000
        case .menuSelect:
            seconds = 0.45
            blip = 0.24; blipFirst = 660; blipSecond = 990; blipSwitch = 0.055; blipDecay = 0.085
            thump = 0.18; thumpStart = 220; thumpEnd = 130; thumpDecay = 0.03
        case .menuBack:
            seconds = 0.35
            blip = 0.21; blipFirst = 740; blipSecond = 494; blipSwitch = 0.05; blipDecay = 0.06
        case .menuDenied:
            seconds = 0.35
            blip = 0.24; blipFirst = 196; blipSecond = 185; blipSwitch = 0.09; blipDecay = 0.09
            noise = 0.05; noiseDecay = 0.03; cutoffStart = 900; cutoffEnd = 500
        }
    }
}

/// Plays one `CueRecipe`.
struct CueVoice {
    private(set) var isActive = false
    private(set) var isInterface = false
    private var recipe = CueRecipe()
    private var delay: Int32 = 0             // samples until the sound arrives
    private var age: Int32 = 0
    private var length: Int32 = 0
    private var gainL: Float = 0
    private var gainR: Float = 0
    private var reverb: Float = 0
    private var pitch: Float = 1

    private var noiseLevel: Float = 1
    private var rumbleLevel: Float = 1
    private var thumpPhase: Float = 0
    private var blipPhase: Float = 0
    private var blipLevel: Float = 1
    private var blast = StateFilter()
    private var roll = StateFilter()
    private var air = StateFilter()
    private var ringA = Resonator(), ringB = Resonator(), ringC = Resonator()
    private(set) var lastL: Float = 0
    private(set) var lastR: Float = 0

    /// Rough loudness still to come, for choosing which voice to give up.
    var importance: Float {
        guard isActive else { return 0 }
        let left = 1 - Float(age) / Float(max(length, 1))
        return max(gainL, gainR) * left * left + (delay > 0 ? 0.2 : 0)
    }

    mutating func start(_ cue: Cue, at place: SoundPlace, noise: inout Noise, sampleRate: Float) {
        self = CueVoice()
        recipe = CueRecipe(cue)
        isInterface = cue.isInterface
        let distance = max(0, place.distance)
        let gain = Distance.blastLevel(distance)
        guard gain > 0 else { return }
        isActive = true
        // Sound needs its time to arrive: about three seconds per kilometer.
        delay = Int32(min(distance / Distance.speedOfSound, 12) * sampleRate)
        length = Int32(recipe.seconds * sampleRate)
        let gains = panGains(place.pan)
        gainL = gains.left * gain * 1.25
        gainR = gains.right * gain * 1.25
        reverb = recipe.reverb * gain
        // No two hits or blasts are the same; menus always are.
        pitch = isInterface ? 1 : 0.9 + 0.2 * noise.unit()
        air.tune(cutoff: Distance.cutoff(distance), resonance: 0.7, sampleRate: sampleRate)
        roll.tune(cutoff: recipe.rumbleCutoff * pitch, resonance: 0.8, sampleRate: sampleRate)
        ringA.tune(hertz: recipe.ringHertz * pitch, decay: recipe.ringDecay, sampleRate: sampleRate)
        ringB.tune(hertz: recipe.ringHertz * pitch * 1.83, decay: recipe.ringDecay * 0.7, sampleRate: sampleRate)
        ringC.tune(hertz: recipe.ringHertz * pitch * 2.71, decay: recipe.ringDecay * 0.45, sampleRate: sampleRate)
    }

    mutating func render(noise: inout Noise, sampleRate: Float, busL: Samples, busR: Samples, send: Samples) {
        guard isActive else { return }
        var first = 0
        if delay > 0 {
            if delay >= Int32(blockFrames) { delay -= Int32(blockFrames); return }
            first = Int(delay)
            delay = 0
        }
        let time = Float(age) / sampleRate
        let slide = expf(-time / recipe.cutoffTime)
        let cutoff = (recipe.cutoffEnd + (recipe.cutoffStart - recipe.cutoffEnd) * slide) * pitch
        blast.tune(cutoff: cutoff, resonance: recipe.bandPass ? 0.9 : 0.75, sampleRate: sampleRate)

        let noiseFall = expf(-1 / (recipe.noiseDecay * sampleRate))
        let rumbleFall = expf(-1 / (recipe.rumbleDecay * sampleRate))
        let blipFall = expf(-1 / (recipe.blipDecay * sampleRate))
        let blipSwitch = Int32(recipe.blipSwitch * sampleRate)
        let fadeFrames = min(Float(length) * 0.25, 0.08 * sampleRate)
        let noiseRise = 1 / (recipe.noiseAttack * sampleRate)
        let rumbleRise = 1 / (recipe.rumbleAttack * sampleRate)
        let blipRise = 1 / (0.0015 * sampleRate)
        let soften = 1 / (0.0008 * sampleRate)
        let hiss = noise.block(), deep = noise.block()

        for i in first..<blockFrames {
            guard age < length else {
                isActive = false
                break
            }
            let n = Float(age)
            let t = n / sampleRate
            var x: Float = 0
            if recipe.noise > 0 {
                let filtered = recipe.bandPass ? blast.bandPass(hiss[i]) : blast.lowPass(hiss[i])
                x += filtered * recipe.noise * noiseLevel * min(1, n * noiseRise)
                noiseLevel *= noiseFall
            }
            if recipe.rumble > 0 {
                x += roll.lowPass(deep[i]) * 3 * recipe.rumble * rumbleLevel * min(1, n * rumbleRise)
                rumbleLevel *= rumbleFall
            }
            if recipe.thump > 0 {
                let fall = expf(-t / recipe.thumpTime)
                thumpPhase += (recipe.thumpEnd + (recipe.thumpStart - recipe.thumpEnd) * fall) * pitch / sampleRate
                if thumpPhase >= 1 { thumpPhase -= 1 }
                x += sinTurn(thumpPhase) * recipe.thump * expf(-t / recipe.thumpDecay)
            }
            if recipe.ring > 0 {
                let strike: Float = age == 0 ? recipe.ring : 0
                x += ringA.next(strike) + 0.6 * ringB.next(strike) + 0.4 * ringC.next(strike)
            }
            if recipe.blip > 0 {
                if age == blipSwitch { blipLevel = 1 }
                blipPhase += (age < blipSwitch ? recipe.blipFirst : recipe.blipSecond) / sampleRate
                if blipPhase >= 1 { blipPhase -= 1 }
                // The second tone gets its own soft attack.
                let since = age < blipSwitch ? n : n - Float(blipSwitch)
                let tone = sinTurn(blipPhase) + 0.25 * sinTurn(3 * blipPhase)
                x += tone * recipe.blip * blipLevel * min(1, since * blipRise)
                blipLevel *= blipFall
            }
            // Even a hit takes a moment to build up.
            x = air.lowPass(x) * min(1, n * soften, Float(length - age) / fadeFrames)
            lastL = x * gainL
            lastR = x * gainR
            busL[i] += lastL
            busR[i] += lastR
            send[i] += x * reverb
            age += 1
        }
        if !isActive { lastL = 0; lastR = 0 }
    }
}

/// How loud and how muffled things are at a distance.
enum Distance {
    @inline(__always) static var speedOfSound: Float { 340 }

    /// Aircraft fade as 1/distance and are gone at 3 km.
    static func aircraftLevel(_ distance: Float) -> Float { fade(distance, reference: 70, limit: 3_000) }

    /// Explosions carry much farther.
    static func blastLevel(_ distance: Float) -> Float { fade(distance, reference: 300, limit: 9_000) }

    private static func fade(_ distance: Float, reference: Float, limit: Float) -> Float {
        guard distance < limit else { return 0 }
        let end = min(1, (limit - distance) / (limit * 0.3))
        return end / (1 + max(0, distance) / reference)
    }

    /// Air swallows high frequencies first.
    static func cutoff(_ distance: Float) -> Float { max(350, 14_000 / (1 + max(0, distance) / 160)) }
}
