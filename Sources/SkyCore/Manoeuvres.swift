import Foundation
import simd

/// The two aircraft of a fight, as angles and distances.
struct Geometry {
    let line: Vec3          // unit vector from me to him
    let range: Double
    let offNose: Double     // between my flight path and him
    let aspect: Double      // 0 when I am straight behind him ... pi when he faces me
    let hisOffNose: Double  // between his nose and me
    let closure: Double     // m/s, positive while the range shrinks

    init(_ me: OwnShip, _ him: Sighting) {
        let offset = him.position - me.position
        range = max(simd_length(offset), 1)
        line = offset / range
        offNose = Bearing.angle(me.course, line)
        aspect = Bearing.angle(him.course, line)
        hisOffNose = Bearing.angle(him.nose, -line)
        closure = -simd_dot(him.velocity - me.velocity, line)
    }
}

// MARK: - Deciding

extension FighterPilot {
    /// How this aircraft should fight that one: 0 keeps its speed and strikes from above, 1 turns.
    var style: Double {
        guard let mine, let his else { return 0.5 }
        let turning = mine.sustainedTurn / his.sustainedTurn - 1
        let running = mine.topSpeed / his.topSpeed - 1
        let climbing = mine.climbRate / max(his.climbRate, 1) - 1
        let edge = 3 * turning - 2.5 * running - 0.3 * climbing
        // A pilot who cannot read the situation fights everything the same way.
        return 0.5 + edge.clamped(-0.5, 0.5) * smoothstep(skill.energySense, edge0: 0, edge1: 0.6)
    }

    /// Speed the pilot does not willingly drop below in a fight.
    var speedFloor: Double {
        guard let mine else { return 100 }
        let turning = lerp(mine.fightingSpeed, mine.sustainedTurnSpeed, smoothstep(style, edge0: 0.4, edge1: 1))
        let running = max(0.68 * mine.topSpeed, turning)
        return lerp(running, turning, smoothstep(style, edge0: 0, edge1: 0.5)) * lerp(0.75, 1, skill.energySense) * floorShare
    }

    /// The same, with this target in mind. Behind a slower target, or against one that flies straight on,
    /// all that speed only leads past it.
    func speedFloor(against him: Sighting, _ g: Geometry) -> Double {
        let isPassive = simd_length(hisAcceleration) < 3 && g.hisOffNose > 0.8
        guard let mine, g.aspect < 1.6 || isPassive else { return speedFloor }
        return min(speedFloor, max(1.15 * him.speed, mine.sustainedTurnSpeed))
    }

    /// How hard to pull: everything while there is speed to spend, what the engine can hold when there is not.
    func loadLimit(_ me: OwnShip, floor: Double) -> Double {
        let hard = me.maxLoad * skill.gUse
        let spare = smoothstep(me.speed, edge0: floor * 0.95, edge1: floor * 1.15)
        // Holding a turn at the best the engine can give is an art.
        let held = me.sustainedLoad * lerp(0.76, 0.99, skill.energySense)
        return lerp(min(hard, max(held, 1.3)), hard, spare) * pullShare
    }

    /// Switches at once.
    private mutating func begin(_ next: Manoeuvre, at time: Double) {
        proposed = next
        guard next != manoeuvre else { return }
        if manoeuvre == .highYoYo || manoeuvre == .lowYoYo { lastYoYo = time }
        if next == .gunRun { runSince = time }
        manoeuvre = next
        manoeuvreSince = time
    }

    /// Going from one of these to another is part of the same attack.
    private static let attacks: Set<Manoeuvre> = [.pursue, .gunRun, .missileRun]

    /// Switches once the pilot has had time to react.
    private mutating func adopt(_ next: Manoeuvre, at time: Double) {
        if next != proposed {
            proposed = next
            proposedSince = time
        }
        let isReflex = [.avoidGround, .avoidCollision, .recoverStall].contains(manoeuvre)
            || Self.attacks.contains(manoeuvre) && Self.attacks.contains(next)
        if isReflex || time - proposedSince >= 0.6 * skill.reaction { begin(next, at: time) }
    }

