import Foundation
import Metal
import SkyCore
import simd

/// `ThreeWars --session-check`: the words on the screen, obeyed to the letter, and other promises made to the player.
enum SessionCheck {
    private static let step = 1.0 / 60

    static func run() -> Bool {
        var isGood = true
        func check(_ name: String, _ faults: [String]) {
            print("\(faults.isEmpty ? "ok   " : "FAIL ")\(name)\(faults.isEmpty ? "" : ": \(faults.joined(separator: "; "))")")
            if !faults.isEmpty { isGood = false }
        }
        let crafts = Theater.allCases.flatMap { theater in
            Side.allCases.flatMap { Roster.fighters(era: theater.era, side: $0) }.map(\.spec).filter { $0.theater == theater }
        }
        let before = Language.current
        defer { Language.current = before }
        for language in Language.checked {
            Language.current = language
            check("\(language), take-off: who does what the line says gets away clean, \(crafts.count) fighters", crafts.flatMap { spec in [0.3, 0.8].compactMap { takeOffFault(spec, reaction: $0) } })
            check("\(language), landing: who does what the line says comes down on the wheels and to a stop", crafts.compactMap { landingFault($0) })
        }
        check("result: a crash after the first touch is no landing", crafts.compactMap { landingFault($0, spoils: true) })
        check("ejecting: E twice works at every pace of the game", [0, 1].flatMap(ejectFaults))
        check("letters: none is missing after any number of window sizes", letterFaults())
        check("turn: the player hears why it goes no harder, but not again and again", turnHelpFaults())
        check("settings: the language is kept, and older files are read", languageFaults())
        check("radar sound: each choice is kept, and can be made from the pause menu", radarSoundFaults())
        check("explosions: fire turns to smoke, pieces stay above the ground, and all of it ends", explosionFaults())
        check("arcade: the setting reaches the flight, and is kept", arcadeFaults())
        check("logbook: flights from before the new name are still there", renamingFaults())
        print(isGood ? "\nALL CHECKS PASSED" : "\nPROBLEMS FOUND")
        return isGood
    }

    /// Fingers that are either on a key or not.
    private struct Player {
        var session: FlightSession
        var clock = 0.0
        private var held: Set<Key> = [], taps: [Key: Double] = [:]

        init(_ session: FlightSession) { self.session = session }

        var line: String { session.adviceLine ?? "" }

        mutating func hold(_ key: Key, _ isDown: Bool) {
            if isDown, held.insert(key).inserted { session.pilot.press(key.rawValue) }
            if !isDown, held.remove(key) != nil { session.pilot.release(key.rawValue) }
        }

        mutating func tap(_ key: Key, every pause: Double) {
            guard clock - (taps[key] ?? -100) > pause else { return }
            taps[key] = clock
            hold(key, true)
        }

        mutating func pass() {
            clock += SessionCheck.step
            for (key, time) in taps where clock - time > 0.1 { hold(key, false) }
            session.advance(realTime: SessionCheck.step)
        }
    }

    private static func attitude(_ craft: Combatant) -> (pitch: Double, bank: Double, heading: Double) {
        let nose = craft.attitude.act(BodyAxis.forward), right = craft.attitude.act(BodyAxis.right)
        return (asin(nose.y.clamped(-1, 1)).degrees, -asin(right.y.clamped(-1, 1)).degrees, atan2(nose.x, -nose.z))
    }

