import Foundation
import SkyCore

/// Numbers about the rendering so far.
public struct SynthMeters: Sendable {
    /// Highest level that reached the limiter; above 1 it had to step in.
    public var peakBeforeLimiter: Float = 0
    /// Lowest gain the limiter used, 1 when it never acted.
    public var lowestLimiterGain: Float = 1
    /// Blocks thrown away because they held infinities or NaN.
    public var faults = 0
    /// Rounds fired by each of your own gun mounts.
    public var roundsFired = Four(repeating: 0)
    public var activeNotes = 0
    public var isMusicPlaying = false

    public init() {}
}

/// The whole synthesizer as plain memory. Only the audio thread touches it once it is running.
struct SynthState {
    private static var cueVoices: Int { 24 }

    let sampleRate: Float
    private let paces: Paces
    private var noise: Noise
    private var musicNoise: Noise

    // From the game.
    private var frames: Mailbox<SoundFrame>
    private var settings: Mailbox<MixSettings>
    private let commands: HandoverQueue<SoundCommand>
    // And back.
    private var report: Mailbox<SynthMeters>
    private var meters = SynthMeters()

    // Voices.
    private var ownEngine = EngineVoice()
    private let otherEngines: UnsafeMutablePointer<EngineVoice>
    private var air = AirVoice()
    private let guns: UnsafeMutablePointer<GunVoice>            // four of your own, then one per nearby aircraft
    private let cues: UnsafeMutablePointer<CueVoice>
    private var cueCut = CutSmoother()
    private var cockpit = CockpitVoice()
    private var ground = GroundVoice()
    private var music: MusicPlayer

    // Mixing.
    private let gameL: Samples, gameR: Samples, gameSend: Samples
    private let blastL: Samples, blastR: Samples                // one-time sounds of the flight
    private var blast: Float = 0                                // how loud they have been lately
    private var makesRoom = Glide()
    private let interfaceL: Samples, interfaceR: Samples
    private let musicL: Samples, musicR: Samples, musicSend: Samples
    private let mainL: Samples, mainR: Samples, room: Samples
    private var reverb: Reverb
    private var limiter: Limiter
    private var offsetL = OffsetFilter(), offsetR = OffsetFilter()
    private var masterGain = Glide(), effectsGain = Glide(), musicGain = Glide()
    private var mainGate = Gate(), gameGate = Gate(), musicGate = Gate()
    private let gateBlocks: Float                               // 20 ms

    private var ready = 0                                       // frames of `mainL/R` not yet handed out

    init(sampleRate: Double, seed: UInt64, frames: Mailbox<SoundFrame>, settings: Mailbox<MixSettings>,
         commands: HandoverQueue<SoundCommand>, report: Mailbox<SynthMeters>, in memory: AudioMemory) {
        self.sampleRate = Float(sampleRate)
        paces = Paces(sampleRate: Float(sampleRate))
        noise = Noise(seed: seed, in: memory)
        // Separate, so that the music is the same whatever happens in the battle.
        musicNoise = Noise(seed: seed &+ 1, in: memory)
        self.frames = frames
        self.settings = settings
        self.commands = commands
        self.report = report
        otherEngines = memory.items(slotCount, EngineVoice())
        let gunCount = slotCount * 2
        guns = memory.items(gunCount, GunVoice(in: memory))
        for i in 0..<gunCount { guns[i] = GunVoice(in: memory) }   // each with its own buffers
        cues = memory.items(Self.cueVoices, CueVoice())
        music = MusicPlayer(sampleRate: sampleRate, in: memory)
        gameL = memory.floats(blockFrames); gameR = memory.floats(blockFrames); gameSend = memory.floats(blockFrames)
        blastL = memory.floats(blockFrames); blastR = memory.floats(blockFrames)
        interfaceL = memory.floats(blockFrames); interfaceR = memory.floats(blockFrames)
        musicL = memory.floats(blockFrames); musicR = memory.floats(blockFrames); musicSend = memory.floats(blockFrames)
        mainL = memory.floats(blockFrames); mainR = memory.floats(blockFrames); room = memory.floats(blockFrames)
        reverb = Reverb(sampleRate: sampleRate, seconds: 1.7, in: memory)
        limiter = Limiter(sampleRate: Float(sampleRate), in: memory)
        gateBlocks = max(1, (0.020 * Float(sampleRate) / Float(blockFrames)).rounded())
        gameGate.value = 1
        musicGate.value = 1
    }

