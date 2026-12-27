import Foundation
import simd
import SkyCore
@_spi(Checks) import SkySound

func checkVolumeAndPause() {
    print("\nVolume, mute and pause")
    let engine = soundFrame { $0.engine = EngineSound(tone: .merlin, power: 0.8) }
    func level(_ change: (inout MixSettings) -> Void) -> (engine: Double, music: Double) {
        var mixing = MixSettings.open
        change(&mixing)
        let a = Studio(mixing: mixing), b = Studio(mixing: mixing)
        a.core.post(engine)
        b.core.playMusic(.menu, era: .ww2)
        return (a.roll(2)[0.5, 2].rms, b.roll(2)[0.5, 2].rms)
    }
    let full = level { _ in }
    // A slider at one half is a gain of one quarter.
    let half = level { $0.master = 0.5 }
    check("master at one half is a quarter of the signal", abs(half.engine / full.engine - 0.25) < 0.005 && abs(half.music / full.music - 0.25) < 0.005,
          String(format: "%.3f and %.3f", half.engine / full.engine, half.music / full.music))
    let noEffects = level { $0.effects = 0 }
    check("effects volume leaves the music alone", noEffects.engine < 1e-6 && abs(noEffects.music / full.music - 1) < 1e-3)
    let noMusic = level { $0.music = 0 }
    check("music volume leaves the effects alone", noMusic.music < 1e-6 && abs(noMusic.engine / full.engine - 1) < 1e-3)

    let studio = Studio()
    studio.core.post(engine)
    let steady = studio.roll(1)[0.5, 1]
    var mixing = MixSettings.open
    mixing.isMuted = true
    studio.core.post(mixing)
    let muting = studio.roll(0.3)
    check("mute is complete and does not click", muting[0.2, 0.3].peak < 1e-5 && !clicks(edge: muting, steady: steady))
    studio.core.post(.open)
    let unmuting = studio.roll(1)
    check("sound comes back after mute without a click", abs(unmuting[0.5, 1].rms / steady.rms - 1) < 0.05 && !clicks(edge: unmuting, steady: steady))

    // Pause in the middle of a missile launch: it has to stand still and then go on.
    func launch() -> Studio {
        let studio = Studio()
        studio.core.play(.missileLaunch)
        return studio
    }
    let flight = launch()
    let flying = flight.roll(0.6)[0.2, 0.6]
    mixing = .open
    mixing.gamePaused = true
    flight.core.post(mixing)
    let pausing = flight.roll(0.3)
    flight.core.play(.menuMove)
    let menu = flight.roll(0.3)
    let quiet = flight.roll(5)[1.5, 5]
    // The echo of the room may ring out after the flight itself has stopped.
    check("pause silences the flight without a click", pausing[0.1, 0.3].rms < flying.rms * 0.05 && quiet.peak < 1e-3 && !clicks(edge: pausing, steady: flying),
          String(format: "rms %.4f, then %.4f, peak later %.5f", flying.rms, pausing[0.1, 0.3].rms, quiet.peak))
    check("menu sounds still work during a pause", menu.peak > 0.05)
    flight.core.post(.open)
    let resumed = flight.roll(0.5)
    // The 20 ms of fading out were still part of the flight.
    let unbroken = launch().roll(1.12)[0.67, 1.12].rms
    check("after a pause of 5.6 s the missile launch goes on where it was",
          abs(resumed[0.05, 0.5].rms / unbroken - 1) < 0.15 && !clicks(edge: resumed, steady: flying),
          String(format: "rms %.3f, without a pause %.3f", resumed[0.05, 0.5].rms, unbroken))

    // Closing and opening the output.
    let closing = Studio()
    closing.core.post(engine)
    let before = closing.roll(1)[0.5, 1]
    mixing = .open
    mixing.isOpen = false
    closing.core.post(mixing)
    let end = closing.roll(0.2)
    check("stopping fades out completely within 60 ms", end[0.06, 0.2].peak < 1e-4 && !clicks(edge: end, steady: before),
          String(format: "%.6f left", end[0.06, 0.2].peak))
}

func checkRepeatability() {
    print("\nRepeatability")
    func session(seed: UInt64, chunk: Int) -> Clip {
        let studio = Studio(seed: seed, chunk: chunk)
        startEverything(studio)
        addStorm(studio)
        return studio.roll(2)
    }
    let first = session(seed: 5, chunk: 512)
    check("the same seed gives the same samples", first.left == session(seed: 5, chunk: 512).left)
    check("the size of the device's buffer changes nothing", first.left == session(seed: 5, chunk: 471).left && first.right == session(seed: 5, chunk: 4_096).right)
    check("another seed gives other noise", first.left != session(seed: 6, chunk: 512).left)
}

