import simd
import SkyCore

/// Finding the way in flight: the autopilot, how fast time runs, and what the map shows besides the ground.
struct Navigator {
    let symbols: [MapSymbol]
    /// How many seconds pass in one.
    private(set) var pace = 1.0
    /// The way flown so far, thinned out.
    private(set) var trail: [Vec3] = []

    private var autopilot: Autopilot?
    private var alarms = 0
    private var trailStep = 200.0           // m

    /// No enemy may be closer when time runs twelve times as fast, m.
    private static let quietSky = 30_000.0

    init(_ sortie: Sortie, mission: Mission) {
        symbols = mission.mapSymbols(from: sortie.start, on: sortie.battle.terrain)
    }

    /// The quiet mark on the screen.
    var status: String? {
        let words = [autopilot == nil ? nil : tr("자동 조종", "Autopilot"), pace > 1 ? tr("시간 \(Int(pace))배", "Time ×\(Int(pace))") : nil].compactMap { $0 }
        return words.isEmpty ? nil : words.joined(separator: "   ")
    }

    // MARK: Autopilot

    mutating func toggleAutopilot(_ sortie: Sortie, pilot: inout PilotInput) -> RadioCall? {
        guard sortie.playerIsFlying else { return nil }
        if autopilot != nil {
            letGo(sortie, pilot: &pilot)
            return RadioCall(text: tr("자동 조종 해제", "Autopilot off"), tone: .neutral)
        }
        if let objection = Autopilot.objection(in: sortie) { return RadioCall(text: objection.refusal, tone: .bad) }
        autopilot = Autopilot(for: sortie.player)
        pilot.handOver()
        return RadioCall(text: tr("자동 조종: ", "Autopilot: ") + (sortie.aim?.name ?? ""), tone: .neutral)
    }

    /// Gives the aircraft back when the player takes the stick or something happens, and slows time down again.
    mutating func keepWatch(_ sortie: Sortie, pilot: inout PilotInput) -> RadioCall? {
        var call: RadioCall?
        if let autopilot {
            if !sortie.playerIsFlying {
                self.autopilot = nil
            } else if pilot.pushesStick {
                letGo(sortie, pilot: &pilot)
                call = RadioCall(text: tr("자동 조종 해제", "Autopilot off"), tone: .neutral)
            } else if let objection = autopilot.objection(in: sortie) {
                letGo(sortie, pilot: &pilot)
                call = RadioCall(text: objection.farewell, tone: .bad)
            }
        }
        // Nobody should lose the bombers while time flies.
        if !sortie.playerIsFlying || (pace > 4 && !mayRush(sortie)) || sortie.alarms != alarms { pace = 1 }
        alarms = sortie.alarms
        return call
    }

    private mutating func letGo(_ sortie: Sortie, pilot: inout PilotInput) {
        autopilot = nil
        pace = 1
        pilot.takeOver(throttle: sortie.player.flight.state.power)
    }

    /// Stick, rudder, throttle and, in a dive, the airbrake while it is on; everything else stays as the pilot has it.
    mutating func fly(_ sortie: Sortie, pilot: ControlInput) -> ControlInput {
        guard let aim = sortie.aim?.position, var input = autopilot?.fly(sortie.player, to: aim, moving: sortie.formation == nil ? .zero : sortie.ward?.velocity ?? .zero, circles: sortie.circlesAim, in: sortie.battle, dt: Sortie.tick)
        else { return pilot }
        input.flaps = pilot.flaps
        input.gearDown = pilot.gearDown
        input.airbrake = pilot.airbrake || input.airbrake
        return input
    }

    // MARK: Time

    @discardableResult
    mutating func changePace(_ sortie: Sortie) -> RadioCall? {
        let isRefused = pace == 4 && autopilot != nil && !mayRush(sortie)
        pace = pace == 1 ? 4 : pace == 4 && mayRush(sortie) ? 12 : 1
        return isRefused ? RadioCall(text: tr("시간 12배 불가: 30 km 안에 적기가 있습니다", "No ×12 time: an enemy is within 30 km"), tone: .bad) : nil
    }

    private func mayRush(_ sortie: Sortie) -> Bool { autopilot != nil && Autopilot.nearestEnemy(in: sortie) > Self.quietSky }

    // MARK: Track

    mutating func note(_ position: Vec3) {
        if let last = trail.last, simd_distance(last, position) < trailStep { return }
        trail.append(position)
        guard trail.count > 500 else { return }
        trail = trail.enumerated().compactMap { $0.offset % 2 == 0 ? $0.element : nil }
        trailStep *= 2
    }
}
