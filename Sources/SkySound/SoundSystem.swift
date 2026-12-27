import AVFoundation
import CoreAudio
import SkyCore

/// Where the sound goes. The app uses `.hardware`; the others are for checks.
public enum SoundOutput: Sendable {
    case hardware
    /// Runs the real audio engine, but on demand and into memory.
    case offline
    /// Behaves like a Mac without any audio device.
    case missing
}

/// Which tones of the missile seeker and the radar warning receiver the pilot listens to.
public enum CockpitTones: Sendable {
    case all
    /// Only the alarm for a missile that comes.
    case alarmOnly
    case none
}

/// All sound of the game. Create one and keep it. Use it from one thread, normally the main thread.
///
/// Without an audio device every call still works and nothing is heard. When a device
/// appears, or the user switches to another one, playback goes on by itself.
public final class SoundSystem {
    private let core: SynthCore
    private let output: SoundOutput
    private var mixing = MixSettings()

    private var engine: AVAudioEngine?
    private var node: AVAudioSourceNode?
    private var engineObserver: NSObjectProtocol?
    private var deviceObserver: NSObjectProtocol?
    private var isWanted = false            // between start and stop, with or without a device
    private var generation = 0              // makes a delayed stop harmless after a new start
    private var restartPending = false
    /// The latest music asked for while no engine was running to play it.
    private var missedMusic: ((SynthCore) -> Void)?
    private var startsToFail = 0            // for checks

    /// True while the audio engine is running.
    public var isRunning: Bool { engine?.isRunning ?? false }

    public init(output: SoundOutput = .hardware, sampleRate: Double = 48_000, seed: UInt64 = 1) {
        self.output = output
        core = SynthCore(sampleRate: sampleRate, seed: seed)
    }

    deinit {
        if let deviceObserver { NotificationCenter.default.removeObserver(deviceObserver) }
        // Rendering has to end before the synthesizer's memory goes away.
        tearDown()
    }

    // MARK: - Running

    /// Fades in. Returns false when there is no audio device; the game can simply carry on.
    @discardableResult
    public func start() -> Bool {
        generation += 1
        isWanted = true
        mixing.isOpen = true
        core.post(mixing)
        observeDevices()
        if !isRunning { build() }
        return isRunning
    }

