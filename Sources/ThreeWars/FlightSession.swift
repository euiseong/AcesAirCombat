import Foundation
import simd
import SkyCore
import SkySound

struct CameraPose {
    var position: Vec3
    var attitude: Quat
    var verticalFieldOfView = 60.0.radians
}

/// One sortie as the player lives it: input, camera, target, effects and the picture.
/// The simulation runs at a fixed rate and is blended between ticks for display.
struct FlightSession {
    private struct Pose {
        var position: Vec3
        var attitude: Quat
    }

    var pilot: PilotInput
    private(set) var sortie: Sortie
    private(set) var isOver = false
    var adviceLine: String? { help.line }
    private(set) var target: CombatantID?
    private(set) var missileIndex = 0
    private var arrow: CombatHUD.Arrow?     // to a target out of the picture, where it stood last
    private(set) var rig = CameraRig()
    private var insideView = CameraRig.Mode.cockpit   // the kind of cockpit used last
    private(set) var map = MapSize.off
    private var navigator: Navigator
    var sound: SoundSystem?

    private let mission: Mission
    private let settings: Settings
    private let sight: LeadSight?
    private var director = SoundDirector()
    private var ears: Listener
    private var before: [Pose] = []
    private var effects = Effects()
    private var gauges: CockpitGauges
    private var calls: [(call: RadioCall, time: Double)] = []
    private var turnHelp = TurnHelp()
    private var pending = 0.0
    private var clock = 0.0                 // s of real time in this sortie
    private var frameTime = 1.0 / 60
    private var shake = 0.0
    private var strain = 0.0                // 0 fresh ... 1 blacked out
    private var sinceLoss = 0.0
    private var askedToLeave = -100.0
    private var launches = false
    private var throwsChute = false
    private var help: LandingHelp
    var scripted: SortiePilot?      // flies sorties that begin on the ground when the computer is to do it
    private var ejects = false

    init(_ mission: Mission, fighter: AircraftSpec, settings: Settings, start: SortieStart = .air, autopilot: Bool = false, seed: UInt64) {
        self.mission = mission
        self.settings = settings
        sortie = Sortie(mission, fighter: fighter, terrain: Countries.terrain(mission.region), skillShift: settings.difficulty.skillShift,
                        playerDamageScale: settings.difficulty == .easy ? 0.45 : 1, stallAssist: settings.difficulty != .hard,
                        isArcade: settings.isArcade, autopilot: autopilot, start: start, seed: seed)
        navigator = Navigator(sortie, mission: mission)
        sight = LeadSight(guns: fighter.guns)
        ears = Listener(position: sortie.player.position, velocity: sortie.player.velocity, attitude: sortie.player.attitude)
        pilot = PilotInput(start: sortie.start)
        help = LandingHelp(start: sortie.start)
        if autopilot, sortie.start != .air { scripted = SortiePilot(sortie) }
        pilot.pullIsUpArrow = settings.pullIsUpArrow
        insideView = settings.realCockpit ? .cockpit : .simple
        rig.mode = insideView
        gauges = CockpitGauges(sortie.player)
        before = Self.poses(sortie.battle)
        target = nearest(within: 60_000)
        if !mission.orders.isEmpty, sortie.hasOpened {
            calls.append((RadioCall(text: mission.goals.isEmpty ? mission.orders : tr("임무 개시", "Begin the mission"), tone: .neutral), 0))
        }
        noteCalls()
    }

    /// For test pictures of the plain sky and panel.
    init(options: LaunchOptions) {
        let theater: Theater = options.region?.theater ?? options.theater ?? (options.era == .korea ? .korea : options.era == .vietnam ? .vietnam : .europe)
        let crafts = Roster.fighters(era: theater.era, side: .unitedStates) + Roster.fighters(era: theater.era, side: .opponent)
        let spec = (crafts.first { $0.spec.id == options.fighter } ?? crafts.first { $0.spec.theater == theater } ?? crafts[0]).spec
        self.init(.trial(for: spec, altitude: options.altitude, heading: options.heading, over: options.region, at: options.place), fighter: spec, settings: Settings(), seed: 1)
        sortie.tilt(pitch: options.pitch.radians, bank: options.bank.radians)
        gauges = CockpitGauges(sortie.player)
        before = Self.poses(sortie.battle)
    }

    private static func poses(_ battle: Battle) -> [Pose] {
        battle.combatants.map { Pose(position: $0.position, attitude: $0.attitude) }
    }

    // MARK: Time

