import Foundation
import simd

/// Anti-aircraft guns or a missile site.
public struct GroundBattery: Sendable {
    public let kind: GroundSite.Kind
    public let position: Vec3
    public let side: Side
    var target: CombatantID?
    var error = Vec3.zero               // m, of the gunners' estimate of where the target will be
    var trackedFor = 0.0                // s
    var untilNextShot = 0.0             // s
    var missilesLeft = 6
}

/// A heavy shell on its way, set to go off at a time and place.
struct FlakRound: Sendable {
    let burst: Vec3
    let time: Double
    let side: Side
}

extension Battle {
    /// Stands in for a shooter that is not an aircraft.
    public static let groundFire: CombatantID = -1

    public mutating func addBattery(_ kind: GroundSite.Kind, x: Double, z: Double, side: Side) {
        batteries.append(GroundBattery(kind: kind, position: Vec3(x, terrain.height(x: x, z: z) + 3, z), side: side))
    }

    mutating func stepBatteries(step: Int, dt: Double) {
        for index in batteries.indices {
            if (step + index * 7) % 24 == 0 { look(battery: index, every: 24 * dt) }
            batteries[index].untilNextShot -= dt
            guard let target = batteries[index].target, batteries[index].untilNextShot <= 0 else { continue }
            switch batteries[index].kind {
            case .lightGuns: fireLightGuns(index, at: target)
            case .heavyGuns: fireHeavyGuns(index, at: target)
            case .missiles: fireMissile(index, at: target)
            }
        }
        burstFlak()
    }

    /// Slant range and height above the ground that each kind can reach, m.
    fileprivate static func reach(_ kind: GroundSite.Kind) -> (range: ClosedRange<Double>, height: ClosedRange<Double>) {
        switch kind {
        case .lightGuns: return (0...3_200, 0...2_800)
        case .heavyGuns: return (1_200...7_500, 700...8_500)
        case .missiles: return (9_000...30_000, 900...24_000)
        }
    }

    private mutating func look(battery index: Int, every interval: Double) {
        let battery = batteries[index]
        let reach = Self.reach(battery.kind)
        var best: (id: CombatantID, distance: Double)?
        for craft in combatants where craft.side != battery.side && craft.status == .flying {
            let distance = simd_distance(craft.position, battery.position)
            let height = craft.position.y - terrain.height(x: craft.position.x, z: craft.position.z)
            guard reach.range.contains(distance), reach.height.contains(height),
                  distance < best?.distance ?? .infinity else { continue }
            best = (craft.id, distance)
        }
        if best?.id == battery.target, best != nil {
            batteries[index].trackedFor += interval
        } else {
            batteries[index].trackedFor = 0
            batteries[index].target = best?.id
        }
        // The estimate gets better the longer the target flies straight.
        guard let best else { return }
        let turning = abs(combatants[best.id].flight.readout.loadFactor - 1)
        let spread = (battery.kind == .heavyGuns ? 0.022 : 0.016) * best.distance * (1 + 1.5 * turning)
            * (batteries[index].trackedFor < 6 ? 1.8 : 1)
        let a = random.nextNormalPair(), b = random.nextNormalPair()
        batteries[index].error = 0.6 * battery.error + 0.8 * spread * Vec3(a.0, a.1, b.0)
    }

    /// Where the target will be after a shell of this average speed has flown to it.
    private func meetingPoint(_ target: CombatantID, from place: Vec3, speed: Double) -> (point: Vec3, time: Double) {
        let craft = combatants[target]
        var time = simd_distance(craft.position, place) / speed
        time = simd_distance(craft.position + craft.velocity * time, place) / speed
        return (craft.position + craft.velocity * time, time)
    }

    /// Several 37 mm guns in short bursts, seen as a stream of tracers.
    private mutating func fireLightGuns(_ index: Int, at target: CombatantID) {
        let battery = batteries[index]
        let muzzleVelocity = 880.0
        let (point, time) = meetingPoint(target, from: battery.position, speed: 720)
        let aim = point + battery.error + Vec3(0, standardGravity * time * time / 2, 0)
        let direction = simd_normalize(aim - battery.position)
        let scatter = random.nextNormalPair()
        shells.append(Shell(
            position: battery.position + Vec3(12 * scatter.0, 0, 12 * scatter.1), velocity: direction * muzzleVelocity,
            caliber: 37, mass: 0.73, shooter: Self.groundFire, isTracer: true, explosiveMass: 0.04
        ))
        batteries[index].untilNextShot = random.nextFraction() < 0.12 ? 1.5 : 0.11
    }

    private mutating func fireHeavyGuns(_ index: Int, at target: CombatantID) {
        let battery = batteries[index]
        let (point, time) = meetingPoint(target, from: battery.position, speed: 560)
        for _ in 0..<4 {
            let a = random.nextNormalPair(), b = random.nextNormalPair()
            flak.append(FlakRound(
                burst: point + battery.error + 45 * Vec3(a.0, a.1, b.0),
                time: self.time + time + 0.25 * random.nextFraction(), side: battery.side
            ))
        }
        batteries[index].untilNextShot = 3.2
    }

    /// Two missiles a few seconds apart, then a wait to see what they did.
    private mutating func fireMissile(_ index: Int, at target: CombatantID) {
        let battery = batteries[index]
        guard battery.missilesLeft > 0, battery.trackedFor > 12 else { return }
        let line = combatants[target].position - battery.position
        let flat = simd_normalize(Vec3(line.x, 0, line.z))
        let climb = max(asin((line.y / simd_length(line)).clamped(-1, 1)), 0) + 18.0.radians
        let direction = flat * cos(climb) + Vec3(0, sin(climb), 0)
        let spec = MissileSpec.sa2
        var missile = Missile(
            position: battery.position + direction * 6, velocity: direction * 60,
            spec: spec, shooter: Self.groundFire, target: random.nextFraction() < spec.reliability ? target : nil
        )
        // Jamming, clutter and rough control: over the war it took dozens of missiles to bring down one aircraft. `CoreCheck sam`
        let a = random.nextNormalPair(), b = random.nextNormalPair()
        missile.trackingError = 300 * Vec3(a.0, a.1, b.0)
        missiles.append(missile)
        events.append(.missileLaunched(shooter: Self.groundFire, target: target))
        batteries[index].missilesLeft -= 1
        batteries[index].untilNextShot = battery.missilesLeft % 2 == 0 ? 5 : 26
    }

    private mutating func burstFlak() {
        let now = time
        let due = flak.filter { $0.time <= now }
        guard !due.isEmpty else { return }
        flak.removeAll { $0.time <= now }
        let bodies = combatants.filter { $0.status != .destroyed }.map(HitBody.init)
        for round in due {
            events.append(.flakBurst(position: round.burst))
            for body in bodies {
                let distance = body.airframe.distance(to: body.toBody.act(round.burst - body.position))
                guard distance < 35 else { continue }
                let share = 1 / (1 + distance * distance / 64)
                scatterFragments(energy: 420_000 * share, count: 5, over: body, by: Self.groundFire)
            }
        }
    }
}

public extension GroundSite.Kind {
    /// As far as it can hit, m.
    var range: Double { Battle.reach(self).range.upperBound }
}
