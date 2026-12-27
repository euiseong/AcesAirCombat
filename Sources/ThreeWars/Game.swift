import Foundation
import simd
import SkyCore
import SkySound

/// The whole game apart from the window: menus, the sortie in progress and the picture of either.
/// The window and the snapshot tool both drive this.
struct Game {
    private(set) var flow: GameFlow
    private(set) var session: FlightSession?
    private let options: LaunchOptions
    private let sound: SoundSystem?
    private var heardPage: GameFlow.Page?
    private var hasFocus = true
    private var clock = 0.0
    private var background: (any TerrainSource)?    // the country behind the menus
    private(set) var wantsToQuit = false
    private var sorties: UInt64 = 0
    /// True from take-off until the ground below has been built: time stands still and the picture says so.
    private(set) var isLoading = false

    init(options: LaunchOptions, logbook: Logbook, sound: SoundSystem? = nil) {
        self.options = options
        self.sound = sound
        Language.current = options.language ?? logbook.settings.language ?? .ofSystem
        flow = GameFlow(logbook: logbook, keepsRecords: options.snapshotPath == nil && !options.autopilot)
        if let page = options.page.flatMap(GameFlow.Page.init(rawValue:)) {
            flow.jump(to: page, mission: options.mission, fighter: options.fighter, start: options.start)
        } else if options.mission != nil {
            flow.jump(to: .flight, mission: options.mission, fighter: options.fighter, start: options.start)
        }
        serveRequests()
    }

    var isFlying: Bool { flow.page == .flight }

    // MARK: Input

    mutating func press(_ code: UInt16) {
        guard let key = Key(rawValue: code) else { return }
        if isFlying {
            if key == .escape { pause() } else { session?.pilot.press(code) }
        } else {
            flow.press(key)
            serveRequests()
        }
    }

    mutating func release(_ code: UInt16) { session?.pilot.release(code) }

    mutating func point(at place: SIMD2<Float>) { if !isFlying { flow.point(at: place) } }

    /// The mouse in flight: where it is, 1 at a third of the view's height, and its button.
    mutating func steer(_ offset: SIMD2<Double>) { if isFlying { session?.pilot.steer(offset) } }
    mutating func trigger(_ isDown: Bool) { session?.pilot.trigger(isDown) }
    mutating func look(_ isDown: Bool) { session?.pilot.look(isDown) }

    mutating func click(at place: SIMD2<Float>) {
        guard !isFlying else { return }
        flow.click(at: place)
        serveRequests()
    }

    /// Called when the window loses focus. A game left alone must not fly into the ground.
    mutating func loseFocus() {
        hasFocus = false
        if isFlying { pause() }
    }

    mutating func gainFocus() { hasFocus = true }

    private mutating func pause() {
        session?.pilot.releaseAll()
        flow.pause()
    }

    private mutating func serveRequests() {
        for request in flow.takeRequests() {
            switch request {
            case .fly(let mission, fighter: let id, start: let start):
                guard let fighter = Roster.aircraft(id)?.spec else { continue }
                sorties += 1
                let seed = options.seed &+ sorties &* 104_729
                // Another sky every time, except in a test picture.
                let weather = Weather(for: mission, amount: options.clouds, seed: options.snapshotPath == nil ? .random(in: 0 ... .max) : seed)
                var started = FlightSession(mission, fighter: fighter, settings: flow.logbook.settings, start: start, autopilot: options.autopilot,
                                            weather: weather, seed: seed)
                started.sound = sound
                started.scripted?.landsOnBelly = options.landsOnBelly
                session = started
                isLoading = true
                if let view = options.view.flatMap(CameraRig.Mode.init(rawValue:)) { session?.look(view) }
            case .resume:
                break
            case .endFlight:
                session?.end()
                endFlight()
            case .quit:
                wantsToQuit = true
            }
        }
    }

    // MARK: Time and picture

    mutating func advance(realTime: Double) {
        clock += realTime
        tendSound()
        guard isFlying, !isLoading else { return }
        session?.advance(realTime: realTime)
        if session?.isOver == true { endFlight() }
    }