    mutating func advance(realTime: Double) {
        // After a long stall, drop the lost time instead of racing to catch up.
        let elapsed = min(realTime, 0.1)
        clock += elapsed
        frameTime = max(elapsed, 1e-4)
        pilot.pass(realTime: elapsed)
        serveActions()
        say(navigator.keepWatch(sortie, pilot: &pilot))
        pending += elapsed * navigator.pace
        while pending >= Sortie.tick {
            before = Self.poses(sortie.battle)
            pilot.advance(dt: Sortie.tick)
            let command = command()
            sortie.step(player: command)
            gauges.advance(sortie, controls: command.flight, fires: command.firesGuns, target: target, missile: missileIndex, dt: Sortie.tick)
            pending -= Sortie.tick
            let events = sortie.battle.events
            if !events.isEmpty {
                effects.note(events, in: sortie.battle, watcher: sortie.player.position, cockpit: rig.isInside ? sortie.playerID : nil)
                feel(events)
            }
            if let sound { director.collect(sortie.battle, listener: ears, sound: sound) }
            for call in sortie.calls { calls.append((call, clock)) }
        }
        if let sound {
            let seeker = sortie.playerIsFlying ? SoundDirector.seeker(in: sortie.battle, missile: missileIndex, target: target) : .off
            director.update(sortie.battle, listener: ears, seeker: seeker, sound: sound)
        }
        effects.advance(sortie.battle, watcher: sortie.player.position, dt: elapsed * navigator.pace)
        navigator.note(sortie.player.position)
        keepTarget()
        tire(elapsed)
        if settings.difficulty != .hard { say(turnHelp.update(sortie, controls: pilot.controls, dt: elapsed)) }
        if settings.difficulty != .hard { help.update(sortie, controls: pilot.controls, nextFlaps: pilot.nextFlaps, pull: settings.pullIsUpArrow ? "↑" : "↓") }
        if sortie.isComplete { leave() }
        if !sortie.playerIsFlying {
            if rig.isInside { rig.mode = .chase }
            sinceLoss += elapsed
            if sinceLoss > 6 { leave() }
        }
        shake = max(0, shake - elapsed * 3)
    }

    private mutating func command() -> PilotCommand {
        if let command = scripted?.command(for: sortie, dt: Sortie.tick) {
            pilot.controls = command.flight
            return command
        }
        // The lever is locked as long as the aircraft stands on its wheels.
        if sortie.player.flight.undercarriage?.isOnWheels == true { pilot.controls.gearDown = true }
        var command = PilotCommand()
        command.flight = pilot.controls
        command.flight.dragChute = throwsChute
        // A pilot who has blacked out lets go of the stick.
        command.flight.pitch *= 1 - 0.8 * smoothstep(strain, edge0: 0.85, edge1: 1)
        command.flight = navigator.fly(sortie, pilot: command.flight)
        command.firesGuns = pilot.firesGuns
        command.launchesMissile = launches
        command.missileIndex = missileIndex
        command.target = target
        command.ejects = ejects
        launches = false
        throwsChute = false
        ejects = false
        return command
    }

    private mutating func serveActions() {
        for action in pilot.takeActions() {
            switch action {
            case .launch: launches = true
            case .nextMissile: missileIndex = (missileIndex + 1) % max(sortie.player.spec.missiles.count, 1)
            case .nextTarget: target = nextTarget()
            case .nearestTarget: target = nearestToNose() ?? target
            case .attackMyTarget: sortie.order(.attackMyTarget, target: target); noteCalls()
            case .coverMe: sortie.order(.coverMe, target: nil); noteCalls()
            case .cockpit:
                if rig.isInside { insideView = insideView == .cockpit ? .simple : .cockpit }
                rig.mode = insideView
            case .view(let mode): rig.mode = mode
            case .map: map = map.next
            case .autopilot: say(navigator.toggleAutopilot(sortie, pilot: &pilot))
            case .nextWaypoint:
                sortie.chooseNextPoint()
                if !sortie.route.isEmpty { say(RadioCall(text: tr("다음 지점: ", "Next point: ") + sortie.route[sortie.nextPoint].name, tone: .neutral)) }
            case .dragChute: throwsChute = true
            case .changeSpeed: say(navigator.changePace(sortie))
            case .eject: ejects = true
            case .goHome: askToLeave()
            }
        }
    }

    private mutating func say(_ call: RadioCall?) { if let call { calls.append((call, clock)) } }

    private mutating func noteCalls() {
        for call in sortie.calls { calls.append((call, clock)) }
        sortie.clearCalls()
    }

    /// The line that says the mission is decided.
    static func ending(succeeded: Bool) -> String {
        (succeeded ? tr("임무 완수", "Mission done") : tr("임무 실패", "Mission failed")) + tr("   H  비행 마치기", "   H  Finish")
    }