func checkHandover() {
    print("\nHand-over between threads")
    // Values that are only valid as a whole: all sixteen fields have to agree.
    struct Block { var a: SIMD8<UInt64>; var b: SIMD8<UInt64>; init(_ n: UInt64) { a = .init(repeating: n); b = .init(repeating: n) } }
    let memory = AudioMemory()
    var (writer, reader) = Mailbox.pair(Block(0), in: memory)
    let rounds: UInt64 = 3_000_000
    let thread = Thread { for n in 1...rounds { writer.post(Block(n)) } }
    thread.start()
    var torn = 0, backwards = 0, changes = 0
    var last: UInt64 = 0
    let limit = Date().addingTimeInterval(20)
    while last < rounds && Date() < limit {
        for _ in 0..<1_000 {
            let value = reader.latest().pointee
            let n = value.a[0]
            if value.a != .init(repeating: n) || value.b != .init(repeating: n) { torn += 1 }
            if n < last { backwards += 1 }
            if n != last { changes += 1 }
            last = n
        }
    }
    check("the newest value arrives whole and in order", torn == 0 && backwards == 0 && last == rounds && changes > 1_000,
          "\(changes) different values seen of \(rounds), \(torn) torn")

    let queue = HandoverQueue(filler: UInt64(0), in: memory)
    let total: UInt64 = 1_000_000
    let sender = Thread {
        var n: UInt64 = 1
        while n <= total { if queue.push(n) { n += 1 } }
    }
    sender.start()
    var expected: UInt64 = 1
    var mistakes = 0
    while expected <= total && Date() < limit.addingTimeInterval(20) {
        if let n = queue.pop() { if n != expected { mistakes += 1 }; expected = n + 1 }
    }
    check("a million queued values arrive once each, in order", mistakes == 0 && expected == total + 1)
    var accepted = 0
    for n in 0..<1_000 where queue.push(UInt64(n)) { accepted += 1 }
    check("a full queue refuses instead of waiting", accepted == 256, "\(accepted) of 1000 accepted")

    // The whole synthesizer with a busy game thread beside it.
    let core = SynthCore(seed: 3)
    core.post(MixSettings.open)
    let done = DispatchSemaphore(value: 0)
    var mostNotes = 0
    let game = Thread {
        var random = SeededRandom(seed: 9)
        for i in 0..<20_000 {
            core.post(soundFrame { frame in
                frame.engine = EngineSound(tone: i % 500 < 250 ? .merlin : .phantomJets, power: .random(in: 0...1, using: &random), boost: .random(in: 0...1, using: &random))
                frame.airspeed = .random(in: 0...400, using: &random)
                frame.guns[0] = GunSound(caliber: 20, roundsPerMinute: 700, barrels: 4, isFiring: .random(using: &random))
                frame.others[i % 4] = neighbor(.daimler, distance: .random(in: 10...3_000, using: &random), id: Int32(i / 100))
            })
            if i % 20 == 0 { core.play(.hit(caliber: 20)) }
            if i % 50 == 0 { mostNotes = max(mostNotes, core.meters.activeNotes) }     // read while the other thread writes
            if i % 2_000 == 0 { core.playMusic(MusicPiece.allCases[i / 2_000 % 4], era: .korea) }
            usleep(50)
        }
        done.signal()
    }
    game.start()
    var left = [Float](repeating: 0, count: 512), right = left
    var peak: Float = 0, blocks = 0, sane = true
    while done.wait(timeout: .now()) == .timedOut {
        core.render(left: &left, right: &right, frames: 512)
        for x in left + right { peak = max(peak, abs(x)); sane = sane && x.isFinite }
        blocks += 1
    }
    check("rendering beside a busy game thread stays clean", sane && peak < 1 && peak > 0.1 && core.meters.faults == 0 && blocks > 50,
          String(format: "%d buffers, peak %.2f", blocks, peak))
    check("the game thread can read the meters meanwhile", mostNotes > 0, "up to \(mostNotes) notes at once")
}

// Heap use is counted through the hook that Apple's own memory tools use. It is not a public
// interface, so the check first makes sure that the hook really works.
private typealias MallocLogger = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void
private let heapCalls = UnsafeMutablePointer<Int>.allocate(capacity: 1)
private let spare = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 1)
private let watchedThread = UnsafeMutablePointer<UInt>.allocate(capacity: 1)