    /// Fades out in 20 ms, then releases the audio device. Safe to call at any time.
    public func stop() {
        guard isWanted else { return }
        isWanted = false
        mixing.isOpen = false
        core.post(mixing)
        generation += 1
        let stopped = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.generation == stopped else { return }
            self.tearDown()
        }
    }

    /// Fades the flight out and freezes it. Menu sounds still work; music goes on unless told otherwise.
    public func pause(music: Bool = false) {
        mixing.gamePaused = true
        mixing.musicPaused = music
        core.post(mixing)
    }

    public func resume() {
        mixing.gamePaused = false
        mixing.musicPaused = false
        core.post(mixing)
    }

    public var isPaused: Bool { mixing.gamePaused }

    // MARK: - Volume

    public var isMuted: Bool {
        get { mixing.isMuted }
        set { mixing.isMuted = newValue; core.post(mixing) }
    }

    /// Slider positions, 0...1. Half way sounds roughly half as loud.
    public var masterVolume: Double {
        get { Double(mixing.master) }
        set { mixing.master = Self.slider(newValue); core.post(mixing) }
    }

    public var effectsVolume: Double {
        get { Double(mixing.effects) }
        set { mixing.effects = Self.slider(newValue); core.post(mixing) }
    }

    public var musicVolume: Double {
        get { Double(mixing.music) }
        set { mixing.music = Self.slider(newValue); core.post(mixing) }
    }

    private static func slider(_ value: Double) -> Float { value.isFinite ? Float(value.clamped(0, 1)) : 0 }

    // MARK: - Sounds

    /// May change at any time, also in flight.
    public var cockpitTones = CockpitTones.all

    /// Describes everything that sounds continuously. Call it once per picture frame during a flight.
    public func update(_ frame: SoundFrame) { core.post(frame.hearing(cockpitTones)) }

    /// Plays a sound once.
    public func play(_ cue: Cue, at place: SoundPlace = .here) {
        // Without a device nothing takes sounds out of the queue. They would all go off when one appears.
        guard isRunning else { return }
        core.play(cue, at: place)
    }

    /// Silences the flight when a mission is over, also one given up while paused. Music and menu sounds are not affected.
    public func endFlight() { core.endFlight() }

    /// Crosses over to a piece. Themes repeat until something else is asked for; stings play once.
    public func playMusic(_ piece: MusicPiece, era: Era) { changeMusic { $0.playMusic(piece, era: era) } }

    /// Lets the music fade away.
    public func stopMusic() { changeMusic { $0.stopMusic() } }

    private func changeMusic(_ change: @escaping (SynthCore) -> Void) {
        if isRunning { change(core) } else { missedMusic = change }
    }

    // MARK: - Audio engine

    private static let defaultOutput = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
    )

    /// AVAudioEngine throws an Objective-C exception, which Swift cannot catch, when it is
    /// started without a device. So ask the system first.
    private static var hasOutputDevice: Bool {
        var address = defaultOutput
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown
    }

    private func build() {
        tearDown()
        if startsToFail > 0 {
            startsToFail -= 1
            return
        }
        switch output {
        case .missing: return
        case .hardware: guard Self.hasOutputDevice else { return }
        case .offline: break
        }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: core.sampleRate, channels: 2) else { return }
        let engine = AVAudioEngine()
        if output == .offline {
            do { try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096) } catch { return }
        } else {
            let hardware = engine.outputNode.outputFormat(forBus: 0)
            guard hardware.sampleRate > 0, hardware.channelCount > 0 else { return }
        }
        // The synthesizer keeps its own rate; the engine's mixer converts to whatever the device wants.
        let node = Self.makeNode(rendering: RenderTarget(state: core.state), format: format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            engine.detach(node)
            return
        }
        self.engine = engine
        self.node = node
        engineObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in self?.outputChanged() }
        missedMusic?(core)
        missedMusic = nil
    }

    private func tearDown() {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        engineObserver = nil
        engine?.stop()
        if let node { engine?.detach(node) }
        node = nil
        engine = nil
    }

    /// Headphones pulled out, another device chosen, or a new sample rate: the engine has stopped
    /// itself and has to be built again. Several such messages usually arrive together.
    private func outputChanged(attempt: Int = 1) {
        guard isWanted, !restartPending else { return }
        restartPending = true
        // Not right here: an engine must not be released from inside its own notification.
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 1 ? 0.15 : 0.5)) { [weak self] in
            guard let self else { return }
            self.restartPending = false
            guard self.isWanted else { return }
            self.build()
            // A device that has just appeared is not always ready, and nothing announces when it is.
            if !self.isRunning && attempt < 6 { self.outputChanged(attempt: attempt + 1) }
        }
    }

    private static let deviceChanged = Notification.Name("SkySound.deviceChanged")

    /// One listener for the whole process, for good. A listener for each instance could never be removed:
    /// Swift wraps the closure in a new block on every call, and the system does not recognize the second one.
    private static let watchDevices: Void = {
        var address = defaultOutput
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { _, _ in
            NotificationCenter.default.post(name: deviceChanged, object: nil)
        }
    }()

    /// Hears about a device that appears after the game started without one.
    private func observeDevices() {
        guard output == .hardware, deviceObserver == nil else { return }
        _ = Self.watchDevices
        deviceObserver = NotificationCenter.default.addObserver(forName: Self.deviceChanged, object: nil, queue: .main) { [weak self] _ in
            self?.outputChanged()
        }
    }

    /// The bare pointer that the audio thread works on, so that rendering counts no references. (Swift's wrapper
    /// around the closure still retains and releases it once per call: two atomic steps that never wait or free.)
    private struct RenderTarget: @unchecked Sendable {
        let state: UnsafeMutablePointer<SynthState>
    }

    /// Kept apart from the class, so that the closure cannot capture anything but the pointer.
    private static func makeNode(rendering target: RenderTarget, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frameCount, buffers -> OSStatus in
            guard buffers.pointee.mNumberBuffers == 2 else { return kAudio_ParamError }
            // Plain pointers instead of UnsafeMutableAudioBufferListPointer, which looks up type
            // information at run time and could take a lock the first time.
            return withUnsafeMutablePointer(to: &UnsafeMutablePointer(mutating: buffers).pointee.mBuffers) { channels in
                guard let left = channels[0].mData, let right = channels[1].mData else { return kAudio_ParamError }
                target.state.pointee.render(
                    left: left.assumingMemoryBound(to: Float.self), right: right.assumingMemoryBound(to: Float.self), frames: Int(frameCount)
                )
                return noErr
            }
        }
    }

    // MARK: - For checks

    /// Only with `.offline` output: renders the next frames through the real audio engine. Left and right alternate.
    public func renderOffline(frames: Int) -> [Float] {
        guard output == .offline, let engine, engine.isRunning,
              let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4_096) else { return [] }
        var samples: [Float] = []
        samples.reserveCapacity(frames * 2)
        while samples.count < frames * 2 {
            let count = AVAudioFrameCount(min(4_096, frames - samples.count / 2))
            guard (try? engine.renderOffline(count, to: buffer)) == .success, let channels = buffer.floatChannelData else { return samples }
            for i in 0..<Int(buffer.frameLength) {
                samples.append(channels[0][i])
                samples.append(channels[1][i])
            }
        }
        return samples
    }

    /// Acts as if the audio device had just changed, and as if the new one could not be opened the first few times.
    public func simulateDeviceChange(failedStarts: Int = 0) {
        guard let engine else { return }
        startsToFail = failedStarts
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: engine)
    }

    public var meters: SynthMeters { core.meters }
}
