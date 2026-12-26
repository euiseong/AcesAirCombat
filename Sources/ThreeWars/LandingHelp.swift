import Foundation
import SkyCore
import simd

/// One line of advice for taking off and landing, made from the aircraft's own numbers.
struct LandingHelp {
    private(set) var line: String?
    private var isLeaving: Bool

    init(start: SortieStart) { isLeaving = start == .runway }

    /// `nextFlaps` is where F would put the flaps, `pull` the key that raises the nose.
    mutating func update(_ sortie: Sortie, controls: ControlInput, nextFlaps: Double, pull: String) {
        line = nil
        let me = sortie.player
        guard sortie.playerIsFlying, let gear = me.flight.undercarriage else { return }
        let place = me.position, terrain = sortie.battle.terrain
        let height = place.y - terrain.height(x: place.x, z: place.z) - gear.plan.standingHeight
        // Full power on the runway, or low over it without sinking, is a new take-off. Power off is the end of one.
        if gear.isOnGround || height < 25 && terrain.airfields.contains(where: { $0.isRunway(x: place.x, z: place.z) }) {
            if controls.throttle > 0.9, gear.isOnGround || me.velocity.y > -0.5 {
                isLeaving = true
            } else if controls.throttle < 0.5, simd_length(me.velocity) > 8 {
                isLeaving = false
            }
        }
        if isLeaving {
            line = departure(me, gear, controls, nextFlaps, pull, height: height)
            if gear.airTime > 5, height > 300 || me.flight.state.gear == 0 && me.flight.state.flaps == 0 { isLeaving = false }
            // Or a low circuit has brought it round to the runway.
            if gear.airTime > 5, let end = terrain.runwayAhead(of: place, velocity: me.velocity, side: me.side), end.place(place).along < 0 { isLeaving = false }
        } else {
            line = arrival(sortie, me, gear, controls, pull)
        }
    }

    private func departure(_ me: Combatant, _ gear: Undercarriage, _ controls: ControlInput, _ nextFlaps: Double, _ pull: String, height: Double) -> String? {
        let state = me.flight.state, plan = gear.plan
        let speed = me.flight.readout.indicatedAirspeed, now = Self.kmh(speed)
        if gear.airTime < 0.5 {     // a hop is no lift-off
            if controls.throttle < 0.9 { return speed < 8 ? tr("W를 길게 눌러 출력을 끝까지 올리십시오", "Hold W for full power") : nil }
            if case .jet(let engine) = me.spec.engine, engine.afterburnerThrust > engine.dryThrust, state.boost < 0.1, speed < 25 { return tr("Tab을 눌러 후기 연소를 켜십시오", "Press Tab for the afterburner") }
            let rotation = (plan.isTailWheel ? 0.92 : 0.85) * plan.liftOffSpeed
            return speed < rotation ? tr("A D로 곧게 달리십시오 · \(now) km/h (\(Self.kmh(rotation))에서 기수 들기)", "Keep straight with A D · \(now) km/h (nose up at \(Self.kmh(rotation)))") : tr("기수를 드십시오 \(pull) · \(now) km/h", "Raise the nose \(pull) · \(now) km/h")
        }
        // Not before it climbs well clear of the ground: heavy jets sink back on their belly.
        if controls.gearDown { return height > 12 && me.velocity.y > 1 || height > 40 ? tr("바퀴를 올리십시오 G", "Wheels up G") : tr("기수를 그대로 두십시오 · \(now) km/h", "Hold the nose there · \(now) km/h") }
        guard controls.flaps > 0 else { return nil }
        let clean = 1.25 * plan.liftOffSpeed
        return speed < clean ? tr("속도를 붙이십시오 · \(now) km/h (\(Self.kmh(clean))에서 플랩 올리기)", "Gain speed · \(now) km/h (flaps up at \(Self.kmh(clean)))") : tr("플랩을 올리십시오 F", "Flaps up F") + (nextFlaps > 0 ? tr(" 두 번", " twice") : "")
    }