/// Allocations and frees on this thread while `work` runs, or nil when they cannot be counted.
private func heapUse(_ work: () -> Void) -> Int? {
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger") else { return nil }
    let slot = symbol.assumingMemoryBound(to: MallocLogger?.self)
    heapCalls.pointee = 0
    watchedThread.pointee = UInt(bitPattern: pthread_self())
    let previous = slot.pointee
    slot.pointee = { _, _, _, _, _, _ in
        if UInt(bitPattern: pthread_self()) == watchedThread.pointee { heapCalls.pointee += 1 }
    }
    work()
    slot.pointee = previous
    return heapCalls.pointee
}

func checkRealTimeSafety() {
    print("\nReal-time safety")
    // The pointer goes through a global, or the compiler would drop the pair altogether.
    let control = heapUse { spare.pointee = malloc(100); free(spare.pointee) }
    check("heap use can be counted", (control ?? 0) >= 2, "\(control ?? 0) calls for one malloc and one free")

    let studio = Studio()
    let left = UnsafeMutablePointer<Float>.allocate(capacity: 512), right = UnsafeMutablePointer<Float>.allocate(capacity: 512)
    defer { left.deallocate(); right.deallocate() }
    var used = 0
    // Everything that can happen: all voices, new sounds, new music, a sting, silence.
    for second in 0..<8 {
        if second == 6 { studio.core.endFlight(); studio.core.stopMusic() } else { startEverything(studio) }
        studio.core.playMusic(MusicPiece.allCases[second % 4], era: Era.allCases[second % 3])
        for _ in 0..<94 {
            addStorm(studio)
            used += heapUse { studio.core.render(left: left, right: right, frames: 512) } ?? 1_000
        }
    }
    check("8 s of everything render without touching the heap", used == 0, "\(used) heap calls")

    // Nonsense from the simulation must not poison the filters.
    let poisoned = Studio()
    poisoned.core.post(soundFrame { frame in
        frame.engine = EngineSound(tone: .merlin, power: .nan, boost: .infinity, roughness: -.infinity)
        frame.airspeed = .nan
        frame.others[0] = neighbor(.merlin, distance: .nan, pan: .infinity, doppler: .nan)
        frame.guns[0] = GunSound(caliber: .nan, roundsPerMinute: .infinity, barrels: 1, isFiring: true)
        frame.guns[1] = GunSound(caliber: 20, roundsPerMinute: -600, barrels: -3, isFiring: true)
        var tone = EngineTone.merlin
        tone.ratedRPM = .nan
        frame.others[1] = neighbor(tone, distance: 50, id: 8)
    })
    poisoned.core.play(.explosion(size: 1), at: SoundPlace(distance: .nan, pan: 0))
    poisoned.roll(0.5)
    poisoned.core.post(soundFrame { $0.engine = EngineSound(tone: .merlin, power: 1) })
    let after = poisoned.roll(1)
    check("bad numbers from the game do no lasting harm", poisoned.tape.isFinite && poisoned.core.meters.faults == 0 && after[0.5, 1].rms > audible)

    // Should a NaN get in all the same, one block is lost and the sound comes back.
    let engine = soundFrame { $0.engine = EngineSound(tone: .merlin, power: 1) }
    let broken = Studio()
    broken.core.post(engine)
    let steady = broken.roll(1)[0.5, 1].rms
    broken.core.poison()
    let recovery = broken.roll(1)
    check("a NaN inside the synthesizer is caught once and never heard",
          broken.core.meters.faults == 1 && recovery.isFinite && recovery.peak < 1 && abs(recovery[0.5, 1].rms / steady - 1) < 0.05,
          "\(broken.core.meters.faults) fault")
}

