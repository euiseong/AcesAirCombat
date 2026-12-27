import Foundation
import simd
import SkyCore

/// Ears in the world: the pilot's head or an outside camera.
public struct Listener: Sendable {
    public var position: Vec3
    /// Your own aircraft's for a camera that moves along with it, zero for one that stands still and lets it fly past.
    public var velocity: Vec3
    /// Same convention as an aircraft: -z ahead, x to the right.
    public var attitude: Quat
    /// 0 in the cockpit ... 1 outside.
    public var exterior: Double

    public init(position: Vec3, velocity: Vec3, attitude: Quat, exterior: Double = 0) {
        self.position = position
        self.velocity = velocity
        self.attitude = attitude
        self.exterior = exterior
    }

    /// Distance and direction of something, for a one-time sound.
    public func place(of point: Vec3) -> SoundPlace {
        let offset = point - position
        let distance = simd_length(offset)
        guard distance > 1 else { return .here }
        let ears = attitude.inverse.act(offset / distance)
        return SoundPlace(distance: Float(distance), pan: Float(ears.x))
    }

    /// Heard pitch over true pitch for a source flying past.
    public func doppler(of point: Vec3, velocity source: Vec3, speedOfSound: Double) -> Double {
        let offset = point - position
        let distance = simd_length(offset)
        guard distance > 1 else { return 1 }
        let away = offset / distance
        // Moving toward the source raises the pitch; a source moving away lowers it.
        let hearing = speedOfSound + simd_dot(velocity, away)
        let emitting = speedOfSound + simd_dot(source, away)
        // Near the speed of sound the formula runs off to infinity.
        return (hearing / max(emitting, speedOfSound * 0.2)).clamped(0.5, 2)
    }
}

/// Turns a running `Battle` into sound: watches what everyone does and what happens.
///
/// Call `collect` after every simulation step and `update` once per picture:
///
///     battle.step(player: command, dt: dt)
///     director.collect(battle, listener: listener, sound: sound)
///     ...
///     director.update(battle, listener: listener, seeker: .searching, sound: sound)
public struct SoundDirector {
    /// A gun counts as firing for a moment after each round.
    private struct Trigger {
        var gun: GunSound
        var until: Double
    }

    private var tones: [CombatantID: EngineTone] = [:]
    private var triggers: [CombatantID: [Int: Trigger]] = [:]
    private var slots = Four<Int32>(repeating: -1)
    private var gear: Double?
    private var flaps: Double?
    private var gearRest = 0.0           // s without movement
    private var flapsRest = 0.0
    private var gearMoving = false
    private var flapsMoving = false
    private var lastTime: Double?
    private var lastCollect: Double?
    /// Clunks of gear and flaps that came to rest in the latest `frame`.
    public private(set) var stops: [Cue] = []

    /// Others are heard within this distance, in meters.
    private let hearing = 3_000.0

    public init() {}

    // MARK: - Events

    /// Plays what happened during the latest simulation step.
    public mutating func collect(_ battle: Battle, listener: Listener, sound: SoundSystem) {
        for event in battle.events {
            for (cue, place) in cues(for: event, in: battle, listener: listener) { sound.play(cue, at: place) }
        }
        noteTurrets(in: battle)
    }

    /// Bomber gunners report no events, but their shells can be seen leaving.
    public mutating func noteTurrets(in battle: Battle) {
        let step = lastCollect.map { battle.time - $0 } ?? 0
        lastCollect = battle.time
        // New shells are at the end of the list, and no older than the latest step.
        for shell in battle.shells.reversed() {
            guard shell.age <= step + 1e-6 else { break }
            guard battle.combatants.indices.contains(shell.shooter) else { continue }
            let turrets = battle.combatants[shell.shooter].spec.turrets
            guard let index = turrets.firstIndex(where: { $0.gun.caliber == shell.caliber }) else { continue }
            noteGunfire(by: shell.shooter, mount: Self.firstTurret + index, gun: GunSound(turrets[index].gun), time: battle.time)
        }
    }

    /// Turrets are numbered after all fixed guns.
    private static let firstTurret = 100

