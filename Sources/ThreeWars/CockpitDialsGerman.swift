import Foundation
import simd

/// Instruments of German aircraft of 1943 to 1945: metric, white on matt black, with hardly a word on them. The large ones
/// have a face of 74 mm in a hole of 80, the small ones of 50. Many scales begin at the bottom of the dial.
extension Dial {
    private static func large(_ radius: Float = 0.037) -> Dial { Dial(radius: radius, .german, face: 0x111213) }
    private static func small(_ radius: Float = 0.0255) -> Dial { Dial(radius: radius, .german, face: 0x111213) }

    // MARK: Flight

    /// Past 750 km/h the hand runs on over the zero at the bottom and is read on the inner scale.
    static func airspeedGerman() -> Dial {
        let sweep: Sweep = [(0, 180), (100, 197), (200, 243), (300, 292), (400, 330), (500, 382), (600, 442), (700, 487), (750, 510), (900, 585)]
        var d = large()
        d.scale(sweep, radius: 0.49)
        d.ticks(every: 10, 750...900, length: 0.04, width: 0.012)
        d.ticks(every: 50, 750...900, length: 0.08, width: 0.022)
        d.numbers([800, 900], inset: 0.15, size: 0.075)
        d.scale(sweep)
        d.ticks(every: 10, 100...750, length: 0.07, width: 0.012)
        d.ticks(every: 50, 100...750, length: 0.11, width: 0.020)
        d.ticks(every: 100, 0...700, length: 0.16, width: 0.034)
        d.numbers([100, 200, 300, 400, 500, 600, 700], inset: 0.29, size: 0.125)
        d.word("km/h", 0, 0.27, size: 0.105)
        d.hand(.lance, length: 0.88, ink: Ink.white) { $0.airspeed.kmh }
        return d
    }

    /// The hand goes round once in a kilometre, from the bottom; the window above counts the kilometres.
    static func altimeterGerman(pressure: String = "1013") -> Dial {
        var d = large()
        d.scale([(0, 180), (1_000, 540)])
        d.ticks(every: 10, length: 0.06, width: 0.011)
        d.ticks(every: 50, length: 0.10, width: 0.018)
        d.ticks(every: 100, length: 0.15, width: 0.034)
        d.numbers(every: 100, factor: 0.001, inset: 0.30, size: 0.112, digits: 1)
        d.word("km", 0.30, 0.30, size: 0.12)
        d.paint { p in
            p.rect(0, 0.30, 0.30, 0.34, Ink.white)
            p.rect(0, -0.34, 0.40, 0.17, Ink.white)
            p.rect(0, -0.34, 0.37, 0.14, 0x111213)
            p.text(pressure, Float2(0, -0.34), size: 0.085, Ink.white)
            p.text("mb", Float2(0.30, -0.34), size: 0.065, Ink.white)
        }
        let cell: Float = 0.34
        let strip = Picture(size: Float2(0.30, cell * 16)) { p in
            p.fill(0x111213)
            for km in 0..<16 { p.text("\(km)", Float2(0, (Float(km) - 7.5) * cell), size: 0.20, Ink.white) }
        }
        d.window(0, 0.30, .box(0.27, 0.31), strip) {
            let km = max($0.altitude, 0) / 1_000, whole = km.rounded(.down)
            return Shift(y: (min(whole + max((km - whole) * 10 - 9, 0), 15) - 7.5) * Double(cell))
        }
        d.hand(.lance, length: 0.88, turns: true) { $0.altitude }
        return d
    }

