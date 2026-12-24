import simd

/// The ground below an aircraft, flat as far as its wheels and wings can reach.
public struct GroundPatch: Sendable {
    /// A point of the surface.
    public let place: Vec3
    public let normal: Vec3
    /// What it is made of, next to the pavement if there is any.
    public let surface: Surface
    /// The airfield whose levelled ground this is.
    public let field: Airfield?
    /// Level and clear enough to come down on.
    public let isOpen: Bool

    public func height(x: Double, z: Double) -> Double {
        place.y - (normal.x * (x - place.x) + normal.z * (z - place.z)) / normal.y
    }

    public func surface(at point: Vec3) -> Surface { field?.isPaved(x: point.x, z: point.z) == true ? .runway : surface }

    /// Drag of a rolling tyre as a share of the weight on it. Fields away from the airfields are soft and rough.
    func rollingFriction(_ surface: Surface) -> Double {
        switch surface {
        case .runway: return 0.02
        case .beach: return 0.20
        case .snow: return 0.12
        default: return field == nil ? 0.14 : 0.06
        }
    }

    /// Best grip of a tyre as a share of the weight on it.
    static func tyreGrip(_ surface: Surface) -> Double { surface == .runway ? 0.75 : surface == .snow ? 0.25 : 0.50 }

    /// The same for bare metal.
    static func scrapingFriction(_ surface: Surface) -> Double {
        switch surface {
        case .runway: return 0.36
        case .snow: return 0.28
        case .beach: return 0.55
        default: return 0.46
        }
    }
}

private extension Airfield {
    /// Runway, taxiway, the links between them and the apron, as the ground shader paints them.
    func isPaved(x: Double, z: Double) -> Bool {
        let (along, across) = runwayCoordinates(x: x, z: z), end = length / 2
        guard abs(along) <= end, across > -width / 2, across < 251 else { return false }
        let isOnLink = min(abs(abs(along) - end + 9), abs(along)) < 9 && across < 158
        return across < width / 2 || isOnLink || abs(across - 150) < 9 || abs(along + 120) < 230 && across > 159
    }
}

extension Battle {
    /// Tells an aircraft with wheels what lies below it, just before it moves.
    mutating func layGround(under id: CombatantID) {
        let place = combatants[id].position
        let reach = max(1.5 * combatants[id].spec.aero.span, 40)
        let height = terrain.height(x: place.x, z: place.z)
        guard place.y - height < reach else {
            combatants[id].flight.undercarriage?.ground = nil
            return
        }
        let ground = Vec3(place.x, height, place.z)
        if let field = terrain.airfields.first(where: { $0.distanceFromPad(x: place.x, z: place.z) == 0 }) {
            combatants[id].flight.undercarriage?.ground = GroundPatch(place: ground, normal: Bearing.up, surface: .farmland, field: field, isOpen: true)
            return
        }
        // Looking at the ground takes time, so only just above it.
        guard place.y - height < 12 else {
            combatants[id].flight.undercarriage?.ground = GroundPatch(place: ground, normal: Bearing.up, surface: .farmland, field: nil, isOpen: false)
            return
        }
        let step = 6.0
        let slopeX = (terrain.height(x: place.x + step, z: place.z) - terrain.height(x: place.x - step, z: place.z)) / (2 * step)
        let slopeZ = (terrain.height(x: place.x, z: place.z + step) - terrain.height(x: place.x, z: place.z - step)) / (2 * step)
        let surface = terrain.surface(x: place.x, z: place.z)
        // One that is down already rolls or slides on over ground that is too steep to come down on.
        let isDown = (combatants[id].flight.undercarriage?.airTime ?? 1_000) < 1
        let isOpen: Bool
        switch surface {
        case .farmland, .beach, .snow, .runway: isOpen = hypot(slopeX, slopeZ) < (isDown ? 0.35 : 0.09)
        case .forest, .rock, .town: isOpen = isDown && simd_length(combatants[id].velocity) < 12
        case .water: isOpen = false
        }
        combatants[id].flight.undercarriage?.ground = GroundPatch(
            place: ground, normal: simd_normalize(Vec3(-slopeX, 1, -slopeZ)), surface: surface, field: nil, isOpen: isOpen)
    }

    /// Passes on what the ground did to an aircraft with wheels during the step. True when nothing is left of it.
    mutating func settleOnGround(_ id: CombatantID) -> Bool {
        guard let gear = combatants[id].flight.undercarriage else { return false }
        for event in gear.news {
            switch event {
            case .touchdown(let touch): events.append(.touchedDown(id, touch))
            case .collapse: events.append(.gearCollapsed(id))
            case .chute(let isOpen): events.append(.dragChute(id, isOpen: isOpen))
            }
        }
        if gear.isWrecked { return true }
        if gear.harm != Undercarriage.Harm() {
            var damage = combatants[id].damage
            damage.structure = max(damage.structure - gear.harm.structure, 0.12)
            damage.leftWing = max(damage.leftWing - gear.harm.leftWing, 0.12)
            damage.rightWing = max(damage.rightWing - gear.harm.rightWing, 0.12)
            if gear.harm.stopsEngine { damage.engine = 0 }
            combatants[id].damage = damage
        }
        // Where nobody can come down, and as a last resort anywhere, the ground ends the flight as it does for everyone.
        let place = combatants[id].position
        let clearance = place.y - terrain.height(x: place.x, z: place.z)
        return clearance <= (gear.ground?.isOpen == true ? 0.15 : 1)
    }
}
