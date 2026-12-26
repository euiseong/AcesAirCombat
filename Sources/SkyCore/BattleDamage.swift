import Foundation
import simd

/// One blow to an aircraft, in its body frame.
struct Strike {
    let part: Airframe.Part
    let point: Vec3
    let direction: Vec3         // unit vector the shell was travelling along
    let kineticEnergy: Double   // J
    let explosiveEnergy: Double // J
}

/// What a strike ends up hurting.
private enum VitalPart {
    case frame, engine, fuel, cockpit, controls, wing
}

/// What fills the fuselage, as fractions of its length from the nose.
private struct FuselageLayout {
    let engine: ClosedRange<Double>
    let cockpit: ClosedRange<Double>
    let fuel: ClosedRange<Double>

    init(_ enginePlace: Airframe.EnginePlace) {
        switch enginePlace {
        case .nose: (engine, cockpit, fuel) = (0.0...0.28, 0.38...0.52, 0.28...0.38)
        case .tail: (engine, cockpit, fuel) = (0.55...1.0, 0.15...0.32, 0.32...0.55)
        case .wings: (engine, cockpit, fuel) = (2.0...2.0, 0.03...0.20, 0.35...0.50)   // none in the fuselage
        }
    }

    func contents(at station: Double, chance: Double) -> VitalPart {
        if engine.contains(station) { return chance < 0.75 ? .engine : .frame }
        if cockpit.contains(station) { return chance < 0.45 ? .cockpit : .frame }
        if fuel.contains(station) { return chance < 0.6 ? .fuel : .frame }
        return chance < 0.25 ? .controls : .frame   // cables and rods run its whole length
    }
}

extension Battle {
    // MARK: Hits

    /// Hurts whatever lies behind the point struck, and remembers who did it.
    mutating func apply(_ strike: Strike, to id: CombatantID, by shooter: CombatantID) {
        guard combatants[id].status != .destroyed else { return }
        let airframe = Airframe(combatants[id].flight.spec)
        let hasFuel = combatants[id].flight.state.fuel > 0
        let (vital, place) = vitalPart(behind: strike, in: airframe)

        // The same shell does more or less depending on what exactly it meets inside.
        let energy = (strike.kineticEnergy + strike.explosiveEnergy) * (0.6 + 0.8 * random.nextFraction())
            * (id == player ? playerDamageScale : 1)
        let bite = energy / airframe.toughness
        // A tank does not care how big the aircraft around it is.
        let spark = energy / 350_000

        var damage = combatants[id].damage
        let before = damage.total
        var fireChance = 0.0
        switch vital {
        case .frame:
            damage.structure -= bite
        case .wing:
            if place.x < 0 { damage.leftWing -= 1.5 * bite } else { damage.rightWing -= 1.5 * bite }
            damage.structure -= 0.35 * bite
        case .controls:
            damage.controls -= 2 * bite
            damage.structure -= 0.5 * bite
        case .engine:
            damage.engine -= 2 * bite
            damage.structure -= 0.3 * bite
            fireChance = 0.4 * spark
        case .fuel:
            damage.structure -= 0.4 * bite
            if hasFuel { damage.fuelLeak = min(damage.fuelLeak + 6 * spark, 10) }
            fireChance = spark
        case .cockpit:
            // Armour behind the seat stops rifle-caliber and half-inch fire from the rear about half the time.
            let isStopped = strike.direction.z < -0.7 && strike.explosiveEnergy == 0 && random.nextFraction() < 0.5
            if !isStopped {
                damage.pilot -= (0.5 + random.nextFraction()) * energy / 25_000 / airframe.crew
            }
            damage.structure -= 0.3 * bite
        }

        let catchesFire = hasFuel && !damage.onFire && random.nextFraction() < fireChance
        if catchesFire { damage.onFire = true }
        damage.limit()
        combatants[id].damage = damage

        let harm = before - damage.total + (catchesFire ? 0.5 : 0)
        blame(shooter, for: harm, isFatal: damage.isWrecked || damage.pilot <= 0, to: id)
        settle(id)
    }