    mutating func decide(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) {
        let time = view.time

        // Staying alive comes before the fight.
        if ground.isRecovering { return begin(.avoidGround, at: time) }
        let slow = me.speed < (manoeuvre == .recoverStall ? 1.35 : 1.1) * me.stallSpeed
        if me.isStalled || slow { return begin(.recoverStall, at: time) }
        if avoidance != nil { return begin(.avoidCollision, at: time) }
        if noticesMissile(me, craft, view) { return adopt(.evadeMissile, at: time) }

        guard let target, let contact = lookout.contact(target) else {
            return adopt(threat == nil ? .cruise : .breakTurn, at: time)
        }
        let him = lookout.sighting(of: contact, in: view)
        let g = Geometry(me, him)
        let lasted = time - manoeuvreSince

        // Somebody in firing position decides what happens next.
        if let threat, let attacker = lookout.contact(threat) {
            let a = Geometry(me, lookout.sighting(of: attacker, in: view))
            let isAstern = a.offNose > 2.6 && a.hisOffNose < 0.35 && a.range < 600
            if manoeuvre == .breakTurn && lasted > 5 && isAstern { return adopt(.jink, at: time) }
            if manoeuvre == .jink && lasted < 5 { return }
            // A faster aircraft with some distance in hand simply runs.
            if a.range > 450 && canOutrun(lookout.sighting(of: attacker, in: view), me) { return adopt(.extend, at: time) }
            if a.range < 1_100 || time - beenHitAt < 1 { return adopt(.breakTurn, at: time) }
        }
        if manoeuvre == .breakTurn && lasted < 1.2 { return }

        // He was behind and slid past: turn the overshoot into a position behind him.
        let isBeside = g.offNose > 0.7 && g.offNose < 2.3 && g.hisOffNose > 0.6
        if (manoeuvre == .breakTurn || manoeuvre == .jink) && g.range < 700 && isBeside && skill.energySense > 0.3 {
            return adopt(.scissors, at: time)
        }
        if manoeuvre == .scissors && lasted < 12 && g.range < 900 && !(g.offNose < 0.6 && g.aspect < 1.1) { return }

        // A radar missile needs the nose held on the target until it arrives.
        if isGuiding(craft, view) { return adopt(.guideMissile, at: time) }

        if shouldExtend(me, him, g, time) { return adopt(.extend, at: time) }

        planMerge(me, g, time)
        let error = gunLead(me, him).map { Bearing.angle(me.nose, $0.direction) } ?? .pi
        let gunReach = gunRange(view.combatants[target].spec) * 1.7
        let isOnTarget = g.range < gunReach && error < (manoeuvre == .gunRun ? 0.6 : 0.4)

        if skill.energySense > 0.35 {
            if keepsHighYoYo(me, him, g, lasted, time) { return adopt(.highYoYo, at: time) }
            if keepsLowYoYo(me, him, g, lasted, time) && !(isOnTarget && error < 0.15) { return adopt(.lowYoYo, at: time) }
        }
        chosenMissile = missileToUse(me, craft, view, him, g)
        if chosenMissile != nil { return adopt(.missileRun, at: time) }
        adopt(isOnTarget ? .gunRun : .pursue, at: time)
    }

    /// Just after a head-on pass, turning after him makes a race of turn rates. Turning the other way makes
    /// a race of turn radii, which the slower and tighter aircraft wins.
    private mutating func planMerge(_ me: OwnShip, _ g: Geometry, _ time: Double) {
        let hasJustPassed = g.range < 500 && g.offNose > 1.6 && g.aspect < 1.2 && g.closure < 0
        guard hasJustPassed, style > 0.65, time - mergedAt > 8 else { return }
        mergedAt = time
        mergeTurn = simd_dot(g.line, Bearing.right(of: me.heading)) >= 0 ? -1 : 1
    }

    /// Speed is about to carry me past him while he turns.
    private func keepsHighYoYo(_ me: OwnShip, _ him: Sighting, _ g: Geometry, _ lasted: Double, _ time: Double) -> Bool {
        if manoeuvre == .highYoYo { return lasted < 1 || lasted < 4 && g.closure > 5 && g.offNose < 1.9 }
        // Close behind and still coming on: up, or into him.
        if g.aspect < 0.7 && g.offNose < 0.7 && g.closure > 6 && g.range < 25 + 2.5 * g.closure { return true }
        guard time - lastYoYo > 5, me.speed > 1.05 * him.speed else { return false }
        return g.range < 1_000 && g.range > 120 && g.closure > 0.22 * g.range
            && g.aspect > 0.55 && g.aspect < 1.9 && g.offNose > 0.2 && g.offNose < 1.3
    }

    /// Behind him in a turn, but not gaining: dive across the inside of the circle.
    private func keepsLowYoYo(_ me: OwnShip, _ him: Sighting, _ g: Geometry, _ lasted: Double, _ time: Double) -> Bool {
        let room = me.position.y - ground.groundAhead
        if manoeuvre == .lowYoYo { return room > 350 && (lasted < 1.2 || lasted < 3.5 && g.closure < 30 && g.offNose > 0.15) }
        guard time - lastYoYo > 5, room > 700, him.position.y > me.position.y - 150 else { return false }
        return g.range > 300 && g.range < 1_800 && g.closure < 8
            && g.aspect < 1.4 && g.offNose > 0.3 && g.offNose < 1.3 && me.speed < 1.15 * speedFloor
    }

