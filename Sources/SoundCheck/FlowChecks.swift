import Foundation
import simd
import SkyCore
@_spi(Checks) import SkySound

// What happens between sounds: giving up a flight, playing without a device, odd orders from the game.

private let tick = 1.0 / 120

func checkGameFlow() {
    checkLeavingAFlight()
    checkMissingDevice()
    checkOddOrders()
    checkManySeeds()
    checkCrash()
    checkMixedGuns()
    checkFlyBy()
}

private func ears(_ battle: Battle) -> Listener {
    let me = battle.combatants[battle.player ?? 0]
    return Listener(position: me.position, velocity: me.velocity, attitude: me.attitude)
}

private func checkLeavingAFlight() {
    print("\nLeaving a flight")
    let flight = soundFrame { frame in
        frame.engine = EngineSound(tone: .merlin, power: 1)
        frame.airspeed = 170
        frame.guns[0] = GunSound(caliber: 20, roundsPerMinute: 700, barrels: 4, isFiring: true)
        frame.others[0] = neighbor(.daimler, distance: 60)
    }
    // Given up from the pause menu: the game resumes the sound and ends the flight in the same moment.
    let studio = Studio()
    studio.core.post(flight)
    studio.core.play(.missileLaunch)
    let flying = studio.roll(0.5)
    var mixing = MixSettings.open
    mixing.gamePaused = true
    studio.core.post(mixing)
    studio.roll(3)
    studio.core.post(.open)
    studio.core.endFlight()
    let after = studio.roll(1)
    check("nothing is heard of a flight given up while paused", flying.peak > 0.2 && after.peak < 1e-3, String(format: "peak %.5f", after.peak))
    studio.core.post(flight)
    check("the next flight sounds as usual", studio.roll(1)[0.5, 1].rms > audible)

    let ending = Studio()
    ending.core.post(flight)
    let steady = ending.roll(1)
    ending.core.endFlight()
    let end = ending.roll(1.5)
    check("a flight that ends normally fades out without a click", !clicks(edge: end, steady: steady[0.4, 1]) && end[1.2, 1.5].peak < 1e-3,
          String(format: "largest step %.3f, in flight %.3f", end.largestJump, steady[0.4, 1].largestJump))
}

private func checkMissingDevice() {
    print("\nA device that comes and goes")
    // Before `start` there is no engine, exactly as without a device.
    let late = SoundSystem(output: .offline)
    for _ in 0..<300 {      // more than the queue holds
        late.playMusic(.briefing, era: .ww2)
        late.play(.explosion(size: 1))
    }
    late.playMusic(.menu, era: .ww2)
    late.start()
    let simple = SoundSystem(output: .offline)
    simple.start()
    simple.playMusic(.menu, era: .ww2)
    let first = late.renderOffline(frames: 48_000), second = simple.renderOffline(frames: 48_000)
    check("sounds missed without a device stay missed, and only the latest music plays", first == second && (first.map(abs).max() ?? 0) > 0.05)

    func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
    late.simulateDeviceChange(failedStarts: 2)
    wait(0.4)       // the first try comes after 0.15 s, the others 0.5 s apart
    check("a new device may refuse at first", !late.isRunning)
    wait(1)
    check("and is tried again until it works", late.isRunning && (late.renderOffline(frames: 24_000).map(abs).max() ?? 0) > 0.02)
}

private func checkOddOrders() {
    print("\nOdd orders")
    let studio = Studio()
    for cue in [Cue.explosion(size: .nan), .explosion(size: .infinity), .hit(caliber: .nan), .hit(caliber: -.infinity)] { studio.core.play(cue) }
    for _ in 0..<300 { studio.core.play(.explosion(size: 1), at: SoundPlace(distance: 20_000, pan: 0)) }
    check("a sound without a proper size is left out, and so are sounds out of earshot",
          studio.roll(0.2).peak == 0 && studio.core.meters.faults == 0 && studio.core.droppedCommands == 0)
    var tone = EngineTone.merlin
    tone.idleRPM = 1e12
    studio.core.post(soundFrame { $0.engine = EngineSound(tone: tone, power: 0) })
    check("an engine with an impossible speed stays silent", studio.roll(0.2).peak == 0 && studio.core.meters.faults == 0)

    // A game that asks for its music in every picture gets the same as one that asks once.
    func change(repeats: Int) -> Clip {
        let studio = Studio()
        studio.core.playMusic(.menu, era: .ww2)
        studio.roll(3)
        for _ in 0..<repeats {
            studio.core.playMusic(.briefing, era: .vietnam)
            studio.roll(0.02)
        }
        return studio.roll(2 - 0.02 * Double(repeats))
    }
    let once = change(repeats: 1), often = change(repeats: 30)
    check("asking for the same music over and over changes nothing", once[1.38, 1.98].left == often[0.8, 1.4].left)
}