    /// The one-time sounds of an event. Also remembers who is firing.
    public mutating func cues(for event: BattleEvent, in battle: Battle, listener: Listener) -> [(Cue, SoundPlace)] {
        func isPlayer(_ id: CombatantID?) -> Bool { id != nil && id == battle.player }
        func combatant(_ id: CombatantID) -> Combatant? { battle.combatants.indices.contains(id) ? battle.combatants[id] : nil }
        /// In or on your own aircraft, unless it flies past the camera.
        func aboard() -> SoundPlace {
            guard let me = battle.player.flatMap(combatant), Self.fliesPast(listener, me) else { return .here }
            return listener.place(of: me.position)
        }

        switch event {
        case .gunFired(let shooter, let mount):
            if let spec = combatant(shooter)?.spec, spec.guns.indices.contains(mount) {
                noteGunfire(by: shooter, mount: mount, gun: GunSound(spec.guns[mount]), time: battle.time)
            }
            return []
        case .shellHit(let target, _, _, let caliber):
            return isPlayer(target) ? [(.hit(caliber: Float(caliber)), aboard())] : []
        case .shellHitGround:
            return []
        case .missileLaunched(let shooter, _):
            if isPlayer(shooter) { return [(.missileLaunch, aboard())] }
            // The missile itself also tells where a launcher on the ground is.
            let origin = combatant(shooter)?.position ?? battle.missiles.last { $0.shooter == shooter }?.position
            return origin.map { [(.missileLaunch, listener.place(of: $0))] } ?? []
        case .flakBurst(let position):
            return [(.flakBurst, listener.place(of: position))]
        case .missileExploded(let position):
            return [(.explosion(size: 0.35), listener.place(of: position))]
        case .crewEjected(let id):
            if isPlayer(id) { return [(.ejection, aboard())] }
            return []
        case .destroyed(let id, _):
            // Every crash is reported twice, first as an impact. One blast is enough.
            let hasCrashed = battle.events.contains { if case .groundImpact(id, _) = $0 { true } else { false } }
            if hasCrashed { return [] }
            return combatant(id).map { [(.explosion(size: 1), listener.place(of: $0.position))] } ?? []
        case .groundImpact(_, let position):
            return [(.explosion(size: 1.3), listener.place(of: position))]
        case .touchedDown(let id, let touch):
            guard isPlayer(id) else { return [] }
            return [(.touchdown(force: Float((touch.sink / 1.2).clamped(0.4, 3)), chirps: touch.onWheels && touch.surface == .runway), aboard())]
        case .gearCollapsed(let id):
            return isPlayer(id) ? [(.touchdown(force: 3, chirps: false), aboard()), (.hit(caliber: 37), aboard())] : []
        case .dragChute(let id, let isOpen):
            return isPlayer(id) && isOpen ? [(.chuteOpens, aboard())] : []
        @unknown default:
            return []     // a kind of event that has no sound yet
        }
    }

    /// A camera that does not move along hears your own aircraft like any other: from its place, fading with
    /// distance and shifted in pitch. Distance would be a poor test, because the listener may be a picture old.
    private static func fliesPast(_ listener: Listener, _ me: Combatant) -> Bool {
        simd_distance(me.velocity, listener.velocity) > 40
    }

    /// Keeps a gun firing until its next round is nearly due. The synthesizer never repeats a barrel
    /// faster than its rate of fire, so slow cannon follow the events round by round.
    public mutating func noteGunfire(by shooter: CombatantID, mount: Int, gun: GunSound, time: Double) {
        let interval = 60 / Double(max(gun.roundsPerMinute, 1))
        var firing = gun
        firing.isFiring = true
        triggers[shooter, default: [:]][mount] = Trigger(gun: firing, until: time + max(0.05, interval * 0.9))
    }

    // MARK: - Continuous sounds

    /// Passes the state of the battle on to the synthesizer. See `frame` for the parameters.
    public mutating func update(
        _ battle: Battle, listener: Listener, seeker: SeekerState = .off, radarWarning: RadarWarningState? = nil, sound: SoundSystem
    ) {
        sound.update(frame(battle, listener: listener, seeker: seeker, radarWarning: radarWarning))
        for cue in stops { sound.play(cue) }
    }