    private static func takeOffFault(_ spec: AircraftSpec, reaction: Double) -> String? {
        let mission = Mission.available(theater: spec.theater, side: spec.side)[0]
        var player = Player(FlightSession(mission, fighter: spec, settings: Settings(), start: .runway, seed: 3))
        guard let end = mission.departureEnd(in: player.session.sortie.battle.terrain) else { return "\(spec.id): no field" }
        var order = "", saidAt = 0.0, hasRaisedWheels = false
        while player.clock < 150, player.session.sortie.playerIsFlying {
            player.pass()
            let me = player.session.sortie.player, gear = me.flight.undercarriage!, line = player.line
            if line.prefix(4) != order { (order, saidAt) = (String(line.prefix(4)), player.clock) }
            let isTime = player.clock - saidAt >= reaction, (pitch, bank, heading) = attitude(me)
            if line.hasPrefix(tr("W를", "Hold W for")) { player.hold(.w, true) } else if player.session.pilot.controls.throttle > 0.99 { player.hold(.w, false) }
            if line.hasPrefix(tr("Tab을", "Press Tab")) { player.tap(.tab, every: 1.5) }
            if gear.isOnGround {
                if hasRaisedWheels { return "\(spec.id): sank back with its wheels up" }
                let off = remainder(heading - end.heading, 2 * .pi).degrees + end.place(me.position).across * 0.1
                player.hold(.a, off > 1)
                player.hold(.d, off < -1)
                player.hold(.up, false)
                player.hold(.down, line.hasPrefix(tr("기수를 드십시오", "Raise the nose")) && pitch < 9)
            } else {
                let isLow = me.position.y < end.field.center.y + 40, wanted = line.hasPrefix(tr("속도를", "Gain speed")) && !isLow ? 3.0 : 8
                player.hold(.a, false)
                player.hold(.d, false)
                player.hold(.left, bank > 3)
                player.hold(.right, bank < -3)
                player.hold(.down, pitch < wanted - 1)
                player.hold(.up, pitch > wanted + 2)
            }
            if line.hasPrefix(tr("바퀴를 올리", "Wheels up")), isTime { player.tap(.g, every: 3); hasRaisedWheels = true }
            if line.hasPrefix(tr("플랩을 올리", "Flaps up")), isTime { player.tap(.f, every: 4) }
            if me.flight.state.flaps > 0.8 { return "\(spec.id): flaps fully down on the climb" }
            if me.flight.state.gear == 0, me.flight.state.flaps == 0 { return me.damage.structure < 1 ? "\(spec.id): damaged" : nil }
        }
        return "\(spec.id): \(player.session.sortie.report.fate) after \(Int(player.clock)) s, \(player.line)"
    }

    /// `spoils`: pulls it off the ground again after the first touch and rolls it over.
    private static func landingFault(_ spec: AircraftSpec, spoils: Bool = false) -> String? {
        let mission = Mission.freeFlight(for: spec)
        var player = Player(FlightSession(mission, fighter: spec, settings: Settings(), start: .approach, seed: 3))
        guard let end = mission.approachEnd(in: player.session.sortie.battle.terrain) else { return "\(spec.id): no field" }
        var advised = 0.0, touchedAt: Double?
        while player.clock < 300, !player.session.isOver {
            player.pass()
            guard player.session.sortie.playerIsFlying else { break }
            let me = player.session.sortie.player, gear = me.flight.undercarriage!, line = player.line
            if let range = line.range(of: tr("권장 ", "best ")) { advised = Double(line[range.upperBound...].prefix { $0.isNumber }) ?? advised }
            if line.hasPrefix(tr("바퀴를 내리", "Wheels down")) { player.tap(.g, every: 5) }
            if line.hasPrefix(tr("플랩을 내리", "Flaps down")) { player.tap(.f, every: 3) }
            if line.contains(tr("L 제동", "L drag")) { player.tap(.l, every: 5) }
            let across = end.place(me.position).across, (_, bank, heading) = attitude(me)
            if spoils, gear.isOnGround, touchedAt == nil {
                touchedAt = player.clock
                if player.session.sortie.report.landing == nil { return "\(spec.id): the first touch was not noted" }
            }
            if let touchedAt {
                for key in [Key.up, .left, .s, .b] { player.hold(key, false) }
                player.hold(.w, true)
                player.hold(.down, true)
                player.hold(.right, player.clock - touchedAt > 1)
                continue
            }
            if gear.isOnGround {
                for key in [Key.down, .up, .left, .right, .w] { player.hold(key, false) }
                player.hold(.s, true)
                player.hold(.b, line.contains("B"))
                let off = remainder(heading - end.heading, 2 * .pi).degrees + across * 0.15
                player.hold(.a, off > 1)
                player.hold(.d, off < -1)
                continue
            }
            let v = me.velocity, track = remainder(atan2(v.x, -v.z) - end.heading, 2 * .pi).degrees
            if line.hasPrefix(tr("출력을 끝까지", "Power off")) {
                let height = me.position.y - end.field.center.y - gear.plan.standingHeight
                player.hold(.w, false)
                player.hold(.s, true)
                player.hold(.up, false)
                player.hold(.down, -v.y > max(0.8, 0.25 * height))
            } else {
                let wanted = line.contains(tr("높음", "Too high")) ? -5.0 : line.contains(tr("낮음", "Too low")) ? -1.5 : -3.4
                let ahead = atan2(v.y, hypot(v.x, v.z)).degrees + me.flight.state.rates.x.degrees * 0.9
                let speed = me.flight.readout.indicatedAirspeed * 3.6
                player.hold(.down, ahead < wanted - 0.7)
                player.hold(.up, ahead > wanted + 0.7)
                player.hold(.w, advised > 0 && speed < advised - 5)
                player.hold(.s, advised > 0 && speed > advised + 8)
            }
            let wantedBank = (-across * 0.05 - track * 2.5).clamped(-20, 20)
            player.hold(.left, bank > wantedBank + 3)
            player.hold(.right, bank < wantedBank - 3)
        }
        let report = player.session.sortie.report
        if spoils { return report.fate.isLoss && report.landing == nil ? nil : "\(spec.id): \(report.fate), \(report.landingTitle ?? "no landing")" }
        return report.fate == .landed && report.landing?.isOnWheels == true ? nil : "\(spec.id): \(report.fate), \(report.landingTitle ?? "no landing"), \(Int(player.clock)) s"
    }