    /// Horizon, turn needle and ball behind one glass: the instrument for flying blind.
    static func horizonGerman() -> Dial {
        var d = large(0.0515)
        d.paint { p in
            for side: Float in [-1, 1] {
                for a: Float in [10, 20, 30, 45, 60, 80] { for way: Float in [-1, 1] { p.line(Painter.onDial(0.80, side * 90 + way * a), Painter.onDial(a == 30 || a == 60 ? 0.93 : 0.87, side * 90 + way * a), width: 0.018, Ink.white) } }
                p.line(Float2(side * 0.80, 0), Float2(side * 0.95, 0), width: 0.034, Ink.white)
            }
            // What the turn needle points at: straight, and the bend of a standard turn to each side.
            for x: Float in [-0.27, 0, 0.27] { p.shape([Float2(x - 0.055, 0.95 - x * x * 0.6), Float2(x + 0.055, 0.95 - x * x * 0.6), Float2(x + 0.04, 0.82 - x * x * 0.6), Float2(x - 0.04, 0.82 - x * x * 0.6)], Ink.white) }
        }
        let perDegree = 0.0125
        let world = Picture(size: Float2(2.2, 3.4)) { p in
            p.fill(0x3B4650)
            p.rect(0, -1, 2.2, 2, 0x17130F)
            p.rect(0, 0, 2.2, 0.045, 0xF4F2E8)
            for side: Float in [-1, 1] { p.shape([Float2(side * 0.77, 0), Float2(side * 0.62, 0.07), Float2(side * 0.62, -0.07)], 0xF4F2E8) }
        }
        d.window(0, 0, .disc(0.77), world) { Shift(y: ($0.pitch * 180 / .pi).clamped(-52, 52) * perDegree, turned: -$0.bank * 180 / .pi) }
        let wing: [Float2] = [Float2(-0.50, -0.022), Float2(-0.12, -0.022), Float2(-0.12, 0.022), Float2(-0.50, 0.022)]
        d.cover(wing, 0xF2EFE2)
        d.cover(wing.map { Float2(-$0.x, $0.y) }.reversed(), 0xF2EFE2)
        d.cover((0..<20).map { Painter.onDial(0.052, -Float($0) * 18) }, 0xF2EFE2)
        d.scale([(-6, -30), (6, 30)], at: Float2(0, -0.12), radius: 1.0)
        d.hand(.lance, length: 0.86, width: 0.075, tail: 0, hub: 0.05) { $0.turnRate * 180 / .pi }
        d.ballTube(y: -0.55, width: 0.80, face: 0x111213)
        return d
    }

    /// The bent tube with its ball in front of whatever moves behind it.
    mutating func ballTube(y: Float, width: Float, face: UInt32) {
        let radius: Float = 1.5, half = asin(width / 2 / radius) * 180 / .pi
        let tube = Picture(size: Float2(width + 0.14, 0.34)) { p in
            p.fill(face)
            p.arc(Float2(0, radius - 0.03), radius, from: 180 + half, to: 180 - half, width: 0.20, 0xDAD8C8)
            for x: Float in [-0.115, 0.115] { p.line(Float2(x, -0.14), Float2(x, 0.08), width: 0.022, 0x0A0A0A) }
        }
        window(0, y + 0.03, .box(width + 0.12, 0.32), tube) { _ in Shift() }
        bead(0, y, radius: radius, size: 0.088) { ($0.slip * 90).clamped(-Double(half) + 3.5, Double(half) - 3.5) }
    }

    /// Metres a second, zero at nine o'clock and climb over the top.
    static func climbGerman() -> Dial {
        var d = large()
        d.scale([(-30, -255), (-20, -225), (-10, -183), (-5, -143), (0, -90), (5, -37), (10, 3), (20, 45), (30, 75)])
        d.ticks(every: 1, -5...5, length: 0.07, width: 0.012)
        d.ticks(every: 5, length: 0.12, width: 0.022)
        d.ticks([-30, -20, -10, -5, 0, 5, 10, 20, 30], length: 0.16, width: 0.034)
        d.names([-30, -20, -10, -5, 0, 5, 10, 20, 30].map { ($0, String(Int(abs($0)))) }, inset: 0.29, size: 0.14)
        d.word("m/s", 0.20, 0.0, size: 0.115)
        d.hand(.lance, length: 0.88) { $0.climb }
        return d
    }

    /// The repeater of a compass in the tail: an aircraft seen from above turns over the rose.
    static func compassGerman() -> Dial {
        var d = large()
        d.scale([(0, 0), (360, 360)])
        d.ticks(every: 5, length: 0.07, width: 0.012)
        d.ticks(every: 10, length: 0.11, width: 0.020)
        d.ticks(every: 30, length: 0.14, width: 0.032)
        d.names([(0, "N"), (30, "3"), (60, "6"), (90, "O"), (120, "12"), (150, "15"), (180, "S"), (210, "21"), (240, "24"), (270, "W"), (300, "30"), (330, "33")], inset: 0.26, size: 0.125)
        let half: [Float2] = [Float2(0.035, -0.56), Float2(0.17, -0.55), Float2(0.17, -0.46), Float2(0.045, -0.42), Float2(0.06, -0.04), Float2(0.48, 0.00), Float2(0.48, 0.10), Float2(0.07, 0.20), Float2(0.05, 0.42), Float2(0.005, 0.62)]
        d.hand(.outline(half + half.reversed().map { Float2(-$0.x, $0.y) }), hub: 0, turns: true) { $0.heading * 180 / .pi }
        return d
    }