func checkAudioEngine() {
    print("\nAVAudioEngine, rendering into memory")
    let sound = SoundSystem(output: .offline)
    check("starts", sound.start() && sound.isRunning)
    sound.update(soundFrame { $0.engine = EngineSound(tone: .merlin, power: 1) })
    sound.playMusic(.menu, era: .ww2)
    func peak(_ seconds: Double) -> Float { sound.renderOffline(frames: Int(seconds * 48_000)).map(abs).max() ?? -1 }
    let playing = sound.renderOffline(frames: 96_000)
    check("the source node delivers sound", playing.count == 192_000 && playing.allSatisfy(\.isFinite) && (playing.map(abs).max() ?? 0) > 0.05)

    sound.pause()
    _ = peak(0.5)
    sound.playMusic(.menu, era: .ww2)
    check("music goes on during a pause", peak(1) > 0.01)
    sound.pause(music: true)
    _ = peak(2.5)
    check("or stops too when asked to", peak(0.5) < 1e-4)
    sound.resume()
    check("resume brings everything back", peak(0.5) > 0.05)
    sound.isMuted = true
    _ = peak(2.5)
    check("mute", peak(0.5) < 1e-4)
    sound.isMuted = false

    // The device changes: the engine is built again and the sound goes on.
    sound.simulateDeviceChange()
    sound.simulateDeviceChange()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    check("goes on after the output device changed", sound.isRunning && peak(0.5) > 0.05)

    sound.stop()
    sound.start()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    check("a start right after a stop wins", sound.isRunning && peak(0.5) > 0.05)
    sound.stop()
    sound.stop()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    check("stops", !sound.isRunning)
    sound.simulateDeviceChange()
    check("starts again", sound.start() && peak(0.5) > 0.05)

    // Many short lives, some of them ending while still running.
    var watched: [() -> SoundSystem?] = []
    for i in 0..<20 {
        let short = SoundSystem(output: .offline, seed: UInt64(i))
        watched.append { [weak short] in short }
        short.start()
        short.play(.explosion(size: 1))
        _ = short.renderOffline(frames: 2_000)
        if i % 2 == 0 { short.stop() }
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    let left = watched.filter { $0() != nil }.count
    check("twenty sound systems come and go without staying in memory", left == 0, "\(left) left")

    print("\nNo audio device")
    let silent = SoundSystem(output: .missing)
    check("start reports that there is no device", !silent.start() && !silent.isRunning)
    silent.playMusic(.menu, era: .korea)
    for _ in 0..<1_000 { silent.update(SoundFrame()); silent.play(.menuMove) }
    silent.pause(); silent.resume(); silent.isMuted = true; silent.masterVolume = 0.3; silent.endFlight(); silent.stopMusic(); silent.stop()
    check("the game carries on in silence", abs(silent.masterVolume - 0.3) < 1e-6 && silent.isMuted)
}

func checkDirector() {
    print("\nFrom battle to sound")
    var battle = Battle(terrain: OpenSea(theater: .pacific), seed: 1)
    let me = battle.add(.testProp, callsign: "Me", side: .unitedStates, position: Vec3(0, 2_000, 0), heading: 0, speed: 120)
    let jet = battle.add(.testJet, callsign: "Jet", side: .opponent, position: Vec3(300, 2_000, 0), heading: 0, speed: 120)
    let far = battle.add(.testJet, callsign: "Far", side: .opponent, position: Vec3(9_000, 2_000, 0), heading: 0, speed: 120)
    battle.player = me
    var director = SoundDirector()
    func ears() -> Listener {
        let own = battle.combatants[me]
        return Listener(position: own.position, velocity: own.velocity, attitude: own.attitude)
    }
    let dt = 1.0 / 120
    var command = PilotCommand()
    command.flight.throttle = 1
    func fly(_ seconds: Double) -> SoundFrame {
        var frame = SoundFrame()
        for _ in 0..<Int(seconds * 60) {
            battle.step(player: command, dt: dt)
            battle.step(player: command, dt: dt)
            frame = director.frame(battle, listener: ears())
        }
        return frame
    }

    var frame = fly(3)
    check("your engine follows the throttle", frame.engine.tone.kind == .piston && frame.engine.isRunning && frame.engine.power > 0.99)
    check("wind is indicated airspeed", abs(Double(frame.airspeed) - battle.combatants[me].flight.readout.indicatedAirspeed) < 0.01 && frame.airspeed > 60)
    let heard = (0..<slotCount).map { frame.others[$0].id }.filter { $0 >= 0 }
    check("only aircraft within 3 km are heard", heard == [Int32(jet)], "\(heard)")
    check("the jet on the right is on the right", frame.others[0].pan > 0.9 && frame.others[0].engine.tone.kind == .jet)
    check("no motor runs without a reason", !frame.gearMoving && !frame.flapsMoving && director.stops.isEmpty)

    command.flight.gearDown = true
    frame = fly(1)
    check("the gear motor runs while the gear moves", frame.gearMoving && !frame.flapsMoving)
    var clunks: [Cue] = []
    for _ in 0..<(6 * 60) {
        battle.step(player: command, dt: dt)
        battle.step(player: command, dt: dt)
        frame = director.frame(battle, listener: ears())
        clunks += director.stops
    }
    check("it stops with a single clunk", !frame.gearMoving && clunks == [.gearLocked], "\(clunks)")

    // Events.
    let place = battle.combatants[me].position + Vec3(0, 0, 500)      // flying north, so this is behind
    func cues(_ event: BattleEvent) -> [(Cue, SoundPlace)] { director.cues(for: event, in: battle, listener: ears()) }
    check("being hit is heard, hitting others is not",
          cues(.shellHit(target: me, shooter: jet, position: place, caliber: 20)).map(\.0) == [.hit(caliber: 20)]
              && cues(.shellHit(target: jet, shooter: me, position: place, caliber: 20)).isEmpty)
    let blast = cues(.missileExploded(position: place)).first
    check("a warhead goes off where it is", blast.map { abs($0.1.distance - 500) < 1 && abs($0.1.pan) < 0.05 } ?? false)
    check("a destroyed aircraft explodes at its own place", cues(.destroyed(far, by: me)).first.map { abs($0.1.distance - 9_000) < 700 } ?? false)
    check("your own missile is heard as it leaves", cues(.missileLaunched(shooter: me, target: jet)).map(\.1) == [.here])
    check("events with unknown aircraft or mounts are harmless", cues(.gunFired(shooter: 99, mount: 0)).isEmpty && cues(.gunFired(shooter: me, mount: 5)).isEmpty)

    // A slow cannon reported round by round: ten events have to give ten rounds, no more and no fewer.
    let cannon = GunSound(caliber: 37, roundsPerMinute: 400, barrels: 1)
    let studio = Studio()
    var fired = 0
    var next = battle.time
    for _ in 0..<150 {      // 2.5 s; ten rounds take 1.5 s
        for _ in 0..<2 {
            battle.step(player: command, dt: dt)
            if fired < 10 && battle.time >= next {
                director.noteGunfire(by: me, mount: 0, gun: cannon, time: battle.time)
                fired += 1
                next += 0.15
            }
        }
        studio.core.post(director.frame(battle, listener: ears()))
        studio.roll(1.0 / 60)
    }
    check("ten rounds of a slow cannon are heard as ten", studio.core.meters.roundsFired[0] == 10, "\(studio.core.meters.roundsFired[0])")

    // Pulling hard at low speed shakes the airframe.
    var stalling = airborneForBuffet()
    stalling.stallLimiter = false
    var mushy = Battle(terrain: OpenSea(theater: .pacific), seed: 2)
    mushy.player = mushy.add(.testProp, callsign: "Me", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: 60)
    mushy.combatants[0].flight = stalling
    var pull = PilotCommand()
    pull.flight.pitch = 1
    var worst: Float = 0
    var other = SoundDirector()
    for _ in 0..<(8 * 120) {
        mushy.step(player: pull, dt: dt)
        let here = Listener(position: mushy.combatants[0].position, velocity: mushy.combatants[0].velocity, attitude: mushy.combatants[0].attitude)
        worst = max(worst, other.frame(mushy, listener: here).buffet)
    }
    check("a stall brings buffet, level flight does not", worst > 0.4 && fly(0.1).buffet < 0.05, String(format: "%.2f", worst))

    // Nobody flies any more.
    battle.combatants[me].status = .destroyed
    battle.combatants[jet].status = .destroyed
    frame = director.frame(battle, listener: Listener(position: .zero, velocity: .zero, attitude: Quat(angle: 0, axis: BodyAxis.up)))
    check("the engine is silent after the crash", !frame.engine.isRunning && (0..<slotCount).allSatisfy { frame.others[$0].id == -1 })

    let names: [(String, EngineTone?)] = [
        ("P-51D Mustang", .merlin), ("F4U-4 Corsair", .doubleWasp), ("F4U-1D Corsair", .doubleWaspThreeBlade), ("F-4E Phantom II", .phantomJets), ("F-86F Sabre", .sabreJet),
        ("F-8E Crusader", .centuryJet), ("F-5E Tiger II", .lightAxialJets), ("Bf 109 G-6", .daimler), ("Fw 190 D-9", .jumoInline),
        ("Fw 190 A-8", .bmwRadial), ("A6M5 Zero", .sakae), ("MiG-15bis", .centrifugalJet), ("MiG-21MF", .fishbedJet), ("MiG-19S", .lightAxialJets),
        ("F-105D Thunderchief", .centuryJet), ("A-4E Skyhawk", .sabreJet), ("Test Prop", nil),
    ]
    let wrong = names.filter { EngineTone.named($0.0) != $0.1 }.map(\.0)
    check("aircraft names find their engines", wrong.isEmpty, wrong.joined(separator: ", "))
}

private func airborneForBuffet() -> FlightModel {
    FlightModel(spec: .testProp, position: Vec3(0, 3_000, 0), heading: 0, speed: 60, fuelFraction: 0.5)
}

func checkCost() {
    // Processor time of this thread, so that other programs running at the moment do not count.
    print("\nCost")
    func clock() -> UInt64 { clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) }
    let left = UnsafeMutablePointer<Float>.allocate(capacity: 512), right = UnsafeMutablePointer<Float>.allocate(capacity: 512)
    defer { left.deallocate(); right.deallocate() }
    func measure(_ name: String, _ prepare: (Studio, Int) -> Void) -> (share: Double, worst: Double) {
        let studio = Studio()
        let buffers = 10 * 48_000 / 512
        var total: UInt64 = 0, worst: UInt64 = 0
        for i in 0..<buffers {
            prepare(studio, i)
            let from = clock()
            studio.core.render(left: left, right: right, frames: 512)
            let spent = clock() - from
            total += spent
            worst = max(worst, spent)
        }
        let share = Double(total) / 1e9 / (Double(buffers * 512) / 48_000)
        let worstShare = Double(worst) / 1e9 / (512 / 48_000)
        print(String(format: "      %@: %.2f %% of real time on average, %.1f %% in the worst buffer", name, share * 100, worstShare * 100))
        return (share, worstShare)
    }
    _ = measure("silence") { _, _ in }
    _ = measure("menu theme") { studio, i in if i == 0 { studio.core.playMusic(.menu, era: .ww2) } }
    let all = measure("everything at once") { studio, i in
        if i == 0 { startEverything(studio) }
        if i % 20 == 0 { addStorm(studio) }
    }
    check("everything at once costs less than 15 % of one core", all.share < 0.15, String(format: "%.2f %%", all.share * 100))
    check("no single buffer takes half of its time", all.worst < 0.5, String(format: "%.1f %%", all.worst * 100))
}

