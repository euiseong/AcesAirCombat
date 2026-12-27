import Foundation
import simd
import SkyCore
@_spi(Checks) import SkySound

/// -46 dB: quieter than this counts as silent.
let audible = 0.005

/// True when a sound begins or ends with a step that stands out from the sound itself.
/// Rough sounds have large steps of their own, so the step is compared with the steady part.
func clicks(edge: Clip, steady: Clip) -> Bool {
    edge.largestJump > max(0.02, steady.largestJump * 1.1)
}

func checkContinuousSounds() {
    print("\nContinuous sounds, one at a time: 2 s on, then off")
    for (name, frame) in continuousSounds {
        let studio = Studio()
        studio.core.post(frame)
        let start = studio.roll(0.010)
        let body = studio.roll(1.990)
        studio.core.post(SoundFrame())
        let end = studio.roll(1.2)
        let peak = Double(studio.core.meters.peakBeforeLimiter)
        let steady = body[0.4, 1.99]
        check("\(name): finite, audible, below full scale before the limiter",
              studio.tape.isFinite && studio.core.meters.faults == 0 && body.rms > audible && peak <= 1,
              String(format: "peak %.2f, rms %.3f", peak, body.rms))
        check("\(name): no click at start or stop", !clicks(edge: start, steady: steady) && !clicks(edge: end, steady: steady),
              String(format: "steps: start %.3f, steady %.3f, stop %.3f", start.largestJump, steady.largestJump, end.largestJump))
        check("\(name): silent after it stops", end[1.0, 1.2].peak < 0.0005, String(format: "%.5f left", end[1.0, 1.2].peak))
    }

    // The click test itself has to notice a sound that is simply cut off.
    let studio = Studio()
    studio.core.post(continuousSounds[1].frame)
    var cut = studio.roll(2)
    let from = (47_000..<48_000).max { abs(cut.left[$0]) < abs(cut.left[$1]) }!
    for i in (from + 1)..<cut.count { cut.left[i] = 0; cut.right[i] = 0 }
    check("the click test notices an engine that is cut off", clicks(edge: cut[0.97, 1.01], steady: cut[0.4, 0.9]))
}