    private mutating func askToLeave() {
        let isDecided = sortie.report.goals.allSatisfy { $0.status != .open }
        if isDecided || clock - askedToLeave < 4 {
            leave()
        } else {
            askedToLeave = clock
            calls.append((RadioCall(text: tr("아직 임무가 끝나지 않았습니다. 포기하려면 H를 한 번 더 누르십시오", "The mission is not over. Press H again to give up"), tone: .bad), clock))
        }
    }

    /// The large word for a flight that is over in the air.
    static func farewell(_ fate: SortieReport.Fate) -> String {
        fate == .bailedOut ? tr("탈출했습니다", "Bailed out") : fate == .crashed ? tr("추락했습니다", "Crashed") : tr("격추되었습니다", "Shot down")
    }

    /// The keys to begin with.
    static func keys(fromAir: Bool, hasMissiles: Bool) -> String {
        let weapons = [tr("스페이스 기총", "Space guns"), hasMissiles ? tr("엔터 미사일", "Enter missile") : nil, tr("T 표적", "T target")]
        let ground = [tr("A D 방향타", "A D rudder"), tr("F 플랩", "F flaps"), tr("G 바퀴", "G wheels"), tr("B 브레이크", "B brakes")]
        let keys = [tr("방향키 조종", "Arrows fly"), tr("W S 출력", "W S power")] + (fromAir ? weapons : ground) + [tr("esc 조작법", "esc controls")]
        return keys.compactMap { $0 }.joined(separator: "    ")
    }

    mutating func look(_ mode: CameraRig.Mode) { rig.mode = mode }
    mutating func end() { leave() }

    private mutating func leave() {
        guard !isOver else { return }
        sortie.finish()
        isOver = true
    }

    // MARK: Targets

    private func enemies() -> [Combatant] {
        sortie.battle.combatants.filter { $0.side != mission.side && $0.status == .flying }
    }

    private func distance(_ craft: Combatant) -> Double { simd_distance(craft.position, sortie.player.position) }

    private func nearest(within reach: Double) -> CombatantID? {
        enemies().filter { distance($0) < reach }.min { distance($0) < distance($1) }?.id
    }

    /// The next one out from the present target, then back to the nearest.
    private func nextTarget() -> CombatantID? {
        let byDistance = enemies().sorted { distance($0) < distance($1) }
        guard let index = byDistance.firstIndex(where: { $0.id == target }) else { return byDistance.first?.id }
        return byDistance[(index + 1) % byDistance.count].id
    }

    private func nearestToNose() -> CombatantID? {
        let nose = sortie.player.attitude.act(BodyAxis.forward)
        func off(_ craft: Combatant) -> Double { -simd_dot(simd_normalize(craft.position - sortie.player.position), nose) }
        return enemies().filter { distance($0) < 20_000 }.min { off($0) < off($1) }?.id
    }

    private mutating func keepTarget() {
        if let target, sortie.battle.combatants[target].status == .flying { return }
        target = nearest(within: 60_000)
    }

    // MARK: What the body feels

    private mutating func feel(_ events: [BattleEvent]) {
        for event in events {
            switch event {
            case .shellHit(target: sortie.playerID, shooter: _, position: _, caliber: let caliber): shake = min(1.5, shake + caliber / 30)
            case .gunFired(shooter: sortie.playerID, mount: _): shake = max(shake, 0.22)
            case .missileExploded(position: let place), .flakBurst(position: let place):
                shake = min(1.5, shake + 40 / max(simd_distance(place, sortie.player.position), 30))
            case .touchedDown(sortie.playerID, let touch): shake = min(1.5, shake + touch.sink / 3)
            case .gearCollapsed(sortie.playerID): shake = 1.5
            default: break
            }
        }
    }

    private mutating func tire(_ dt: Double) {
        let load = sortie.player.flight.readout.loadFactor
        let push = load > 5.5 ? (load - 5.5) / 16 : load < -2 ? (-load - 2) / 8 : -0.30
        strain = (strain + push * dt).clamped(0, 1)
        let readout = sortie.player.flight.readout
        // The wing buffets before it stalls, and says that pulling harder is of no use.
        let buffet = 0.12 * smoothstep(abs(readout.wingUse), edge0: 0.86, edge1: 0.98) * smoothstep(readout.indicatedAirspeed, edge0: 30, edge1: 60)
        shake = max(shake, 0.35 * readout.separation, 0.10 * smoothstep(load, edge0: 5, edge1: 8), buffet, rumble)
    }

    /// The seat shakes on the ground: a little on a runway, more on grass, hard on the belly.
    private var rumble: Double {
        guard let gear = sortie.player.flight.undercarriage, gear.isOnGround, let ground = gear.ground else { return 0 }
        let roughness = gear.isScraping ? 0.7 : ground.surface(at: sortie.player.position) == .runway ? 0.10 : 0.35
        return roughness * smoothstep(simd_length(sortie.player.velocity), edge0: 1, edge1: 40)
    }