/// Opens the real output device, but with the volume at zero, so nothing can be heard.
func checkLiveMuted() {
    print("Real audio device, muted")
    let sound = SoundSystem()
    sound.isMuted = true
    sound.masterVolume = 0
    let started = sound.start()
    print("      start() returned \(started)")
    guard started else { return }
    sound.playMusic(.briefing, era: .korea)
    sound.update(soundFrame { $0.engine = EngineSound(tone: .merlin, power: 1) })
    for _ in 0..<10 { sound.play(.hit(caliber: 20)); RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
    let meters = sound.meters
    check("the device asks for sound", meters.isMusicPlaying && meters.activeNotes > 0, "\(meters.activeNotes) notes sounding")
    sound.simulateDeviceChange()
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    check("runs again after a device change", sound.isRunning)
    sound.pause()
    sound.resume()
    sound.stop()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    check("releases the device", !sound.isRunning && sound.meters.faults == 0)
}

/// Writes every sound, a short dogfight and all music as WAV files.
func exportSounds(to folder: URL, withoutMusic: Bool) {
    func save(_ name: String, _ clip: Clip) {
        let file = name.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined() + ".wav"
        do { try writeWAV(clip, to: folder.appendingPathComponent(file)) } catch { print("cannot write \(file): \(error.localizedDescription)") }
    }
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for (name, frame) in continuousSounds {
        let studio = Studio()
        studio.core.post(frame)
        studio.roll(2.5)
        studio.core.post(SoundFrame())
        studio.roll(0.7)
        save(name, studio.tape)
    }
    for (name, cue, place) in singleSounds {
        let studio = Studio()
        studio.core.play(cue, at: place)
        save(name, studio.roll(Double(place.distance) / 340 + 4))
    }
    for era in Era.allCases where !withoutMusic {
        for piece in MusicPiece.allCases {
            let studio = Studio()
            studio.core.playMusic(piece, era: era)
            studio.roll(Score.score(piece, era: era).seconds + 2)
            save("music " + Score.score(piece, era: era).name, studio.tape)
        }
    }
    print("wrote sounds to \(folder.path)")
}
