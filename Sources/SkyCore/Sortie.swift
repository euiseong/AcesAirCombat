import Foundation
import simd

/// Something said on the radio, or a change the player should know about.
public struct RadioCall: Sendable {
    public enum Tone: Sendable { case neutral, good, bad }
    public let text: String
    public let tone: Tone

    public init(text: String, tone: Tone) {
        self.text = text
        self.tone = tone
    }
}

/// One mission being flown: puts the flights in the air, sends in the late ones, and keeps score.
public struct Sortie: Sendable {
    public static let tick = 1.0 / 120

    public let mission: Mission
    public private(set) var battle: Battle
    public private(set) var report: SortieReport
    public let playerID: CombatantID
    public let start: SortieStart
    /// The field the player belongs to, if the theater has one.
    public let homeBase: Airfield?
    public private(set) var route: [RoutePoint]
    /// The point of the route the player is flying to.
    public internal(set) var nextPoint = 0
    /// Everyone who has taken off so far, by flight.
    public private(set) var groups: [String: [CombatantID]] = [:]
    /// Said during the latest step only.
    public private(set) var calls: [RadioCall] = []
    /// Who has reached the end of a route.
    private var through: Set<CombatantID> = []
    private var routeEnds: [CombatantID: Vec3] = [:]
    private var waiting: [Flight]
    private var steps = 0
    private var skillShift: Int
    private var fighter: AircraftSpec
    private var isDecided = false
    /// For a player who starts on the runway the mission opens only when the player gets there.
    private var heldBack: [Flight] = []
    private let seed: UInt64
    /// The moment from which late arrivals are counted.
    private var openedAt: Double?
    public var hasOpened: Bool { openedAt != nil }
    /// The height at which the others wait for a player who takes off, as far as this fighter can climb to it, m.
    private var meetingHeight = 0.0
    private var hasAskedToClimb = false
    /// Flights that somebody has called out to those they are after.
    private var calledOut: Set<String> = []
    /// Goes up whenever something happens for which the player should have time as it is, not run faster.
    public private(set) var alarms = 0
    private var watch: LandingWatch

    /// `skillShift` makes enemy pilots better (+1) or worse (-1) than the mission says.
    /// `isArcade` gives the player endless weapons and fuel, and wider targets.
    /// `autopilot` lets the computer fly the player's aircraft too, for tests.
    public init(
        _ mission: Mission, fighter: AircraftSpec, terrain: any TerrainSource, skillShift: Int = 0,
        playerDamageScale: Double = 1, stallAssist: Bool = true, isArcade: Bool = false, autopilot: Bool = false, start: SortieStart = .air, seed: UInt64
    ) {
        self.mission = mission
        self.seed = seed
        homeBase = mission.homeBase(for: start, in: terrain)
        self.start = homeBase == nil ? .air : start
        watch = LandingWatch(isInFlight: self.start != .runway)
        route = mission.route(from: self.start, terrain: terrain)
        self.fighter = fighter
        self.skillShift = skillShift
        battle = Battle(terrain: terrain, seed: seed)
        report = SortieReport(goals: self.start == .approach ? [] : mission.goals)
        playerID = 0
        waiting = self.start == .approach ? [] : mission.flights.filter { $0.arrival > 0 }
        // The player's flight comes first, so that the player is number 0. Escorts and attackers
        // need to know the numbers of those they were sent to, so routes come before them.
        let first = mission.flights.filter { $0.arrival <= 0 }
        let order: (Flight) -> Int = {
            switch $0.duty {
            case .followPlayer: return 0
            case .route: return 1
            default: return 2
            }
        }
        let opening = first.sorted { order($0) < order($1) }
        switch self.start {
        case .air:
            openedAt = 0
            for flight in opening { launch(flight, seed: seed) }
        case .runway:
            // Nobody waits for a pilot on a free flight.
            if mission.goals.isEmpty { openedAt = 0 } else { heldBack = opening }
            meetingHeight = min(opening[0].start.altitude, Self.fightingCeiling(of: fighter)) - 600
            placeOnRunway(opening[0])
        case .approach:
            openedAt = 0
            placeOnApproach(opening[0])
        }
        if autopilot, self.start == .air {
            battle.setBrain(FighterPilot(skill: .veteran, seed: seed, order: ordersForPlayer), of: playerID)
        } else {
            battle.player = playerID
            let flight = battle.combatants[playerID].flight
            battle.combatants[playerID].flight.undercarriage = Undercarriage(flight.spec, mass: flight.mass, stands: self.start == .runway)
        }
        battle.playerDamageScale = playerDamageScale
        battle.isArcade = isArcade
        battle.combatants[playerID].flight.stallLimiter = stallAssist
        battle.combatants[playerID].flight.leadsStick = !autopilot
        battle.sunDirection = mission.sunDirection
        if self.start == .air { placeSites() }
        report.fate = .flying
    }