    private func canOutrun(_ attacker: Sighting, _ me: OwnShip) -> Bool {
        guard let mine, let chaser, skill.energySense > 0.3 else { return false }
        return mine.topSpeed > 1.1 * chaser.topSpeed && me.speed > 0.95 * attacker.speed
    }

    /// Whether to leave the turn and come back with more speed or height.
    private func shouldExtend(_ me: OwnShip, _ him: Sighting, _ g: Geometry, _ time: Double) -> Bool {
        guard let mine, skill.energySense > 0.3 else { return false }
        let lasted = time - manoeuvreSince
        let hisEnergy = him.position.y + him.speed * him.speed / (2 * standardGravity)
        // Far enough to turn round before he arrives.
        let farEnough = 180 / mine.sustainedTurn * him.speed + 500
        if manoeuvre == .extend {
            let isLeftAlone = g.hisOffNose > 1 && me.energyHeight > hisEnergy + 200 && g.range > 0.5 * farEnough
            let isReady = g.range > farEnough || isLeftAlone
            let isChased = g.hisOffNose < 0.5 && g.closure < 0
            return lasted < 2 || lasted < (isChased ? 90 : 25) && !isReady
        }
        guard g.range < farEnough * 0.6 else { return false }
        // Heavy and fast: after the pass, or when the turn has eaten the speed, go straight through.
        if style < 0.35 {
            let isPassing = g.aspect > 1.3 && g.offNose > 1.1 && g.range < 900
            let turnTime = g.offNose.degrees / mine.sustainedTurn
            let isSpent = me.speed < speedFloor && g.offNose > 0.5 && turnTime > g.range / max(g.closure, 20)
            if isPassing || isSpent { return true }
        }
        // Anyone: slow, low, and not about to shoot.
        return me.speed < 0.72 * speedFloor && me.energyHeight < hisEnergy - 250 && g.offNose > 0.8 && g.range > 400
    }
}

// MARK: - Steering

extension FighterPilot {
    mutating func steer(_ me: OwnShip, _ craft: Combatant, _ view: BattleView, dt: Double, command: inout PilotCommand) -> FlightGoal {
        if ground.isRecovering { return ground.recovery(me) }
        var goal = steerFreely(me, craft, view, dt: dt, command: &command)
        // A torn wing does not take the full load any more.
        goal.maxLoad = min(goal.maxLoad, craft.spec.aero.maxG * strength)
        return goal
    }

    private mutating func steerFreely(
        _ me: OwnShip, _ craft: Combatant, _ view: BattleView, dt: Double, command: inout PilotCommand
    ) -> FlightGoal {
        if let avoidance, manoeuvre == .avoidCollision {
            var goal = FlightGoal()
            goal.turn = avoidance * (standardGravity * me.maxLoad)
            goal.maxLoad = me.maxLoad
            return goal
        }

        switch manoeuvre {
        case .recoverStall: return recoverStall(me)
        case .evadeMissile: return evadeMissile(me, craft, view)
        case .cruise: return cruise(me, craft, view, dt: dt)
        default: break
        }
        // Defence is about the attacker, everything else about the target.
        let isDefending = manoeuvre == .breakTurn || manoeuvre == .jink
        guard let id = isDefending ? threat ?? target : target, let contact = lookout.contact(id) else {
            return cruise(me, craft, view, dt: dt)
        }
        let him = lookout.sighting(of: contact, in: view)
        if id == target { watchTurn(of: him, isInSight: contact.inSight, at: view.time, dt: dt) }
        return fight(him, me, craft, view, command: &command)
    }

    /// Estimates how the target is turning. It takes a reaction time to notice a change.
    private mutating func watchTurn(of him: Sighting, isInSight: Bool, at time: Double, dt: Double) {
        let share = min(1, dt / max(skill.reaction, 0.1))
        guard isInSight else {
            hisAcceleration -= hisAcceleration * share
            hisLast = nil
            return
        }
        // After looking away, for whatever reason, the difference since then is no measure of his turn.
        if let last = hisLast, time - last.time < 1.5 * dt {
            hisAcceleration += ((him.velocity - last.velocity) / dt - hisAcceleration) * share
        }
        hisLast = (him.velocity, time)
    }