    /// Everything that sounds right now.
    /// - Parameters:
    ///   - seeker: state of the selected infrared missile, `.off` when none is selected
    ///   - radarWarning: nil lets the director raise the launch alarm for radar-guided missiles by itself
    public mutating func frame(
        _ battle: Battle, listener: Listener, seeker: SeekerState = .off, radarWarning: RadarWarningState? = nil
    ) -> SoundFrame {
        let dt = lastTime.map { max(0, battle.time - $0) } ?? 0
        lastTime = battle.time
        stops.removeAll(keepingCapacity: true)

        var frame = SoundFrame()
        let me = battle.player.flatMap { battle.combatants.indices.contains($0) ? battle.combatants[$0] : nil }
        // Once its crew is out, or for a camera that stands still, your aircraft is one among the others.
        let isAboard = me.map { $0.status == .flying && !Self.fliesPast(listener, $0) } ?? false
        if let me, me.status == .flying {
            own(me, time: battle.time, dt: dt, into: &frame)
            if !isAboard {
                frame = SoundFrame()
                stops.removeAll(keepingCapacity: true)
            }
            frame.seeker = seeker
            frame.radarWarning = radarWarning ?? (isUnderRadarMissile(me.id, battle) ? .launch : .silent)
        } else {
            gear = nil
            flaps = nil
        }
        frame.exterior = Float(listener.exterior.clamped(0, 1))
        nearby(battle, listener: listener, includingPlayer: !isAboard, into: &frame)
        return frame
    }

    private mutating func tone(of combatant: Combatant) -> EngineTone {
        if let known = tones[combatant.id] { return known }
        let tone = EngineTone.suggested(for: combatant.spec)
        tones[combatant.id] = tone
        return tone
    }

    private mutating func engine(of combatant: Combatant) -> EngineSound {
        let state = combatant.flight.state
        var sound = EngineSound(tone: tone(of: combatant), power: Float(state.power), boost: Float(state.boost),
                                roughness: Float((1 - combatant.damage.engine).clamped(0, 1)))
        sound.isRunning = combatant.status != .destroyed && state.fuel > 0 && combatant.damage.engine > 0
        return sound
    }

    private mutating func own(_ me: Combatant, time: Double, dt: Double, into frame: inout SoundFrame) {
        let state = me.flight.state
        let readout = me.flight.readout
        frame.engine = engine(of: me)
        frame.airspeed = Float(readout.indicatedAirspeed)
        frame.labor = Float(max((abs(readout.loadFactor) - 1.3) / 5, 0.7 * smoothstep(abs(readout.wingUse), edge0: 0.4, edge1: 0.95)).clamped(0, 1))
        frame.turbulence = Float((0.5 * state.gear + 0.35 * state.flaps + 0.6 * state.airbrake).clamped(0, 1))
        frame.buffet = Float(Self.buffet(spec: me.spec, state: state, readout: readout))
        let worst = min(me.damage.structure, me.damage.controls, me.damage.leftWing, me.damage.rightWing)
        frame.damage = Float((1 - worst).clamped(0, 1))
        for (mount, trigger) in triggers[me.id] ?? [:] where mount < slotCount && mount >= 0 {
            frame.guns[mount] = trigger.gun
            frame.guns[mount].isFiring = time < trigger.until
        }
        // Motors run while the parts move, and for a moment longer so that they do not stutter.
        let gearWasMoving = gearMoving, flapsWereMoving = flapsMoving
        Self.follow(state.gear, last: &gear, rest: &gearRest, moving: &gearMoving, dt: dt)
        Self.follow(state.flaps, last: &flaps, rest: &flapsRest, moving: &flapsMoving, dt: dt)
        if gearWasMoving && !gearMoving { stops.append(.gearLocked) }
        if flapsWereMoving && !flapsMoving { stops.append(.flapsStopped) }
        frame.gearMoving = gearMoving
        frame.flapsMoving = flapsMoving
        Self.ground(me, into: &frame)
    }

    /// Wheels or metal on the ground.
    private static func ground(_ me: Combatant, into frame: inout SoundFrame) {
        guard let gear = me.flight.undercarriage, gear.isOnGround, let ground = gear.ground else { return }
        let speed = Float(simd_length(me.velocity))
        guard speed > 0.3 else { return }
        if gear.isScraping { frame.scraping = speed } else { frame.rolling = speed }
        frame.roughness = ground.surface(at: me.position) == .runway ? 0 : ground.field != nil ? 0.6 : 1
    }

    private static func follow(_ value: Double, last: inout Double?, rest: inout Double, moving: inout Bool, dt: Double) {
        if let last, abs(value - last) > 1e-6 {
            rest = 0
            moving = true
        } else {
            rest += dt
            if rest > 0.04 { moving = false }
        }
        last = value
    }

