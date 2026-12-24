import Foundation
import simd

/// What a fighter pilot is doing at the moment.
public enum Manoeuvre: String, CaseIterable, Sendable {
    case cruise                // nobody to fight: following orders or the leader
    case pursue                // lead, pure or lag pursuit, as the geometry asks
    case gunRun                // nose on the lead point
    case missileRun            // nose on the target until the seeker has it
    case highYoYo              // too fast to stay behind: over the top
    case lowYoYo               // cannot bring the nose to bear: cut the corner below
    case breakTurn             // an attacker is in or near firing position
    case jink                  // the break did not shake it off
    case scissors              // the attacker overshot: reversals to get behind
    case extend                // out of energy or out of position: away, then up
    case evadeMissile
    case guideMissile          // keeps the nose on the target for a radar missile
    case recoverStall
    case avoidGround
    case avoidCollision
}

/// Flies a fighter: finds a target it can see, fights to the strengths of its aircraft, and follows orders.
///
/// Work is spread over time: eyes 5 times a second, decisions 10 times, and only the steering
/// that follows a moving target on every step.
public struct FighterPilot: PilotBrain {
    public let skill: PilotSkill
    public internal(set) var order: MissionOrder
    /// Sent off the leader's wing by an order in flight, until those targets are gone.
    var isDetached = false
    /// Flies on this aircraft's wing and guards it.
    public var leader: CombatantID?
    /// Place on the leader's wing, metres: x right, y up, z behind.
    public var slot: Vec3
    /// Where to go with empty guns, little fuel or heavy damage. Nil stays and does its best.
    public var home: Vec3?

    public internal(set) var manoeuvre = Manoeuvre.cruise
    public internal(set) var target: CombatantID?

    // Eyes and hands.
    var random: SeededRandom
    var lookout = Lookout()
    var ground = GroundWatch()
    var hands = Hands()
    var station = StationKeeper()
    var elbowRoom = Vec3.zero        // see BattleView.elbowRoom
    var tick = 0

    // The aircraft types in this fight.
    var sight: LeadSight?
    var radarRange = 0.0
    var qualities: [QualitiesKey: FightingQualities] = [:]
    var mine: FightingQualities?
    var his: FightingQualities?
    var chaser: FightingQualities?   // the one that threatens me, not always my target

    // Decisions in progress.
    var proposed = Manoeuvre.cruise
    var proposedSince = 0.0
    var manoeuvreSince = 0.0
    var runSince = 0.0               // when the present gun run began
    var lastYoYo = -100.0
    var threat: CombatantID?
    var lastHealth = 0.0
    var avoidance: Vec3?
    var wing: Vec3?                   // last known way to turn when jinking
    var jinkUntil = 0.0
    var fix: RadioFix?
    var beenHitAt = -100.0

    // Judgement drifts: nobody flies equally well all the time, a novice least of all.
    var pullShare = 1.0
    var floorShare = 1.0
    var mergeTurn = 0.0              // -1 or +1 while committed to a side after a head-on pass
    var mergedAt = -100.0

    // Aim.
    var aimOffset = SIMD2<Double>.zero
    var leadScale = 1.0
    var hisLast: (velocity: Vec3, time: Double)?
    var hisAcceleration = Vec3.zero

    // Missiles.
    var chosenMissile: Int?
    var lockedSince: Double?
    var nextLaunch = 0.0
    var missileSeenAt = -100.0       // one coming at me
    var strength = 1.0               // of the airframe, less when it is shot up

    struct QualitiesKey: Hashable, Sendable {
        let spec: String
        let band: Int
    }

    /// The ground controller's rough word on where the enemy is.
    struct RadioFix: Sendable {
        let place: Vec3
        let velocity: Vec3
        let time: Double
    }

    public init(
        skill: PilotSkill, seed: UInt64, order: MissionOrder = .attackAnything,
        leader: CombatantID? = nil, slot: Vec3 = Vec3(200, 20, 150), home: Vec3? = nil
    ) {
        self.skill = skill
        self.order = order
        self.leader = leader
        self.slot = slot
        self.home = home
        random = SeededRandom(seed: seed)
    }