    private mutating func fight(
        _ him: Sighting, _ me: OwnShip, _ craft: Combatant, _ view: BattleView, command: inout PilotCommand
    ) -> FlightGoal {
        let g = Geometry(me, him)
        var goal: FlightGoal
        switch manoeuvre {
        case .gunRun: goal = gunRun(him, g, me, craft, view, command: &command)
        case .highYoYo: goal = highYoYo(him, g, me)
        case .lowYoYo: goal = lowYoYo(him, g, me)
        case .breakTurn: goal = breakTurn(him, g, me, view)
        case .jink: goal = jink(me, view)
        case .scissors: goal = scissors(him, g, me)
        case .extend: goal = extend(him, g, me)
        case .missileRun: goal = missileRun(g, him, me, craft, view, command: &command)
        case .guideMissile: goal = guideMissile(g, him, me)
        default: goal = pursue(him, g, me, time: view.time)
        }
        usePower(&goal, me)
        return goal
    }

    /// Emergency power is short-lived, so a pilot saves it for when it matters.
    private func usePower(_ goal: inout FlightGoal, _ me: OwnShip) {
        guard goal.throttle > 0.99, let mine else { return }
        let isPressed = [.breakTurn, .jink, .extend, .lowYoYo].contains(manoeuvre)
        let reserve = isPressed ? 0 : 40.0
        let needsSpeed = isPressed || me.speed < 0.9 * mine.topSpeed
        goal.emergencyPower = needsSpeed && me.emergencyLeft > reserve && me.fuelFraction > 0.12
    }

    /// Combat flaps help an aircraft that is turning at its lift limit and slowly.
    private func combatFlaps(_ me: OwnShip) -> Double {
        guard let mine, style > 0.4, skill.energySense > 0.3 else { return 0 }
        return me.speed < 0.95 * mine.sustainedTurnSpeed && me.speed < 1.9 * me.stallSpeed ? 0.35 : 0
    }

    // MARK: Attack

    /// Range at which this pilot opens fire on this type. Big targets and fast shells allow more.
    func gunRange(_ target: AircraftSpec) -> Double {
        guard let sight else { return 0 }
        return skill.openFireRange * (sight.muzzleVelocity / 800).clamped(0.7, 1.3) * (target.length / 10).squareRoot().clamped(0.9, 1.6)
    }

    /// Where the pilot believes the guns have to point.
    func gunLead(_ me: OwnShip, _ him: Sighting) -> (direction: Vec3, time: Double)? {
        guard let sight, let aim = sight.aim(
            from: me.position, velocity: me.velocity, up: me.up, at: him.position, velocity: him.velocity, acceleration: hisAcceleration
        ) else { return nil }
        let line = simd_normalize(him.position - me.position)
        let judged = line + (aim.direction - line) * leadScale
        let right = me.attitude.act(BodyAxis.right)
        return (simd_normalize(judged + right * aimOffset.x + me.up * aimOffset.y), aim.time)
    }

    private func gunRun(
        _ him: Sighting, _ g: Geometry, _ me: OwnShip, _ craft: Combatant, _ view: BattleView, command: inout PilotCommand
    ) -> FlightGoal {
        guard let target, let lead = gunLead(me, him) else { return pursue(him, g, me, time: view.time) }
        var goal = FlightGoal()
        // The sight line turns at this rate, and the nose has to turn with it.
        let rate = simd_cross(g.line, him.velocity - me.velocity) / g.range
        goal.turn = me.turn(noseToward: lead.direction, rate: rate, gain: 2.2)
        goal.maxLoad = me.maxLoad * skill.gUse
        // Rudder for the last degree or two.
        let body = me.attitude.inverse.act(lead.direction)
        let sideways = atan2(body.x, -body.z)
        if abs(sideways) < 0.08 { goal.yaw = (sideways / 8.0.radians * 0.8).clamped(-0.5, 0.5) }
        manageClosure(&goal, him, g, me)

        let spec = view.combatants[target].spec
        let error = Bearing.angle(me.nose, lead.direction)
        let picture = skill.triggerSlack * (0.4 * spec.length / g.range + 0.003)
        let hasRounds = craft.roundsLeft.contains { $0 > 0 }
        // A pilot who sits behind the target but cannot get closer takes the longer shot in the end.
        let patience = smoothstep(view.time - runSince, edge0: 2, edge1: 6)
        let reach = gunRange(spec) * lerp(1, 1.5, patience)
        if hasRounds && g.range < reach && error < picture && !isFriendInLine(me, g, view) {
            command.firesGuns = true
        }
        return goal
    }

    /// Whether a friend is in or near the line of fire.
    private func isFriendInLine(_ me: OwnShip, _ g: Geometry, _ view: BattleView) -> Bool {
        for contact in lookout.contacts where !contact.isEnemy {
            let offset = lookout.sighting(of: contact, in: view).position - me.position
            let range = simd_length(offset)
            if range < g.range + 400 && Bearing.angle(me.nose, offset) < 0.03 + 15 / max(range, 15) { return true }
        }
        return false
    }