    /// Fills both channels. Safe to call from the audio thread: it never allocates, locks or waits.
    mutating func render(left: Samples, right: Samples, frames count: Int) {
        var done = 0
        while done < count {
            if ready == 0 {
                renderBlock()
                ready = blockFrames
            }
            let share = min(ready, count - done)
            let from = blockFrames - ready
            for i in 0..<share {
                left[done + i] = mainL[from + i]
                right[done + i] = mainR[from + i]
            }
            ready -= share
            done += share
        }
    }

    private mutating func renderBlock() {
        while let command = commands.pop() { obey(command) }
        // Looked at after the commands: whatever was sent before one of them has then arrived for certain.
        let mixing = settings.latest().pointee
        let frame = frames.latest()

        for i in 0..<blockFrames {
            gameL[i] = 0; gameR[i] = 0; gameSend[i] = 0
            blastL[i] = 0; blastR[i] = 0
            interfaceL[i] = 0; interfaceR[i] = 0
            musicL[i] = 0; musicR[i] = 0; musicSend[i] = 0
        }

        // A paused game fades out and then stands still, so that it goes on from the same place.
        let game = gameGate.ramp(open: !mixing.gamePaused, blocks: gateBlocks)
        let gameRuns = game.start > 0 || gameGate.value > 0
        if gameRuns { renderGame(frame) }
        for i in 0..<Self.cueVoices {
            if cues[i].isInterface {
                cues[i].render(noise: &noise, sampleRate: sampleRate, busL: interfaceL, busR: interfaceR, send: gameSend)
            } else if gameRuns {
                cues[i].render(noise: &noise, sampleRate: sampleRate, busL: blastL, busR: blastR, send: gameSend)
            }
        }
        if gameRuns { layBlastsOverGame() }
        cueCut.render(interfaceL, interfaceR)

        let tune = musicGate.ramp(open: !mixing.musicPaused, blocks: gateBlocks)
        if tune.start > 0 || musicGate.value > 0 {
            music.render(noise: &musicNoise, sampleRate: sampleRate, busL: musicL, busR: musicR, send: musicSend)
        }

        // Mix.
        let effects = effectsGain.ramp(to: MixSettings.gain(slider: mixing.effects), pace: paces.quick)
        let score = musicGain.ramp(to: MixSettings.gain(slider: mixing.music), pace: paces.quick)
        let master = masterGain.ramp(to: mixing.isMuted ? 0 : MixSettings.gain(slider: mixing.master), pace: paces.quick)
        let open = mainGate.ramp(open: mixing.isOpen, blocks: gateBlocks)
        for i in 0..<blockFrames {
            let e = effects.at(i), g = e * game.at(i), m = score.at(i) * tune.at(i)
            mainL[i] = gameL[i] * g + interfaceL[i] * e + musicL[i] * m
            mainR[i] = gameR[i] * g + interfaceR[i] * e + musicR[i] * m
            room[i] = gameSend[i] * g + musicSend[i] * m
        }
        reverb.render(room, mainL, mainR)
        var peak: Float = 0
        var isSane = true
        for i in 0..<blockFrames {
            let volume = master.at(i) * open.at(i)
            mainL[i] = offsetL.next(mainL[i] * volume, keep: 0.998)
            mainR[i] = offsetR.next(mainR[i] * volume, keep: 0.998)
            let size = max(abs(mainL[i]), abs(mainR[i]))
            if !(size < 1_000) { isSane = false }          // also true for NaN
            peak = max(peak, size)
        }
        if !isSane {
            recover()
            peak = 0
        }
        limiter.render(mainL, mainR, newPeak: peak)

        meters.peakBeforeLimiter = max(meters.peakBeforeLimiter, peak)
        meters.lowestLimiterGain = min(meters.lowestLimiterGain, limiter.gain)
        for i in 0..<slotCount { meters.roundsFired[i] = guns[i].roundsFired }
        meters.activeNotes = music.activeNotes
        meters.isMusicPlaying = music.isPlaying
        report.post(meters)
    }