    private mutating func placeSites() {
        for site in mission.sites {
            battle.addBattery(site.kind, x: site.east * 1_000, z: site.south * 1_000, side: site.side)
        }
    }

    /// What the mission asks of the player, in the terms a computer pilot understands.
    public var ordersForPlayer: MissionOrder {
        switch mission.goals.first {
        case .shootDown(let ids, _): return .intercept(ids.flatMap { groups[$0] ?? [] })
        case .stop(let id, _): return .intercept(groups[id] ?? [])
        case .protect(let id, _): return .escort(groups[id] ?? [])
        case .reach(let place, _): return .goHome(Vec3(place.east * 1_000, 1_500, place.south * 1_000))
        case nil: return .attackAnything
        }
    }

    public var player: Combatant { battle.combatants[playerID] }
    public var wingmen: [CombatantID] { (groups["lead"] ?? []).filter { $0 != playerID } }

    // MARK: Taking off

    private mutating func placeOnRunway(_ flight: Flight) {
        guard let end = mission.departureEnd(in: battle.terrain), let plan = GearPlan.plan(for: fighter.id) else { return }
        let id = battle.add(
            fighter, callsign: flight.count > 1 ? "\(flight.callsign) 1" : flight.callsign, side: flight.side,
            position: end.threshold + end.direction * 40 + Vec3(0, plan.standingHeight, 0), heading: end.heading, speed: 0, fuelFraction: 1)
        var state = battle.combatants[id].flight.state
        state.attitude *= Quat(angle: plan.standingPitch, axis: BodyAxis.right)
        (state.gear, state.flaps, state.power) = (1, 0.5, 0)
        battle.combatants[id].flight.state = state
        groups[flight.id] = [id]
        let way = direction(to: flight.start), away = Int(distance(to: flight.start) / 1_000)
        let height = Int((meetingHeight + 600) / 100) * 100
        let meeting = hasOpened ? "" : tr(". 집결점은 \(way) \(away) km, 고도 \(height) m", ". Join up \(away) km \(way) at \(height) m")
        say(tr("관제: 이륙을 허가합니다", "Control: take off") + meeting, .neutral)
    }

    private mutating func placeOnApproach(_ flight: Flight) {
        guard let end = mission.approachEnd(in: battle.terrain), let plan = GearPlan.plan(for: fighter.id) else { return }
        let distance = 7_000.0
        let place = end.threshold - end.direction * distance + Vec3(0, (distance + 150) * tan(3.5.radians), 0)
        let id = battle.add(fighter, callsign: flight.callsign, side: flight.side, position: place, heading: end.heading,
                            speed: 1.45 * plan.approachSpeed, fuelFraction: 0.35)
        battle.combatants[id].flight.state.power = 0.3
        groups[flight.id] = [id]
        say(tr("관제: 활주로가 비어 있습니다. 착륙을 허가합니다", "Control: runway is clear, you may land"), .neutral)
    }