    /// Behind a target, arrive at firing distance with its speed. Elsewhere, full power.
    private func manageClosure(_ goal: inout FlightGoal, _ him: Sighting, _ g: Geometry, _ me: OwnShip) {
        guard g.aspect < 1.2, g.offNose < 0.9 else { return }
        let station = 170.0
        // The engine takes its time to spool down, and the range shrinks meanwhile.
        let spare = g.range - station - max(0, g.closure) * me.throttleLag
        // What the drag alone can still brake off before getting there.
        let braking = me.drag / me.mass * 0.7
        let closing = spare > 0 ? (2 * braking * spare).squareRoot() : 0.2 * spare
        let wanted = max(him.speed + closing, 1.3 * me.stallSpeed)
        goal.throttle = me.throttle(forSpeed: wanted, gain: 0.5)
        goal.airbrake = me.speed > wanted + 10
    }

    /// Climb angle that trades surplus speed for height, or height for missing speed, during a hard turn.
    private func energySlope(_ me: OwnShip, floor: Double) -> Double {
        ((me.speed - 1.1 * floor) / floor).clamped(-0.25, 0.3) * skill.energySense
    }

    /// Flattens a climb that would leave the aircraft hanging without speed.
    private func affordable(_ direction: Vec3, _ me: OwnShip, floor: Double) -> Vec3 {
        let steady = asin(((me.fullThrust - me.drag) / (me.mass * standardGravity)).clamped(0, 0.5))
        let zoom = smoothstep(me.speed, edge0: floor, edge1: 1.6 * floor)
        let steepest = lerp(steady, 1.3, zoom)
        guard asin(direction.y.clamped(-1, 1)) > steepest else { return direction }
        return (direction.horizontal ?? me.heading) * cos(steepest) + Bearing.up * sin(steepest)
    }

    /// Small corrections go straight for the direction. A turn of more than about 60 degrees goes round
    /// level or on the slope that suits the speed, because pulling straight across wastes height or speed.
    private func hardTurn(toward direction: Vec3, _ me: OwnShip, floor: Double, time: Double) -> Vec3 {
        let direct = me.turn(toward: direction)
        let share = smoothstep(Bearing.angle(me.course, direction), edge0: 0.6, edge1: 1.2)
        guard share > 0 else { return direct }
        let right = Bearing.right(of: me.heading)
        var side = simd_dot(direction, right)
        if abs(side) < 0.1 { side = simd_dot(me.up, right) }    // straight behind: keep turning as banked
        let slope = energySlope(me, floor: floor) + 0.4 * asin(direction.y.clamped(-1, 1))
        if time - mergedAt < 4 { side = mergeTurn }
        let round = right * (side >= 0 ? cos(slope) : -cos(slope)) + Bearing.up * sin(slope)
        let turn = me.turn(toward: ground.keepingClear(round, me, margin: 100))
        return direct * (1 - share) + turn * share
    }

    private func pursue(_ him: Sighting, _ g: Geometry, _ me: OwnShip, time: Double) -> FlightGoal {
        var goal = FlightGoal()
        let floor = speedFloor(against: him, g)
        goal.maxLoad = loadLimit(me, floor: floor)
        let near = me.speed * 9
        let hisTurn = simd_length(hisAcceleration) / max(him.speed, 1)
        var place = him.position
        if g.range > near {
            // Far away: fly to where he will be. While he turns, that is anyone's guess, so go straight for him.
            let ahead = min(g.range / max(g.closure, 0.6 * me.speed), 14)
            place += him.velocity * min(ahead, 0.25 / max(hisTurn, 0.01))
            // Nose to nose, pass to one side: that leaves room to start the turn before he does.
            if g.offNose < 0.5 && g.aspect > 2.7 {
                var beside = me.position - him.position
                beside -= him.course * simd_dot(beside, him.course)
                let side = (simd_length(beside) > 5 ? beside : Bearing.right(of: me.heading)).horizontal ?? me.up
                place += side * 250 * skill.energySense
            }
        } else {
            // Will I be past him before I have turned onto his course? Then go for the place he is leaving,
            // to arrive behind him. With time in hand, cut the corner instead.
            let myTurn = standardGravity * max(goal.maxLoad, 1.5) / me.speed
            let turnTime = g.aspect / max(myTurn - hisTurn, 0.35 * myTurn)
            let passTime = g.range / max(g.closure, 5)
            let spare = (1 - turnTime / passTime).clamped(-1, 1)
            if spare > 0 {
                place += him.velocity * (spare * 0.55 * g.range / me.speed)
            } else {
                // Only when close: further out it would give away the angle already won.
                let radius = me.speed * me.speed / (standardGravity * max(me.maxLoad * skill.gUse, 1.5))
                let isClose = 1 - smoothstep(g.range, edge0: radius, edge1: 3 * radius)
                place += him.course * (spare * isClose * min(lerp(1.2, 0.8, style) * radius, 0.5 * g.range))
            }
        }
        // Arrive with height in hand.
        if g.range > near { place.y += min(400, 0.08 * g.range) * lerp(1.6, 0.2, style) }
        let direction = affordable(simd_normalize(place - me.position), me, floor: floor)
        goal.turn = hardTurn(toward: ground.keepingClear(direction, me, margin: 100), me, floor: floor, time: time)
        goal.flaps = combatFlaps(me)
        manageClosure(&goal, him, g, me)
        return goal
    }