    private func arrival(_ sortie: Sortie, _ me: Combatant, _ gear: Undercarriage, _ controls: ControlInput, _ pull: String) -> String? {
        let terrain = sortie.battle.terrain
        let speed = me.flight.readout.indicatedAirspeed, plan = gear.plan
        if gear.isOnGround {
            guard speed > 0.6, !gear.isScraping else { return nil }
            if speed < 4 { return tr("B를 누른 채 멈추십시오", "Hold B until you stop") }
            let canBrakeInAir = gear.hasChute && gear.chute == 0 && gear.isOnMains && speed < plan.chuteLimit && speed > 25
            return (canBrakeInAir ? tr("L 제동 낙하산 · ", "L drag chute · ") : "") + tr("B 브레이크 · A D로 곧게", "B brakes · keep straight with A D")
        }
        guard let end = terrain.runwayAhead(of: me.position, velocity: me.velocity, side: me.side) else { return nil }
        let (along, across) = end.place(me.position)
        let away = max(-along, 0), height = me.position.y - end.field.center.y
        // Passing over the field in a fight is no approach.
        let isBusy = sortie.battle.combatants.contains {
            $0.side != me.side && $0.status == .flying && simd_distance($0.position, me.position) < 6_000
        }
        guard along < 0 ? height < 400 + 0.12 * away : height < 25, !isBusy || controls.gearDown else { return nil }

        if away < 150, height < 25, controls.gearDown, controls.throttle < 0.9 || me.velocity.y < -0.5 { return tr("출력을 끝까지 줄이고 기수를 살며시 드십시오 S \(pull)", "Power off S, then ease the nose up \(pull)") }
        var parts: [String] = []
        if !controls.gearDown, away < 6_000 {
            parts.append(tr("바퀴를 내리십시오 G", "Wheels down G"))
        } else if controls.flaps < 1, away < 5_000 {
            parts.append(tr("플랩을 내리십시오 F", "Flaps down F"))
        } else if abs(across) > 30 + 0.02 * away {
            parts.append(tr("활주로가 \(across > 0 ? "왼쪽" : "오른쪽")에 있습니다", "Runway is to the \(across > 0 ? "left" : "right")"))
        }
        // The usual three and a half degrees, or more where hills stand in the way.
        let path = (away + 150) * tan(max(3.5.radians, end.approachSlope(over: terrain) + 1.0.radians))
        let judged = height > 1.3 * path + 25 ? tr("고도 높음", "Too high") : height < 0.8 * path - 3 ? tr("고도 낮음", "Too low") : tr("고도 알맞음", "Height good")
        let advised = away > 4_500 ? 1.3 * plan.approachSpeed : away > 300 ? plan.approachSpeed : 1.1 * plan.touchdownSpeed
        parts.append(String(format: tr("활주로 %.1f km", "Runway %.1f km"), away / 1_000))
        parts.append(judged)
        parts.append("\(Self.kmh(speed)) km/h (" + tr("권장", "best") + " \(Self.kmh(min(advised, plan.approachSpeed * 1.3))))")
        return parts.joined(separator: " · ")
    }

    private static func kmh(_ speed: Double) -> Int { Int((speed * 3.6 / 5).rounded()) * 5 }
}

extension SortieReport {
    /// Nil without a landing. Wheels down on the field of the other side is a good landing in the wrong place.
    var landingTitle: String? {
        landing.map { fate == .forcedDown && $0.isOnWheels && $0.field != nil ? tr("적 비행장에 착륙", "Enemy airfield") : $0.title }
    }
}

extension Landing {
    var title: String { isOnWheels ? gradeTitle : tr("동체 착륙", "Belly landing") }

    private var gradeTitle: String {
        switch grade {
        case .smooth: return tr("매끄러운 착륙", "Smooth landing")
        case .good: return tr("좋은 착륙", "Good landing")
        case .rough: return tr("거친 착륙", "Rough landing")
        case .dangerous: return tr("위험한 착륙", "Bad landing")
        }
    }

    /// For the result page.
    var details: [(String, String)] {
        var rows = [
            (tr("착륙 평가", "Landing"), gradeTitle), (tr("비행장", "Airfield"), field?.name ?? tr("비행장 밖", "None")),
            (tr("내려앉은 빠르기", "Rate of descent"), String(format: tr("초속 %.1f m", "%.1f m/s"), sink)), (tr("닿을 때 속도", "Touchdown speed"), "\(Int((speed * 3.6).rounded())) km/h"),
        ]
        if let along, let across, field != nil {
            rows.append((tr("닿은 곳", "Touchdown point"), along < 0 ? tr("활주로 \(Int(-along)) m 앞", "\(Int(-along)) m short of the runway") : tr("활주로 끝에서 \(Int(along)) m", "\(Int(along)) m down the runway")))
            rows.append((tr("중심선에서", "Off the centerline"), abs(across) < 1 ? tr("정확히 가운데", "Dead center") : "\(across > 0 ? tr("오른쪽", "right") : tr("왼쪽", "left")) \(Int(abs(across).rounded())) m"))
        }
        if bounces > 0 { rows.append((tr("튀어 오른 횟수", "Bounces"), tr("\(bounces)번", "\(bounces)"))) }
        if !isOnWheels { rows.append((tr("바퀴", "Wheels"), tr("동체로 내려앉음", "Down on its belly"))) }
        return rows
    }
}