    /// A blast numbs the ear for a moment: engine, wind and guns step back, and the blast stands out without being louder.
    private mutating func layBlastsOverGame() {
        var energy: Float = 0
        for i in 0..<blockFrames { energy += blastL[i] * blastL[i] + blastR[i] * blastR[i] }
        let level = (energy / Float(2 * blockFrames)).squareRoot()
        blast = level > blast ? level : blast + (level - blast) * paces.slow
        let room = makesRoom.ramp(to: 1.9 * max(0, blast - 0.04), pace: paces.quick)
        for i in 0..<blockFrames {
            let share = 1 / (1 + room.at(i))
            gameL[i] = gameL[i] * share + blastL[i]
            gameR[i] = gameR[i] * share + blastR[i]
        }
    }

    private mutating func renderGame(_ frame: UnsafePointer<SoundFrame>) {
        let outside = clamp(frame.pointee.exterior, 0, 1)
        let own = EngineVoice.Setting(
            id: 0, sound: frame.pointee.engine, level: 0.55, pan: 0, doppler: 1, cutoff: mix(1_700, 6_000, outside),
            width: 1, labor: clamp(frame.pointee.labor, 0, 1)
        )
        ownEngine.render(own, noise: &noise, paces: paces, sampleRate: sampleRate, busL: gameL, busR: gameR)
        air.render(frame, noise: &noise, paces: paces, sampleRate: sampleRate, busL: gameL, busR: gameR)

        for i in 0..<slotCount {
            // Seen from the cockpit, mounts sit slightly to either side.
            let pan: Float = i == 0 ? 0 : (i % 2 == 0 ? 0.12 : -0.12)
            guns[i].render(frame.pointee.guns[i], level: 1, pan: pan, cutoff: 14_000,
                           noise: &noise, paces: paces, sampleRate: sampleRate, busL: gameL, busR: gameR)

            let other = frame.pointee.others[i]
            let isHeard = other.id >= 0
            let level = isHeard ? Distance.aircraftLevel(other.distance) : 0
            let cutoff = min(Distance.cutoff(other.distance), 9_000)
            var sound = other.engine
            if !isHeard { sound.isRunning = false }
            let setting = EngineVoice.Setting(
                id: other.id, sound: sound, level: level, pan: other.pan * 0.9,
                doppler: clamp(other.doppler, 0.4, 2.5), cutoff: cutoff
            )
            otherEngines[i].render(setting, noise: &noise, paces: paces, sampleRate: sampleRate, busL: gameL, busR: gameR)
            var gun = other.gun
            if !isHeard { gun.isFiring = false }
            // Guns carry farther than engines.
            let gunLevel = isHeard ? min(0.8, 3 * Distance.aircraftLevel(other.distance)) : 0
            guns[slotCount + i].render(gun, level: gunLevel, pan: other.pan * 0.9, cutoff: cutoff,
                                             noise: &noise, paces: paces, sampleRate: sampleRate, busL: gameL, busR: gameR)
        }
        ground.render(frame, noise: &noise, paces: paces, sampleRate: sampleRate, busL: gameL, busR: gameR)
        cockpit.render(frame, noise: &noise, paces: paces, sampleRate: sampleRate, busL: gameL, busR: gameR)
    }

    private mutating func obey(_ command: SoundCommand) {
        switch command {
        case .cue(let cue, let place):
            var chosen = 0
            var least = Float.greatestFiniteMagnitude
            for i in 0..<Self.cueVoices {
                if !cues[i].isActive { chosen = i; break }
                if cues[i].importance < least { least = cues[i].importance; chosen = i }
            }
            cueCut.add(left: cues[chosen].lastL, right: cues[chosen].lastR)
            cues[chosen].start(cue, at: place, noise: &noise, sampleRate: sampleRate)
        case .music(let score):
            music.play(score, sampleRate: sampleRate)
        case .endMusic:
            music.end(sampleRate: sampleRate)
        case .endFlight:
            // A flight given up from the pause menu stands still behind a closed gate. Even its fading
            // out would be heard as a blip when the gate opens for the next one.
            if gameGate.value == 0 || mainGate.value == 0 {
                resetFlight()
                return
            }
            for i in 0..<Self.cueVoices where cues[i].isActive && !cues[i].isInterface {
                cueCut.add(left: cues[i].lastL, right: cues[i].lastR)
                cues[i] = CueVoice()
            }
        }
    }