    public mutating func receive(_ order: MissionOrder) {
        self.order = order
        if case .intercept = order { isDetached = true } else { isDetached = false }
        fix = nil
    }

    // MARK: One step

    static let thinkEvery = 12       // steps, 10 Hz
    static let lookEvery = 24        // steps, 5 Hz

    public mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand {
        let craft = view.combatants[id]
        let me = OwnShip(craft.flight)
        if tick == 0 { getReady(craft) }

        // The offset keeps a group from doing its heavy thinking all on the same step.
        let beat = tick + id * 5
        if tick == 0 || beat % Self.lookEvery == 0 {
            lookout.look(me, id: id, in: view, skill: skill, radarRange: radarRange, random: &random)
        }
        if tick == 0 || beat % Self.thinkEvery == 6 {
            think(me, craft, view)
        }
        tick += 1

        var command = PilotCommand()
        command.target = target
        let goal = steer(me, craft, view, dt: dt, command: &command)
        command.flight = hands.move(toward: me.controls(for: goal), lag: skill.handLag, dt: dt)
        command.ejects = shouldEject(me, craft)
        return command
    }

    private mutating func getReady(_ craft: Combatant) {
        sight = LeadSight(guns: craft.spec.guns)
        // An aircraft that guides missiles by radar can also search with it.
        let carriesRadarMissile = craft.spec.missiles.contains {
            if case .semiActiveRadar = $0.missile.guidance { return true } else { return false }
        }
        radarRange = carriesRadarMissile ? 30_000 : 0
        lastHealth = Self.health(craft.damage)
    }

    private static func health(_ damage: Damage) -> Double {
        damage.structure + damage.engine + damage.controls + damage.leftWing + damage.rightWing + damage.pilot
    }

    // MARK: Thinking

    /// Height the pilot keeps between a pull-out and the ground, m.
    var groundMargin: Double { lerp(70, 45, skill.energySense) }

    private mutating func think(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) {
        ground.look(me, spec: craft.spec, terrain: view.terrain, time: view.time, margin: groundMargin)
        driftSkill()
        noticeHits(me, craft, view)
        strength = lerp(0.5, 1, max(0, min(craft.damage.structure, craft.damage.leftWing, craft.damage.rightWing)))
        if (tick / Self.thinkEvery) % 5 == 0 || target == nil || !isAlive(target, view) {
            chooseTarget(me, craft, view)
        }
        threat = worstThreat(me, craft, view)
        learnTypes(me, craft, view)
        avoidance = collisionCourse(me, craft, view)
        elbowRoom = view.elbowRoom(for: craft.id, me)
        decide(me, craft, view)
    }

    /// The aim wanders slowly around the right spot, further for a poor shot. So does judgement.
    private mutating func driftSkill() {
        let keep = 0.93                  // per think: a wander of about 1.5 s
        let kick = skill.aimError * (1 - keep * keep).squareRoot()
        aimOffset = aimOffset * keep + SIMD2(gaussian(), gaussian()) * kick
        if Double.random(in: 0..<1, using: &random) < 0.05 {
            leadScale = 1 - skill.leadError * Double.random(in: -0.4...1, using: &random)
        }
        if Double.random(in: 0..<1, using: &random) < 0.015 {
            let spread = lerp(0.30, 0.06, skill.energySense)
            pullShare = 1 - Double.random(in: 0...spread, using: &random)
            floorShare = 1 + Double.random(in: -spread...spread, using: &random)
        }
    }

    private mutating func gaussian() -> Double {
        let u = Double.random(in: 1e-9..<1, using: &random)
        let v = Double.random(in: 0..<1, using: &random)
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }

    /// Being hit tells even a careless pilot that someone is behind.
    private mutating func noticeHits(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) {
        let health = Self.health(craft.damage)
        defer { lastHealth = health }
        guard health < lastHealth - 1e-6 else { return }
        beenHitAt = view.time
        var shooter: (id: CombatantID, off: Double)?
        for other in view.combatants.indices where isAlive(other, view) && view.combatants[other].side != craft.side {
            let line = me.position - view.combatants[other].position
            let off = Bearing.angle(view.combatants[other].attitude.act(BodyAxis.forward), line)
            if simd_length(line) < 1_500 && off < 0.35 && off < (shooter?.off ?? .infinity) { shooter = (other, off) }
        }
        if let shooter { lookout.warn(of: shooter.id, in: view) }
    }