    /// Two needles that cross over the middle when the aircraft flies toward the beacon at the right distance.
    static func homingGerman() -> Dial {
        var d = small(0.026)
        d.paint { p in
            p.ring(.zero, 0.30, width: 0.03, Ink.white)
            for x: Float in [-0.62, -0.40, 0.40, 0.62] { p.disc(Float2(x, 0), 0.04, Ink.white) }
            p.text("AFN 2", Float2(0, 0.66), size: 0.10, Ink.white)
        }
        d.scale([(-1, -40), (1, 40)], at: Float2(0, -0.78), radius: 1.45)
        d.hand(.bar, length: 1.30, width: 0.045, tail: 0, hub: 0) { sin($0.flightTime * 0.35) * 0.10 }
        d.scale([(-1, 50), (1, 130)], at: Float2(-0.78, 0), radius: 1.45)
        d.hand(.bar, length: 1.30, width: 0.045, tail: 0, hub: 0) { 0.12 + sin($0.flightTime * 0.21) * 0.06 }
        d.lamp(0, -0.62, size: 0.11, 0xD8D0B0) { _ in false }
        return d
    }

    static func clockGerman(radius: Float = 0.026) -> Dial {
        var d = small(radius)
        d.scale([(0, 0), (60, 360)], at: Float2(0, -0.34), radius: 0.24)
        d.paint { p in p.ring(Float2(0, -0.34), 0.25, width: 0.014, Ink.white) }
        d.ticks(every: 10, length: 0.07, width: 0.018)
        d.hand(.needle, length: 0.20, width: 0.045, tail: 0.05, hub: 0.03, turns: true) { $0.clock.truncatingRemainder(dividingBy: 60).rounded(.down) }
        d.scale([(0, 0), (12, 360)])
        d.ticks(every: 0.2, length: 0.05, width: 0.014)
        d.ticks(every: 1, length: 0.10, width: 0.034)
        d.names([1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12].map { (Double($0 % 12), "\($0)") }, inset: 0.25, size: 0.17, ink: Ink.lume)
        d.hand(.leaf, length: 0.52, width: 0.15, tail: 0.12, ink: Ink.lume, turns: true) { $0.clock / 3_600 }
        d.hand(.lance, length: 0.82, width: 0.09, tail: 0.15, ink: Ink.lume, turns: true) { $0.clock / 300 }
        return d
    }

    // MARK: Engine

    /// Manifold pressure in atmospheres.
    static func boostGerman(_ sweep: Sweep, numbers: [Double], limit: Double) -> Dial {
        var d = large()
        d.scale(sweep)
        d.ticks(every: 0.02, length: 0.06, width: 0.011)
        d.ticks(every: 0.1, length: 0.11, width: 0.022)
        d.ticks(numbers, length: 0.16, width: 0.034)
        d.numbers(numbers, inset: 0.30, size: 0.125, digits: 1)
        d.word("ata", 0, 0.27, size: 0.12)
        d.word("LADEDRUCK", 0, -0.30, size: 0.062)
        d.redline(limit)
        d.hand(.lance, length: 0.88) { $0.manifold.ata }
        return d
    }

    /// Hundreds of revolutions a minute.
    static func tachometerGerman(_ sweep: Sweep, numbers: [Double], limit: Double) -> Dial {
        var d = large()
        d.scale(sweep)
        d.ticks(every: 0.5, length: 0.06, width: 0.011)
        d.ticks(every: 1, length: 0.10, width: 0.018)
        d.ticks(numbers, length: 0.16, width: 0.034)
        d.numbers(numbers, inset: 0.29, size: 0.135)
        d.word("U/min", 0, 0.27, size: 0.095)
        d.word("× 100", 0, -0.27, size: 0.095)
        d.redline(limit)
        d.hand(.lance, length: 0.88) { $0.rpm / 100 }
        return d
    }

    /// The angle of the propeller blades, shown like the time: 12:00 is the finest pitch, for take-off.
    static func propellerGerman(diameter: Double, gear: Double) -> Dial {
        var d = small(0.0265)
        d.scale([(0, 0), (12, 360)])
        d.ticks(every: 0.2, length: 0.06, width: 0.014)
        d.ticks(every: 1, length: 0.13, width: 0.034)
        d.names((1...12).map { (Double($0 % 12), "\($0)") }, inset: 0.28, size: 0.17)
        func time(_ r: PanelReadings) -> Double {
            // The air meets the blade at this angle three quarters of the way out; six degrees are an hour.
            let round = max(r.rpm * gear / 60 * 2 * .pi * diameter / 2 * 0.75, 20)
            return 12 - ((atan(r.trueAirspeed / round) * 180 / .pi - 23) / 6).clamped(0, 5.5)
        }
        d.hand(.leaf, length: 0.50, width: 0.15, tail: 0.10, turns: true) { time($0) }
        d.hand(.lance, length: 0.84, width: 0.09, tail: 0.14, turns: true) { time($0) * 12 }
        return d
    }