func checkSingleSounds() {
    print("\nOne-time sounds")
    for (name, cue, place) in singleSounds {
        let studio = Studio()
        studio.core.play(cue, at: place)
        let clip = studio.roll(12)
        let peak = Double(studio.core.meters.peakBeforeLimiter)
        check("\(name): finite, audible, below full scale before the limiter",
              clip.isFinite && studio.core.meters.faults == 0 && clip.peak > 0.03 && peak <= 1,
              String(format: "peak %.2f", peak))
        // A blast is allowed to be sudden, but it has to rise from zero and end at zero. Loud noise has large steps of its own.
        let isBlast = if case .explosion = cue { true } else { false }
        let first = clip.left.firstIndex { abs($0) > 1e-5 } ?? 0
        let onset = Clip(left: Array(clip.left[max(0, first - 1)...(first + 7)]), right: Array(clip.right[max(0, first - 1)...(first + 7)]))
        check("\(name): no click at start or stop", onset.largestJump < 0.05 && clip.largestJump < (isBlast ? 0.5 : 0.35) && clip[11.8, 12].peak < 0.0005,
              String(format: "steps: first %.3f, largest %.3f", onset.largestJump, clip.largestJump))
    }

    // Sound needs time: 680 m at 340 m/s is two seconds. Allow for the two blocks inside the synthesizer.
    let studio = Studio()
    studio.core.play(.explosion(size: 1), at: SoundPlace(distance: 680, pan: 0))
    let clip = studio.roll(4)
    let arrival = Double(clip.left.firstIndex { abs($0) > 1e-3 } ?? 0) / Clip.rate
    check("an explosion 680 m away is heard after 2 s", abs(arrival - 2) < 0.02, String(format: "%.3f s", arrival))

    func blast(_ distance: Float) -> Clip {
        let studio = Studio()
        studio.core.play(.explosion(size: 1), at: SoundPlace(distance: distance, pan: 0))
        return studio.roll(12)
    }
    let near = blast(60), far = blast(3_000)
    func crack(_ clip: Clip) -> Double {
        // The arrival belongs in the middle, because a spectrum pays no attention to its ends.
        let arrival = clip.left.firstIndex { abs($0) > 1e-4 } ?? 0
        let spectrum = Spectrum([Float](repeating: 0, count: 8_192) + clip.left[arrival..<(arrival + 8_192)])
        return spectrum.energy(from: 1_000, to: 20_000) / spectrum.energy(from: 0, to: 20_000)
    }
    check("a distant explosion is quieter than a near one and has lost its crack", far.peak < near.peak * 0.4 && crack(far) < crack(near) * 0.1,
          String(format: "peaks %.2f and %.2f, energy above 1 kHz %.2f %% and %.4f %%", near.peak, far.peak, crack(near) * 100, crack(far) * 100))
    check("an explosion 10 km away is not heard", blast(10_000).peak < 1e-4)
    // It rolls on instead of being over at once: half a second above half of its greatest loudness.
    let swell = stride(from: 0, to: near.count - 4_800, by: 4_800).map { Clip.rms(Array(near.left[$0..<($0 + 4_800)])) }
    let long = swell.filter { $0 > 0.5 * (swell.max() ?? 0) }.count
    let shares = Spectrum(Array(near.left[..<96_000])), low = shares.energy(from: 0, to: 60) / shares.energy(from: 0, to: 20_000)
    check("an explosion lasts, and most of it can be heard on small loudspeakers", long >= 5 && low < 0.35,
          String(format: "%.1f s above half its loudness, %.0f %% of it below 60 Hz", Double(long) / 10, low * 100))

    // For a moment the engine steps back behind it. A jet at idle whistles on one note, which shows how loud it still is.
    func whistle(_ explodes: Bool) -> Double {
        let studio = Studio()
        studio.core.post(soundFrame { $0.engine = EngineSound(tone: plainJet, power: 0) })
        studio.roll(1)
        if explodes { studio.core.play(.explosion(size: 1)) }
        return Spectrum(studio.roll(0.5)[0.05, 0.45].left).energy(from: 1_497, to: 1_503).squareRoot()
    }
    let undisturbed = whistle(false), numbed = whistle(true)
    check("a near blast drowns the engine for a moment", numbed < undisturbed * 0.8, String(format: "%.0f %% of its loudness left", numbed / undisturbed * 100))

    // Far more hits than there are voices.
    let storm = Studio()
    for _ in 0..<80 { storm.core.play(.gearLocked); storm.roll(0.008) }
    let single = Studio()
    single.core.play(.gearLocked)
    let one = single.roll(1).largestJump
    // Some fifty overlap at 8 ms spacing and 0.5 s length; steps of independent sounds add up like their count's root.
    check("taking over a busy voice does not click", storm.tape.largestJump < one * 50.0.squareRoot(),
          String(format: "largest step %.3f, a single one %.3f", storm.tape.largestJump, one))
}