    /// The player has reached the others, and their height: whoever arrives far below cannot help those to be guarded, and
    /// is lost against anybody who comes from above. Nothing begins before that, however long the climb takes.
    private var isAtOpening: Bool { isInTheArea && isHighEnough }

    private var isInTheArea: Bool {
        guard let gear = player.flight.undercarriage, gear.airTime > 5 else { return false }
        let hostile = heldBack.filter { $0.side != mission.side }.map(\.start), meeting = mission.flights[0].start
        // Where the enemy is near from the beginning, not so far to that side.
        let nearest = hostile.map { hypot($0.east - meeting.east, $0.south - meeting.south) * 1_000 }.min() ?? .infinity
        if distance(to: meeting) < min(5_000, 0.35 * nearest) { return true }
        // Straight to the fight is a way too, but not for an escort.
        return wards.isEmpty && hostile.contains { distance(to: $0) < 12_000 }
    }

    /// Whether the player who has taken off is as high as the others are.
    public var isHighEnough: Bool {
        player.position.y > max(meetingHeight, battle.terrain.height(x: player.position.x, z: player.position.z) + 100)
    }

    /// Where it still climbs at 4 m/s, well enough to fight, m.
    private static func fightingCeiling(of spec: AircraftSpec) -> Double {
        stride(from: 14_000.0, to: 1_000, by: -500).first { Performance(spec: spec, altitude: $0).bestClimbRate > 4 } ?? 1_000
    }

    /// Said once to somebody who comes too low.
    private mutating func askToClimb() {
        guard !hasAskedToClimb, let gear = player.flight.undercarriage, gear.airTime > 60,
              distance(to: mission.flights[0].start) < 12_000, !isHighEnough else { return }
        hasAskedToClimb = true
        let height = Int((meetingHeight + 600) / 100) * 100
        say(tr("관제: 집결 고도는 \(height) m입니다. 선회하며 올라오십시오. 모두 기다리고 있습니다", "Control: the others are at \(height) m. Circle and climb, they will wait"), .neutral)
    }

    /// How fast the player's fighter travels at its present height, m/s.
    private var pace: Double {
        let speed = 0.75 * Performance(spec: fighter, altitude: player.position.y).maxLevelSpeed
        return speed.isFinite ? speed : simd_length(player.velocity)
    }

    // MARK: Those to be stopped

    /// The nearest aircraft on its way through that has to be shot down, while the player is where such aircraft are to be met.
    var quarry: (flight: Flight, craft: Combatant)? {
        guard hasOpened, route.indices.contains(nextPoint), route[nextPoint].kind == .objective else { return nil }
        let wanted = report.goals.filter { $0.status == .open }.flatMap { state -> [String] in
            switch state.goal {
            case .shootDown(let ids, _): return ids
            case .stop(let id, _): return [id]
            case .protect, .reach: return []
            }
        }
        let flights = mission.flights.filter { flight in
            if case .route = flight.duty { return wanted.contains(flight.id) } else { return false }
        }
        let craft = flights.flatMap { flight in
            (groups[flight.id] ?? []).filter { battle.combatants[$0].status == .flying && !through.contains($0) }.map { (flight: flight, craft: battle.combatants[$0]) }
        }
        return craft.min { simd_distance($0.craft.position, player.position) < simd_distance($1.craft.position, player.position) }
    }

    /// Ground control works out a new place to meet them. Where they are stays the pilot's to find out: the map does not show it.
    mutating func follow(_ quarry: (flight: Flight, craft: Combatant)) {
        let place = quarry.craft.position
        // Nearer than this the player sees them.
        guard simd_distance(place, player.position) > 6_000,
              let point = mission.interception(of: quarry.flight, now: place, terrain: battle.terrain, departure: (player.position, pace)),
              simd_length((point.position - player.position) * Vec3(1, 0, 1)) > 4_000 else { return }
        route[nextPoint] = point
        let way = Self.direction(from: player.position, to: place), away = Int(simd_length((place - player.position) * Vec3(1, 0, 1)) / 1_000)
        say(tr("관제: 적 편대는 \(way) \(away) km. 새 요격점으로 가십시오", "Control: they are \(away) km \(way) of you. Go to the new intercept point"), .neutral)
    }