    // MARK: Picture

    /// `canvas` is the size of the view in points. `era` overrides the panel style for test pictures.
    mutating func frame(canvas: SIMD2<Float>, era: Era? = nil) -> SceneFrame {
        let battle = sortie.battle
        let blend = (pending / Sortie.tick).clamped(0, 1)
        let poses = battle.combatants.map { craft -> Pose in
            guard craft.id < before.count else { return Pose(position: craft.position, attitude: craft.attitude) }
            return Pose(position: simd_mix(before[craft.id].position, craft.position, Vec3(repeating: blend)),
                        attitude: simd_slerp(before[craft.id].attitude, craft.attitude, blend))
        }
        let me = sortie.player
        let own = poses[me.id]
        let sitsInCockpit = rig.mode == .cockpit && Cockpits.has(me.spec.id)
        let camera = rig.pose(
            position: own.position, attitude: own.attitude, velocity: me.velocity, length: me.spec.length,
            eye: PilotSeat.eye(in: me.spec.id), posture: sitsInCockpit ? Posture.of(me.spec.id) : nil,
            target: target.map { poses[$0].position }, looksBack: pilot.looksBack, zooms: pilot.zooms,
            looksDown: pilot.looksDown, glance: pilot.glance, load: me.flight.readout.loadFactor, shake: shake, clock: clock,
            ground: { battle.terrain.height(x: $0, z: $1) }, footing: me.flight.undercarriage?.footing ?? 0, dt: frameTime
        )
        // A camera that stands still hears aircraft rush by; the others move along with the aircraft.
        ears = Listener(position: camera.position, velocity: rig.mode == .flyby ? .zero : me.velocity, attitude: camera.attitude,
                        exterior: rig.isInside ? 0 : 1)
        var frame = SceneFrame(camera: camera, time: battle.time + pending)
        frame.sun = mission.sunDirection
        frame.darkness = mission.darkness
        frame.terrain = battle.terrain
        frame.rear = rearView(own, head: camera, inCockpit: sitsInCockpit, aspect: Double(canvas.x / canvas.y))
        for craft in battle.combatants where craft.status != .destroyed {
            let state = craft.flight.state
            frame.aircraft.append(AircraftInstance(
                specID: craft.spec.id, position: poses[craft.id].position, attitude: poses[craft.id].attitude,
                power: craft.damage.engine > 0 && state.fuel > 0 ? max(state.power, 0.15) : 0, boost: state.boost * craft.damage.engine,
                gear: state.gear, flaps: state.flaps, isCockpitView: craft.id == me.id && rig.isInside,
                isOnGround: craft.flight.undercarriage?.isOnGround == true
            ))
        }
        // Shells and missiles exist only at whole ticks; carry them back to the moment shown.
        let late = Sortie.tick - pending
        for shell in battle.shells where shell.isTracer && shell.age > 0.02 {
            let head = shell.position - shell.velocity * late
            let color: SIMD3<Float> = battle.combatants.indices.contains(shell.shooter) && battle.combatants[shell.shooter].side == .unitedStates
                ? SIMD3(1.0, 0.45, 0.12) : SIMD3(0.55, 1.0, 0.35)
            frame.tracers.append(Tracer(tail: head - shell.velocity * 0.03, head: head, color: color))
        }
        for missile in battle.missiles {
            let head = missile.position - missile.velocity * late
            let length = missile.spec.id == "sa2" ? 10.0 : 3
            frame.tracers.append(Tracer(tail: head - simd_normalize(missile.velocity) * length, head: head, color: SIMD3(0.85, 0.85, 0.85)))
        }
        frame.puffs = effects.puffs(darkness: mission.darkness)
        if mission.darkness > 0.3 { frame.puffs += RunwayLights.puffs(on: battle.terrain, side: mission.side, seenFrom: camera) }
        if let chute = DragChute(behind: me, position: own.position, attitude: own.attitude, time: frame.time) { frame.chutes = [chute] }
        if sitsInCockpit {
            frame.cockpit = CockpitView(aircraft: me.spec.id, position: own.position, attitude: own.attitude, readings: gauges.readings)
        }
        frame.hud.size = canvas
        let mirrors = rig.isInside && !sitsInCockpit && frame.rear != nil ? MirrorPainter(me.spec, aircraft: own.attitude, view: camera.attitude) : nil
        var arrow = arrow
        paintHUD(on: &frame.hud, camera: camera, own: own, mirrors: mirrors, positions: poses.map(\.position), inCockpit: sitsInCockpit, era: era,
                 arrow: &arrow)
        self.arrow = arrow
        if map != .off { frame.map = Charts.sheet(of: mission.region) }
        return frame
    }