    private func highYoYo(_ him: Sighting, _ g: Geometry, _ me: OwnShip) -> FlightGoal {
        var goal = FlightGoal()
        let place = him.position - him.course * 120 + Bearing.up * (0.5 * g.range + 100)
        goal.turn = me.turn(toward: simd_normalize(place - me.position))
        goal.maxLoad = loadLimit(me, floor: speedFloor(against: him, g))
        return goal
    }

    private func lowYoYo(_ him: Sighting, _ g: Geometry, _ me: OwnShip) -> FlightGoal {
        var goal = FlightGoal()
        let place = him.position + him.velocity * 1.5 - Bearing.up * (0.3 * g.range)
        let direction = ground.keepingClear(simd_normalize(place - me.position), me, margin: 200)
        goal.turn = me.turn(toward: direction)
        goal.maxLoad = max(me.sustainedLoad, 0.8 * loadLimit(me, floor: speedFloor(against: him, g)))
        return goal
    }

    // MARK: Defence

    private func breakTurn(_ him: Sighting, _ g: Geometry, _ me: OwnShip, _ view: BattleView) -> FlightGoal {
        var goal = FlightGoal()
        goal.turn = hardTurn(toward: g.line, me, floor: speedFloor, time: view.time)
        goal.turn *= standardGravity * me.maxLoad / max(simd_length(goal.turn), 1)
        // Everything at first. If that does not do it, a turn that can be kept up.
        let isLong = view.time - manoeuvreSince > 4 && me.speed < speedFloor * 0.8
        goal.maxLoad = isLong ? max(1.15 * me.sustainedLoad, 0.75 * me.maxLoad) * skill.gUse : me.maxLoad * skill.gUse
        goal.flaps = combatFlaps(me)
        return goal
    }

    /// Sharp changes of direction that no attacker can predict.
    private mutating func jink(_ me: OwnShip, _ view: BattleView) -> FlightGoal {
        if view.time > jinkUntil || wing == nil {
            let right = Bearing.right(of: me.heading)
            let goesRight = wing.map { simd_dot($0, right) < 0 } ?? Bool.random(using: &random)
            let room = me.position.y - ground.groundAhead
            wing = right * (goesRight ? 1 : -1) + Bearing.up * Double.random(in: (room > 500 ? -0.6 : 0)...0.5, using: &random)
            jinkUntil = view.time + Double.random(in: 1.0...2.2, using: &random)
        }
        var goal = FlightGoal()
        goal.turn = (wing ?? me.up) * (standardGravity * me.maxLoad)
        goal.maxLoad = me.maxLoad * skill.gUse
        return goal
    }

    /// Side by side, the slower one ends up behind. Turn into him each time he crosses, with the power back.
    private func scissors(_ him: Sighting, _ g: Geometry, _ me: OwnShip) -> FlightGoal {
        var goal = FlightGoal()
        let place = him.position - him.course * min(200, 0.6 * g.range)
        let direction = ground.keepingClear(simd_normalize(place - me.position), me, margin: 100)
        goal.turn = me.turn(toward: direction, gain: 2.5)
        goal.maxLoad = me.maxLoad * skill.gUse
        let isAhead = simd_dot(g.line, me.course) < 0.3
        let canSlow = me.speed > 1.5 * me.stallSpeed && me.speed > 0.9 * him.speed
        if isAhead && canSlow {
            goal.throttle = 0.2
            goal.airbrake = true
        }
        if me.speed < 2 * me.stallSpeed { goal.flaps = 0.5 }
        return goal
    }