    // MARK: Those to be guarded

    /// The flights that the player has to see through.
    private var wards: [String] { mission.goals.compactMap { if case .protect(let id, _) = $0 { return id } else { return nil } } }

    /// The foremost of them that is still on its way.
    public var ward: Combatant? {
        guard hasOpened, report.goals.contains(where: { $0.status == .open }) else { return nil }
        return wards.flatMap { groups[$0] ?? [] }.first { battle.combatants[$0].status == .flying && !through.contains($0) }.map { battle.combatants[$0] }
    }

    /// The bombers see fighters coming and say so.
    private mutating func callOut() {
        guard let ward else { return }
        for flight in mission.flights where flight.side != mission.side && !calledOut.contains(flight.id) {
            guard let near = (groups[flight.id] ?? []).map({ battle.combatants[$0] }).first(where: {
                $0.status == .flying && simd_distance($0.position, ward.position) < 7_000
            }) else { continue }
            calledOut.insert(flight.id)
            alarms += 1
            let way = Self.direction(from: ward.position, to: near.position), away = simd_length((ward.position - player.position) * Vec3(1, 0, 1))
            let place = away < 3_000 ? "" : tr(". 우리는 \(Self.direction(from: player.position, to: ward.position)) \(Int(away / 1_000)) km에 있습니다",
                                               ". We are \(Int(away / 1_000)) km \(Self.direction(from: player.position, to: ward.position)) of you")
            say(tr("\(ward.callsign): \(near.spec.name), \(way)에서 접근", "\(ward.callsign): \(near.spec.name) from the \(way)") + place, .bad)
        }
    }

    /// Brings in everyone who belongs to the beginning of the mission.
    private mutating func open() {
        openedAt = battle.time
        alarms += 1
        // Whoever comes from the runway is not where the plan had the flight begin, and may be slower than it took for granted.
        // The way is set once more from here, or those to be stopped are gone when the player gets there.
        route = mission.route(from: start, terrain: battle.terrain, departure: (player.position, pace))
        if let first = route.firstIndex(where: { $0.kind == .objective }), nextPoint < first { nextPoint = first }
        for flight in heldBack {
            if case .followPlayer = flight.duty { joinPlayer(flight) } else { launch(flight, seed: seed) }
        }
        heldBack = []
        placeSites()
    }

    /// The wingmen have caught up, unseen from behind.
    private mutating func joinPlayer(_ flight: Flight) {
        guard flight.count > 1 else { return say(tr("관제: 임무 구역입니다. 임무 개시", "Control: you are in the area. Begin the mission"), .neutral) }
        let me = player
        let forward = me.velocity.horizontal ?? me.attitude.act(BodyAxis.forward).horizontal ?? Vec3(0, 0, -1)
        let right = Bearing.right(of: forward)
        let slots = Self.slots(for: fighter, isBox: false)
        let speed = max(simd_length(me.velocity), 1.4 * Performance(spec: fighter, altitude: me.position.y).stallSpeed)
        var ids = [playerID]
        for number in 1..<flight.count {
            let slot = slots[(number - 1) % slots.count]
            var place = me.position + right * slot.x + Vec3(0, slot.y, 0) - forward * slot.z
            place.y = max(place.y, battle.terrain.height(x: place.x, z: place.z) + 150)
            let id = battle.combatants.count
            battle.add(
                fighter, callsign: "\(flight.callsign) \(number + 1)", side: flight.side, position: place,
                heading: atan2(forward.x, -forward.z), speed: speed, fuelFraction: 0.65,
                brain: brain(for: flight, number: number, slot: slot, skill: PilotSkill(level: flight.skill.level(shiftedBy: 0)),
                             lead: ids, seed: seed &+ UInt64(id) &* 7_919))
            battle.combatants[id].flight.state.power = 0.8
            ids.append(id)
        }
        groups[flight.id] = ids
        say(tr("\(flight.callsign) 2: 합류했습니다. 뒤를 따르겠습니다", "\(flight.callsign) 2: joined up, right behind you"), .good)
        say(tr("관제: 임무 개시", "Control: begin the mission"), .neutral)
    }

