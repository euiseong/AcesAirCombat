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
            if controls.throttle < 0.9 { return speed < 8 ? "W를 길게 눌러 출력을 끝까지 올리십시오" : nil }
            if case .jet(let engine) = me.spec.engine, engine.afterburnerThrust > engine.dryThrust, state.boost < 0.1, speed < 25 { return "Tab을 눌러 후기 연소를 켜십시오" }
            let rotation = (plan.isTailWheel ? 0.92 : 0.85) * plan.liftOffSpeed
            return speed < rotation ? "A D로 곧게 달리십시오 · \(now) km/h (\(Self.kmh(rotation))에서 기수 들기)" : "기수를 드십시오 \(pull) · \(now) km/h"
        }
        // Not before it climbs well clear of the ground: heavy jets sink back on their belly.
        if controls.gearDown { return height > 12 && me.velocity.y > 1 || height > 40 ? "바퀴를 올리십시오 G" : "기수를 그대로 두십시오 · \(now) km/h" }
        guard controls.flaps > 0 else { return nil }
        let clean = 1.25 * plan.liftOffSpeed
        return speed < clean ? "속도를 붙이십시오 · \(now) km/h (\(Self.kmh(clean))에서 플랩 올리기)" : "플랩을 올리십시오 F" + (nextFlaps > 0 ? " 두 번" : "")
    }

    private func arrival(_ sortie: Sortie, _ me: Combatant, _ gear: Undercarriage, _ controls: ControlInput, _ pull: String) -> String? {
        let terrain = sortie.battle.terrain
        let speed = me.flight.readout.indicatedAirspeed, plan = gear.plan
        if gear.isOnGround {
            guard speed > 0.6, !gear.isScraping else { return nil }
            if speed < 4 { return "B를 누른 채 멈추십시오" }
            let canBrakeInAir = gear.hasChute && gear.chute == 0 && gear.isOnMains && speed < plan.chuteLimit && speed > 25
            return (canBrakeInAir ? "L 제동 낙하산 · " : "") + "B 브레이크 · A D로 곧게"
        }
        guard let end = terrain.runwayAhead(of: me.position, velocity: me.velocity, side: me.side) else { return nil }
        let (along, across) = end.place(me.position)
        let away = max(-along, 0), height = me.position.y - end.field.center.y
        // Passing over the field in a fight is no approach.
        let isBusy = sortie.battle.combatants.contains {
            $0.side != me.side && $0.status == .flying && simd_distance($0.position, me.position) < 6_000
        }
        guard along < 0 ? height < 400 + 0.12 * away : height < 25, !isBusy || controls.gearDown else { return nil }

        if away < 150, height < 25, controls.gearDown, controls.throttle < 0.9 || me.velocity.y < -0.5 { return "출력을 끝까지 줄이고 기수를 살며시 드십시오 S \(pull)" }
        var parts: [String] = []
        if !controls.gearDown, away < 6_000 {
            parts.append("바퀴를 내리십시오 G")
        } else if controls.flaps < 1, away < 5_000 {
            parts.append("플랩을 내리십시오 F")
        } else if abs(across) > 30 + 0.02 * away {
            parts.append("활주로가 \(across > 0 ? "왼쪽" : "오른쪽")에 있습니다")
        }
        // The usual three and a half degrees, or more where hills stand in the way.
        let path = (away + 150) * tan(max(3.5.radians, end.approachSlope(over: terrain) + 1.0.radians))
        let judged = height > 1.3 * path + 25 ? "높음" : height < 0.8 * path - 3 ? "낮음" : "알맞음"
        let advised = away > 4_500 ? 1.3 * plan.approachSpeed : away > 300 ? plan.approachSpeed : 1.1 * plan.touchdownSpeed
        parts.append(String(format: "활주로 %.1f km", away / 1_000))
        parts.append("고도 \(judged)")
        parts.append("\(Self.kmh(speed)) km/h (권장 \(Self.kmh(min(advised, plan.approachSpeed * 1.3))))")
        return parts.joined(separator: " · ")
    }

    private static func kmh(_ speed: Double) -> Int { Int((speed * 3.6 / 5).rounded()) * 5 }
}

extension SortieReport {
    /// Nil without a landing. Wheels down on the field of the other side is a good landing in the wrong place.
    var landingTitle: String? {
        landing.map { fate == .forcedDown && $0.isOnWheels && $0.field != nil ? "적 비행장에 착륙" : $0.title }
    }
}

extension Landing {
    var title: String { isOnWheels ? gradeTitle : "동체 착륙" }

    private var gradeTitle: String {
        switch grade {
        case .smooth: return "매끄러운 착륙"
        case .good: return "좋은 착륙"
        case .rough: return "거친 착륙"
        case .dangerous: return "위험한 착륙"
        }
    }

    /// For the result page.
    var details: [(String, String)] {
        var rows = [
            ("착륙 평가", gradeTitle), ("비행장", field?.name ?? "비행장 밖"),
            ("내려앉은 빠르기", String(format: "초속 %.1f m", sink)), ("닿을 때 속도", "\(Int((speed * 3.6).rounded())) km/h"),
        ]
        if let along, let across, field != nil {
            rows.append(("닿은 곳", along < 0 ? "활주로 \(Int(-along)) m 앞" : "활주로 끝에서 \(Int(along)) m"))
            rows.append(("중심선에서", abs(across) < 1 ? "정확히 가운데" : "\(across > 0 ? "오른쪽" : "왼쪽") \(Int(abs(across).rounded())) m"))
        }
        if bounces > 0 { rows.append(("튀어 오른 횟수", "\(bounces)번")) }
        if !isOnWheels { rows.append(("바퀴", "동체로 내려앉음")) }
        return rows
    }
}