    /// Presses E twice with a gap that a hand has, at the normal pace or four times that.
    private static func ejectFaults(_ faster: Int) -> [String] {
        let spec = Roster.fighters(era: .korea, side: .unitedStates)[0].spec
        return [0.15, 0.3, 0.5, 0.8, 1.5].compactMap { gap in
            var session = FlightSession(.freeFlight(for: spec), fighter: spec, settings: Settings(), start: .air, seed: 3)
            for _ in 0..<faster { session.pilot.press(Key.v.rawValue) }
            func wait(_ time: Double) { for _ in 0..<Int((time / step).rounded()) { session.advance(realTime: step) } }
            wait(0.5)
            for _ in 0..<2 {
                session.pilot.press(Key.e.rawValue)
                wait(0.05)
                session.pilot.release(Key.e.rawValue)
                wait(gap - 0.05)
            }
            let hasEjected = session.sortie.report.fate == .bailedOut
            return hasEjected == (gap < 1) ? nil : "\(gap) s apart at pace \(faster == 0 ? 1 : 4): \(session.sortie.report.fate)"
        }
    }

    /// Pulls the stick all the way for a minute, slow and high, and fast and low.
    private static func turnHelpFaults() -> [String] {
        var faults: [String] = []
        for (id, altitude, speed, wanted) in [("p51d", 7_500.0, 140.0, TurnHelp.Reason.tooSlow), ("f4e", 6_000, 190, .tooSlow), ("bf109g", 1_500, 215, .tooFast), ("p51d", 1_000, 150, nil)] {
            let spec = Roster.aircraft(id)!.spec, mission = Mission.freeFlight(for: spec)
            var flight = FlightModel(spec: spec, position: Vec3(0, altitude, 0), heading: 0, speed: speed), input = ControlInput()
            flight.leadsStick = true
            flight.state.power = 1
            input.throttle = 1
            input.pitch = 1
            for _ in 0..<150 { flight.step(input, dt: 1.0 / 120) }
            let reason = TurnHelp.reason(flight, input)
            if reason != wanted { faults.append("\(id) at \(Int(speed * 3.6)) km/h: \(reason.map { "\($0)" } ?? "nothing")") }
            // The whole way, with the sortie and its clock.
            var help = TurnHelp(), sortie = Sortie(mission, fighter: spec, terrain: Countries.terrain(mission.region), seed: 1), words = 0
            var command = PilotCommand()
            command.flight = input
            for _ in 0..<(90 * 120) {
                sortie.step(player: command)
                if help.update(sortie, controls: input, dt: 1.0 / 120) != nil { words += 1 }
            }
            if words > TurnHelp.most * TurnHelp.Reason.allCases.count { faults.append("\(id) hears it \(words) times") }
        }
        for reason in TurnHelp.Reason.allCases {
            for hasBoost in [true, false] {
                let line = reason.words(hasBoost: hasBoost), width = Typesetter.width(line, size: 14.5)
                if width > 390 { faults.append("\"\(line)\" is \(Int(width)) wide") }
            }
        }
        return faults
    }