    /// The camera for the mirrors, whenever the pilot can see one. Nowhere else is this decided.
    private func rearView(_ own: Pose, head: CameraPose, inCockpit: Bool, aspect: Double) -> CameraPose? {
        let id = sortie.player.spec.id, turn = own.attitude.inverse * head.attitude
        guard rig.isInside, sortie.playerIsFlying, let camera = inCockpit ? RearCamera.hung(in: id) : RearCamera.fitted(to: id) else { return nil }
        // The simple cockpit finds room for them unless the pilot looks away. In the real one they stay where they are.
        guard inCockpit ? CockpitMirror.hung(in: id).contains(where: {
            $0.isSeen(by: turn, verticalFieldOfView: head.verticalFieldOfView, aspect: aspect)
        }) : simd_dot(turn.act(BodyAxis.forward), BodyAxis.forward) > Self.facingAhead else { return nil }
        // The mirrors of the real cockpit hang in front of a pilot who is bent forward.
        return camera.pose(position: own.position, attitude: own.attitude, eye: PilotSeat.eye(in: id) + (inCockpit ? Posture.of(id).shift : .zero))
    }

    /// Cosine of how far the head may turn before the simple cockpit, which is painted on the glass, no longer fits.
    private static let facingAhead = cos(6.0.radians)