func checkEngines() {
    print("\nEngine pitch")
    // Four-stroke: every cylinder fires on every second turn. Worked out by hand. The banks and the single cylinders are
    // heard as well, as lines below and beside this one; the nearest is 5.5 % away.
    let pistons: [(String, EngineTone, Float, Float, Double)] = [
        ("V-12 at 3,000 rpm: 3000 / 60 / 2 x 12", plainV12, 1, 0, 300),
        ("V-12 at half power, 1,800 rpm", plainV12, 0.5, 0, 180),
        ("V-12 at emergency power, 3,120 rpm", plainV12, 1, 1, 312),
        ("18 cylinders at 2,700 rpm: 2700 / 60 / 2 x 18", plainRadial, 1, 0, 405),
        ("Merlin preset at 3,000 rpm", .merlin, 1, 0, 300),
        ("BMW 801 preset, 14 cylinders at 2,700 rpm", .bmwRadial, 1, 0, 315),
    ]
    for (name, tone, power, boost, expected) in pistons {
        let studio = Studio()
        studio.core.post(soundFrame { $0.engine = EngineSound(tone: tone, power: power, boost: boost) })
        let measured = Spectrum(studio.roll(3)[0.5, 3].left).peak(from: expected * 0.96, to: expected * 1.04)
        check(name, abs(measured - expected) < expected * 0.005, String(format: "measured %.2f Hz, expected %.2f Hz", measured, expected))
    }

    // Three blades geared 2:1 behind 3,000 rpm: 25 turns a second, 75 blades a second.
    let studio = Studio()
    studio.core.post(soundFrame { $0.engine = EngineSound(tone: plainV12, power: 1) })
    let prop = Spectrum(studio.roll(3)[0.5, 3].left).peak(from: 55, to: 95)
    check("propeller beat of three blades at 1,500 rpm", abs(prop - 75) < 0.5, String(format: "measured %.2f Hz, expected 75 Hz", prop))

    // Whine at 2,500 Hz full, 60 % of that at idle.
    for (power, expected) in [(Float(0), 1_500.0), (1, 2_500)] {
        let studio = Studio()
        studio.core.post(soundFrame { $0.engine = EngineSound(tone: plainJet, power: power) })
        let measured = Spectrum(studio.roll(3)[0.5, 3].left).peak(from: 1_200, to: 6_000)
        check("jet whine at \(power == 0 ? "idle" : "full thrust") follows the spool", abs(measured - expected) < expected * 0.005,
              String(format: "measured %.1f Hz, expected %.1f Hz", measured, expected))
    }

    // What makes an engine dull is a single steady hum. These figures were 64 %, 7 % and nothing for a Merlin once.
    for (name, tone) in [("Merlin", EngineTone.merlin), ("Double Wasp", .doubleWasp), ("DB 605", .daimler), ("Sakae", .sakae)] {
        let studio = Studio()
        studio.core.post(soundFrame { $0.engine = EngineSound(tone: tone, power: 1) })
        let clip = studio.roll(4)[0.5, 4], spectrum = Spectrum(clip.left), firing = tone.firing
        let hum = spectrum.energy(from: firing * 0.98, to: firing * 1.02) / spectrum.energy(from: 20, to: 20_000)
        let growl = throb(clip), apart = Clip.rms(zip(clip.left, clip.right).map { $0 - $1 }) / clip.rms
        check("\(name): more than a hum, it growls, and it is all round the pilot", hum < 0.35 && growl > 0.10 && apart > 0.3,
              String(format: "hum %.0f %%, growl %.0f %%, difference between the ears %.0f %%", hum * 100, growl * 100, apart * 100))
    }

    func level(_ frame: SoundFrame) -> (rms: Double, spectrum: Spectrum) {
        let studio = Studio()
        studio.core.post(frame)
        let clip = studio.roll(4)[0.6, 4]
        return (clip.rms, Spectrum(clip.left))
    }
    let dry = level(soundFrame { $0.engine = EngineSound(tone: .centuryJet, power: 1) })
    let wet = level(soundFrame { $0.engine = EngineSound(tone: .centuryJet, power: 1, boost: 1) })
    let deep = wet.spectrum.energy(from: 30, to: 160) / dry.spectrum.energy(from: 30, to: 160)
    check("afterburner adds a deep rumble", deep > 2, String(format: "%.1f times the energy below 160 Hz", deep))
    let calm = level(soundFrame { $0.engine = EngineSound(tone: .merlin, power: 1) })
    let strained = level(soundFrame { $0.engine = EngineSound(tone: .merlin, power: 1, boost: 1) })
    // The growl comes once per crankshaft turn, 52 Hz at 3,120 rpm, so it adds a sideband 52 Hz below the firing rate of 312 Hz.
    let growl = (strained.spectrum.energy(from: 255, to: 265) / strained.spectrum.energy(from: 305, to: 319))
        / (calm.spectrum.energy(from: 245, to: 255) / calm.spectrum.energy(from: 293, to: 307))
    // A hard turn: the propeller chops the air, a jet's intake rumbles.
    for (name, tone) in [("propeller", EngineTone.merlin), ("jet", .centuryJet)] {
        let straight = level(soundFrame { $0.engine = EngineSound(tone: tone, power: 1) })
        let turning = level(soundFrame { $0.engine = EngineSound(tone: tone, power: 1); $0.labor = 1 })
        let more = turning.spectrum.energy(from: 40, to: 120) / straight.spectrum.energy(from: 40, to: 120)
        check("a hard turn is heard in the \(name)", more > 1.5, String(format: "%.1f times the energy below 120 Hz", more))
    }
    // A roar is noise, but it must not hiss or crackle like a bad loudspeaker. The Sabre once stood at 10 dB.
    for (name, tone) in [("J47 of the Sabre", EngineTone.sabreJet), ("centrifugal jet", .centrifugalJet), ("early jet", .earlyAxialJet),
                         ("F-105's", .centuryJet), ("two J79s", .phantomJets), ("MiG-21's", .fishbedJet)] {
        for power in [0.6, 1] as [Float] {
            let studio = Studio()
            studio.core.post(soundFrame { $0.engine = EngineSound(tone: tone, power: power) })
            let clip = studio.roll(4)[0.5, 4], below = hissBelowAll(clip)
            check("\(name) at \(Int(power * 100)) %: a roar without hiss", below > 15 && clip.rms > 0.05,
                  String(format: "hiss %.1f dB below the whole, rms %.3f", below, clip.rms))
        }
    }
    let lit = Studio()
    lit.core.post(soundFrame { $0.engine = EngineSound(tone: .phantomJets, power: 1) })
    lit.roll(1)
    lit.core.post(soundFrame { $0.engine = EngineSound(tone: .phantomJets, power: 1, boost: 1) })
    let start = lit.roll(0.3), after = lit.roll(2)[1, 2]
    check("an afterburner lights with a bang", start.rms > after.rms * 1.1, String(format: "%.2f against %.2f a second later", start.rms, after.rms))
    check("emergency power makes the engine growl", growl > 2, String(format: "sideband %.1f times stronger", growl))

    let slow = level(soundFrame { $0.airspeed = 60 }), medium = level(soundFrame { $0.airspeed = 130 }), fast = level(soundFrame { $0.airspeed = 260 })
    check("wind grows louder and brighter with airspeed",
          fast.rms > medium.rms * 1.8 && medium.rms > slow.rms * 1.8 && fast.spectrum.center > slow.spectrum.center * 1.3,
          String(format: "rms %.3f, %.3f, %.3f", slow.rms, medium.rms, fast.rms))
    check("still air is silent", level(SoundFrame()).rms < 1e-6)

    // A damaged engine fires unevenly: its loudness wanders far more than that of a healthy one.
    func unevenness(_ roughness: Float) -> Double {
        let studio = Studio()
        studio.core.post(soundFrame { $0.engine = EngineSound(tone: .merlin, power: 0.6, roughness: roughness) })
        let levels = envelope(studio.roll(3)[0.5, 3].left)
        // Averaged over one engine cycle and more, a healthy engine is perfectly steady.
        let smooth = stride(from: 0, to: levels.count - 50, by: 50).map { Double(levels[$0..<($0 + 50)].reduce(0, +)) / 50 }
        let mean = smooth.reduce(0, +) / Double(smooth.count)
        return (smooth.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(smooth.count)).squareRoot() / mean
    }
    let healthy = unevenness(0), broken = unevenness(1)
    check("a damaged engine runs unevenly", broken > healthy * 2.5, String(format: "%.1f %% against %.1f %%", broken * 100, healthy * 100))
}