    private static func languageFaults() -> [String] {
        var faults: [String] = []
        for language in [nil] + Language.allCases {
            var settings = Settings()
            settings.language = language
            guard let data = try? JSONEncoder().encode(settings), let back = try? JSONDecoder().decode(Settings.self, from: data) else { return ["cannot be saved"] }
            if back != settings { faults.append("\(language?.rawValue ?? "none") comes back as \(back.language?.rawValue ?? "none")") }
        }
        // As the version before wrote it, and as a later one might.
        for (text, difficulty) in [(#"{"difficulty":"hard","effectsVolume":0.3}"#, Difficulty.hard), (#"{"difficulty":"hard","language":"latin"}"#, .hard)] {
            let read = try? JSONDecoder().decode(Settings.self, from: Data(text.utf8))
            if read?.difficulty != difficulty || read?.language != nil { faults.append("\(text) is not read") }
        }
        let tags: [([String], Language)] = [(["ko-KR", "en-US"], .korean), (["en-KR", "ko-KR"], .english), (["ja-JP", "ko-KR"], .korean), (["de-DE"], .english), ([], .english)]
        for (list, language) in tags where Language.first(of: list) != language { faults.append("a system in \(list) gives \(Language.first(of: list))") }
        return faults
    }

    private static func radarSoundFaults() -> [String] {
        var faults: [String] = []
        for sound in RadarSound.allCases {
            var settings = Settings()
            settings.radarSound = sound
            guard let data = try? JSONEncoder().encode(settings), let back = try? JSONDecoder().decode(Settings.self, from: data) else { return ["cannot be saved"] }
            if back != settings { faults.append("\(sound) comes back as \(back.radarSound)") }
        }
        var flow = GameFlow(logbook: Logbook(), keepsRecords: false)
        flow.jump(to: .paused, mission: "vietnam-us-1", fighter: "f4e")
        for key in [Key.down, .down, .down, .enter, .down, .down, .down, .right] { flow.press(key) }
        if flow.page != .settings { faults.append("the pause menu leads to \(flow.page)") }
        if flow.logbook.settings.radarSound != .alarmOnly { faults.append("the right arrow gives \(flow.logbook.settings.radarSound)") }
        flow.press(.escape)
        if flow.page != .paused { faults.append("esc leads to \(flow.page), not back to the pause") }
        return faults
    }

    /// Blows everything up at once and watches what becomes of it.
    private static func explosionFaults() -> [String] {
        guard let spec = Roster.aircraft("p51d")?.spec else { return ["no p51d"] }
        var faults: [String] = []
        let session = FlightSession(.freeFlight(for: spec), fighter: spec, settings: Settings(), start: .air, seed: 3)
        let battle = session.sortie.battle, ground = battle.terrain, above = session.sortie.player.position
        let floor = Vec3(above.x + 300, ground.height(x: above.x + 300, z: above.z), above.z)
        for (name, isWater) in [("air", nil), ("ground", false), ("water", true)] as [(String, Bool?)] {
            var effects = Effects()
            if let isWater { effects.impact(at: floor, velocity: Vec3(60, -90, 0), size: 1.5, onWater: isWater) } else { effects.explosion(at: floor + Vec3(0, 400, 0), velocity: Vec3(120, 0, 0), size: 1.5) }
            let first = effects.puffs(darkness: 0)
            if !first.contains(where: { $0.kind == .flash }) || !first.contains(where: { $0.heat > 0.7 }) { faults.append("\(name): no flash or no fire") }
            var most = 0, clock = 0.0
            while clock < Effects.burningTime + 25 {
                effects.advance(battle, watcher: above, dt: step)
                clock += step
                most = max(most, effects.count)
                if effects.pieces.contains(where: { $0.position.y < ground.height(x: $0.position.x, z: $0.position.z) - 1 }) { faults.append("\(name): a piece sinks into the ground"); break }
                if abs(clock - 4) < step / 2, effects.puffs(darkness: 0).contains(where: { $0.heat > 0.35 && $0.position.y > floor.y + 60 }) { faults.append("\(name): still burning in the air after 4 s") }
            }
            let left = effects.puffs(darkness: 0)
            if !left.allSatisfy({ $0.position.x.isFinite && $0.radius.isFinite && $0.color.w.isFinite }) { faults.append("\(name): not a number") }
            if !left.isEmpty || !effects.fires.isEmpty || !effects.pieces.isEmpty { faults.append("\(name): \(left.count) puffs left after \(Int(clock)) s") }
            if most > Effects.limit / 3 { faults.append("\(name): \(most) puffs at once") }
        }
        return faults
    }

    private static func arcadeFaults() -> [String] {
        var faults: [String] = []
        for id in ["p51d", "f4e"] {
            guard let spec = Roster.aircraft(id)?.spec else { return ["no \(id)"] }
            for isArcade in [false, true] {
                var settings = Settings()
                settings.isArcade = isArcade
                var player = Player(FlightSession(.freeFlight(for: spec), fighter: spec, settings: settings, start: .air, seed: 3))
                let before = player.session.sortie.player
                player.hold(.space, true)
                for _ in 0..<120 { player.pass() }
                player.hold(.space, false)
                let me = player.session.sortie.player, isFull = me.roundsLeft == before.roundsLeft && me.flight.state.fuel == before.flight.state.fuel
                if me.roundsFired.reduce(0, +) == 0 { faults.append("\(id) does not fire") }
                if isFull != isArcade { faults.append("\(id) \(isArcade ? "uses up" : "keeps") what it carries") }
                guard let data = try? JSONEncoder().encode(settings), let back = try? JSONDecoder().decode(Settings.self, from: data), back == settings else {
                    faults.append("the setting is lost")
                    continue
                }
            }
        }
        // A flight written down before there was this mode.
        let old = #"{"date":0,"missionID":"skirmish","aircraftID":"p51d","succeeded":true,"survived":true,"victories":1}"#
        if let entry = try? JSONDecoder().decode(Logbook.Entry.self, from: Data(old.utf8)) {
            if entry.isArcade != nil { faults.append("an old flight counts as arcade") }
        } else {
            faults.append("an old flight cannot be read")
        }
        return faults
    }

    /// In a folder of its own, never where the player's logbook is.
    private static func renamingFaults() -> [String] {
        let folder = FileManager.default.temporaryDirectory.appending(path: "logbook-check-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = folder.appending(path: "old/logbook.json"), new = folder.appending(path: "new/logbook.json")
        func entry(_ id: String) -> Logbook.Entry { .init(date: Date(timeIntervalSince1970: 0), missionID: id, aircraftID: "p51d", succeeded: true, survived: true, victories: 1) }
        var faults: [String] = [], book = Logbook()
        if !Logbook.ofPlayer(at: new, before: old).entries.isEmpty { faults.append("a new player has flown already") }
        book.entries = [entry("europe-us-1")]
        book.save(to: old)
        let before = try? Data(contentsOf: old)
        var moved = Logbook.ofPlayer(at: new, before: old)
        if moved.entries.map(\.missionID) != ["europe-us-1"] { faults.append("the old flights are lost") }
        moved.entries.append(entry("europe-us-2"))
        moved.save(to: new)
        if Logbook.ofPlayer(at: new, before: old).entries.count != 2 { faults.append("the new file is not read") }
        if before == nil || (try? Data(contentsOf: old)) != before { faults.append("the old file has been touched") }
        // A damaged old file stays where it is, and the game starts all the same.
        try? FileManager.default.removeItem(at: new)
        try? Data("?".utf8).write(to: old)
        if !Logbook.ofPlayer(at: new, before: old).entries.isEmpty || !FileManager.default.fileExists(atPath: old.path) { faults.append("a damaged old file is not left alone") }
        return faults
    }

    /// Draws a page in many sizes, as when the corner of the window is dragged, and looks for gaps in the last one.
    private static func letterFaults() -> [String] {
        guard let device = MTLCreateSystemDefaultDevice(), let atlas = try? GlyphAtlas(device: device), let fresh = try? GlyphAtlas(device: device) else { return ["no GPU"] }
        let words = Language.allCases.flatMap { language in
            Language.current = language
            return Mission.all.flatMap { [$0.title, $0.orders] }
        }
        var faults: [String] = [], refills = 0
        for size in stride(from: Float(12), to: 30, by: 0.05) {
            for word in words where atlas.layout(word, size: size).glyphs.contains(where: { $0.uvMin.x <= 0 }) {
                faults.append("a letter of \(word.prefix(8)) at \(size) lies at the edge of the sheet")
            }
            guard atlas.isFull else { continue }
            atlas.startOver()
            refills += 1
            for word in words {
                let count = atlas.layout(word, size: size).glyphs.count
                if count != fresh.layout(word, size: size).glyphs.count { faults.append("\(word.prefix(8)) at \(size)") }
            }
            fresh.startOver()
            if atlas.isFull { faults.append("one page does not fit at \(size)"); break }
        }
        return refills < 3 ? faults + ["filled only \(refills) times"] : faults
    }
}