    private func distance(to place: Waypoint) -> Double { simd_length((place.position - player.position) * Vec3(1, 0, 1)) }

    private mutating func launch(_ flight: Flight, seed: UInt64) {
        let spec = flight.aircraft.flatMap { Roster.aircraft($0)?.spec } ?? fighter
        let heading = flight.heading.radians
        let forward = Vec3(sin(heading), 0, -cos(heading))
        let right = Vec3(cos(heading), 0, sin(heading))
        // Not higher than the player's fighter can fight, and never inside a hill, whatever the mission says.
        let height = flight.aircraft == nil ? min(flight.start.altitude, Self.fightingCeiling(of: spec)) : flight.start.altitude
        var base = Vec3(flight.start.east * 1_000, height, flight.start.south * 1_000)
        base.y = max(base.y, battle.terrain.height(x: base.x, z: base.z) + 300)

        var speed = 0.72 * Performance(spec: spec, altitude: base.y).maxLevelSpeed
        var isRoute = false
        if case .route(_, let routeSpeed) = flight.duty { (speed, isRoute) = (routeSpeed, true) }
        let slots = Self.slots(for: spec, isBox: isRoute)
        let shift = flight.side == mission.side ? 0 : skillShift
        let skill = PilotSkill(level: flight.skill.level(shiftedBy: shift))

        var ids: [CombatantID] = []
        for number in 0..<flight.count {
            let slot = number == 0 ? Vec3.zero : slots[(number - 1) % slots.count]
            let id = battle.combatants.count
            let brain: (any PilotBrain)? = id == playerID ? nil
                : brain(for: flight, number: number, slot: slot, skill: skill, lead: ids, seed: seed &+ UInt64(id) &* 7_919)
            battle.add(
                spec, callsign: flight.count > 1 ? "\(flight.callsign) \(number + 1)" : flight.callsign, side: flight.side,
                position: base + right * slot.x + Vec3(0, slot.y, 0) - forward * slot.z,
                heading: heading, speed: speed, fuelFraction: 0.65, brain: brain
            )
            battle.combatants[id].flight.state.power = 0.8   // already on the way
            ids.append(id)
            if case .route(let route, _) = flight.duty, let end = route.last {
                routeEnds[id] = Vec3(end.east * 1_000, end.altitude, end.south * 1_000)
            }
        }
        groups[flight.id] = ids
    }

    private func brain(
        for flight: Flight, number: Int, slot: Vec3, skill: PilotSkill, lead: [CombatantID], seed: UInt64
    ) -> any PilotBrain {
        if case .route(let route, let speed) = flight.duty {
            let path = RoutePilot(waypoints: route.map { Vec3($0.east * 1_000, $0.altitude, $0.south * 1_000) }, speed: speed)
            return number == 0 ? path : FormationPilot(leader: lead[0], slot: slot, route: path)
        }
        let order: MissionOrder
        switch flight.duty {
        case .attack(let id): order = groups[id].map { .intercept($0) } ?? .attackAnything
        case .escort(let id): order = groups[id].map { .escort($0) } ?? .attackAnything
        default: order = .attackAnything
        }
        // Pairs: the second flies with the first, the fourth with the third.
        let leader = number == 0 ? nil : number == 3 ? lead[2] : lead[0]
        let place = number == 3 ? Vec3(180, 10, 120) : slot
        return FighterPilot(skill: skill, seed: seed, order: order, leader: leader, slot: place)
    }