    /// Follows a shell from the skin to the thing it damages.
    private mutating func vitalPart(behind strike: Strike, in airframe: Airframe) -> (VitalPart, Vec3) {
        let chance = random.nextFraction()
        switch strike.part {
        case .tailplane, .fin:
            return (chance < 0.6 ? .controls : .frame, strike.point)

        case .wing:
            let outward = abs(strike.point.x) / airframe.halfSpan
            if airframe.enginePlace == .wings, (0.15...0.55).contains(outward), chance < 0.35 { return (.engine, strike.point) }
            if outward < 0.45, chance > 0.7 { return (.fuel, strike.point) }
            if outward > 0.55, chance > 0.8 { return (.controls, strike.point) }   // ailerons
            return (.wing, strike.point)

        case .fuselage:
            let layout = FuselageLayout(airframe.enginePlace)
            func station(_ point: Vec3) -> Double { (point.z - airframe.nose) / airframe.length }   // 0 nose ... 1 tail

            // Explosive shells go off just inside the skin. Solid shot bores on through light structure,
            // so from astern it can reach the seat, but an engine stops it.
            let depth = (strike.explosiveEnergy > 0 ? 0.4 : 8.0) * random.nextFraction()
            var place = strike.point
            var bored = 0.0
            while bored < depth, !layout.engine.contains(station(place)) {
                let stride = min(0.25, depth - bored)
                place = simd_clamp(place + strike.direction * stride, airframe.fuselage.low, airframe.fuselage.high)
                bored += stride
            }
            return (layout.contents(at: station(place), chance: chance), place)
        }
    }

    // MARK: What damage does afterwards

    /// Fire, leaks and overstressed wings, and then the effect of it all on how the aircraft flies.
    mutating func wear(_ id: CombatantID, dt: Double) {
        guard combatants[id].status != .destroyed else { return }
        var damage = combatants[id].damage
        overstress(&damage, id, dt: dt)
        burn(&damage, id, dt: dt)
        if damage.fuelLeak > 0 {
            if combatants[id].flight.burnsFuel { combatants[id].flight.state.fuel = max(0, combatants[id].flight.state.fuel - damage.fuelLeak * dt) }
            damage.fuelLeak *= 1 - dt / 60   // self-sealing tanks slowly close
        }
        damage.limit()
        combatants[id].damage = damage
        settle(id)
        combatants[id].flight.impairment = FlightImpairment(
            damage, wingArea: combatants[id].flight.spec.aero.wingArea, hasCrew: combatants[id].status == .flying)
    }

    /// Airframes are built with a margin of half again over the limit load. Damage begins inside
    /// that margin, and a wing full of holes gives way much sooner.
    private func overstress(_ damage: inout Damage, _ id: CombatantID, dt: Double) {
        let load = combatants[id].flight.readout.loadFactor
        let limit = load >= 0 ? combatants[id].flight.spec.aero.maxG : combatants[id].flight.spec.aero.minG
        guard limit != 0 else { return }
        let weakest = min(damage.structure, damage.leftWing, damage.rightWing)
        let excess = (load / limit - 1.25 * lerp(0.35, 1, weakest)) / 0.25
        guard excess > 0 else { return }
        let loss = 2 * excess * excess * dt
        damage.leftWing -= loss
        damage.rightWing -= loss
        damage.structure -= loss / 2
    }

    private mutating func burn(_ damage: inout Damage, _ id: CombatantID, dt: Double) {
        guard damage.onFire else { return }
        let flight = combatants[id].flight
        // A fast dive can blow a fire out, and it dies soon after the fuel is gone.
        var goingOut = 0.03 + 0.15 * smoothstep(flight.readout.indicatedAirspeed, edge0: 150, edge1: 250)
        if flight.state.fuel <= 0 { goingOut += 0.5 }
        if random.nextFraction() < goingOut * dt {
            damage.onFire = false
            return
        }
        // It spreads from the engine and tanks into the wing roots and the cockpit.
        let size = (Airframe(flight.spec).toughness / 350_000).squareRoot()
        damage.engine -= 0.050 * dt / size
        damage.structure -= 0.025 * dt / size
        damage.leftWing -= 0.015 * dt / size
        damage.rightWing -= 0.015 * dt / size
        damage.controls -= 0.015 * dt / size
        damage.pilot -= 0.010 * dt / size
        // Burning vapour from a leaking tank can set off the rest.
        if damage.fuelLeak > 0.2, flight.state.fuel > 0, random.nextFraction() < 0.02 * dt { damage.structure = 0 }
    }