func checkGuns() {
    print("\nRate of fire")
    // Rounds per second are rounds per minute over 60.
    let guns: [(String, GunSound, Double)] = [
        (".50 machine gun, 800 per minute", GunSound(caliber: 12.7, roundsPerMinute: 800, barrels: 1, isFiring: true), 13.333),
        ("20 mm cannon, 700 per minute", GunSound(caliber: 20, roundsPerMinute: 700, barrels: 1, isFiring: true), 11.667),
        ("30 mm cannon, 650 per minute", GunSound(caliber: 30, roundsPerMinute: 650, barrels: 1, isFiring: true), 10.833),
        ("37 mm cannon, 400 per minute", GunSound(caliber: 37, roundsPerMinute: 400, barrels: 1, isFiring: true), 6.667),
        ("20 mm rotary cannon, 6,000 per minute", GunSound(caliber: 20, roundsPerMinute: 6_000, barrels: 1, isFiring: true), 100),
    ]
    for (name, gun, expected) in guns {
        let studio = Studio()
        studio.core.post(soundFrame { $0.guns[0] = gun })
        let clip = studio.roll(5.5)[0.5, 5.5]
        let measured = Spectrum(envelope(clip.left), rate: 1_000).peak(from: 2, to: 400)
        check("\(name): beat of the sound", abs(measured - expected) < expected * 0.01,
              String(format: "measured %.2f per second, expected %.2f", measured, expected))
        if expected < 20 {
            // Counting is a second opinion: a spectrum could lock on to a multiple.
            let count = countBursts(clip.left)
            check("\(name): rounds counted in 5 s", abs(Double(count) - expected * 5) <= 1.01, "\(count), expected \(String(format: "%.1f", expected * 5))")
        }
    }

    // Six guns at 800 per minute: 80 rounds a second.
    let six = Studio()
    six.core.post(soundFrame { $0.guns[0] = GunSound(caliber: 12.7, roundsPerMinute: 800, barrels: 6, isFiring: true) })
    six.roll(5)
    let fired = six.core.meters.roundsFired[0]
    check("six guns fire 400 rounds in 5 s", abs(fired - 400) <= 8, "\(fired)")

    // A rotary cannon needs a moment to reach its rate.
    let rotary = Studio()
    rotary.core.post(soundFrame { $0.guns[0] = GunSound(caliber: 20, roundsPerMinute: 6_000, barrels: 1, isFiring: true) })
    rotary.roll(0.1)
    let early = rotary.core.meters.roundsFired[0]
    check("a rotary cannon spins up", early >= 4 && early <= 8, "\(early) rounds in the first 0.1 s instead of 10")

    // The bigger the gun, the lower it sounds.
    func center(_ caliber: Double) -> Double {
        let studio = Studio()
        studio.core.post(soundFrame { $0.guns[0] = GunSound(caliber: caliber, roundsPerMinute: 600, barrels: 1, isFiring: true) })
        return Spectrum(studio.roll(3).left).center
    }
    let centers = [7.7, 12.7, 20, 37].map(center)
    check("bigger guns sound lower", zip(centers, centers.dropFirst()).allSatisfy { $0 > $1 * 1.1 },
          centers.map { String(format: "%.0f", $0) }.joined(separator: ", ") + " Hz")

    // A touch of the trigger is one round, and the barrel cannot be hurried by releasing it.
    let tap = Studio()
    let cannon = GunSound(caliber: 37, roundsPerMinute: 400, barrels: 1, isFiring: true)
    for _ in 0..<20 {        // on and off every 10 ms for 0.4 s: rounds at 0, 0.15 and 0.30 s
        tap.core.post(soundFrame { $0.guns[0] = cannon })
        tap.roll(0.010)
        tap.core.post(soundFrame { $0.guns[0] = cannon; $0.guns[0].isFiring = false })
        tap.roll(0.010)
    }
    check("tapping the trigger does not outrun the gun", tap.core.meters.roundsFired[0] == 3, "\(tap.core.meters.roundsFired[0]) rounds in 0.4 s")
}