    /// Places behind and beside the leader, m: right, up, back.
    private static func slots(for spec: AircraftSpec, isBox: Bool) -> [Vec3] {
        if isBox {
            let gap = 1.7 * spec.aero.span + 12
            return [Vec3(-gap, 8, gap), Vec3(gap, -8, gap), Vec3(-2 * gap, -14, 2 * gap), Vec3(2 * gap, 14, 2 * gap),
                    Vec3(0, -20, 2.4 * gap), Vec3(0, 22, 3.4 * gap)]
        }
        var isJet = false
        if case .jet = spec.engine { isJet = true }
        let wide = isJet ? 1.8 : 1.0
        return [Vec3(-150 * wide, 5, 90 * wide), Vec3(210 * wide, 25, 130 * wide), Vec3(360 * wide, 35, 230 * wide), Vec3(-320 * wide, -20, 240 * wide)]
    }

    // MARK: Time

    public mutating func step(player command: PilotCommand) {
        calls.removeAll(keepingCapacity: true)
        battle.step(player: command, dt: Self.tick)
        steps += 1
        if openedAt == nil {
            if isAtOpening { open() } else if steps % 30 == 0 { askToClimb() }
        }
        sendLateFlights()
        report(battle.events)
        watchLanding()
        if steps % 30 == 0 {
            judge()
            followRoute()
            callOut()
        }
        report.duration = battle.time
    }

    public var playerIsFlying: Bool { player.status == .flying }

    public mutating func clearCalls() { calls.removeAll() }

    /// Stopped after a landing with nothing left to do, long enough to look around.
    public var isComplete: Bool { (watch.stoppedFor ?? 0) > 5 && report.goals.allSatisfy { $0.status != .open } }

    private mutating func watchLanding() {
        let hadStopped = watch.stoppedFor != nil
        watch.observe(player, events: battle.events, over: battle.terrain, dt: Self.tick)
        guard !report.fate.isLoss else { return report.landing = nil }
        report.landing = watch.landing
        guard let landing = watch.landing, watch.stoppedFor != nil else {
            if watch.landing == nil { report.fate = .flying }
            return
        }
        guard !hadStopped else { return }
        report.fate = landing.isOnWheels && landing.field?.side == mission.side ? .landed : .forcedDown
        if report.fate == .landed {
            let field = landing.field?.name ?? ""
            say(tr("관제: \(field) 착륙 확인. 수고하셨습니다", "Control: safely down at \(field). Well done"), .good)
        } else if landing.field?.side == mission.side {
            say(tr("관제: 동체 착륙 확인. 구조대가 갑니다", "Control: on your belly, but down. Help is coming"), .neutral)
        } else if landing.isOnWheels, let field = landing.field {
            say(tr("관제: \(field.name) 비행장은 적의 것입니다", "Control: \(field.name) belongs to the enemy"), .bad)
        } else {
            say(tr("관제: 불시착 위치를 확인했습니다. 구조대를 보냅니다", "Control: we saw you come down. Help is coming"), .neutral)
        }
        if report.goals.contains(where: { $0.status == .open }) { say(tr("임무가 남아 있습니다. 여기서 끝내려면 H", "The mission is not over. Press H to end it here"), .neutral) }
    }

    /// Puts the player's aircraft at an angle, for test pictures.
    public mutating func tilt(pitch: Double, bank: Double) {
        var state = battle.combatants[playerID].flight.state
        state.attitude = state.attitude * Quat(angle: pitch, axis: BodyAxis.right) * Quat(angle: -bank, axis: Vec3(0, 0, 1))
        state.velocity = state.attitude.act(BodyAxis.forward) * simd_length(state.velocity)
        battle.combatants[playerID].flight.state = state
    }