    private mutating func tendSound() {
        guard let sound else { return }
        let settings = flow.logbook.settings
        sound.effectsVolume = settings.effectsVolume
        sound.musicVolume = settings.musicVolume
        sound.cockpitTones = settings.radarSound == .all ? .all : settings.radarSound == .alarmOnly ? .alarmOnly : .none
        // The menu opened in flight belongs to the flight, which waits in silence.
        let isWaiting = session != nil && !isFlying
        if isWaiting || !hasFocus {
            if !sound.isPaused { sound.pause(music: true) }
        } else if sound.isPaused {
            sound.resume()
        }
        for cue in flow.takeCues() {
            switch cue {
            case .move: sound.play(.menuMove)
            case .choose: sound.play(.menuSelect)
            case .back: sound.play(.menuBack)
            }
        }
        guard flow.page != heardPage, !isWaiting else { return }
        heardPage = flow.page
        let era = flow.region.theater.era
        switch flow.page {
        case .flight:
            sound.stopMusic()
        case .result:
            sound.endFlight()
            let hadGoals = flow.report?.goals.isEmpty == false
            sound.playMusic(!hadGoals ? .menu : flow.report?.succeeded == true ? .success : .failure, era: era)
        case .briefing:
            sound.playMusic(.briefing, era: era)
        default:
            sound.endFlight()
            sound.playMusic(.menu, era: era)
        }
    }

    private mutating func endFlight() {
        guard let session else { return }
        flow.finish(session.sortie.report)
        self.session = nil
    }

    mutating func finishedLoading() { isLoading = false }

    /// The flight as it will first appear, whose ground is to be built while `isLoading`.
    mutating func flightFrame(canvas: SIMD2<Float>) -> SceneFrame? {
        let era = options.era
        return session?.frame(canvas: canvas, era: era)
    }

    /// Shown while the ground is being built.
    mutating func loadingFrame(canvas: SIMD2<Float>) -> SceneFrame {
        var frame = backdrop()
        frame.hud.size = canvas
        frame.hud.box(.zero, canvas, color: SIMD4(0.01, 0.012, 0.015, 0.9))
        frame.hud.text(tr("출격 준비 중", "Getting ready"), at: canvas / 2, size: 26, color: SIMD4(0.94, 0.92, 0.84, 1), align: .center)
        return frame
    }

    mutating func frame(canvas: SIMD2<Float>) -> SceneFrame {
        var frame: SceneFrame
        if session != nil, isFlying || flow.page == .paused {
            frame = session!.frame(canvas: canvas, era: options.era)
            if isFlying { return frame }
            frame.hud = HUDCanvas()
        } else {
            frame = backdrop()
            if let spec = flow.shownFighter { present(spec, aspect: Double(canvas.x / canvas.y), in: &frame) }
        }
        frame.hud = flow.paint(size: canvas)
        if flow.page == .briefing, let mission = flow.mission { frame.map = Charts.sheet(of: mission.region) }
        return frame
    }

    /// Hangs the aircraft being chosen in the upper right of the picture, turning slowly.
    private func present(_ spec: AircraftSpec, aspect: Double, in frame: inout SceneFrame) {
        let distance = 1.75 * max(spec.aero.span, spec.length)
        let edge = tan(frame.camera.verticalFieldOfView / 2) * distance
        let place = frame.camera.position + frame.camera.attitude.act(Vec3(0.40 * edge * aspect, 0.40 * edge, -distance))
        let turn = Quat(angle: 0.35 * clock + 2.6, axis: Vec3(0, 1, 0)) * Quat(angle: 0.22, axis: BodyAxis.right) * Quat(angle: 0.18, axis: Vec3(0, 0, 1))
        frame.aircraft = [AircraftInstance(specID: spec.id, position: place, attitude: frame.camera.attitude * turn, power: 0.9)]
    }

    /// A slow turn high over the chosen country, behind the menus.
    private mutating func backdrop() -> SceneFrame {
        let heading = clock * 0.012 + 0.6
        let look = Quat(angle: -heading, axis: Vec3(0, 1, 0)) * Quat(angle: -0.06, axis: BodyAxis.right)
        var place = Vec3(6_000 * sin(heading * 0.7), 1_900, 6_000 * cos(heading * 0.7))
        // The last one stays until the next has been read.
        let terrain = Countries.terrainIfReady(flow.region) ?? background ?? Countries.terrain(flow.region)
        background = terrain
        place.y = max(place.y, terrain.height(x: place.x, z: place.z) + 450)
        var frame = SceneFrame(camera: CameraPose(position: place, attitude: look), time: clock)
        frame.terrain = terrain
        return frame
    }
}