func checkNearbyAircraft() {
    print("\nOther aircraft: distance, direction, Doppler shift")
    func hear(_ other: NearbyAircraft, seconds: Double = 2) -> Clip {
        let studio = Studio()
        studio.core.post(soundFrame { $0.others[0] = other })
        return studio.roll(seconds)[0.4, seconds]
    }
    let levels = [100, 400, 1_600, 3_100].map { hear(neighbor(plainV12, distance: $0)).rms }
    check("aircraft fade with distance and are gone beyond 3 km",
          levels[0] > levels[1] * 2 && levels[1] > levels[2] * 2 && levels[2] > 0 && levels[3] < 1e-5,
          levels.map { String(format: "%.4f", $0) }.joined(separator: ", "))

    // Flying east, an aircraft to the south is on the right-hand side.
    let east = Quat(angle: -90.0.radians, axis: BodyAxis.up)
    let listener = Listener(position: Vec3(0, 0, 0), velocity: .zero, attitude: east)
    let place = listener.place(of: Vec3(0, 0, 200))
    check("flying east, south is to the right", place.pan > 0.99 && abs(place.distance - 200) < 0.01)
    let right = hear(neighbor(plainV12, distance: 200, pan: place.pan))
    check("a sound from the right is louder in the right ear", Clip.rms(right.right) > Clip.rms(right.left) * 3)
    let center = hear(neighbor(plainV12, distance: 200, pan: listener.place(of: Vec3(200, 0, 0)).pan))
    check("a sound from ahead is equal in both ears", abs(Clip.rms(center.right) / Clip.rms(center.left) - 1) < 0.02)

    // Sound at 340.3 m/s, source closing at 100 m/s: 300 Hz becomes 300 x 340.3 / 240.3 = 424.8 Hz; receding, 231.9 Hz.
    let c = Atmosphere.seaLevel.speedOfSound
    for (name, velocity, expected) in [("closing", -100.0, 424.8), ("receding", 100.0, 231.9)] {
        let shift = listener.doppler(of: Vec3(500, 0, 0), velocity: Vec3(velocity, 0, 0), speedOfSound: c)
        let measured = Spectrum(hear(neighbor(plainV12, distance: 200, doppler: Float(shift)), seconds: 3).left).peak(from: expected * 0.96, to: expected * 1.04)
        check("Doppler shift, aircraft \(name) at 100 m/s", abs(measured - expected) < expected * 0.005,
              String(format: "measured %.1f Hz, expected %.1f Hz", measured, expected))
    }
    // The listener moves at 100 m/s toward a source at rest: 340.3 + 100 over 340.3 is 1.294.
    let moving = Listener(position: .zero, velocity: Vec3(100, 0, 0), attitude: east)
    check("Doppler shift of a moving listener", abs(moving.doppler(of: Vec3(500, 0, 0), velocity: .zero, speedOfSound: c) - 1.2939) < 0.001)
    check("flying in formation there is no shift", abs(moving.doppler(of: Vec3(500, 80, 30), velocity: Vec3(100, 0, 0), speedOfSound: c) - 1) < 1e-9)

    // The voice changes hands without a jump.
    let studio = Studio()
    studio.core.post(soundFrame { $0.others[0] = neighbor(plainV12, distance: 40, pan: -0.8, id: 1) })
    let before = studio.roll(1)
    studio.core.post(soundFrame { $0.others[0] = neighbor(.centrifugalJet, distance: 40, pan: 0.8, id: 2) })
    let after = studio.roll(1)
    check("handing a voice from one aircraft to another does not click",
          !clicks(edge: after[0, 0.1], steady: Clip(left: before[0.4, 1].left + after[0.4, 1].left, right: before[0.4, 1].right + after[0.4, 1].right)),
          String(format: "largest step %.3f", after[0, 0.1].largestJump))
}