    public enum WingOrder: Sendable { case attackMyTarget, coverMe }

    public mutating func order(_ order: WingOrder, target: CombatantID?) {
        let wing = wingmen.filter { battle.combatants[$0].status == .flying }
        guard !wing.isEmpty else { return }
        switch order {
        case .attackMyTarget:
            guard let target, battle.combatants[target].side != mission.side else { return say(tr("표적이 없습니다", "No target"), .neutral) }
            wing.forEach { battle.order(.intercept([target]), to: $0) }
            say(tr("\(battle.combatants[wing[0]].callsign): 표적을 공격합니다", "\(battle.combatants[wing[0]].callsign): attacking your target"), .neutral)
        case .coverMe:
            wing.forEach { battle.order(.escort([playerID]), to: $0) }
            say(tr("\(battle.combatants[wing[0]].callsign): 뒤를 지키겠습니다", "\(battle.combatants[wing[0]].callsign): covering you"), .neutral)
        }
    }

    /// The player breaks off. Whatever is not done by now counts as failed.
    public mutating func finish() {
        judge()
        for index in report.goals.indices where report.goals[index].status == .open { report.goals[index].status = .lost }
    }

    private mutating func say(_ text: String, _ tone: RadioCall.Tone) { calls.append(RadioCall(text: text, tone: tone)) }

    private mutating func sendLateFlights() {
        guard !waiting.isEmpty, let openedAt else { return }
        let due = waiting.filter { $0.arrival <= battle.time - openedAt }
        guard !due.isEmpty else { return }
        waiting.removeAll { $0.arrival <= battle.time - openedAt }
        alarms += 1
        for flight in due {
            launch(flight, seed: UInt64(steps))
            let isFriend = flight.side == mission.side
            let spec = flight.aircraft.flatMap { Roster.aircraft($0)?.spec } ?? fighter
            say(tr("관제: \(spec.name) \(flight.count)대, \(direction(to: flight.start))에서 접근 중", "Control: \(flight.count) \(spec.name) from the \(direction(to: flight.start))"), isFriend ? .good : .bad)
        }
    }

    private func direction(to point: Waypoint) -> String { Self.direction(from: player.position, to: point.position) }

    private static func direction(from place: Vec3, to other: Vec3) -> String {
        let angle = atan2(other.x - place.x, -(other.z - place.z))
        let names = [Phrase("북쪽", "north"), Phrase("북동쪽", "northeast"), Phrase("동쪽", "east"), Phrase("남동쪽", "southeast"),
                     Phrase("남쪽", "south"), Phrase("남서쪽", "southwest"), Phrase("서쪽", "west"), Phrase("북서쪽", "northwest")]
        return names[(Int((angle / (.pi / 4)).rounded()) + 8) % 8].wrappedValue
    }

    // MARK: Score

    private mutating func report(_ events: [BattleEvent]) {
        for event in events {
            switch event {
            case .crewEjected(let id):
                if id == playerID { report.fate = .bailedOut } else { announceLoss(id) }
            case .destroyed(let id, by: let attacker):
                if id == playerID {
                    if !report.fate.isLoss { report.fate = attacker == nil ? .crashed : .shotDown }
                } else {
                    announceLoss(id)
                }
            case .shellHit(target: let target, shooter: playerID, position: _, caliber: _) where target != playerID:
                report.hits += 1
            case .missileLaunched(shooter: let shooter, target: let target):
                if shooter == playerID { report.missilesFired += 1 }
                if shooter == Battle.groundFire, target == playerID { say(tr("관제: 지대공 미사일 발사! 회피하십시오", "Control: SAM launch! Break!"), .bad) }
            default: break
            }
        }
        if player.status == .abandoned, !report.fate.isLoss { report.fate = .shotDown }
        report.victories = player.victories
        report.flightVictories = wingmen.reduce(0) { $0 + battle.combatants[$1].victories }
        report.wingmenLost = wingmen.filter { battle.combatants[$0].status != .flying }.count
        report.roundsFired = player.roundsFired.reduce(0, +)
    }

