import Foundation
import simd
import SkyCore

/// What the engine instruments of a type show at full power. The simulation knows only power; this turns it into the
/// figures a pilot would read.
struct EngineFigures {
    var idle: Double            // revolutions per minute
    var rated: Double           // at full power without emergency boost
    var boosted: Double
    /// Manifold pressure at full power and with emergency power, Pa. Zero for a jet.
    var manifold = 0.0
    var boostedManifold = 0.0
    /// Exhaust temperature at full power and with the afterburner, degrees Celsius.
    var exhaust = 0.0
    var boostedExhaust = 0.0

    static func of(_ id: String) -> EngineFigures { table[id] ?? EngineFigures(idle: 3_000, rated: 10_000, boosted: 10_000, exhaust: 650, boostedExhaust: 700) }

    private static func piston(_ idle: Double, _ rated: Double, _ boosted: Double, _ pressure: Double, _ high: Double) -> EngineFigures {
        EngineFigures(idle: idle, rated: rated, boosted: boosted, manifold: pressure, boostedManifold: high)
    }

    private static func jet(_ idle: Double, _ rated: Double, _ exhaust: Double, _ burning: Double) -> EngineFigures {
        EngineFigures(idle: idle, rated: rated, boosted: rated, exhaust: exhaust, boostedExhaust: burning)
    }

    private static let table: [String: EngineFigures] = [
        "p51d": piston(700, 3_000, 3_000, 61 * 3386.4, 67 * 3386.4), "p47d": piston(650, 2_700, 2_700, 52 * 3386.4, 65 * 3386.4),
        "f6f5": piston(650, 2_700, 2_700, 54 * 3386.4, 60 * 3386.4), "f4u1d": piston(650, 2_700, 2_700, 54 * 3386.4, 60 * 3386.4),
        "bf109g": piston(600, 2_600, 2_800, 1.30 * 98_066, 1.42 * 98_066), "fw190d9": piston(650, 3_000, 3_250, 1.50 * 98_066, 1.80 * 98_066),
        "a6m5": piston(550, 2_700, 2_750, 960 * 133.32, 1_060 * 133.32), "ki84": piston(600, 2_900, 3_000, 1_010 * 133.32, 1_110 * 133.32),
        "la11": piston(550, 2_400, 2_500, 1_000 * 133.32, 1_200 * 133.32), "yak9p": piston(600, 3_000, 3_200, 1_050 * 133.32, 1_140 * 133.32),
        "f80c": jet(4_000, 11_750, 660, 660), "f86f": jet(2_800, 7_950, 690, 690), "f9f2": jet(3_500, 12_300, 680, 680),
        "mig15bis": jet(2_500, 11_560, 690, 690), "mig17f": jet(2_500, 11_560, 690, 740), "mig19": jet(4_200, 11_150, 625, 650),
        "mig21": jet(3_900, 11_150, 640, 680), "f4e": jet(4_850, 7_460, 625, 645), "f8e": jet(5_800, 9_900, 600, 620), "f105d": jet(5_200, 8_650, 590, 610),
    ]
}

/// Keeps the instruments of the real cockpit moving as real ones do: late, and never in jumps.
struct CockpitGauges {
    private(set) var readings: PanelReadings
    private let figures: EngineFigures
    private var isWarm = false          // the first reading is taken over at once
    private var heading = 0.0

    init(_ craft: Combatant) {
        readings = PanelReadings(craft.flight)
        figures = .of(craft.spec.id)
    }