    /// The wing starts to shake a little before it stalls.
    static func buffet(spec: AircraftSpec, state: FlightState, readout: FlightReadout) -> Double {
        let aero = spec.aero
        let limit = (aero.maxLift * aero.maxLiftByMach(readout.mach) + state.flaps * aero.flapLift) / aero.liftSlope
        guard limit > 0, readout.indicatedAirspeed > 15 else { return 0 }
        let warning = 0.45 * smoothstep(abs(readout.alpha) / limit, edge0: 0.86, edge1: 1.0)
        return min(1, warning + 0.55 * min(1, readout.separation * 4))
    }

    /// A receiver only hears radar, so a heat seeker comes without any warning.
    private func isUnderRadarMissile(_ id: CombatantID, _ battle: Battle) -> Bool {
        battle.missiles.contains { missile in
            guard missile.target == id else { return false }
            if case .infrared = missile.spec.guidance { return false }
            return true
        }
    }

    /// What the seeker of the player's selected missile should sound like, for `update` and `frame`.
    public static func seeker(in battle: Battle, missile index: Int, target: CombatantID?) -> SeekerState {
        guard let player = battle.player, battle.combatants.indices.contains(player) else { return .off }
        let me = battle.combatants[player]
        guard me.status == .flying, me.spec.missiles.indices.contains(index), me.missilesLeft[index] > 0,
              case .infrared = me.spec.missiles[index].missile.guidance else { return .off }
        guard let target, battle.combatants.indices.contains(target) else { return .searching }
        let shot = battle.missileShot(by: player, index: index, at: target)
        switch shot.refusal {
        case nil, .tooClose?: return .locked      // it sees the target, whether or not the shot is wise
        case .tooFar?: return shot.range < 2 * shot.maxRange ? .locked : .searching
        default: return .searching
        }
    }

    /// Gives the nearest aircraft a voice each. An aircraft keeps its voice as long as it is among them.
    private mutating func nearby(_ battle: Battle, listener: Listener, includingPlayer: Bool, into frame: inout SoundFrame) {
        let close = battle.combatants
            .filter { ($0.id != battle.player || includingPlayer) && $0.status != .destroyed }
            .map { (combatant: $0, distance: simd_length($0.position - listener.position)) }
            .filter { $0.distance < hearing }
            .sorted { $0.distance < $1.distance }
            .prefix(slotCount)
        for slot in 0..<slotCount where !close.contains(where: { Int32($0.combatant.id) == slots[slot] }) { slots[slot] = -1 }

        let speedOfSound = Atmosphere.at(altitude: listener.position.y).speedOfSound
        for (other, distance) in close {
            let id = Int32(other.id)
            let isKnown = (0..<slotCount).contains { slots[$0] == id }
            if !isKnown, let free = (0..<slotCount).first(where: { slots[$0] == -1 }) { slots[free] = id }
            guard let slot = (0..<slotCount).first(where: { slots[$0] == id }) else { continue }

            var voice = NearbyAircraft()
            voice.id = id
            voice.engine = engine(of: other)
            voice.distance = Float(distance)
            voice.pan = listener.place(of: other.position).pan
            voice.doppler = Float(listener.doppler(of: other.position, velocity: other.velocity, speedOfSound: speedOfSound))
            voice.gun = gun(of: other.id, time: battle.time)
            frame.others[slot] = voice
        }
    }

    /// Each aircraft nearby has a single gun voice, which goes to the heaviest gun of the last half second.
    /// Going by the present moment, it would change to the machine guns in every pause between the rounds
    /// of a slow cannon, and a voice that keeps changing plays neither of them properly.
    private func gun(of id: CombatantID, time: Double) -> GunSound {
        // In a fixed order, so that equal guns are always chosen the same way.
        let mounts = (triggers[id] ?? [:]).sorted { $0.key < $1.key }.map(\.value)
        let recent = mounts.filter { time < $0.until + 0.5 }
        guard var gun = (recent.isEmpty ? mounts : recent).max(by: { $0.gun.caliber < $1.gun.caliber })?.gun else { return GunSound() }
        gun.isFiring = mounts.contains { $0.gun.caliber == gun.caliber && time < $0.until }
        return gun
    }
}