    func isAlive(_ id: CombatantID?, _ view: BattleView) -> Bool {
        guard let id, view.combatants.indices.contains(id) else { return false }
        return view.combatants[id].status == .flying
    }

    /// An aircraft acts on a new contact only after the pilot's reaction time.
    func hasRegistered(_ contact: Contact, _ view: BattleView) -> Bool {
        view.time - contact.firstSeen >= skill.reaction
    }

    private mutating func learnTypes(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) {
        let band = Int((me.position.y / 2_500).rounded())
        mine = lookUp(craft.spec, band: band)
        if let target { his = lookUp(view.combatants[target].spec, band: band) }
        if let threat { chaser = lookUp(view.combatants[threat].spec, band: band) }
    }

    private mutating func lookUp(_ spec: AircraftSpec, band: Int) -> FightingQualities {
        let key = QualitiesKey(spec: spec.id, band: band)
        if let known = qualities[key] { return known }
        let fresh = FightingQualities(spec: spec, altitude: Double(max(band, 0)) * 2_500)
        qualities[key] = fresh
        return fresh
    }

    // MARK: Targets and threats

    /// 0 harmless ... 1 in firing position on the victim.
    static func menace(from attacker: Sighting, to position: Vec3, velocity: Vec3) -> Double {
        let line = position - attacker.position
        let range = simd_length(line)
        guard range < 1_800 else { return 0 }
        let offNose = Bearing.angle(attacker.nose, line)
        // From ahead, a threat is mutual and short.
        let fromBehind = Bearing.angle(velocity, line) < 1.75 ? 1.0 : 0.35
        return fromBehind * (1 - smoothstep(offNose, edge0: 0.2, edge1: 0.75)) * (1 - smoothstep(range, edge0: 700, edge1: 1_800))
    }

    var isGoingHome: Bool { if case .goHome = order { return true } else { return false } }

    /// The leader whose wing this pilot has to hold right now.
    func presentLeader(_ view: BattleView) -> CombatantID? {
        guard let leader, isAlive(leader, view), !isGoingHome else { return nil }
        if isDetached, case .intercept(let ids) = order, ids.contains(where: { isAlive($0, view) }) { return nil }
        return leader
    }

    private func canStillFight(_ me: OwnShip, _ craft: Combatant) -> Bool {
        let hasRounds = craft.roundsLeft.contains { $0 > 0 }
        let hasMissiles = craft.missilesLeft.contains { $0 > 0 }
        let damage = craft.damage
        let isFit = min(damage.engine, damage.controls, damage.pilot, damage.structure) > 0.35 && !damage.onFire
        return (hasRounds || hasMissiles) && isFit && me.fuelFraction > 0.08
    }