    /// `inCockpit`: the instruments, the sight and the radar are real things there, and the head turns freely.
    private func paintHUD(
        on hud: inout HUDCanvas, camera: CameraPose, own: Pose, mirrors: MirrorPainter?, positions: [Vec3], inCockpit: Bool, era: Era?,
        arrow: inout CombatHUD.Arrow?
    ) {
        let battle = sortie.battle
        let me = sortie.player
        let blackout = Float(0.96 * smoothstep(strain, edge0: 0.35, edge1: 1))
        if blackout > 0 { hud.box(.zero, hud.size, color: SIMD4(0, 0, 0, blackout)) }
        var readings = PanelReadings(me.flight)
        if let era { readings.era = era }
        readings.rounds = me.roundsLeft.isEmpty ? nil : me.roundsLeft.reduce(0, +)
        readings.isEndless = battle.hasArcadeHelp(me.id)
        let combat = CombatHUD(camera: camera, era: readings.era, difficulty: settings.difficulty, isArcade: readings.isEndless)
        var paper: Area?, textsUnderMap = 0
        var drop: Float = 0     // of the lines below the compass, to make room for a mirror
        var glasses: [Outline] = []     // the mirrors right now
        var still: [Outline] = []       // those of the simple cockpit for a head that does not shake
        // What is written on the picture of the real cockpit keeps clear of its mirrors where they hang while the pilot
        // looks ahead, and the small map lies on the wall of the cockpit, clear of them too.
        let hung = inCockpit ? CombatHUD.mirrorsAtRest(of: me.spec.id, in: hud.size).map(\.box) : []
        let chart = openMap(position: positions[me.id], heading: readings.heading,
                            wall: inCockpit && map == .small ? FlightMap.corner(in: hud.size, onWall: true, clear: hung) : nil)
        // The large map is open, not merely asked for: without a next point there is none.
        let isLarge = chart?.size == .large
        // The real cockpit has no compass tape and no radar scope over the picture, so the lines go to the upper right
        // corner, below the figures.
        func line(_ y: Float) -> SIMD2<Float> { inCockpit ? SIMD2(hud.size.x - 20, y - 16 + Figures.corner) : SIMD2(hud.center.x, y + drop) }
        let align: HUDAlignment = inCockpit ? .right : .center
        // The advice for take-off and landing, and the keys to begin with: below the sight if a mirror leaves no room above it.
        // In the real cockpit the advice stands under the heading at the top, clear of a mirror that hangs there, and the
        // keys at the lower edge.
        let figures = Figures(canvas: hud.size, glasses: hung, paper: chart?.area(in: hud.size))
        let title = simd_length(me.velocity) < 5 && [.landed, .forcedDown].contains(sortie.report.fate) ? sortie.report.landingTitle : nil
        // The mission is decided, and the pilot may end the flight.
        let isDecided = !sortie.report.goals.isEmpty && sortie.playerIsFlying && sortie.report.goals.allSatisfy { $0.status != .open }
        let verdict = (Self.ending(succeeded: sortie.report.succeeded), sortie.report.succeeded ? CombatHUD.good : CombatHUD.warning)
        var strips: (foot: Float, isLow: Bool) { MirrorPainter.strips(in: hud.size, drop: drop, clear: still) }
        // Over the simple cockpit the lines in the middle stand below the others there, and clear of the mirrors.
        func middle(_ base: Float, half: Float, size: Float, texts: [Area]) -> SIMD2<Float> {
            let over: MirrorPainter.Over = isDecided ? .verdict : pilot.usesMouse ? .mouse : navigator.status != nil && !isLarge ? .autopilot : .compass
            return MirrorPainter.middle(base: base, half: half, size: size, over: over, drop: drop, in: hud.size, clear: still, texts: texts)
        }
        func verdictPlace() -> SIMD2<Float> {
            MirrorPainter.verdict(at: line(138), half: Typesetter.width(verdict.0, size: 20) / 2, clear: still)
        }
        // The small map over the simple cockpit, where a mirror must not hang.
        let sheet = map == .small && !inCockpit && sortie.route.indices.contains(sortie.nextPoint) ? FlightMap.corner(in: hud.size, onWall: false) : nil
        var damageTop = hud.center.y + 40
        // The advice stands on the large map only where that lies under all of its strip: in a wide window, or with a
        // long way north to south, the map ends left of the middle.
        let sheetFoot: Float? = {
            guard isLarge, let paper = figures.paper else { return nil }
            let strip = Figures.strip(of: paper.origin.y + 26, in: hud.size)
            let lies = strip.origin.x >= paper.origin.x && strip.origin.x + strip.extent.x <= paper.origin.x + paper.extent.x
            return lies ? paper.origin.y + 26 : nil
        }()
        var left: Area?     // the figures at the left edge of the real cockpit
        func advice() -> Notice? {
            guard title == nil, let line = help.line else { return nil }
            let place = sheetFoot.map { SIMD2(hud.center.x, $0) }
                ?? (inCockpit ? figures.advicePlace(beside: left) : SIMD2(hud.center.x, strips.foot + 36))
            return Notice(text: line, place: place, half: Typesetter.width(line, size: Notice.adviceSize) / 2 + 14, isAdvice: true)
        }
        func hint() -> Notice? {
            guard clock < 9, sortie.playerIsFlying, !mission.goals.isEmpty || sortie.start != .air, !isLarge else { return nil }
            let text = Self.keys(fromAir: sortie.start == .air, hasMissiles: !me.spec.missiles.isEmpty)
            return Notice(text: text, place: SIMD2(hud.center.x, inCockpit ? hud.size.y - 24 : strips.foot), half: Typesetter.width(text, size: Notice.keySize) / 2 + 14)
        }
        /// The word that ends the flight on the ground: its foot, and its width to each side.
        func titlePlace(_ title: String) -> (foot: SIMD2<Float>, half: Float) {
            let half = Typesetter.width(title, size: 32) / 2 + 4
            guard !inCockpit else { return (SIMD2(hud.center.x, figures.title), half) }
            return (middle(hud.center.y - 120, half: half, size: 32, texts: [hint()?.area].compactMap { $0 }), half)
        }
        // In the real cockpit the advice stands at the top.
        let callsTop = CombatHUD.callsTop(goals: sortie.report.goals.count, under: inCockpit ? Figures.strip(of: figures.advice, in: hud.size) : nil)

        if sortie.playerIsFlying {
            let showsSight = rig.mode != .target && rig.mode != .flyby && !pilot.looksBack
            // Where the nose points in the picture; only a turned head moves it from the middle.
            let way = own.attitude.act(BodyAxis.forward), facesAhead = simd_dot(way, camera.attitude.act(BodyAxis.forward)) > Self.facingAhead
            let nose = rig.isInside ? combat.screen(camera.position + way * 1_000, on: hud) : hud.center
            var figureFrames: [Area] = []
            // The word for a stall over the simple cockpit makes way for the strips where they stand below the sight.
            var stallFoot = InstrumentPanel.stallFoot
            if !inCockpit {
                if rig.isInside, facesAhead {
                    CockpitFrame(me.spec).draw(load: me.flight.readout.loadFactor, darkness: mission.darkness, on: &hud)
                }
                if let mirrors {
                    let light = SIMD2(Float(1 - 0.75 * mission.darkness), 1) * (1 - blackout)
                    let fixtures = MirrorPainter.fixtures(in: hud.size, goals: sortie.report.goals.count)
                    glasses = mirrors.paint(clear: fixtures, beside: sheet, casing: light.x, glass: light.y, on: &hud).shapes
                    // What is written near them does not follow the head, which gunfire and buffet shake.
                    if let calm = MirrorPainter(me.spec, aircraft: own.attitude, view: own.attitude)?.hang(in: hud.size, clear: fixtures, beside: sheet) {
                        still = calm.shapes
                        drop = max(0, calm.lowest - 74)
                    }
                }
                if strips.isLow, advice() != nil || hint() != nil { stallFoot = 100 }
                InstrumentPanel(era: readings.era).paint(readings, showsSight: showsSight && rig.isInside && facesAhead, stall: stallFoot, on: &hud)
            } else {
                glasses = combat.mirrors(of: me.spec.id, position: own.position, attitude: own.attitude, on: hud)
                // Under the large map the lines at the left stand low, and the list of damage lies on the paper. The line
                // that ends the mission stands with the figures, which know the mirrors.
                let painted = figures.paint(readings, verdict: isDecided ? verdict : nil, on: &hud)
                left = painted.left
                figureFrames = painted.others + [painted.left]
                if !isLarge { damageTop = max(damageTop, painted.left.origin.y + painted.left.extent.y + 22) }
            }
            // The sight grows with the window in the real cockpit, and so does the way to the line above it.
            let below = drop + (pilot.usesMouse ? 142 : navigator.status != nil ? 122 : 98)
            // In the real cockpit the warnings in the middle keep clear of a mirror there and of the advice.
            let isHunted = battle.missiles.contains { $0.target == me.id }
            // On the large map the advice is in nobody's way.
            let notices = [sheetFoot == nil ? advice() : nil, hint()].compactMap { $0 }
            let warnings = figures.warnings(under: notices.first { $0.isAdvice }?.place.y, isHunted: isHunted)
            // What else is written on the picture: the arrow to a target outside it keeps off that too, and off the map.
            var written = figureFrames + notices.map(\.area) + (isLarge ? [] : [figures.paper].compactMap { $0 })
            let stallWord = inCockpit ? Area(hud.center.x - 30, warnings.stall - 22, 60, 30) : Area(hud.center.x - 36, hud.center.y + stallFoot - 24, 72, 32)
            let alarm = inCockpit ? SIMD2(hud.center.x, warnings.alarm)
                : middle(max(hud.center.y - 150, below), half: 135, size: 22, texts: written + (readings.isStalling ? [stallWord] : []))
            if isHunted { written.append(Area(alarm.x - 170, alarm.y - 22, 340, 30)) }
            // The word for a stall comes and goes: its place stays free, so that the arrow does not hop with it.
            if !inCockpit || settings.difficulty != .hard { written.append(stallWord) }
            if let title {
                let (foot, half) = titlePlace(title)
                written.append(Area(foot.x - half, foot.y - 32, 2 * half, 38))
            }
            written += CombatHUD.callAreas(calls, now: clock, below: callsTop)
            if inCockpit {
                if !me.spec.missiles.isEmpty || navigator.status != nil || pilot.usesMouse {
                    written.append(Figures.cornerLines(in: hud.size))
                }
            } else {
                written += MirrorPainter.fixtures(in: hud.size, goals: sortie.report.goals.count)
                if navigator.status != nil, !isLarge { written.append(Area(hud.center.x - 150, line(92).y - 14, 300, 20)) }
                if pilot.usesMouse, !isLarge { written.append(Area(hud.center.x - 45, line(112).y - 13, 90, 18)) }
                if isDecided { written.append(Area(verdictPlace().x - 125, line(138).y - 20, 250, 28)) }
            }
            let brackets = combat.paintAircraft(battle, positions: positions, me: me.id, target: target, clear: glasses, texts: written,
                                                arrow: &arrow, on: &hud)
            if showsSight, let target, let sight {
                combat.paintLead(sight, me: me, position: positions[me.id], target: battle.combatants[target],
                                 targetPosition: positions[target], on: &hud)
            }
            if showsSight, me.spec.missiles.indices.contains(missileIndex) {
                combat.paintMissile(battle.missileShot(by: me.id, index: missileIndex, at: target), load: me.spec.missiles[missileIndex],
                                    left: me.missilesLeft[missileIndex], nose: nose, textTop: inCockpit ? 30 + Figures.corner : hud.size.y - 222,
                                    clear: glasses, on: &hud)
            }
            if !inCockpit { combat.paintScope(battle, positions: positions, me: me.id, target: target, heading: readings.heading, on: &hud) }
            let glass = inCockpit ? nose.map { nose -> Area in
                let half = 0.12 * combat.scale(on: hud)
                return Area(nose.x - 0.75 * half, nose.y - half, 1.5 * half, 2 * half)
            } : nil
            let taken = [brackets, isHunted ? Area(alarm.x - 170, alarm.y - 22, 340, 30) : nil].compactMap { $0 }
            // The large map covers the flag, and what stands on it is in nobody's way.
            paper = paintWay(on: &hud, combat: combat, position: positions[me.id], heading: readings.heading, glass: glass, taken: taken,
                             closed: notices.map(\.area) + glasses.map(\.box) + (inCockpit ? [figures.headingArea] : []),
                             chart: chart, inCockpit: inCockpit)
            textsUnderMap = hud.texts.count
            if inCockpit, readings.isStalling, settings.difficulty != .hard {
                hud.text(tr("실속", "Stall"), at: SIMD2(hud.center.x, warnings.stall), size: 22, color: CombatHUD.warning, align: .center)
            }
            combat.paintThreats(battle, me: me, position: positions[me.id], clock: clock, at: alarm, on: &hud)
            combat.paintDamage(me, top: damageTop, bottom: inCockpit ? hud.size.y - 34 : InstrumentPanel.statusTop(readings, in: hud.size) - 6,
                               on: &hud)
            if pilot.usesMouse {
                // Where the mouse holds the stick.
                if let nose {
                    let stick = nose + SIMD2<Float>(pilot.mouse) * hud.size.y / 3
                    hud.line(nose, stick, width: 1, color: CombatHUD.plain * SIMD4(1, 1, 1, 0.25))
                    hud.circle(stick, radius: 6, width: 1.5, color: CombatHUD.plain * SIMD4(1, 1, 1, 0.8))
                }
                // Over the simple cockpit the advice stands in this place on the large map.
                if inCockpit || !isLarge { hud.text(tr("마우스 조종", "Mouse control"), at: line(112), size: 12, color: CombatHUD.plain, align: align) }
            }
            if let status = navigator.status, !isLarge {
                hud.text(status, at: line(92), size: 13, color: CombatHUD.good * SIMD4(1, 1, 1, 0.85), align: align)
            }
        } else {
            hud.text(Self.farewell(sortie.report.fate), at: SIMD2(hud.center.x, inCockpit ? figures.title : hud.center.y - 120), size: 32, color: CombatHUD.warning, align: .center)
        }
        combat.paintGoals(sortie.report, mission: mission, on: &hud)
        combat.paintCalls(calls, now: clock, below: callsTop, on: &hud)
        if isDecided, !inCockpit { hud.text(verdict.0, at: verdictPlace(), size: 20, color: verdict.1, align: align) }
        if let title {
            hud.text(title, at: titlePlace(title).foot, size: 32, color: sortie.report.fate == .landed ? CombatHUD.good : CombatHUD.warning, align: .center)
        }
        advice()?.paint(on: &hud)
        hint()?.paint(on: &hud)
        // Warnings and radio calls stay readable on the paper.
        if let paper { hud.backTexts(in: paper, after: textsUnderMap) }
    }