    private func extend(_ him: Sighting, _ g: Geometry, _ me: OwnShip) -> FlightGoal {
        var goal = FlightGoal()
        let top = mine?.topSpeed ?? 150
        // Away from him, but without spending speed on a turn to get there.
        let away = (-g.line).horizontal ?? me.heading
        let level = (me.heading + away * 0.5).horizontal ?? me.heading
        // Dive a little to gather speed, then turn it into height.
        let isClear = smoothstep(g.range, edge0: 700, edge1: 1_600)      // no climbing in front of his guns
        let excess = (me.speed - lerp(0.9, 0.75, isClear) * top) / (0.2 * top)
        let slope = excess > 0 ? min(excess, 1) * 25.0.radians * isClear : max(excess, -1) * 10.0.radians
        let direction = ground.keepingClear(level * cos(slope) + Bearing.up * sin(slope), me, margin: 250)
        goal.turn = me.turn(toward: direction, gain: 0.8)
        goal.maxLoad = max(1.5, min(2.5, me.sustainedLoad * 0.8))
        return goal
    }

    private func recoverStall(_ me: OwnShip) -> FlightGoal {
        var goal = FlightGoal()
        let room = me.position.y - ground.groundAhead
        let slope = room > 300 ? 25.0.radians : 8.0.radians
        goal.turn = me.turn(toward: me.heading * cos(slope) - Bearing.up * sin(slope), gain: 1.2)
        // An unloaded wing flies again at once.
        goal.maxLoad = 0.5 * me.maxLoad
        goal.emergencyPower = true
        return goal
    }
}

// MARK: - Missiles

extension FighterPilot {
    /// The missile for this moment, if the target is well inside what it can do. A poor pilot shoots at the edges.
    /// The nose may still be some way off; `missileRun` sees to that.
    private func missileToUse(_ me: OwnShip, _ craft: Combatant, _ view: BattleView, _ him: Sighting, _ g: Geometry) -> Int? {
        guard view.time >= nextLaunch, let target, lookout.contact(target)?.inSight == true else { return nil }
        guard Bearing.angle(me.nose, g.line) < 0.5 else { return nil }
        // One at a time: wait and see what the last one does.
        guard !view.missiles.contains(where: { $0.shooter == craft.id && $0.target == target }) else { return nil }
        for (index, load) in craft.spec.missiles.enumerated() where craft.missilesLeft[index] > 0 {
            let missile = load.missile
            let judgement = skill.energySense
            // Thin air lets a missile coast further, and a target flying toward it comes part of the way.
            let thinAir = pow(Atmosphere.at(altitude: me.position.y).sigma, -0.5)
            let reach = missile.maxRange * thinAir * (missile.rearAspectOnly ? 1 : lerp(1, 1.8, g.aspect / .pi))
            let closest = (missile.minRange + 1.5 * max(0, g.closure)) * lerp(0.9, 1.15, judgement)
            let isInRange = g.range > closest && g.range < reach * lerp(1, 0.75, judgement)
            let isBehind = !missile.rearAspectOnly || g.aspect < lerp(0.9, 0.55, judgement)
            guard isInRange, isBehind, !isFriendNear(g.line, within: 0.15, range: g.range + 800, me, view) else { continue }
            // With some training a pilot also knows when the sun or the ground behind the target blinds the seeker.
            if skill.energySense > 0.3 {
                let refusal = view.missileShot(by: craft.id, index: index, at: target).refusal
                if refusal == .sunInSeeker || refusal == .groundClutter { continue }
            }
            return index
        }
        return nil
    }

    /// Holds the nose on the target, eases the pull to what the launch rail allows, and lets go once the seeker has it.
    private mutating func missileRun(
        _ g: Geometry, _ him: Sighting, _ me: OwnShip, _ craft: Combatant, _ view: BattleView, command: inout PilotCommand
    ) -> FlightGoal {
        guard let index = chosenMissile else { return guideMissile(g, him, me) }
        let missile = craft.spec.missiles[index].missile
        let sightLine = simd_cross(g.line, him.velocity - me.velocity) / g.range
        let offBoresight = Bearing.angle(me.nose, g.line).degrees

        var goal = FlightGoal()
        goal.turn = me.turn(noseToward: g.line, rate: sightLine, gain: 2)
        goal.maxLoad = loadLimit(me, floor: speedFloor(against: him, g))
        if offBoresight < 5 { goal.maxLoad = min(goal.maxLoad, 0.8 * missile.maxLaunchG) }

        let hasLock = offBoresight < 0.75 * missile.seekerHalfAngle
            && abs(craft.flight.readout.loadFactor) < 0.9 * missile.maxLaunchG
            && simd_length(sightLine).degrees < 0.6 * missile.trackingRate
        guard hasLock else {
            lockedSince = nil
            return goal
        }
        let since = lockedSince ?? view.time
        lockedSince = since
        // Listen for the seeker's tone, then launch.
        guard view.time - since >= 0.3 + 0.5 * skill.reaction else { return goal }
        command.launchesMissile = true
        command.missileIndex = index
        nextLaunch = view.time + 3 + Double.random(in: 0...2, using: &random)
        lockedSince = nil
        chosenMissile = nil
        return goal
    }