    /// `controls` is what the player's hands do; the computer's are worked out from how the aircraft moves.
    mutating func advance(_ sortie: Sortie, controls: ControlInput, fires: Bool, target: CombatantID?, missile: Int, dt: Double) {
        let me = sortie.player, state = me.flight.state, readout = me.flight.readout
        let old = readings
        var new = PanelReadings(me.flight)
        let air = Atmosphere.at(altitude: state.position.y)
        func ease(_ value: Double, _ target: Double, _ time: Double) -> Double {
            isWarm ? value + (target - value) * (1 - exp(-dt / time)) : target
        }

        new.airspeed = ease(old.airspeed, readout.indicatedAirspeed, 0.15)
        new.altitude = ease(old.altitude, state.position.y, 0.2)
        new.trueAirspeed = readout.airspeed
        new.mach = readout.mach
        new.alpha = ease(old.alpha, readout.alpha, 0.1)
        new.loadFactor = ease(old.loadFactor, readout.loadFactor, 0.06)
        // An aircraft that starts in the air needs a moment until its wings carry it.
        let counts = sortie.battle.time > 2
        new.highestLoad = counts ? max(old.highestLoad, new.loadFactor) : 1
        new.lowestLoad = counts ? min(old.lowestLoad, new.loadFactor) : 1
        new.height = max(state.position.y - sortie.battle.terrain.height(x: state.position.x, z: state.position.z), 0)
        new.climb = ease(old.climb, state.velocity.y, 1.2)
        let turned = remainder(new.heading - heading, 2 * .pi)
        heading = new.heading
        new.turnRate = ease(old.turnRate, isWarm && dt > 0 ? turned / dt : 0, 0.35)
        // The ball hangs where the pull of the wings and the ground points: against the side force.
        new.slip = ease(old.slip, (readout.beta * 0.9).clamped(-0.35, 0.35), 0.25)

        // Engine.
        let runs = state.fuel > 0 && me.damage.engine > 0.02
        let health = runs ? 0.45 + 0.55 * me.damage.engine : 0
        let full = lerp(figures.rated, figures.boosted, state.boost)
        // A constant-speed propeller holds its revolutions down to about a third of the power.
        let isPiston = figures.manifold > 0
        let windmill = isPiston ? min(state.power * 3, 1) : state.power
        let wanted = runs ? lerp(figures.idle, full, windmill) * (0.7 + 0.3 * health) : isPiston ? min(readout.airspeed * 9, 1_400) : readout.airspeed * 6
        new.rpm = ease(old.rpm, wanted, isPiston ? 0.5 : 0.8)
        new.rpmShare = new.rpm / figures.rated
        var pressure = air.pressure
        if case .piston(let engine) = me.spec.engine {
            let best = lerp(engine.militaryPower(state.position.y) / engine.militaryPower(0), engine.emergencyPower(state.position.y) / engine.emergencyPower(0), state.boost)
            let top = lerp(figures.manifold, figures.boostedManifold, state.boost) * min(best, 1)
            pressure = runs ? lerp(0.30 * air.pressure, max(top, 0.5 * air.pressure), state.power) : air.pressure
        }
        new.manifold = ease(old.manifold, pressure, 0.4)
        let heat = figures.exhaust * (0.62 + 0.38 * state.power) + (figures.boostedExhaust - figures.exhaust) * state.boost
        new.exhaust = ease(old.exhaust, runs ? heat + (1 - me.damage.engine) * 120 : 60, 1.5)
        new.outsideAir = air.temperature - 273.15
        let hot = me.damage.onFire || me.damage.engine < 0.6 ? 45.0 : 0
        new.coolant = ease(old.coolant, runs ? 92 + 16 * state.power + 8 * state.boost + hot : 30, 14)
        new.oilHeat = ease(old.oilHeat, runs ? 62 + 18 * state.power + hot * 0.8 : 25, 18)
        new.oilPressure = ease(old.oilPressure, runs ? (0.35 + 0.65 * new.rpmShare) * 5.4e5 * me.damage.engine : 0, 0.8)
        new.fuelMass = state.fuel

        // Hands and feet.
        let isFlownByHand = sortie.battle.player == me.id
        let roll = me.spec.aero.rollRateByIAS(readout.indicatedAirspeed).radians
        let guess = SIMD2((-state.rates.z / max(roll, 0.2)).clamped(-1, 1), ((readout.loadFactor - 1) / (me.spec.aero.maxG - 1)).clamped(-1, 1))
        let stick = isFlownByHand ? SIMD2(controls.roll, controls.pitch) : guess
        new.stick = SIMD2(ease(old.stick.x, stick.x, 0.07), ease(old.stick.y, stick.y, 0.07))
        new.pedals = ease(old.pedals, isFlownByHand ? controls.yaw : 0, 0.1)
        new.throttleLever = ease(old.throttleLever, isFlownByHand ? controls.throttle : state.power, 0.12)
        new.gearLever = ease(old.gearLever, isFlownByHand ? (controls.gearDown ? 1 : 0) : state.gear.rounded(), 0.12)
        new.flapLever = ease(old.flapLever, isFlownByHand ? controls.flaps : state.flaps, 0.12)
        new.fires = fires

        new.rounds = me.roundsLeft.isEmpty ? nil : me.roundsLeft.reduce(0, +)
        new.missiles = me.missilesLeft
        new.missile = missile
        new.missileIsReady = me.spec.missiles.indices.contains(missile) && sortie.battle.missileShot(by: me.id, index: missile, at: target).isValid
        new.onFire = me.damage.onFire
        new.isDamaged = me.damage.controls < 0.7 || me.damage.structure < 0.5
        let coming = sortie.battle.missiles.filter { $0.target == me.id }
            .min { simd_distance($0.position, state.position) < simd_distance($1.position, state.position) }
        new.isHunted = coming != nil
        if let coming {
            let seen = state.attitude.inverse.act(coming.position - state.position)
            new.threatBearing = atan2(seen.x, -seen.z)
            if case .command = coming.spec.guidance { new.threatIsGround = true }
        }
        new.clock = sortie.mission.hour * 3_600 + sortie.battle.time
        new.flightTime = sortie.battle.time
        new.contacts = Self.contacts(in: sortie.battle, of: me, target: target)
        new.targetRange = new.contacts.first(where: \.isTarget)?.range
        readings = new
        isWarm = true
    }

    /// Everyone within 60 degrees of the nose, nearest first.
    private static func contacts(in battle: Battle, of me: Combatant, target: CombatantID?) -> [RadarContact] {
        let toBody = me.attitude.inverse
        let found = battle.combatants.compactMap { craft -> RadarContact? in
            guard craft.id != me.id, craft.status == .flying else { return nil }
            let place = toBody.act(craft.position - me.position)
            let range = simd_length(place)
            guard place.z < -0.5 * range, range < 80_000 else { return nil }
            return RadarContact(bearing: atan2(place.x, -place.z), elevation: atan2(place.y, -place.z), range: range,
                                isTarget: craft.id == target, isFriend: craft.side == me.side)
        }
        return Array(found.sorted { $0.range < $1.range }.prefix(12))
    }
}

extension PanelReadings {
    /// How full a tank is that holds this part of all the fuel; the fuel near 0 is burnt last.
    func tank(_ share: ClosedRange<Double>) -> Double {
        ((fuel - share.lowerBound) / (share.upperBound - share.lowerBound)).clamped(0, 1)
    }
}