    /// Any small gauge with a scale of its own. Its colour stands on the ring outside: see `Bezel.german`.
    static func gaugeGerman(
        _ name: String, unit: String, _ sweep: Sweep, every step: Double, numbers: [Double], factor: Double = 1, digits: Int = 0, good: ClosedRange<Double>? = nil, limit: Double? = nil,
        radius: Float = 0.0245, _ read: @escaping Reading
    ) -> Dial {
        var d = small(radius)
        d.scale(sweep)
        if let good { d.band(good.lowerBound, good.upperBound, Ink.white, width: 0.05) }
        d.ticks(every: step, length: 0.10, width: 0.020)
        d.ticks(numbers, length: 0.17, width: 0.038)
        d.numbers(numbers, factor: factor, inset: 0.34, size: 0.165, digits: digits)
        d.word(name, 0, 0.23, size: 0.105)
        d.word(unit, 0, -0.33, size: 0.115)
        if let limit { d.redline(limit, length: 0.22) }
        d.hand(.lance, length: 0.86, width: 0.10, hub: 0.10, read)
        return d
    }

    /// Fuel pressure on the left, oil pressure on the right, both from the bottom up.
    static func pressuresGerman(oil most: Double) -> Dial {
        var d = small()
        d.paint { p in
            p.text("kg/cm²", Float2(0, 0.26), size: 0.095, Ink.white)
            p.text("KRAFTSTOFF", Float2(-0.30, -0.06), size: 0.055, Ink.yellow, narrow: 0.85)
            p.text("ÖL", Float2(0.34, -0.05), size: 0.09, 0xC98A5A)
        }
        d.scale([(0, 200), (3, 335)])
        d.ticks(every: 0.5, length: 0.10, width: 0.020)
        d.ticks(every: 1, length: 0.17, width: 0.036)
        d.numbers(every: 1, inset: 0.32, size: 0.15)
        d.hand(.lance, length: 0.82, width: 0.10, hub: 0.10) { $0.oilPressure > 1e5 ? 1.6 : 0 }
        d.scale([(0, 160), (most, 25)])
        d.ticks(every: 1, length: 0.10, width: 0.020)
        d.ticks(every: 5, length: 0.17, width: 0.036)
        d.numbers(every: 5, inset: 0.32, size: 0.15)
        d.hand(.lance, length: 0.82, width: 0.10, hub: 0.10) { $0.oilPressure / 98_066 }
        return d
    }

    /// One hand for two tanks, whichever the selector beside it is turned to: the rear one, emptied first, is read on the
    /// outer scale, the front one on the inner. Litres.
    static func fuelFw190(rear: Double, front: Double, _ isFront: @escaping (PanelReadings) -> Bool) -> Dial {
        var d = small(0.0245)
        d.paint { p in
            p.text("HINTEN", Float2(0, 0.27), size: 0.095, Ink.white)
            p.text("VORN", Float2(0, -0.40), size: 0.095, Ink.white)
            p.text("LITER", Float2(0, -0.62), size: 0.085, Ink.white)
        }
        d.scale([(0, -120), (front, 120)], radius: 0.52)
        d.ticks(every: 50, length: 0.10, width: 0.026)
        d.ticks([0, front], length: 0.14, width: 0.034)
        d.scale([(0, -120), (rear, 120)])
        d.ticks(every: 20, length: 0.08, width: 0.018)
        d.ticks([0, 100, 200, rear], length: 0.15, width: 0.036)
        d.numbers([0, 100, 200, rear], inset: 0.27, size: 0.125)
        d.scale([(0, -120), (1, 120)])
        d.hand(.lance, length: 0.86, width: 0.10, hub: 0.10) { $0.tank(isFront($0) ? 0...(front / (front + rear)) : (front / (front + rear))...1) }
        return d
    }