    func poison() { reverb.poison() }

    /// Forgets every sound of the flight at once. Menu sounds and music go on.
    private mutating func resetFlight() {
        ownEngine = EngineVoice()
        blast = 0
        makesRoom = Glide()
        air = AirVoice()
        cockpit = CockpitVoice()
        ground = GroundVoice()
        for i in 0..<slotCount { otherEngines[i] = EngineVoice() }
        for i in 0..<(slotCount * 2) { guns[i].reset() }
        for i in 0..<Self.cueVoices where !cues[i].isInterface { cues[i] = CueVoice() }
    }

    /// A filter has blown up. Silence is better than a bang, so start every voice afresh.
    private mutating func recover() {
        meters.faults += 1
        for i in 0..<blockFrames { mainL[i] = 0; mainR[i] = 0 }
        resetFlight()
        for i in 0..<Self.cueVoices { cues[i] = CueVoice() }
        cueCut = CutSmoother()
        music.reset()
        reverb.clear()
        limiter.reset()
        offsetL = OffsetFilter()
        offsetR = OffsetFilter()
    }
}

/// The synthesizer with a thread-safe front: one thread controls it, one thread renders.
/// The live output and the offline checks both go through this same code.
@_spi(Checks) public final class SynthCore {
    let state: UnsafeMutablePointer<SynthState>
    private let memory: AudioMemory
    private var frames: Mailbox<SoundFrame>
    private var settings: Mailbox<MixSettings>
    private let commands: HandoverQueue<SoundCommand>
    private var report: Mailbox<SynthMeters>
    public let sampleRate: Double
    /// One-time sounds lost because too many arrived at once.
    public private(set) var droppedCommands = 0

    public init(sampleRate: Double = 48_000, seed: UInt64 = 1) {
        self.sampleRate = sampleRate
        memory = AudioMemory()
        let frameBox = Mailbox.pair(SoundFrame(), in: memory)
        let settingBox = Mailbox.pair(MixSettings(), in: memory)
        frames = frameBox.writer
        settings = settingBox.writer
        commands = HandoverQueue(filler: SoundCommand.endFlight, in: memory)
        let reportBox = Mailbox.pair(SynthMeters(), in: memory)
        report = reportBox.reader
        state = .allocate(capacity: 1)
        state.initialize(to: SynthState(
            sampleRate: sampleRate, seed: seed, frames: frameBox.reader, settings: settingBox.reader,
            commands: commands, report: reportBox.writer, in: memory
        ))
    }

    /// The renderer must have stopped by now.
    deinit { state.deallocate() }

    // Control side.

    public func post(_ frame: SoundFrame) { frames.post(frame.madeFinite) }
    public func post(_ mixing: MixSettings) { settings.post(mixing) }

    public func play(_ cue: Cue, at place: SoundPlace = .here) {
        guard place.distance.isFinite, place.pan.isFinite, cue.isFinite else { return }
        // Too far away to be heard, and not worth taking a voice from another sound.
        guard Distance.blastLevel(place.distance) > 0 else { return }
        send(.cue(cue, place))
    }

    /// Silences everything that belongs to the flight.
    public func endFlight() {
        post(SoundFrame())
        send(.endFlight)
    }

    public func playMusic(_ piece: MusicPiece, era: Era) { send(.music(score: Int32(Score.index(piece, era: era)))) }
    public func stopMusic() { send(.endMusic) }

    private func send(_ command: SoundCommand) {
        if !commands.push(command) { droppedCommands += 1 }
    }

    // Rendering side.

    public func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        state.pointee.render(left: left, right: right, frames: frames)
    }

    /// Damages the synthesizer's memory on purpose, to check that it recovers.
    public func poison() { state.pointee.poison() }

    /// From the block rendered last. For the controlling thread.
    public var meters: SynthMeters { report.latest().pointee }
}
