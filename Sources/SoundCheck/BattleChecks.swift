import Foundation
import simd
import SkyCore
@_spi(Checks) import SkySound

// The director with the real aircraft and weapons of the game.

private let tick = 1.0 / 120

/// Flies a battle with sound: two steps, one picture, a sixtieth of a second of samples.
private struct SoundStage {
    var director = SoundDirector()
    let studio = Studio()
    var cues: [Cue] = []
    private(set) var gunfire = 0      // pictures in which a gun was heard

    /// `step` advances the battle by one tick and returns it.
    mutating func advance(step: () -> Battle) {
        var latest: Battle?
        for _ in 0..<2 {
            let battle = step()
            latest = battle
            for event in battle.events {
                for (cue, place) in director.cues(for: event, in: battle, listener: Self.ears(battle)) {
                    cues.append(cue)
                    studio.core.play(cue, at: place)
                }
            }
            director.noteTurrets(in: battle)
        }
        if let latest {
            let frame = director.frame(latest, listener: Self.ears(latest))
            if (0..<slotCount).contains(where: { frame.guns[$0].isFiring || frame.others[$0].gun.isFiring }) { gunfire += 1 }
            studio.core.post(frame)
        }
        studio.roll(1.0 / 60)
    }

    static func ears(_ battle: Battle) -> Listener {
        let me = battle.combatants[battle.player ?? 0]
        return Listener(position: me.position, velocity: me.velocity, attitude: me.attitude)
    }
}

func checkRealBattles() {
    print("\nThe real aircraft of the game")
    // Cylinders of each engine, from any encyclopedia; 0 for a jet.
    let cylinders: [String: Int32] = [
        "p51d": 12, "p47d": 18, "bf109g": 12, "fw190d9": 12, "f6f5": 18, "f4u1d": 18, "a6m5": 14, "ki84": 18,
        "f86f": 0, "f80c": 0, "f9f2": 0, "mig15bis": 0, "la11": 14, "yak9p": 12,
        "f4e": 0, "f8e": 0, "f105d": 0, "mig17f": 0, "mig19": 0, "mig21": 0,
        "b17g": 9, "g4m": 14, "b29": 18, "b52d": 0,
    ]
    var wrong: [String] = []
    for spec in Roster.all.map(\.spec) {
        let tone = EngineTone.suggested(for: spec)
        let isRight = tone.kind == .jet ? cylinders[spec.id] == 0 : cylinders[spec.id] == tone.cylinders
        if !isRight || EngineTone.named(spec.name) == nil { wrong.append(spec.id) }
    }
    check("every aircraft in the roster has its own kind of engine", wrong.isEmpty && Roster.all.count >= 20,
          wrong.isEmpty ? "\(Roster.all.count) aircraft" : wrong.joined(separator: ", "))

    // What is heard has to be what was fired, gun by gun, for guns from 400 to 6,000 rounds per minute.
    for id in ["mig15bis", "p51d", "bf109g", "f4e"] {
        guard let spec = Roster.aircraft(id)?.spec else { check("\(id) exists", false); continue }
        var battle = Battle(terrain: OpenSea(theater: spec.theater), seed: 4)
        battle.player = battle.add(spec, callsign: "Me", side: spec.side, position: Vec3(0, 4_000, 0), heading: 0, speed: 180)
        var stage = SoundStage()
        var command = PilotCommand()
        command.flight.throttle = 1
        // Four bursts of 0.75 s with pauses between them, then half a second to die away.
        for picture in 0..<240 {
            command.firesGuns = picture < 210 && picture % 60 < 45
            stage.advance { battle.step(player: command, dt: tick); return battle }
        }
        for mount in spec.guns.indices where mount < slotCount {
            let gun = spec.guns[mount]
            let fired = gun.count * gun.roundsPerGun - battle.combatants[0].roundsLeft[mount]
            let heard = stage.studio.core.meters.roundsFired[mount]
            // Each burst may differ by what a barrel fires in the 50 ms for which a gun is held.
            // A rotary cannon also spins up in every burst, which the simulation does not do.
            let perSecond = Double(gun.count) * gun.roundsPerMinute / 60
            let slack = 4 * max(1, perSecond * 0.07) + (gun.roundsPerMinute >= 4_000 ? 4 * perSecond * 0.12 : 0)
            check("\(spec.name), \(gun.name): heard as fired", fired > 5 && abs(Double(heard - fired)) <= slack,
                  "\(fired) fired, \(heard) heard")
        }
    }

    // A bomber that defends itself.
    if let bomber = Roster.aircraft("b17g")?.spec, let fighter = Roster.aircraft("bf109g")?.spec {
        var battle = Battle(terrain: OpenSea(theater: .europe), seed: 2)
        battle.player = battle.add(fighter, callsign: "Me", side: .opponent, position: Vec3(0, 5_000, 350), heading: 0, speed: 120)
        battle.add(bomber, callsign: "Bomber", side: .unitedStates, position: Vec3(0, 5_000, 0), heading: 0, speed: 100)
        var director = SoundDirector()
        var firing = 0, tone = EngineTone.silent
        for _ in 0..<360 {
            battle.step(player: PilotCommand(), dt: tick)
            director.noteTurrets(in: battle)
            let frame = director.frame(battle, listener: SoundStage.ears(battle))
            if frame.others[0].gun.isFiring { firing += 1 }
            tone = frame.others[0].engine.tone
        }
        check("the gunners of a bomber are heard", firing > 20 && tone == .cyclones, "\(firing) of 360 steps")
    }

    // Missiles.
    if let phantom = Roster.aircraft("f4e")?.spec, let mig = Roster.aircraft("mig17f")?.spec,
       let heat = phantom.missiles.firstIndex(where: { $0.missile.guidance == .infrared }) {
        var battle = Battle(terrain: OpenSea(theater: .vietnam), seed: 2)
        let me = battle.add(phantom, callsign: "Me", side: .unitedStates, position: Vec3(0, 4_000, 1_500), heading: 0, speed: 260)
        let ahead = battle.add(mig, callsign: "Ahead", side: .opponent, position: Vec3(0, 4_000, 0), heading: 0, speed: 240)
        let behind = battle.add(mig, callsign: "Behind", side: .opponent, position: Vec3(0, 4_000, 4_000), heading: 0, speed: 240)
        battle.player = me
        battle.step(player: PilotCommand(), dt: tick)
        check("the seeker locks on a target ahead and only searches otherwise",
              SoundDirector.seeker(in: battle, missile: heat, target: ahead) == .locked
                  && SoundDirector.seeker(in: battle, missile: heat, target: behind) == .searching
                  && SoundDirector.seeker(in: battle, missile: heat, target: nil) == .searching
                  && SoundDirector.seeker(in: battle, missile: 99, target: ahead) == .off)
        var launch = PilotCommand()
        launch.launchesMissile = true
        launch.missileIndex = heat
        launch.target = ahead
        battle.step(player: launch, dt: tick)
        var director = SoundDirector()
        let cues = battle.events.flatMap { director.cues(for: $0, in: battle, listener: SoundStage.ears(battle)) }
        check("launching a missile is heard", cues.map(\.0) == [.missileLaunch])
    } else {
        check("the F-4E carries heat seekers", false)
    }

    // A minute of a real fight for each era, with every sound it brings. The computer flies for the player,
    // and the sound sets in with the first hit or missile.
    for id in ["p51d", "f86f", "f4e"] {
        guard let spec = Roster.aircraft(id)?.spec else { check("\(id) exists", false); continue }
        guard var sortie = fight(for: spec) else { check("somebody fights the \(spec.name)", false); continue }
        var stage = SoundStage()
        for _ in 0..<(60 * 60) {
            stage.advance {
                sortie.step(player: PilotCommand())
                var battle = sortie.battle
                battle.player = sortie.player.id        // the autopilot leaves this open
                return battle
            }
        }
        let meters = stage.studio.core.meters
        check("a minute of fighting in the \(spec.name) sounds clean",
              stage.studio.tape.isFinite && meters.faults == 0 && stage.studio.tape.peak < 1 && stage.studio.tape.rms > 0.05
                  && stage.studio.core.droppedCommands == 0 && meters.lowestLimiterGain > 0.4,
              String(format: "rms %.3f, peak before the limiter %.2f, its lowest gain %.2f",
                     stage.studio.tape.rms, meters.peakBeforeLimiter, meters.lowestLimiterGain))
        check("and it was a fight", stage.gunfire >= 60 || stage.cues.count >= 3,
              "guns heard in \(stage.gunfire) of 3600 pictures, \(stage.cues.count) one-time sounds")
    }
}