    /// Two eyelids that open with every breath.
    static func oxygenFlowGerman() -> Dial {
        var d = small(0.0235)
        d.word("O₂", 0, 0.56, size: 0.17)
        d.paint { $0.rect(0, -0.02, 1.16, 0.62, 0x050505) }
        let lids = Picture(size: Float2(1.2, 2.2)) { p in
            p.fill(0x0A0A0A)
            p.rect(0, 0.55, 1.2, 1.1, 0xE9E7DA)
            p.rect(0, 0.55, 1.2, 0.04, 0x0A0A0A)
        }
        d.window(0, -0.02, .box(1.10, 0.56), lids) { Shift(y: sin($0.flightTime * 1.6) > -0.1 ? 0.55 : -0.55) }
        return d
    }
}

extension Finish {
    /// Black knobs and grips, rubbed a little: what is not worn at all would shine at night along its edges.
    static let ebonite = Finish(.paint, 0x17140F, gloss: 0.50, wear: 0.05)
}

extension Bezel {
    /// The black flange of a German instrument, or with a ring in the colour of what runs through its pipes.
    static func german(_ ring: UInt32? = nil) -> Bezel {
        Bezel(width: ring == nil ? 0.0055 : 0.0060, height: 0.0065, finish: Finish(.paint, ring ?? 0x1C1D1F, gloss: 0.32, wear: 0.35))
    }

    enum GermanPipe {
        static let fuel: UInt32 = 0xD9A81E, oil: UInt32 = 0x7A3B22, coolant: UInt32 = 0x3F7A3F, oxygen: UInt32 = 0x3F8FC0
    }
}

extension CockpitBuilder {
    /// The rounds left in each gun, as white strips that shrink in their windows.
    /// - Parameter full: rounds with which the aircraft takes off, all guns together
    mutating func roundsGerman(_ place: Place, _ width: Float, _ height: Float, strips: Int, lamps: Bool = false, full: Int, _ finish: Finish) {
        let front = box(place, width, height, 0.012, corner: 0.006, finish)
        let tall = height * (lamps ? 0.62 : 0.72), low = -height / 2 + height * 0.10, apart = width / Float(strips + 1) * 1.12
        for i in 0..<strips {
            let x = (Float(i) - Float(strips - 1) / 2) * apart, foot = front.moved(x, low)
            box(foot.moved(0, tall / 2), 0.0135, tall + 0.005, 0.0015, corner: 0.001, round: 0.0004, .gunMetal)
            painted(foot.moved(0, 0, 0.0014), [Float2(-0.0050, 0), Float2(0.0050, 0), Float2(0.0050, tall), Float2(-0.0050, tall)], 0x060606, gloss: 0.1)
            moving(Motion { r in
                var m = matrix_identity_float4x4
                let share = Float((Double(r.rounds ?? 0) / Double(full)).clamped(0.004, 1)), up = foot.up, base = simd_dot(foot.origin, up)
                for (i, axis) in [Float3(1, 0, 0), Float3(0, 1, 0), Float3(0, 0, 1)].enumerated() { m[i] = SIMD4(axis + up * ((share - 1) * simd_dot(up, axis)), 0) }
                m[3] = SIMD4(up * (base * (1 - share)), 1)
                return m
            }) { c in
                c.solid.flat([foot.point(-0.0042, 0, 0.0021), foot.point(0.0042, 0, 0.0021), foot.point(0.0042, tall, 0.0021), foot.point(-0.0042, tall, 0.0021)],
                             normal: foot.out, Finish(.paint, Ink.white, gloss: 0.2, wear: 0), part: c.part)
            }
            for mark in 0...4 { label("–", front, x - 0.0095, low + tall * Float(mark) / 4, size: 0.0030) }
            if lamps { lamp(front, x, height * 0.36, radius: 0.0042, 0xD8281A) { ($0.rounds ?? 0) == 0 } }
        }
    }

    /// The card that tells what the compass really shows on each course.
    mutating func compassCardGerman(_ place: Place, turned: Float = 0) {
        placard(place.turned(turned), 0, 0, 0.150, 0.080) { p in
            p.fill(0xD9D5C4)
            p.text("DEVIATION", Float2(0, 0.030), size: 0.0056, 0x181818)
            for (i, row) in [["N", "30", "60", "O", "120", "150"], ["1", "31", "62", "91", "119", "148"], ["S", "210", "240", "W", "300", "330"], ["179", "211", "242", "272", "301", "329"]].enumerated() {
                for (k, text) in row.enumerated() { p.text(text, Float2(-0.058 + Float(k) * 0.0232, 0.016 - Float(i) * 0.0145), size: 0.0054, i % 2 == 0 ? 0x181818 : 0x9A1C14) }
            }
            p.line(Float2(-0.070, -0.0055), Float2(0.070, -0.0055), width: 0.0005, 0x181818)
        }
    }
}
