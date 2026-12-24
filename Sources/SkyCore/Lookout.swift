import Foundation
import simd

/// One aircraft the pilot has seen, as last seen.
struct Contact: Sendable {
    let id: CombatantID
    let isEnemy: Bool
    let firstSeen: Double
    var lastSeen: Double
    var inSight: Bool
    var position: Vec3
    var velocity: Vec3
    var nose: Vec3
}

/// Where an aircraft is as far as the pilot can tell, seen or remembered.
struct Sighting {
    var position: Vec3
    var velocity: Vec3
    var nose: Vec3
    var speed: Double { simd_length(velocity) }
    var course: Vec3 { velocity / max(simd_length(velocity), 1) }
}

/// The pilot's eyes. Everything the pilot does about other aircraft goes through here:
/// limited range, blind spots of the own airframe, hills in the way, and a memory that fades.
struct Lookout: Sendable {
    private(set) var contacts: [Contact] = []

    /// Chance that one look catches an aircraft in this direction (body frame, unit length). Zero is a blind spot.
    static func attention(toward body: Vec3) -> Double {
        // Low behind, the tail and the fuselage are in the way.
        if body.z > 0.8 && body.y < 0.12 { return 0 }
        // Below, the cockpit floor and the nose are.
        if body.y < -0.6 && abs(body.x) < 0.5 { return 0 }
        let offNose = acos((-body.z).clamped(-1, 1))
        if offNose < 1.0 { return 0.5 }
        if offNose < 1.9 { return 0.25 }
        return 0.08                       // over the shoulder, now and then
    }

    /// - Parameter radarRange: how far the radar sees in a cone ahead, zero without one, m
    mutating func look(
        _ me: OwnShip, id: CombatantID, in view: BattleView, skill: PilotSkill, radarRange: Double,
        random: inout SeededRandom
    ) {
        let toBody = me.attitude.inverse
        let mySide = view.combatants[id].side
        for other in view.combatants.indices where other != id {
            let known = contacts.firstIndex { $0.id == other }
            let isFlying = view.combatants[other].status == .flying
            if known == nil && !isFlying { continue }
            let isTracked = known.map { contacts[$0].inSight } ?? false

            let offset = view.combatants[other].position - me.position
            let range = max(simd_length(offset), 1)
            let body = toBody.act(offset / range)
            let eyeRange = view.combatants[other].spec.length * skill.eyesight
            var chance = 0.0
            if range < eyeRange * (isTracked ? 1.2 : 1) {
                chance = Self.attention(toward: body) * lerp(0.3, 1, skill.awareness) * (1.2 - range / eyeRange)
            }
            if range < radarRange && -body.z > 0.75 { chance = max(chance, 0.4) }
            // Once found, an aircraft is easy to follow until something gets in the way.
            if isTracked && chance > 0 { chance = 1 }

            let isSeen = chance > 0
                && (chance >= 1 || Double.random(in: 0..<1, using: &random) < chance)
                && hasClearView(from: me.position, to: view.combatants[other].position, terrain: view.terrain)
            if isSeen && isFlying {
                let seen = view.combatants[other]
                let contact = Contact(
                    id: other, isEnemy: seen.side != mySide,
                    firstSeen: known.map { contacts[$0].firstSeen } ?? view.time, lastSeen: view.time, inSight: true,
                    position: seen.position, velocity: seen.velocity, nose: seen.attitude.act(BodyAxis.forward)
                )
                if let known { contacts[known] = contact } else { contacts.append(contact) }
            } else if let known {
                contacts[known].inSight = false
                // Forget what faded from memory, and what was seen to go down.
                if isSeen || view.time - contacts[known].lastSeen > skill.memory { contacts.remove(at: known) }
            }
        }
    }

    private func hasClearView(from a: Vec3, to b: Vec3, terrain: any TerrainSource) -> Bool {
        // High up, hills do not matter; no terrain in this game reaches 4 km.
        guard min(a.y, b.y) < 4_000 else { return true }
        for share in [0.2, 0.4, 0.6, 0.8] {
            let place = a + (b - a) * share
            if terrain.height(x: place.x, z: place.z) > place.y { return false }
        }
        return true
    }

    func contact(_ id: CombatantID) -> Contact? { contacts.first { $0.id == id } }

    /// An aircraft in sight is where it is. One out of sight is where it would be had it flown straight on.
    func sighting(of contact: Contact, in view: BattleView) -> Sighting {
        if contact.inSight {
            return Sighting(
                position: view.combatants[contact.id].position,
                velocity: view.combatants[contact.id].velocity,
                nose: view.combatants[contact.id].attitude.act(BodyAxis.forward)
            )
        }
        let gone = view.time - contact.lastSeen
        return Sighting(position: contact.position + contact.velocity * gone, velocity: contact.velocity, nose: contact.nose)
    }

    /// Its shells strike home: the attacker is known, though not yet watched.
    mutating func warn(of id: CombatantID, in view: BattleView) {
        let known = contact(id)
        guard known?.inSight != true else { return }
        contacts.removeAll { $0.id == id }
        let seen = view.combatants[id]
        // Under steady fire this comes again and again. The time to react runs from the first hit.
        contacts.append(Contact(
            id: id, isEnemy: true, firstSeen: known?.firstSeen ?? view.time, lastSeen: view.time, inSight: false,
            position: seen.position, velocity: seen.velocity, nose: seen.attitude.act(BodyAxis.forward)
        ))
    }
}