/// A quick fight at its first hit or missile, one of those in which more than that follows within a minute.
private func fight(for spec: AircraftSpec) -> Sortie? {
    func shots(_ sortie: Sortie) -> Int {
        sortie.battle.events.reduce(0) { sum, event in
            switch event {
            case .shellHit: return sum + 1
            case .missileLaunched: return sum + 4
            default: return sum
            }
        }
    }
    for seed in 11...22 as ClosedRange<UInt64> {
        var sortie = Sortie(Mission.skirmish(for: spec), fighter: spec, terrain: OpenSea(theater: spec.theater), autopilot: true, seed: seed)
        for _ in 0..<(240 * 120) where shots(sortie) == 0 { sortie.step(player: PilotCommand()) }
        guard shots(sortie) > 0 else { continue }
        var rest = sortie, later = 0
        for _ in 0..<(60 * 120) where later < 12 {
            rest.step(player: PilotCommand())
            later += shots(rest)
        }
        if later >= 12 { return sortie }
    }
    return nil
}

/// The engine alone at three settings, then the start of a real fight with all it brings.
func exportEngines(to folder: URL) {
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    func save(_ name: String, _ clip: Clip) {
        do { try writeWAV(clip, to: folder.appendingPathComponent(name + ".wav")) } catch { print("cannot write \(name): \(error.localizedDescription)") }
    }
    let fighters = Era.allCases.flatMap { era in Side.allCases.flatMap { Roster.fighters(era: era, side: $0) } }.map(\.spec)
    DispatchQueue.concurrentPerform(iterations: fighters.count) { index in
        let spec = fighters[index]
        for power in [0, 0.6, 1] as [Float] {
            let studio = Studio()
            studio.core.post(soundFrame { $0.engine = EngineSound(tone: .suggested(for: spec), power: power) })
            studio.roll(1)
            save("\(spec.id)-\(Int(power * 100))", studio.roll(4))
        }
        var sortie = Sortie(Mission.skirmish(for: spec), fighter: spec, terrain: OpenSea(theater: spec.theater), autopilot: true, seed: 11)
        var stage = SoundStage()
        for _ in 0..<(10 * 60) {
            stage.advance {
                sortie.step(player: PilotCommand())
                var battle = sortie.battle
                battle.player = sortie.player.id
                return battle
            }
        }
        save("\(spec.id)-flight", stage.studio.tape)
    }
    print("wrote engines to \(folder.path)")
}