func checkWarnings() {
    print("\nSeeker and radar warning")
    func clip(_ frame: SoundFrame) -> Clip {
        let studio = Studio()
        studio.core.post(frame)
        return studio.roll(6.5)[0.5, 6.5]
    }
    let searching = clip(soundFrame { $0.seeker = .searching }), locked = clip(soundFrame { $0.seeker = .locked })
    let low = Spectrum(searching.left).peak(from: 40, to: 4_000), high = Spectrum(locked.left).peak(from: 40, to: 4_000)
    check("the seeker jumps to a much higher and louder tone when it locks", high > low * 3 && locked.rms > searching.rms * 1.3,
          String(format: "%.0f Hz to %.0f Hz", low, high))

    // A lock may last for minutes, so the tone steps back once it has been heard.
    let studio = Studio()
    studio.core.post(soundFrame { $0.seeker = .locked })
    let fresh = studio.roll(1.2)[0.2, 1.2].rms, old = studio.roll(3)[1.5, 3].rms
    check("a lock that lasts grows quiet", old < fresh * 0.6 && old > audible, String(format: "%.3f, then %.3f", fresh, old))

    // One chirp per 1.5 s; five beeps per second.
    let search = countBursts(clip(soundFrame { $0.radarWarning = .search }).left)
    let tracking = countBursts(clip(soundFrame { $0.radarWarning = .tracking }).left)
    let alarm = Studio()
    alarm.core.post(soundFrame { $0.radarWarning = .launch })
    let first = envelope(alarm.roll(1.3)[0.1, 1.3].left), later = envelope(alarm.roll(9.5)[0.5, 9.5].left)
    check("radar search chirps 4 times in 6 s", search == 4, "\(search)")
    check("radar tracking beeps 30 times in 6 s", abs(tracking - 30) <= 1, "\(tracking)")
    let loudest = first.max() ?? 0, quiet = Double(later.filter { $0 < loudest * 0.05 }.count) / Double(later.count)
    check("the launch alarm begins without a pause, then only reminds", (first.min() ?? 0) > loudest * 0.4 && quiet > 0.6 && (later.max() ?? 0) > loudest * 0.4,
          String(format: "silent for %.0f %% of the time after 2 s", quiet * 100))

    // The switch in the settings, through the same door the game uses.
    func heard(_ tones: CockpitTones, _ change: (inout SoundFrame) -> Void) -> Bool {
        let sound = SoundSystem(output: .offline)
        sound.start()
        sound.cockpitTones = tones
        sound.update(soundFrame(change))
        return (sound.renderOffline(frames: 48_000).map(abs).max() ?? 0) > 0.01
    }
    let tones: [(CockpitTones, Bool, Bool)] = [(.all, true, true), (.alarmOnly, false, true), (.none, false, false)]
    for (setting, seeker, warning) in tones {
        check("cockpit tones \(setting): seeker \(seeker ? "on" : "off"), missile alarm \(warning ? "on" : "off")",
              heard(setting) { $0.seeker = .locked } == seeker && heard(setting) { $0.radarWarning = .launch } == warning)
    }
    check("switching the tones off leaves the engine alone", heard(.none) { $0.engine = EngineSound(tone: .merlin, power: 1) })
}

