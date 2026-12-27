import Foundation

/// How to build a one-time sound out of a few simple layers.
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

    // The shock wave: pressure that leaps up, falls below nothing and comes back.
    var crack: Float = 0
    var crackTime: Float = 0.004

    // Pieces that clatter and snap after a blast.
    var debris: Float = 0
    var debrisStart: Float = 0.1
    var debrisDecay: Float = 0.5

    /// How much the rumble boils up and dies down.
    var boil: Float = 0
    /// Tanks and ammunition that go up a moment after the rest, 0...2.
    var echoes: Int32 = 0
    /// Above 1 the sound is pressed against its limit, which makes it fuller, not louder.
    var drive: Float = 1
    /// 0 comes from one point ... 1 from all round.
    var width: Float = 0

    var reverb: Float = 0

    init() {}

    init(_ cue: Cue) {
        switch cue {
        case .hit(let caliber):
            let size = powf(clamp(caliber, 5, 60) / 20, 0.5)
            seconds = 0.6
            noise = 0.43 * size; noiseDecay = 0.022 * size
            cutoffStart = 5_000 / size; cutoffEnd = 700; cutoffTime = 0.02
            crack = 0.16 * size; crackTime = 0.0025
            debris = 0.14 * size; debrisStart = 0.02; debrisDecay = 0.12
            thump = 0.42 * size; thumpStart = 170 / size; thumpEnd = 60 / size; thumpTime = 0.03; thumpDecay = 0.07 * size
            ring = 0.15; ringHertz = 760 / size; ringDecay = 0.10
            reverb = 0.05
        case .explosion(let size):
            let s = clamp(size, 0.05, 2)
            seconds = 1.8 + 2.9 * s
            crack = 0.55 * powf(s, 0.3); crackTime = 0.004 + 0.002 * s
            noise = 1.05 * powf(s, 0.35); noiseAttack = 0.0015; noiseDecay = 0.18 + 0.36 * s
            cutoffStart = 4_600; cutoffEnd = 430; cutoffTime = 0.12 + 0.20 * s
            rumble = 0.80 * s.squareRoot(); rumbleAttack = 0.03; rumbleDecay = 0.45 + 0.90 * s; rumbleCutoff = 230; boil = 0.6
            // No deeper than small loudspeakers can follow for long.
            thump = 0.62 * s.squareRoot(); thumpStart = 150; thumpEnd = 54; thumpTime = 0.12; thumpDecay = 0.16 + 0.12 * s
            debris = 0.30 * s.squareRoot(); debrisStart = 0.12; debrisDecay = 0.3 + 0.4 * s
            echoes = s > 1.1 ? 1 : s > 0.7 ? 2 : 0
            drive = 1.9; width = 0.7
            reverb = 0.25
        case .flakBurst:
            // A short, hard crump, without the rolling of a burning aircraft.
            seconds = 1.3
            crack = 0.55; crackTime = 0.004
            drive = 1.6; width = 0.5; boil = 0.3
            debris = 0.12; debrisStart = 0.03; debrisDecay = 0.15
            noise = 0.85; noiseAttack = 0.001; noiseDecay = 0.13
            cutoffStart = 4_600; cutoffEnd = 420; cutoffTime = 0.08
            rumble = 0.50; rumbleAttack = 0.02; rumbleDecay = 0.36; rumbleCutoff = 240
            thump = 0.50; thumpStart = 160; thumpEnd = 66; thumpTime = 0.07; thumpDecay = 0.14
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
    private var thumpLevel: Float = 1
    private var thumpHeld: Float = 0          // the same without jumps
    private var burst: Float = 0              // s since the latest blast, of which there may be several
    private var echoAges: (Int32, Int32) = (.max, .max)
    private var boiling: Float = 0
    private var debrisLevel: Float = 1
    private var blipPhase: Float = 0
    private var blipLevel: Float = 1
    private var blast = StateFilter()
    private var roll = StateFilter()
    private var air = StateFilter()
    // The same for the other ear.
    private var blastR = StateFilter(), rollR = StateFilter(), airR = StateFilter()
    private var snapL = StateFilter(), snapR = StateFilter()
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
        airR = air
        roll.tune(cutoff: recipe.rumbleCutoff * pitch, resonance: 0.8, sampleRate: sampleRate)
        rollR = roll
        snapL.tune(cutoff: 2_300 * pitch, resonance: 2.2, sampleRate: sampleRate)
        snapR.tune(cutoff: 3_100 * pitch, resonance: 2.2, sampleRate: sampleRate)
        if recipe.echoes > 0 { echoAges.0 = Int32((0.13 + 0.15 * noise.unit()) * sampleRate) }
        if recipe.echoes > 1 { echoAges.1 = Int32((0.38 + 0.30 * noise.unit()) * sampleRate) }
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
        let slide = expf(-burst / recipe.cutoffTime)
        let cutoff = (recipe.cutoffEnd + (recipe.cutoffStart - recipe.cutoffEnd) * slide) * pitch
        blast.tune(cutoff: cutoff, resonance: recipe.bandPass ? 0.9 : 0.75, sampleRate: sampleRate)
        let isWide = recipe.width > 0
        if isWide { blastR.tune(cutoff: cutoff * 1.04, resonance: recipe.bandPass ? 0.9 : 0.75, sampleRate: sampleRate) }

        let noiseFall = expf(-1 / (recipe.noiseDecay * sampleRate))
        let rumbleFall = expf(-1 / (recipe.rumbleDecay * sampleRate))
        let blipFall = expf(-1 / (recipe.blipDecay * sampleRate))
        let blipSwitch = Int32(recipe.blipSwitch * sampleRate)
        let fadeFrames = min(Float(length) * 0.25, 0.08 * sampleRate)
        let noiseRise = 1 / (recipe.noiseAttack * sampleRate)
        let rumbleRise = 1 / (recipe.rumbleAttack * sampleRate)
        let blipRise = 1 / (0.0015 * sampleRate)
        let soften = 1 / (0.0008 * sampleRate)
        let thumpFall = expf(-1 / (recipe.thumpDecay * sampleRate))
        let hiss = noise.block(), deep = noise.block(), hissR = noise.block(), deepR = noise.block()
        // Slow noise of strength one: about nine changes a second.
        let boilPace = 9 * Float(blockFrames) / sampleRate
        boiling = boiling * (1 - boilPace) + (noise.unit() - 0.5) * (6 * boilPace).squareRoot()
        let swell = max(0.1, 1 + recipe.boil * boiling)
        // At most one piece snaps in each block, some ninety a second in all.
        var snapAt = -1, snapStrength: Float = 0
        if recipe.debris > 0, Float(age) > recipe.debrisStart * sampleRate {
            debrisLevel *= expf(-Float(blockFrames) / (recipe.debrisDecay * sampleRate))
            if noise.unit() < 90 * Float(blockFrames) / sampleRate {
                let size = noise.unit()
                snapStrength = recipe.debris * debrisLevel * (0.4 + 3 * size * size * size)
                snapAt = Int(noise.unit() * Float(blockFrames - 1))
            }
        }
        let snapsPort = snapAt % 2 == 0
        let limit = 1 / recipe.drive.squareRoot()

        for i in first..<blockFrames {
            guard age < length else {
                isActive = false
                break
            }
            let n = Float(age)
            if age == echoAges.0 || age == echoAges.1 {
                noiseLevel += 0.55
                thumpLevel += 0.60
                burst = 0.3 * recipe.cutoffTime
            }
            var x: Float = 0
            var y: Float = 0            // what reaches the right ear alone, where the sound is wide
            if recipe.noise > 0 {
                let filtered = recipe.bandPass ? blast.bandPass(hiss[i]) : blast.lowPass(hiss[i])
                let level = recipe.noise * noiseLevel * min(1, n * noiseRise)
                x += filtered * level
                if isWide { y += (recipe.bandPass ? blastR.bandPass(hissR[i]) : blastR.lowPass(hissR[i])) * level }
                noiseLevel *= noiseFall
            }
            if recipe.rumble > 0 {
                let level = 3 * recipe.rumble * rumbleLevel * min(1, n * rumbleRise) * swell
                x += roll.lowPass(deep[i]) * level
                if isWide { y += rollR.lowPass(deepR[i]) * level }
                rumbleLevel *= rumbleFall
            }
            // So far each ear has its own noise. The rest is the same for both.
            let own = isWide ? 0.5 * (x - y) * recipe.width : 0
            if isWide { x = 0.62 * (x + y) }
            if recipe.crack > 0 {
                let place = n / (recipe.crackTime * sampleRate)
                if place < 2.5 { x += recipe.crack * min(1, place * 12) * (1 - place) * expf(-1.6 * place) }
            }
            if recipe.thump > 0 {
                let fall = expf(-burst / recipe.thumpTime)
                thumpPhase += (recipe.thumpEnd + (recipe.thumpStart - recipe.thumpEnd) * fall) * pitch / sampleRate
                if thumpPhase >= 1 { thumpPhase -= 1 }
                thumpHeld += (thumpLevel - thumpHeld) * 0.02
                x += sinTurn(thumpPhase) * recipe.thump * thumpHeld
                thumpLevel *= thumpFall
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
            var (portSide, starboardSide) = (x + own, x - own)
            if recipe.debris > 0 {
                let snap: Float = i == snapAt ? snapStrength * 6 : 0
                portSide += snapL.bandPass(snapsPort ? snap : 0)
                starboardSide += snapR.bandPass(snapsPort ? 0 : snap)
            }
            if recipe.drive > 1 {
                portSide = softClip(portSide * recipe.drive) * limit
                starboardSide = softClip(starboardSide * recipe.drive) * limit
            }
            // Even a hit takes a moment to build up.
            let gate = min(1, n * soften, Float(length - age) / fadeFrames)
            portSide = air.lowPass(portSide) * gate
            starboardSide = isWide || recipe.debris > 0 ? airR.lowPass(starboardSide) * gate : portSide
            x = 0.5 * (portSide + starboardSide)
            lastL = portSide * gainL
            lastR = starboardSide * gainR
            burst += 1 / sampleRate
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