private func checkManySeeds() {
    print("\nChance")
    // Noise and pitch differ from one time to the next, so a single take proves little about loudness.
    var worst = (name: "", peak: Float(0))
    func note(_ name: String, _ studio: Studio) {
        let peak = studio.core.meters.peakBeforeLimiter
        if peak > worst.peak { worst = (name, peak) }
    }
    for seed in 2...25 as ClosedRange<UInt64> {
        for (name, cue, place) in singleSounds {
            let studio = Studio(seed: seed)
            studio.core.play(cue, at: place)
            studio.roll(Double(place.distance) / 340 + 0.6)
            note(name, studio)
        }
    }
    for seed in 2...6 as ClosedRange<UInt64> {
        for (name, frame) in continuousSounds {
            let studio = Studio(seed: seed)
            studio.core.post(frame)
            studio.roll(2)
            note(name, studio)
        }
    }
    check("no single sound passes full scale before the limiter, whatever the noise", worst.peak <= 1 && worst.peak > 0.5,
          String(format: "loudest: %@, %.2f", worst.name, worst.peak))
}

private func checkCrash() {
    print("\nThe director in awkward moments")
    var battle = Battle(terrain: OpenSea(theater: .pacific), seed: 4)
    battle.player = battle.add(.testProp, callsign: "Me", side: .unitedStates, position: Vec3(0, 200, 0), heading: 0, speed: 120)
    let other = battle.add(.testJet, callsign: "Other", side: .opponent, position: Vec3(400, 3_000, 0), heading: 0, speed: 120)
    var director = SoundDirector()
    var dive = PilotCommand()
    dive.flight.pitch = -1
    var cues: [Cue] = []
    for _ in 0..<(30 * 120) where battle.combatants[0].status != .destroyed {
        battle.step(player: dive, dt: tick)
        cues += battle.events.flatMap { director.cues(for: $0, in: battle, listener: ears(battle)) }.map(\.0)
    }
    check("a crash is one blast", cues == [.explosion(size: 1.3)], "\(cues)")
    let shot = director.cues(for: .destroyed(other, by: 0), in: battle, listener: ears(battle))
    check("an aircraft that blows up in the air still does", shot.map(\.0) == [.explosion(size: 1)])
}

private func checkMixedGuns() {
    // A MiG-15 opens up with its two 23 mm guns at 800 per minute, and the 37 mm at 400 joins in after 0.3 s.
    var battle = Battle(terrain: OpenSea(theater: .korea), seed: 4)
    battle.player = battle.add(.testJet, callsign: "Me", side: .unitedStates, position: Vec3(0, 4_000, 200), heading: 0, speed: 150)
    let foe = battle.add(.testJet, callsign: "Foe", side: .opponent, position: Vec3(0, 4_000, 0), heading: 0, speed: 150)
    let heavy = GunSound(caliber: 37, roundsPerMinute: 400, barrels: 1), light = GunSound(caliber: 23, roundsPerMinute: 800, barrels: 2)
    var director = SoundDirector()
    let studio = Studio()
    var nextHeavy = 0.3, nextLight = 0.0
    var changes = 0, firedInTime = 0, heardBefore = 0
    var last: Float = 0
    for picture in 0..<240 {
        for _ in 0..<2 {
            battle.step(player: PilotCommand(), dt: tick)
            if battle.time >= nextLight { director.noteGunfire(by: foe, mount: 1, gun: light, time: battle.time); nextLight += 0.0375 }
            if battle.time >= nextHeavy {
                director.noteGunfire(by: foe, mount: 0, gun: heavy, time: battle.time)
                nextHeavy += 0.15
                if picture >= 60 { firedInTime += 1 }
            }
        }
        // Heard through the first of the player's own mounts, whose rounds are counted.
        let gun = director.frame(battle, listener: ears(battle)).others[0].gun
        if gun.caliber != last { changes += 1; last = gun.caliber }
        if picture == 60 { heardBefore = studio.core.meters.roundsFired[0] }
        studio.core.post(soundFrame { $0.guns[0] = gun })
        studio.roll(1.0 / 60)
    }
    let heard = studio.core.meters.roundsFired[0] - heardBefore
    // In the three seconds after the first: 3 / 0.15 = 20 rounds.
    check("a slow cannon among faster guns is heard round by round", abs(firedInTime - 20) <= 1 && abs(heard - 20) <= 1 && changes == 2,
          "\(firedInTime) fired, \(heard) heard, \(changes) changes of gun")
    // And it has to be the cannon's own voice, which is lower than that of the 23 mm guns.
    func center(of gun: GunSound) -> Double {
        let alone = Studio()
        var firing = gun
        firing.isFiring = true
        alone.core.post(soundFrame { $0.guns[0] = firing })
        return Spectrum(alone.roll(4)[2, 4].left).center
    }
    let mixed = Spectrum(studio.tape[2, 4].left).center, cannon = center(of: heavy), faster = center(of: light)
    check("with the voice of the cannon", abs(mixed / cannon - 1) < 0.1 && faster > cannon * 1.2,
          String(format: "%.0f Hz; the cannon alone %.0f Hz, the faster guns %.0f Hz", mixed, cannon, faster))
}

