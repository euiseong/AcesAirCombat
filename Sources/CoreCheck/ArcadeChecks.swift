import Foundation
import SkyCore
import simd

/// The arcade mode: the player never runs out of anything and hits more easily, and nobody else gets any of it.
func arcadeChecks() {
    let p51 = Roster.aircraft("p51d")!.spec, f4 = Roster.aircraft("f4e")!.spec, mig = Roster.aircraft("mig21")!.spec
    endlessChecks(p51, f4)
    gunneryChecks(p51)
    seekerChecks(f4, mig)
    seekerChecks(mig, f4)
}

private func command(guns: Bool = false, missile: Int? = nil, at target: CombatantID? = nil) -> PilotCommand {
    var command = PilotCommand()
    command.flight.throttle = 1
    command.firesGuns = guns
    command.launchesMissile = missile != nil
    command.missileIndex = missile ?? 0
    command.target = target
    return command
}

/// The player at 3,000 m, flying north, and another aircraft ahead at the same speed.
private func pair(_ spec: AircraftSpec, _ other: AircraftSpec, side: Side = .opponent, ahead: Double, aside: Double = 0, isArcade: Bool, speed: Double = 150) -> Battle {
    var battle = Battle(terrain: OpenSea(theater: .europe), seed: 5)
    battle.player = battle.add(spec, callsign: "P", side: .unitedStates, position: Vec3(0, 3_000, 0), heading: 0, speed: speed)
    battle.add(other, callsign: "T", side: side, position: Vec3(aside, 3_000, -ahead), heading: 0, speed: speed)
    battle.isArcade = isArcade
    return battle
}

private func endlessChecks(_ prop: AircraftSpec, _ jet: AircraftSpec) {
    // The trigger held for a minute and a half: far longer than the belts last, and not a drop of fuel less.
    for isArcade in [true, false] {
        var battle = pair(prop, prop, ahead: 40_000, isArcade: isArcade)
        battle.setBrain(Trigger(), of: 1)
        let before = battle.combatants
        var tracers = 0, late = 0, sides: Set<Bool> = []
        for step in 0..<Int(90 / dt) {
            battle.step(player: command(guns: true), dt: dt)
            // Kept in one place, or it would dive into the sea.
            battle.combatants[0].flight.state.position = Vec3(0, 3_000, 0)
            guard step > Int(80 / dt) else { continue }
            for shell in battle.shells where shell.shooter == 0 && shell.age < 0.6 * dt {
                late += 1
                if shell.isTracer { tracers += 1 }
                let place = battle.combatants[0].attitude.inverse.act(shell.position - battle.combatants[0].position)
                sides.insert(place.x > 0)
            }
        }
        let me = battle.combatants[0], fired = me.roundsFired.reduce(0, +), loaded = before[0].roundsLeft.reduce(0, +)
        let foe = battle.combatants[1]
        if isArcade {
            check("arcade: the guns fire on after a minute and a half", me.roundsLeft == before[0].roundsLeft && fired > loaded && late > 100, "\(fired) rounds fired of \(loaded) carried")
            check("arcade: from both wings, with a tracer now and then", sides.count == 2 && close(Double(tracers), Double(late) / 5, within: 0.35), "\(tracers) of \(late) are tracers")
            check("arcade: no fuel is burnt", me.flight.state.fuel == before[0].flight.state.fuel)
            check("arcade: the enemy still runs out", foe.roundsLeft.reduce(0, +) == 0 && foe.flight.state.fuel < before[1].flight.state.fuel)
        } else {
            check("realistic: the guns fall silent and fuel is burnt", me.roundsLeft.allSatisfy { $0 == 0 } && fired == loaded && late == 0 && me.flight.state.fuel < before[0].flight.state.fuel, "\(fired) rounds fired")
        }
    }

    var leaking = pair(prop, prop, ahead: 40_000, isArcade: true)
    leaking.combatants[0].damage.fuelLeak = 5
    let fuel = leaking.combatants[0].flight.state.fuel
    for _ in 0..<600 { leaking.step(player: command(), dt: dt) }
    check("arcade: a holed tank does not run dry", leaking.combatants[0].flight.state.fuel == fuel)

    for index in jet.missiles.indices {
        var battle = pair(jet, jet, ahead: 2_500, isArcade: true, speed: 250)
        let before = battle.combatants[0]
        var rails: [Bool] = []
        for _ in 0..<Int(12 / dt) {
            battle.step(player: command(missile: index, at: 1), dt: dt)
            if let new = battle.missiles.last, new.age < 1.5 * dt {
                rails.append(battle.combatants[0].attitude.inverse.act(new.position - battle.combatants[0].position).x > 0)
            }
        }
        let me = battle.combatants[0]
        check("arcade: \(jet.missiles[index].missile.name) never runs out", me.missilesFired >= 11 && me.missilesLeft == before.missilesLeft && me.flight.storesMass == before.flight.storesMass,
              "\(me.missilesFired) fired, \(me.missilesLeft[index]) on the rails")
        check("arcade: from one wing and the other in turn", !zip(rails, rails.dropFirst()).contains { $0 == $1 }, "\(rails.count) seen")
    }
}

/// Holds the trigger whatever happens.
private struct Trigger: PilotBrain {
    mutating func command(for id: CombatantID, in view: BattleView, dt: Double) -> PilotCommand {
        var command = PilotCommand()
        (command.flight.throttle, command.firesGuns) = (1, true)
        return command
    }
}