    // MARK: Losses

    /// Someone leaves the aircraft, or nobody is left to fly it.
    mutating func abandon(_ id: CombatantID, ejected: Bool) {
        guard combatants[id].status == .flying else { return }
        combatants[id].status = .abandoned
        // Left standing on the ground, it stays there.
        if combatants[id].flight.undercarriage?.isOnGround != true { combatants[id].flight.undercarriage = nil }
        if ejected { events.append(.crewEjected(id)) }
        creditVictory(over: id)
    }

    mutating func destroy(_ id: CombatantID) {
        guard combatants[id].status != .destroyed else { return }
        combatants[id].status = .destroyed
        reportDestroyed(id)
    }

    /// `Battle.step` has already marked these as destroyed.
    mutating func settleCrashes() {
        for case .groundImpact(let id, _) in events { reportDestroyed(id) }
    }

    private mutating func reportDestroyed(_ id: CombatantID) {
        creditVictory(over: id)
        events.append(.destroyed(id, by: combatants[id].lastAttacker))
    }

    private mutating func settle(_ id: CombatantID) {
        let damage = combatants[id].damage
        if damage.isWrecked {
            destroy(id)
        } else if damage.pilot <= 0 {
            abandon(id, ejected: false)
        }
    }

    /// The last to do meaningful damage gets the victory. A stray round or two does not steal it, but
    /// finishing off an aircraft that nobody else has a claim to does count.
    private mutating func blame(_ shooter: CombatantID, for harm: Double, isFatal: Bool, to id: CombatantID) {
        guard shooter != id, !combatants[id].isLossSettled else { return }
        let sum = combatants[id].harmBy[shooter, default: 0] + harm
        combatants[id].harmBy[shooter] = sum
        if sum >= 0.1 || (isFatal && combatants[id].lastAttacker == nil) { combatants[id].lastAttacker = shooter }
    }

    /// Counts a loss once, as soon as the crew or the aircraft is gone. Shooting down a friend counts for nothing.
    private mutating func creditVictory(over id: CombatantID) {
        guard !combatants[id].isLossSettled else { return }
        combatants[id].isLossSettled = true
        guard let shooter = combatants[id].lastAttacker, combatants.indices.contains(shooter),
              combatants[shooter].side != combatants[id].side else { return }
        combatants[shooter].victories += 1
    }
}

extension Damage {
    var total: Double { structure + engine + controls + leftWing + rightWing + pilot }
    var isWrecked: Bool { structure <= 0 || (leftWing <= 0 && rightWing <= 0) }

    mutating func limit() {
        structure = structure.clamped(0, 1)
        engine = engine.clamped(0, 1)
        controls = controls.clamped(0, 1)
        leftWing = leftWing.clamped(0, 1)
        rightWing = rightWing.clamped(0, 1)
        pilot = pilot.clamped(0, 1)
        fuelLeak = max(fuelLeak, 0)
    }
}

extension FlightImpairment {
    init(_ damage: Damage, wingArea: Double, hasCrew: Bool) {
        self.init()
        thrust = damage.engine > 0 ? lerp(0.35, 1, damage.engine) : 0
        leftLift = Self.lift(wing: damage.leftWing)
        rightLift = Self.lift(wing: damage.rightWing)
        let linkage = damage.controls > 0 ? lerp(0.25, 1, damage.controls) : 0
        controls = linkage * lerp(0.4, 1, damage.pilot)
        // The wing that is left has one aileron, far too little to hold it up against no wing at all.
        if leftLift == 0 || rightLift == 0 { controls *= 0.1 }
        let torn = 3 - damage.structure - damage.leftWing - damage.rightWing
        dragArea = 0.006 * torn * wingArea
        if !hasCrew {
            // Nobody is there to level the wings, so it drops one and spirals down.
            controls = 0
            if leftLift < rightLift { leftLift *= 0.85 } else { rightLift *= 0.85 }
        }
    }

    /// Holes cost up to 40 % of the lift, more and more as they join up. At 0 the wing is gone.
    private static func lift(wing health: Double) -> Double {
        health > 0 ? 1 - 0.4 * pow(1 - health, 1.5) : 0
    }
}
