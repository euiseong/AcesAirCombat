import Foundation
import simd

extension Battle {
    /// Fires guns and missiles, moves everything in flight, and applies hits.
    /// `commands` has one entry per combatant.
    ///
    /// Aircraft have already moved, so their positions are those at the end of the step while
    /// shells and missiles are still where they were at its start.
    mutating func stepWeapons(_ commands: [PilotCommand], dt: Double) {
        settleCrashes()

        for id in combatants.indices where combatants[id].status == .flying {
            if commands[id].ejects {
                abandon(id, ejected: true)
                continue
            }
            fireGuns(of: id, trigger: commands[id].firesGuns, dt: dt)
            if !combatants[id].gunners.isEmpty { fireTurrets(of: id, step: tick, dt: dt) }
            combatants[id].launchDelay = max(0, combatants[id].launchDelay - dt)
            if commands[id].launchesMissile {
                launchMissile(from: id, index: commands[id].missileIndex, at: commands[id].target)
            }
        }

        if !batteries.isEmpty { stepBatteries(step: tick, dt: dt) }
        tick += 1

        if !shells.isEmpty || !missiles.isEmpty {
            let bodies = combatants.lazy.filter { $0.status != .destroyed }.map(HitBody.init)
            let targets = Array(bodies)
            moveShells(past: targets, dt: dt)
            moveMissiles(past: targets, dt: dt)
        }

        for id in combatants.indices { wear(id, dt: dt) }
    }
}

extension SeededRandom {
    /// Evenly spread over 0..<1.
    mutating func nextFraction() -> Double {
        Double(next() >> 11) * 0x1p-53
    }

    /// Two independent values from a normal distribution with a standard deviation of 1.
    mutating func nextNormalPair() -> (Double, Double) {
        let radius = (-2 * log(1 - nextFraction())).squareRoot()
        let angle = 2 * Double.pi * nextFraction()
        return (radius * cos(angle), radius * sin(angle))
    }
}