    private var announced: Set<CombatantID> = []

    private mutating func announceLoss(_ id: CombatantID) {
        guard announced.insert(id).inserted else { return }
        let craft = battle.combatants[id]
        if craft.side == mission.side {
            say(tr("\(craft.callsign), 격추됨", "\(craft.callsign) is down"), .bad)
        } else if craft.lastAttacker == playerID {
            say(tr("\(craft.spec.name) 격추!", "\(craft.spec.name) shot down!"), .good)
        } else if let attacker = craft.lastAttacker, battle.combatants.indices.contains(attacker),
                  battle.combatants[attacker].side == mission.side {
            say(tr("\(battle.combatants[attacker].callsign): \(craft.spec.name) 격추", "\(battle.combatants[attacker].callsign): \(craft.spec.name) shot down"), .good)
        } else {
            say(tr("\(craft.spec.name) 추락", "\(craft.spec.name) crashed"), .good)
        }
    }

    private mutating func judge() {
        guard openedAt != nil else { return }
        for (id, end) in routeEnds where !through.contains(id) && battle.combatants[id].status == .flying {
            let away = battle.combatants[id].position - end
            if hypot(away.x, away.z) < 1_800 { through.insert(id) }
        }
        for index in report.goals.indices where report.goals[index].status == .open {
            let (count, status) = judge(report.goals[index].goal)
            report.goals[index].count = count
            report.goals[index].status = status
        }
        guard !isDecided, !report.goals.isEmpty else { return }
        if report.succeeded {
            isDecided = true
            say(tr("임무 완수. 귀환해도 좋습니다", "Mission complete. You may head home"), .good)
        } else if report.goals.contains(where: { $0.status == .lost }) {
            isDecided = true
            say(tr("임무 실패. 귀환하십시오", "Mission failed. Head home"), .bad)
        }
        if isDecided { turnHome() }
    }

    private func judge(_ goal: Goal) -> (Int, GoalState.Status) {
        func members(_ ids: [String]) -> [CombatantID] { ids.flatMap { groups[$0] ?? [] } }
        func size(_ ids: [String]) -> Int { mission.flights.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.count } }
        func isDown(_ id: CombatantID) -> Bool { battle.combatants[id].status != .flying }
        switch goal {
        case .shootDown(let ids, let count):
            let down = members(ids).filter(isDown).count
            let gone = members(ids).filter { !isDown($0) && through.contains($0) }.count
            return (down, down >= count ? .done : size(ids) - gone < count ? .lost : .open)
        case .protect(let id, let atLeast):
            let safe = members([id]).filter(through.contains).count
            let down = members([id]).filter { isDown($0) && !through.contains($0) }.count
            return (safe, safe >= atLeast ? .done : size([id]) - down < atLeast ? .lost : .open)
        case .stop(let id, let atMost):
            let passed = members([id]).filter(through.contains).count
            let down = members([id]).filter { isDown($0) && !through.contains($0) }.count
            return (passed, passed > atMost ? .lost : size([id]) - down <= atMost ? .done : .open)
        case .reach(let place, let within):
            let away = hypot(player.position.x - place.east * 1_000, player.position.z - place.south * 1_000)
            return (0, away < within && playerIsFlying ? .done : playerIsFlying ? .open : .lost)
        }
    }
}

extension Skill {
    func level(shiftedBy shift: Int) -> Double {
        let levels = [-0.25, 0, 0.4, 0.7, 1.0]     // the first only by a shift: a beginner gets worse too
        let index = Skill.allCases.firstIndex(of: self) ?? 1
        return levels[min(max(Int(index) + 1 + shift, 0), 4)]
    }
}