private func checkFlyBy() {
    // A camera that stands still, 600 m ahead of an aircraft at about 120 m/s. The speed of sound at 2 km is 332.5 m/s.
    var battle = Battle(terrain: OpenSea(theater: .pacific), seed: 1)
    let me = battle.add(.testProp, callsign: "Me", side: .unitedStates, position: Vec3(0, 2_000, 0), heading: 0, speed: 120)
    battle.player = me
    let camera = Listener(position: Vec3(25, 2_000, -600), velocity: .zero, attitude: Quat(angle: .pi, axis: BodyAxis.up), exterior: 1)
    var director = SoundDirector()
    var command = PilotCommand()
    command.flight.throttle = 0.7
    var first: (heard: Double, expected: Double)?, latest: (heard: Double, expected: Double)?
    var voices: Set<Int> = []
    var last: Float?, largestStep: Float = 0
    var launch: SoundPlace?
    for step in 0..<(10 * 120) {
        battle.step(player: command, dt: tick)
        let frame = director.frame(battle, listener: camera)
        let own = (0..<slotCount).filter { frame.others[$0].id == Int32(me) }
        voices.insert(frame.engine.isRunning ? -1 : own.count)
        if let slot = own.first {
            if let last { largestStep = max(largestStep, abs(frame.others[slot].doppler - last)) }
            last = frame.others[slot].doppler
            let speed = simd_length(battle.combatants[me].velocity)
            let isComing = battle.combatants[me].position.z > camera.position.z
            let pair = (Double(frame.others[slot].doppler), 332.5 / (332.5 + (isComing ? -speed : speed)))
            if first == nil { first = pair }
            latest = pair
        }
        if step == 0 { launch = director.cues(for: .missileLaunched(shooter: me, target: nil), in: battle, listener: camera).first?.1 }
    }
    func isRight(_ pair: (heard: Double, expected: Double)?) -> Bool { pair.map { abs($0.heard / $0.expected - 1) < 0.01 } ?? false }
    check("your own aircraft flies past a camera that stands still", isRight(first) && isRight(latest) && (first?.expected ?? 0) > 1.3 && (latest?.expected ?? 1) < 0.8,
          String(format: "pitch %.3f coming, %.3f going; expected %.3f and %.3f", first?.heard ?? 0, latest?.heard ?? 0, first?.expected ?? 0, latest?.expected ?? 0))
    // It passes at 25 m, so the direction turns by at most 120 / 25 = 4.8 radians per second, and the pitch
    // can change by about 0.36 x 4.8 / 120 = 0.015 in a step.
    check("in one voice all the way, without a jump in pitch", voices == [1] && largestStep < 0.03, String(format: "largest step %.3f", largestStep))
    check("its missiles leave from where it is", launch.map { abs($0.distance - 600) < 10 } ?? false)

    // A chase camera 35 m behind moves along: no shift, and the full sound of being there.
    let own = battle.combatants[me]
    let chase = Listener(position: own.position + own.attitude.act(Vec3(0, 6, 34)), velocity: own.velocity, attitude: own.attitude, exterior: 1)
    let frame = director.frame(battle, listener: chase)
    check("a camera close behind hears it as its own", frame.engine.isRunning && frame.airspeed > 60 && (0..<slotCount).allSatisfy { frame.others[$0].id == -1 })
    battle.combatants[me].status = .abandoned
    let falling = director.frame(battle, listener: chase)
    check("and goes on hearing it when the pilot has bailed out", !falling.engine.isRunning && falling.others[0].id == Int32(me) && falling.others[0].engine.isRunning)
    battle.combatants[me].status = .destroyed
    check("until it hits the ground", (0..<slotCount).allSatisfy { director.frame(battle, listener: chase).others[$0].id == -1 })

    // The game places the listener once per picture. At four times the speed of time, a slow picture leaves it
    // 0.4 s behind: more than 100 m for a jet, which still is not a camera that stands still.
    var fast = Battle(terrain: OpenSea(theater: .vietnam), seed: 1)
    fast.player = fast.add(.testJet, callsign: "Me", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 280)
    let jet = fast.combatants[0]
    let stale = Listener(position: jet.position + Vec3(0, 6, 34), velocity: jet.velocity, attitude: jet.attitude, exterior: 1)
    var turn = PilotCommand()
    turn.flight.throttle = 1
    turn.flight.roll = 0.5
    for _ in 0..<48 { fast.step(player: turn, dt: tick) }
    let distance = simd_distance(fast.combatants[0].position, stale.position)
    var pilot = SoundDirector()
    check("a listener that lags a picture behind is still aboard", distance > 100 && pilot.frame(fast, listener: stale).engine.isRunning,
          String(format: "%.0f m behind", distance))
}
