import SkyCore

/// Says why the aircraft will not turn any harder, when the player pulls the stick all the way and gets little for it.
struct TurnHelp {
    enum Reason: CaseIterable {
        case tooSlow, tooFast

        func words(hasBoost: Bool) -> String {
            switch self {
            case .tooSlow:
                return hasBoost ? tr("속도가 모자라 더 못 돕니다. Tab으로 가속하거나 하강하십시오", "Too slow to turn harder. Press Tab or dive")
                    : tr("속도가 모자라 더 못 돕니다. 하강해 속도를 얻으십시오", "Too slow to turn harder. Dive for speed")
            case .tooFast: return tr("너무 빨라 조종간이 무겁습니다. 속도를 줄이십시오", "Too fast: the stick is heavy. Slow down")
            }
        }
    }

    /// Pulling so long before anything is said, s.
    static let patience = 1.5
    /// Quiet after a word, s, and words for each reason in one flight.
    static let pause = 45.0, most = 2

    private var pulling: [Reason: Double] = [:]
    private var said: [Reason: Int] = [:]
    private var quiet = 0.0

    mutating func update(_ sortie: Sortie, controls: ControlInput, dt: Double) -> RadioCall? {
        quiet -= dt
        let reason = sortie.playerIsFlying ? Self.reason(sortie.player.flight, controls) : nil
        for other in Reason.allCases where other != reason { pulling[other] = 0 }
        guard let reason else { return nil }
        pulling[reason, default: 0] += dt
        guard pulling[reason]! >= Self.patience, quiet <= 0, said[reason, default: 0] < Self.most else { return nil }
        said[reason, default: 0] += 1
        quiet = Self.pause
        let flight = sortie.player.flight
        return RadioCall(text: reason.words(hasBoost: flight.state.boost < 0.5 && !controls.emergencyPower && flight.spec.engine.hasBoost), tone: .neutral)
    }

    /// What keeps a pilot who pulls all the way from two thirds of the load the aircraft can take, if anything does.
    static func reason(_ flight: FlightModel, _ controls: ControlInput) -> Reason? {
        let readout = flight.readout, aero = flight.spec.aero
        guard controls.pitch > 0.9, flight.state.gear < 0.5, flight.undercarriage?.isOnGround != true, readout.loadFactor < 0.66 * aero.maxG else { return nil }
        if readout.wingUse > 0.93 { return .tooSlow }
        return readout.stickReach < 0.8 && readout.wingUse < 0.8 ? .tooFast : nil
    }
}

extension Powerplant {
    /// Whether Tab does anything.
    var hasBoost: Bool {
        switch self {
        case .piston(let engine): return engine.emergencyLimit > 0
        case .jet(let engine): return engine.afterburnerThrust > engine.dryThrust
        }
    }
}