/// Share of the rounds that strike an aircraft straight ahead while the nose points `off` degrees above it, and how far
/// from its middle they strike at most, to the side and up or down.
private func gunnery(
    _ spec: AircraftSpec, range: Double, off: Double, side: Side = .opponent, isArcade: Bool, playerShoots: Bool = true
) -> (rate: Double, reach: SIMD2<Double>) {
    var battle = pair(spec, spec, side: side, ahead: range, isArcade: isArcade)
    if !playerShoots {
        battle.player = 1
        battle.setBrain(Trigger(), of: 0)
    }
    let sight = LeadSight(guns: spec.guns)!, target = battle.combatants[1].flight, me = battle.combatants[0].flight
    var hits = 0, reach = SIMD2<Double>.zero
    for _ in 0..<240 {
        // Both held still in the air: this is about the guns alone.
        battle.combatants[0].flight = me
        battle.combatants[1].flight = target
        let aim = sight.aim(from: me.state.position, velocity: me.state.velocity, up: Vec3(0, 1, 0), at: target.state.position, velocity: target.state.velocity)!.direction
        battle.combatants[0].flight.state.attitude = Quat(angle: asin(aim.y) + off.radians, axis: BodyAxis.right)
        battle.combatants[1].damage = Damage()
        battle.step(player: command(guns: playerShoots), dt: dt)
        for case .shellHit(target: 1, shooter: 0, position: let place, caliber: _) in battle.events {
            hits += 1
            reach = simd_max(reach, simd_abs(SIMD2(place.x, place.y) - SIMD2(target.state.position.x, target.state.position.y)))
        }
    }
    return (Double(hits) / Double(max(1, battle.combatants[0].roundsFired.reduce(0, +))), reach)
}

private func gunneryChecks(_ spec: AircraftSpec) {
    func rate(_ range: Double, _ off: Double, _ isArcade: Bool) -> Double { gunnery(spec, range: range, off: off, isArcade: isArcade).rate }
    let table = [150.0, 300, 450].map { range in (range, [0, 0.2, 0.4, 1.5].map { (off: $0, real: rate(range, $0, false), arcade: rate(range, $0, true)) }) }
    let words = table.map { range, rows in "\(Int(range)) m: " + rows.map { "\($0.off) deg \(Int(100 * $0.real))/\(Int(100 * $0.arcade)) %" }.joined(separator: ", ") }.joined(separator: "; ")
    check("arcade: rounds that pass close by hit as well", table.allSatisfy { $0.1.dropLast().allSatisfy { $0.arcade >= $0.real } && $0.1[1].arcade > 1.5 * $0.1[1].real }, words)
    check("arcade: a pilot who does not aim still misses", table.dropFirst().allSatisfy { $0.1[3].arcade == 0 })

    let near = gunnery(spec, range: 300, off: 0.4, isArcade: true)
    check("arcade: such a hit shows on the skin, not beside it", near.rate > 0.5 && near.reach.x <= spec.aero.span / 2 + 0.1 && near.reach.y <= 0.17 * spec.length + 0.1,
          "\(text(near.reach.x)) m aside, \(text(near.reach.y)) m up at most")
    // Not to the last round: the barrels do not take their turns in the same order.
    let friend = [false, true].map { gunnery(spec, range: 300, off: 0.2, side: .unitedStates, isArcade: $0).rate }
    check("arcade: a friend is no wider than he is", abs(friend[0] - friend[1]) < 0.03, friend.map { "\(Int(100 * $0)) %" }.joined(separator: " and "))
    let enemy = [false, true].map { gunnery(spec, range: 300, off: 0.2, isArcade: $0, playerShoots: false).rate }
    check("arcade: nor is the player, for those who shoot at him", enemy[0] == enemy[1] && enemy[0] > 0)
}

private func seekerChecks(_ jet: AircraftSpec, _ foe: AircraftSpec) {
    for (index, load) in jet.missiles.enumerated() {
        // Further to the side than the seeker sees by itself.
        let aside = 1_500 * tan((load.missile.guidance == .infrared ? 1.5 : 1.25) * load.missile.seekerHalfAngle.radians)
        var arcade = pair(jet, foe, ahead: 1_500, aside: aside, isArcade: true, speed: 250), real = pair(jet, foe, ahead: 1_500, aside: aside, isArcade: false, speed: 250)
        arcade.step(player: command(), dt: dt)
        real.step(player: command(), dt: dt)
        let wide = arcade.missileShot(by: 0, index: index, at: 1), narrow = real.missileShot(by: 0, index: index, at: 1)
        check("arcade: \(load.missile.name) sees further to the side", wide.isValid && narrow.refusal == .outsideSeeker,
              "\(text(wide.offBoresight)) deg off, sees \(text(wide.seekerHalfAngle)) instead of \(text(narrow.seekerHalfAngle))")
        for _ in 0..<3 { arcade.step(player: command(missile: index, at: 1), dt: dt) }
        check("arcade: and flies there once fired", arcade.missiles.first?.target == 1)
        arcade.player = nil
        check("arcade: a missile of the computer does not", arcade.missileShot(by: 0, index: index, at: 1).refusal == .outsideSeeker)
    }
}