/// The loudest moment one could ever get into, for the level and cost checks.
func startEverything(_ studio: Studio) {
    studio.core.playMusic(.briefing, era: .vietnam)
    studio.core.post(soundFrame { frame in
        frame.engine = EngineSound(tone: .phantomJets, power: 1, boost: 1, roughness: 0.7)
        frame.airspeed = 330
        frame.turbulence = 1
        frame.buffet = 1
        frame.damage = 1
        frame.exterior = 1
        frame.guns[0] = GunSound(caliber: 20, roundsPerMinute: 6_000, barrels: 1, isFiring: true)
        frame.guns[1] = GunSound(caliber: 12.7, roundsPerMinute: 1_200, barrels: 8, isFiring: true)
        frame.guns[2] = GunSound(caliber: 37, roundsPerMinute: 400, barrels: 1, isFiring: true)
        frame.guns[3] = GunSound(caliber: 20, roundsPerMinute: 800, barrels: 4, isFiring: true)
        for (slot, tone) in [EngineTone.merlin, .twinAllison, .fishbedJet, .lightAxialJets].enumerated() {
            frame.others[slot] = neighbor(tone, distance: 25, pan: Float(slot) * 0.6 - 0.9, id: Int32(slot))
            frame.others[slot].engine.boost = 1
            frame.others[slot].gun = GunSound(caliber: 23, roundsPerMinute: 850, barrels: 2, isFiring: true)
        }
        frame.gearMoving = true
        frame.flapsMoving = true
        frame.seeker = .locked
        frame.radarWarning = .launch
    })
}

func addStorm(_ studio: Studio) {
    studio.core.play(.explosion(size: 1.3), at: SoundPlace(distance: 20, pan: -0.5))
    studio.core.play(.explosion(size: 0.35), at: SoundPlace(distance: 40, pan: 0.6))
    studio.core.play(.hit(caliber: 37))
    studio.core.play(.hit(caliber: 20))
    studio.core.play(.missileLaunch)
    studio.core.play(.menuSelect)
}

func checkFullMix() {
    print("\nEverything at once")
    let studio = Studio()
    startEverything(studio)
    for _ in 0..<40 {
        addStorm(studio)
        studio.roll(0.25)
    }
    let meters = studio.core.meters
    check("the full mix stays below full scale", studio.tape.isFinite && meters.faults == 0 && studio.tape.peak < 1,
          String(format: "peak %.3f; %.2f before the limiter, which went down to %.2f", studio.tape.peak, meters.peakBeforeLimiter, meters.lowestLimiterGain))
    check("the limiter had something to do in that test", meters.peakBeforeLimiter > 1)

    // An ordinary dogfight should hardly need it.
    let fight = Studio()
    fight.core.post(soundFrame { frame in
        frame.engine = EngineSound(tone: .merlin, power: 1, boost: 1)
        frame.airspeed = 170
        frame.guns[0] = GunSound(caliber: 12.7, roundsPerMinute: 800, barrels: 6, isFiring: true)
        frame.others[0] = neighbor(.daimler, distance: 180, pan: 0.3)
    })
    fight.roll(1)
    fight.core.play(.hit(caliber: 20))
    fight.core.play(.explosion(size: 1), at: SoundPlace(distance: 250, pan: 0.2))
    fight.roll(4)
    check("in an ordinary fight the limiter takes off less than 3 dB", fight.core.meters.lowestLimiterGain > 0.71,
          String(format: "lowest gain %.2f, peak before it %.2f", fight.core.meters.lowestLimiterGain, fight.core.meters.peakBeforeLimiter))
}
