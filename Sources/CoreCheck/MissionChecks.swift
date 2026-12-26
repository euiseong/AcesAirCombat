import Foundation
import SkyCore
import simd

/// The mission list is hand-written, so every name and place in it is checked here.
func missionChecks() {
    check("missions: 24 with unique ids", Mission.all.count == 24 && Set(Mission.all.map(\.id)).count == 24)
    for theater in Theater.allCases {
        for side in Side.allCases {
            let count = Mission.available(theater: theater, side: side).count
            check("missions: three for \(theater.rawValue) \(side.rawValue)", count == 3, "\(count)")
        }
    }
    for mission in Mission.all {
        let faults = faults(in: mission)
        check("mission \(mission.id): consistent", faults.isEmpty, faults.joined(separator: "; "))
    }
    defer { Language.current = .korean }
    for language in Language.allCases {
        Language.current = language
        let faults = Mission.all.flatMap { mission -> [String] in
            let texts = [mission.title, mission.date, mission.place, mission.background, mission.orders] + mission.flights.map(\.callsign)
            let fighters = Roster.fighters(era: mission.theater.era, side: mission.side).map(\.spec)
            let notes = fighters.flatMap { mission.historyNotes(flying: $0) } + fighters.compactMap { mission.drawback(of: $0) }
            return texts.filter { $0.isEmpty || $0.hasHangul != (language == .korean) }.map { "\(mission.id): \"\($0)\"" }
                + notes.filter { $0.hasHangul != (language == .korean) }
        }
        check("missions: told in \(language)", faults.isEmpty, faults.joined(separator: "; "))
    }
    // Warnings name real pairs, and somebody warned is always told what to fly instead.
    let pairs = Mission.all.flatMap { mission in
        Roster.fighters(era: mission.theater.era, side: mission.side).filter { $0.spec.theater == mission.theater && mission.drawback(of: $0.spec) != nil }
    }
    let written = Roster.drawbacks.values.map(\.count).reduce(0, +)
    check("missions: every warning about a fighter is shown", pairs.count == written, "\(pairs.count) of \(written)")
    check("missions: a suited fighter for each", Mission.all.allSatisfy { !$0.suitedFighters.isEmpty })
    check("missions: the same day in both languages", Mission.all.allSatisfy { mission in
        func numbers(_ language: Language) -> [Int] {
            Language.current = language
            return mission.date.split { !$0.isNumber }.compactMap { Int($0) }
        }
        let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        let korean = numbers(.korean), english = numbers(.english)      // year, month, day against day, year
        return korean.first == english.last && Array(korean.dropFirst(2)) == Array(english.dropLast()) && mission.date.hasPrefix(months[korean[1] - 1])
    })
}

extension String {
    var hasHangul: Bool { unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) } }
}

private func faults(in mission: Mission) -> [String] {
    var faults: [String] = []
    let flights = Dictionary(mission.flights.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    if flights.count != mission.flights.count { faults.append("two flights share an id") }

    guard let lead = mission.flights.first else { return ["no flights"] }
    if lead.id != "lead" || lead.aircraft != nil || lead.side != mission.side || lead.arrival != 0 {
        faults.append("the first flight is not the player's")
    }

    let aircraftCount = mission.flights.reduce(0) { $0 + $1.count }
    if aircraftCount > 16 { faults.append("\(aircraftCount) aircraft is more than was measured for speed") }

    func isRoute(_ id: String) -> Bool {
        if let flight = flights[id], case .route = flight.duty { return true }
        return false
    }

    for flight in mission.flights {
        if let id = flight.aircraft {
            if let spec = Roster.aircraft(id)?.spec {
                if spec.side != flight.side { faults.append("\(flight.id): \(id) is on the other side") }
                if spec.theater != mission.theater { faults.append("\(flight.id): \(id) is from another theater") }
            } else {
                faults.append("\(flight.id): unknown aircraft \(id)")
            }
        }
        switch flight.duty {
        case .attack(let target):
            if flights[target]?.side == flight.side || flights[target] == nil { faults.append("\(flight.id) attacks \(target)") }
        case .escort(let target):
            if flights[target]?.side != flight.side { faults.append("\(flight.id) escorts \(target)") }
        case .route(let points, let speed):
            guard let last = points.last else { faults.append("\(flight.id): empty route"); continue }
            // Straight-line time from start to end. Longer than eight minutes would drag.
            let minutes = simd_distance(flight.start.position, last.position) / speed / 60
            if !(1.5...8).contains(minutes) { faults.append(String(format: "%@: route takes %.1f min", flight.id, minutes)) }
        case .followPlayer:
            if flight.id != "lead" { faults.append("\(flight.id) follows the player") }
        case .hunt:
            break
        }
        // Nobody appears on top of the player.
        if flight.side != mission.side, flight.arrival == 0 {
            let distance = simd_distance(flight.start.position, lead.start.position)
            if distance < 8_000 { faults.append("\(flight.id) starts \(Int(distance)) m from the player") }
        }
    }

    for goal in mission.goals {
        switch goal {
        case .shootDown(let ids, let count):
            let targets = ids.compactMap { flights[$0] }
            if targets.count != ids.count || targets.contains(where: { $0.side == mission.side }) { faults.append("wrong targets") }
            if targets.reduce(0, { $0 + $1.count }) < count { faults.append("asks for more kills than there are targets") }
        case .protect(let id, let count):
            if !isRoute(id) || flights[id]?.side != mission.side || count > flights[id]?.count ?? 0 { faults.append("cannot protect \(id)") }
        case .stop(let id, let count):
            if !isRoute(id) || flights[id]?.side == mission.side || count >= flights[id]?.count ?? 0 { faults.append("cannot stop \(id)") }
        case .reach(let point, let radius):
            if radius <= 0 || simd_distance(point.position, lead.start.position) < 10_000 { faults.append("goal is too close") }
        }
    }
    return faults
}