    private mutating func chooseTarget(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) {
        if home != nil, !isGoingHome, !canStillFight(me, craft), let home { order = .goHome(home) }

        let friends = lookout.contacts.filter { !$0.isEnemy && $0.inSight }
        let isOnWing = presentLeader(view) != nil
        var wards: [CombatantID] = [], listed: Set<CombatantID> = []
        if case .escort(let ids) = order { wards = ids.filter { isAlive($0, view) } }
        if case .intercept(let ids) = order { listed = Set(ids.filter { isAlive($0, view) }) }
        let guarded = [leader].compactMap { $0 }.filter { isAlive($0, view) } + wards

        var best: (id: CombatantID, score: Double)?
        for contact in lookout.contacts where contact.isEnemy && hasRegistered(contact, view) && isAlive(contact.id, view) {
            let seen = lookout.sighting(of: contact, in: view)
            let line = seen.position - me.position
            let range = simd_length(line)
            let threatToMe = Self.menace(from: seen, to: me.position, velocity: me.velocity)
            var threatToFriends = 0.0
            var nearGuarded = false
            for ward in guarded {
                let friend = view.combatants[ward]
                threatToFriends = max(threatToFriends, Self.menace(from: seen, to: friend.position, velocity: friend.velocity))
                if simd_distance(seen.position, friend.position) < 5_000 { nearGuarded = true }
            }

            // Does the order allow it? Self defence always is. With nobody left to guard or to intercept, anyone will do.
            var allowed: Bool
            switch order {
            case .attackAnything: allowed = true
            case .patrol(let center, let radius):
                let reach = contact.id == target ? 1.4 : 1
                allowed = simd_length((seen.position - center) * Vec3(1, 0, 1)) < radius * reach
            case .escort: allowed = nearGuarded || wards.isEmpty
            case .intercept: allowed = listed.isEmpty || listed.contains(contact.id)
            case .goHome: allowed = false
            }
            // A wingman does not leave to chase something far from the leader.
            if isOnWing && !nearGuarded { allowed = false }
            guard allowed || threatToMe > 0.3 || threatToFriends > 0.5 else { continue }

            var score = 4 - range / 1_500 - Bearing.angle(me.course, line) / 1.2
            score += 3 * threatToMe + 2.5 * threatToFriends
            if Bearing.angle(seen.course, line) < 1 { score += 0.7 }       // already behind it
            if contact.id == target { score += 1 }                        // changing horses costs time
            if !contact.inSight { score -= 1 }
            for friend in friends {
                let other = lookout.sighting(of: friend, in: view)
                let hisLine = seen.position - other.position
                if simd_length(hisLine) < 1_500 && Bearing.angle(other.nose, hisLine) < 0.5 { score -= 0.8 }
            }
            if score > (best?.score ?? -.infinity) { best = (contact.id, score) }
        }
        if best?.id != target {
            target = best?.id
            hisLast = nil
            hisAcceleration = .zero
        }
    }

    private func worstThreat(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) -> CombatantID? {
        var worst: (id: CombatantID, menace: Double)?
        for contact in lookout.contacts where contact.isEnemy && hasRegistered(contact, view) && isAlive(contact.id, view) {
            guard contact.inSight || view.time - contact.lastSeen < 3 else { continue }
            let seen = lookout.sighting(of: contact, in: view)
            // Only from the sides and behind; one in front is a target.
            guard Bearing.angle(me.course, seen.position - me.position) > 1.05 else { continue }
            let danger = Self.menace(from: seen, to: me.position, velocity: me.velocity)
            if danger > max(0.3, worst?.menace ?? 0) { worst = (contact.id, danger) }
        }
        return worst?.id
    }

    /// Which way to move to miss the aircraft on the closest collision course, if any.
    private func collisionCourse(_ me: OwnShip, _ craft: Combatant, _ view: BattleView) -> Vec3? {
        var soonest = Double.infinity
        var away: Vec3?
        for other in view.combatants.indices where other != craft.id && isAlive(other, view) {
            // Friends say where they are on the radio. An enemy has to be seen.
            let isEnemy = view.combatants[other].side != craft.side
            let offset = view.combatants[other].position - me.position
            guard simd_length_squared(offset) < 1_500 * 1_500, !isEnemy || lookout.contact(other)?.inSight == true else { continue }
            let drift = view.combatants[other].velocity - me.velocity
            let closing = simd_length_squared(drift)
            guard closing > 1 else { continue }
            let time = -simd_dot(offset, drift) / closing
            // A turn takes effect with the square of time, so a second or two decides.
            let horizon = isEnemy ? 1.5 : 2.5
            guard time > 0, time < min(horizon, soonest) else { continue }
            let miss = offset + drift * time
            let room = (craft.spec.length + view.combatants[other].spec.length) * (isEnemy ? 1.3 : 2)
            guard simd_length(miss) < room else { continue }
            soonest = time
            var direction = -miss
            if simd_length(direction) < 2 { direction = me.up }
            direction -= me.course * simd_dot(me.course, direction)
            away = simd_length(direction) > 1e-3 ? simd_normalize(direction) : me.up
        }
        return away
    }

    private func shouldEject(_ me: OwnShip, _ craft: Combatant) -> Bool {
        let damage = craft.damage
        guard damage.pilot > 0 else { return false }
        let height = me.position.y - ground.groundAhead
        if damage.isBreakingUp { return true }
        let isGliding = damage.engine < 0.05 || me.fuelFraction <= 0
        return (isGliding || damage.onFire && damage.structure < 0.5) && height < 700
    }
}