    /// The map as it is open now, or nil. `wall` is the place of the small one in the real cockpit.
    private func openMap(position: Vec3, heading: Double, wall: Area?) -> FlightMap? {
        guard map != .off, sortie.route.indices.contains(sortie.nextPoint) else { return nil }
        return FlightMap(size: map, symbols: navigator.symbols, route: sortie.route, next: sortie.nextPoint, side: mission.side,
                         position: position, velocity: sortie.player.velocity, heading: heading, trail: navigator.trail,
                         darkness: mission.darkness, status: navigator.status, place: wall, formation: sortie.formation)
    }

    /// The marks towards the next point, and the map over everything painted so far. Whatever matters more comes after it.
    /// Returns the place of the map if it is open.
    private func paintWay(on hud: inout HUDCanvas, combat: CombatHUD, position: Vec3, heading: Double, glass: Area?, taken: [Area],
                          closed: [Area], chart: FlightMap?, inCockpit: Bool) -> Area? {
        guard let aim = sortie.aim else { return nil }
        if settings.difficulty != .hard {
            let marks = RouteMarks(point: aim, position: position)
            if !inCockpit { marks.paintCompass(heading: heading, on: &hud) }     // the real one has no such tape
            // The field he is standing on needs no flag.
            if marks.point.kind != .takeOff { marks.paintHorizon(combat, glass: glass, taken: taken, closed: closed, on: &hud) }
        }
        guard let chart else { return nil }
        chart.paint(on: &hud)
        return chart.area(in: hud.size)
    }
}

/// A line of words on a dark strip in the middle of the picture.
struct Notice {
    static let adviceSize: Float = 15.5, keySize: Float = 14

    let text: String
    let place: SIMD2<Float>     // of the words, in the middle of their foot
    let half: Float             // width of the strip to each side
    var isAdvice = false

    var area: Area { Area(place.x - half, place.y - (isAdvice ? 21 : 20), 2 * half, isAdvice ? 32 : 30) }

    func paint(on hud: inout HUDCanvas) {
        hud.box(area.origin, area.extent, color: SIMD4(0.01, 0.012, 0.016, 0.55))
        hud.text(text, at: place, size: isAdvice ? Self.adviceSize : Self.keySize, color: isAdvice ? CombatHUD.good : CombatHUD.plain, align: .center)
    }
}
