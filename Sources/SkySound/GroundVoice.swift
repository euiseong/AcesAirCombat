/// Your own aircraft on the ground: wheels that drum over the surface, and metal that scrapes along it.
struct GroundVoice {
    private var speed: Float = 0
    private var roughness: Float = 0
    private var joints = 0.0                 // seams of the runway passed, whole and part
    private var judder = 0.0

    private var drumL = StateFilter(), drumR = StateFilter()
    private var tyres = StateFilter()
    private var knock = StateFilter()
    private var screech = StateFilter(), grind = StateFilter()
    private var drumLevel = Glide(), tyreLevel = Glide(), knockLevel = Glide(), scrapeLevel = Glide()

    mutating func render(_ frame: UnsafePointer<SoundFrame>, noise: inout Noise, paces: Paces,
                         sampleRate: Float, busL: Samples, busR: Samples) {
        let rolling = clamp(frame.pointee.rolling, 0, 120), scraping = clamp(frame.pointee.scraping, 0, 120)
        speed += (max(rolling, scraping) - speed) * paces.smooth
        roughness += (clamp(frame.pointee.roughness, 0, 1) - roughness) * paces.smooth

        let pace = min(rolling / 60, 1.3)
        let drum = drumLevel.ramp(to: pace * 1.1 * (1 + 1.6 * roughness), pace: paces.smooth)
        let hiss = tyreLevel.ramp(to: 0.10 * pace * (1 - 0.6 * roughness), pace: paces.smooth)
        let bumps = knockLevel.ramp(to: rolling > 0 ? 2.2 * min(pace * 3, 1) * (0.35 + roughness) : 0, pace: paces.smooth)
        let scrape = scrapeLevel.ramp(to: scraping > 0 ? 0.25 + 0.75 * min(scraping / 40, 1) : 0, pace: paces.smooth)
        guard drumLevel.value + tyreLevel.value + knockLevel.value + scrapeLevel.value > 1e-6
            || drum.start + hiss.start + bumps.start + scrape.start > 0 else { return }

        let brisk = min(speed / 60, 1.3)
        drumL.tune(cutoff: 55 + 60 * brisk, resonance: 0.9, sampleRate: sampleRate)
        drumR.tune(cutoff: 60 + 58 * brisk, resonance: 0.9, sampleRate: sampleRate)
        tyres.tune(cutoff: 380 + 700 * brisk, resonance: 0.8, sampleRate: sampleRate)
        knock.tune(cutoff: 34 + 16 * brisk, resonance: 1.4, sampleRate: sampleRate)
        screech.tune(cutoff: 1_250 + 900 * brisk, resonance: 5, sampleRate: sampleRate)
        grind.tune(cutoff: 240 + 130 * brisk, resonance: 1.1, sampleRate: sampleRate)

        let a = noise.block(), b = noise.block(), c = noise.block(), d = noise.block()
        let jointStart = Float(joints), jointStep = speed / 9 / sampleRate        // slabs of 9 m
        let judderStart = Float(judder), judderStep = (7 + 9 * brisk) / sampleRate
        for i in 0..<blockFrames {
            let n = Float(i)
            let deep = drum.at(i)
            let seam = max(0, sinTurn(jointStart + jointStep * n))
            let bump = softClip(knock.bandPass(c[i]) * bumps.at(i) * (0.3 + 1.4 * seam * seam * seam))
            let hum = tyres.bandPass(d[i]) * hiss.at(i)
            let shake = 0.6 + 0.4 * sinTurn(judderStart + judderStep * n)
            let metal = softClip((screech.bandPass(d[i]) * 1.1 + grind.bandPass(a[i]) * 1.5) * scrape.at(i) * shake)
            busL[i] += drumL.lowPass(a[i]) * deep + 0.6 * bump + hum + 0.65 * metal
            busR[i] += drumR.lowPass(b[i]) * deep + 0.6 * bump + hum + 0.65 * metal
        }
        joints += Double(jointStep) * Double(blockFrames)
        joints -= joints.rounded(.down)
        judder += Double(judderStep) * Double(blockFrames)
        judder -= judder.rounded(.down)
    }
}