    private func isFriendNear(_ line: Vec3, within spread: Double, range: Double, _ me: OwnShip, _ view: BattleView) -> Bool {
        lookout.contacts.contains { contact in
            guard !contact.isEnemy else { return false }
            let offset = lookout.sighting(of: contact, in: view).position - me.position
            return simd_length(offset) < range && Bearing.angle(line, offset) < spread
        }
    }

    private func isGuiding(_ craft: Combatant, _ view: BattleView) -> Bool {
        view.missiles.contains {
            guard $0.shooter == craft.id, $0.target == target, case .semiActiveRadar = $0.spec.guidance else { return false }
            return true
        }
    }

    private func guideMissile(_ g: Geometry, _ him: Sighting, _ me: OwnShip) -> FlightGoal {
        var goal = FlightGoal()
        let rate = simd_cross(g.line, him.velocity - me.velocity) / g.range
        goal.turn = me.turn(noseToward: g.line, rate: rate, gain: 1.2)
        goal.maxLoad = loadLimit(me, floor: speedFloor)
        goal.throttle = 0.85
        return goal
    }

    /// The missile that is coming for me, as far as eyes can tell: it is close, and flying my way.
    private func incoming(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) -> (line: Vec3, timeLeft: Double, isInView: Bool)? {
        var worst: (line: Vec3, timeLeft: Double, isInView: Bool)?
        for missile in view.missiles {
            // Not my own, nor a friend's. Ground launchers are nobody in the list of aircraft.
            if view.combatants.indices.contains(missile.shooter), view.combatants[missile.shooter].side == craft.side { continue }
            let offset = missile.position - me.position
            let range = simd_length(offset)
            // The smoke trail shows from afar.
            guard range < 5_000, range > 1 else { continue }
            let line = offset / range
            let isInView = Lookout.attention(toward: me.attitude.inverse.act(line)) > 0
            guard Bearing.angle(missile.velocity, -offset) < 0.45 else { continue }
            let closing = simd_dot(missile.velocity - me.velocity, -line)
            guard closing > 30 else { continue }
            let left = range / closing
            if left < (worst?.timeLeft ?? 12) { worst = (line, left, isInView) }
        }
        return worst
    }

    private mutating func noticesMissile(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) -> Bool {
        guard !view.missiles.isEmpty, let threat = incoming(me, craft, view) else { return false }
        // Once seen it is watched. Until then each look is a matter of luck and care.
        if manoeuvre == .evadeMissile || view.time - missileSeenAt < 2 { return true }
        var chance = lerp(0.06, 0.35, skill.awareness)
        if !threat.isInView {
            // Hidden behind the tail. A friend nearby may call it out; alone, a careful pilot swings the tail now and then.
            let hasCompany = view.combatants.contains {
                $0.side == craft.side && $0.id != craft.id && $0.status == .flying && simd_distance($0.position, me.position) < 3_000
            }
            chance = (hasCompany ? 0.04 : 0) + 0.04 * skill.awareness * skill.awareness
        }
        guard Double.random(in: 0..<1, using: &random) < chance else { return false }
        missileSeenAt = view.time
        return true
    }

    /// Far off, turn side on so that the missile has to lead. Close in, break as hard as possible into it.
    private func evadeMissile(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) -> FlightGoal {
        var goal = FlightGoal()
        goal.maxLoad = me.maxLoad * skill.gUse
        guard let threat = incoming(me, craft, view) else {
            goal.turn = me.up * (standardGravity * me.maxLoad)
            return goal
        }
        if threat.timeLeft > 3.2 {
            var beam = me.heading - threat.line * simd_dot(me.heading, threat.line)
            if simd_length(beam) < 0.1 { beam = Bearing.right(of: threat.line.horizontal ?? me.heading) }
            var direction = simd_normalize(beam)
            direction.y -= 0.15
            goal.turn = me.turn(toward: ground.keepingClear(simd_normalize(direction), me, margin: 200), gain: 2)
        } else {
            var toward = threat.line - me.course * simd_dot(me.course, threat.line)
            if simd_length(toward) < 0.1 { toward = me.up }
            goal.turn = simd_normalize(toward) * (standardGravity * me.maxLoad)
        }
        return goal
    }
}
