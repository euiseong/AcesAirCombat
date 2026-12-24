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
        check("take-off: who does what the line says gets away clean, \(crafts.count) fighters", crafts.flatMap { spec in [0.3, 0.8].compactMap { takeOffFault(spec, reaction: $0) } })
        check("landing: who does what the line says comes down on the wheels and to a stop", crafts.compactMap { landingFault($0) })
        check("result: a crash after the first touch is no landing", crafts.compactMap { landingFault($0, spoils: true) })
        check("ejecting: E twice works at every pace of the game", [0, 1].flatMap(ejectFaults))
        check("letters: none is missing after any number of window sizes", letterFaults())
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
            if line.hasPrefix("W를") { player.hold(.w, true) } else if player.session.pilot.controls.throttle > 0.99 { player.hold(.w, false) }
            if line.hasPrefix("Tab을") { player.tap(.tab, every: 1.5) }
            if gear.isOnGround {
                if hasRaisedWheels { return "\(spec.id): sank back with its wheels up" }
                let off = remainder(heading - end.heading, 2 * .pi).degrees + end.place(me.position).across * 0.1
                player.hold(.a, off > 1)
                player.hold(.d, off < -1)
                player.hold(.up, false)
                player.hold(.down, line.hasPrefix("기수를 드십시오") && pitch < 9)
            } else {
                let isLow = me.position.y < end.field.center.y + 40, wanted = line.hasPrefix("속도를") && !isLow ? 3.0 : 8
                player.hold(.a, false)
                player.hold(.d, false)
                player.hold(.left, bank > 3)
                player.hold(.right, bank < -3)
                player.hold(.down, pitch < wanted - 1)
                player.hold(.up, pitch > wanted + 2)
            }
            if line.hasPrefix("바퀴를 올리"), isTime { player.tap(.g, every: 3); hasRaisedWheels = true }
            if line.hasPrefix("플랩을 올리"), isTime { player.tap(.f, every: 4) }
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
            if let range = line.range(of: "권장 ") { advised = Double(line[range.upperBound...].prefix { $0.isNumber }) ?? advised }
            if line.hasPrefix("바퀴를 내리") { player.tap(.g, every: 5) }
            if line.hasPrefix("플랩을 내리") { player.tap(.f, every: 3) }
            if line.contains("L 제동") { player.tap(.l, every: 5) }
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
            if line.hasPrefix("출력을 끝까지") {
                let height = me.position.y - end.field.center.y - gear.plan.standingHeight
                player.hold(.w, false)
                player.hold(.s, true)
                player.hold(.up, false)
                player.hold(.down, -v.y > max(0.8, 0.25 * height))
            } else {
                let wanted = line.contains("높음") ? -5.0 : line.contains("낮음") ? -1.5 : -3.4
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

    /// Draws a page in many sizes, as when the corner of the window is dragged, and looks for gaps in the last one.
    private static func letterFaults() -> [String] {
        guard let device = MTLCreateSystemDefaultDevice(), let atlas = try? GlyphAtlas(device: device), let fresh = try? GlyphAtlas(device: device) else { return ["no GPU"] }
        let words = Mission.all.flatMap { [$0.title, $0.orders] }
        var faults: [String] = [], refills = 0
        for size in stride(from: Float(12), to: 30, by: 0.05) {
            for word in words { _ = atlas.layout(word, size: size) }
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
