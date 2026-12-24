import Foundation
import simd

/// Instruments of the first American jets, 1950: knots with a drum for the tens, per cent of full revolutions, the heat of
/// the jet pipe. What they share with propeller aircraft is in CockpitDialsUS.swift.
extension Dial {
    private static func large(_ inches: Float = 2.75) -> Dial { Dial(inches: inches, .american, ink: Ink.cream) }
    private static func small(_ inches: Float = 1.85) -> Dial { Dial(inches: inches, .american, ink: Ink.cream) }

    // MARK: Flight

    /// Two and three figures of the airspeed on one scale. The little drum counts what lies between the hundreds.
    static func airspeedKorea(
        _ sweep: Sweep, numbers: [Double], unit: String = "KNOTS", caution: Double? = nil, redline: Double, hasDrum: Bool = true, limitHand: Double? = nil
    ) -> Dial {
        var d = large()
        let inKnots = unit == "KNOTS", read: Reading = { inKnots ? $0.airspeed.knots : $0.airspeed.mph }
        d.scale(sweep)
        d.ticks(every: 10, length: 0.08, width: 0.013)
        d.ticks(every: 50, length: 0.15, width: 0.026)
        d.numbers(numbers, inset: 0.29, size: 0.125)
        d.word("AIRSPEED", 0, hasDrum ? -0.22 : 0.30, size: 0.072)
        d.word(unit, 0, hasDrum ? -0.34 : 0.17, size: 0.080)
        if let caution { d.ticks([caution], length: 0.17, width: 0.034, ink: Ink.yellow) }
        d.redline(redline)
        if hasDrum {
            let cell = 0.17
            let strip = Picture(size: Float2(0.36, 12 * Float(cell))) { p in
                p.fill(0x0A0A0A)
                for i in -1...10 {
                    p.text(String(format: "%02d", (i + 10) % 10 * 10), Float2(-0.03, (Float(i) - 4.5) * Float(cell)), size: 0.105, Ink.cream)
                    p.line(Float2(0.12, (Float(i) - 4.5) * Float(cell)), Float2(0.18, (Float(i) - 4.5) * Float(cell)), width: 0.014, Ink.cream)
                }
            }
            d.paint { p in p.rect(0, 0.26, 0.42, 0.38, 0x2C2C2E) }
            d.window(0, 0.26, .box(0.36, 0.32), strip, roller: true) { Shift(y: (max(read($0), 0).truncatingRemainder(dividingBy: 100) / 10 - 4.5) * cell) }
        }
        if let limitHand { d.hand(.outline([Float2(-0.02, 0), Float2(0.02, 0), Float2(0.03, 0.80), Float2(-0.03, 0.80)]), ink: Ink.red) { _ in limitHand } }
        d.hand(.lance, length: 0.86, read)
        return d
    }

    /// As in all aircraft, but with a striped flag that warns below 16,000 feet.
    static func altimeterKorea(ink: UInt32 = Ink.cream) -> Dial {
        var d = large()
        d.ink = ink
        d.scale([(0, 0), (1_000, 360)])
        d.ticks(every: 20, length: 0.08, width: 0.013)
        d.ticks(every: 100, length: 0.15, width: 0.028)
        d.numbers(every: 100, factor: 0.01, inset: 0.28, size: 0.17)
        d.word("ALTITUDE", 0, 0.34, size: 0.075)
        d.word("100 FEET", 0, 0.23, size: 0.060)
        d.paint { p in
            p.rect(0.42, 0, 0.27, 0.13, 0x050505)
            p.rect(0.42, 0, 0.25, 0.11, Ink.cream)
            p.text("29.92", Float2(0.42, 0), size: 0.075, 0x101010, narrow: 0.9)
        }
        let flag = Picture(size: Float2(0.44, 0.48)) { p in
            p.fill(0x0A0A0A)
            p.rect(0, 0.12, 0.44, 0.24, Ink.cream)
            for i in -4...4 {
                let x = Float(i) * 0.11
                p.shape([Float2(x - 0.12, 0), Float2(x - 0.065, 0), Float2(x + 0.175, 0.24), Float2(x + 0.12, 0.24)], 0x0A0A0A)
            }
        }
        d.window(0, -0.36, .box(0.42, 0.17), flag) { Shift(y: $0.altitude.feet < 16_000 ? 0.12 : -0.12) }
        d.hand(.arrow, length: 0.42, width: 0.09, tail: 0.12, turns: true) { $0.altitude.feet / 100 }
        d.hand(.leaf, length: 0.56, width: 0.17, tail: 0.14, turns: true) { $0.altitude.feet / 10 }
        d.hand(.lance, length: 0.88, width: 0.075, turns: true) { $0.altitude.feet }
        return d
    }

    /// The black ball of the J-8 with its white bar, under a little pair of wings. The card says where nose and ground are
    /// when the bar has gone out of sight.
    /// - Parameter seen: from how far above its axis the pilot looks at the dial, degrees. The ball bulges toward him, and
    ///   only when it is set for that angle do bar and wings meet in level flight.
    static func attitudeKorea(inches: Float = 2.85, seen: Double = 24) -> Dial {
        var d = large(inches)
        // The ball has 0.9 radii of the dial and its front stands 0.37 before the wings.
        let lift = asin(tan(seen * .pi / 180) * 0.37 / 0.9)
        d.paint { p in
            for a: Float in [-90, -60, -30, 0, 30, 60, 90] { p.line(Painter.onDial(0.83, a), Painter.onDial(a == 0 ? 0.97 : 0.93, a), width: a == 0 ? 0.045 : 0.026, Ink.cream) }
            for a: Float in [-20, -10, 10, 20] { p.line(Painter.onDial(0.83, a), Painter.onDial(0.89, a), width: 0.014, Ink.cream) }
        }
        d.ball(radius: 0.80, paint: { p in
            p.fill(0x121314)
            p.rect(0, 45, 360, 90, 0x1D2022)
            p.rect(0, 0, 360, 2.6, 0xF6F2E2)
            for pitch: Float in [-60, -30, 30, 60] {
                p.rect(0, pitch, 40, 0.8, Ink.cream)
                p.text(pitch > 0 ? "CLIMB" : "DIVE", Float2(0, pitch * 0.76), size: 6, Ink.cream)
                p.text("\(Int(abs(pitch)))", Float2(-26, pitch), size: 4.6, Ink.cream)
                p.text("\(Int(abs(pitch)))", Float2(26, pitch), size: 4.6, Ink.cream)
            }
            for pitch: Float in [-15, 15] { p.rect(0, pitch, 16, 0.6, Ink.cream) }
        }, turn: { Self.leaning($0, by: lift) })
        d.scale([(-180, 180), (180, -180)])
        d.hand(.outline([Float2(-0.055, 0.66), Float2(0.055, 0.66), Float2(0, 0.79)]), hub: 0, turns: true) { $0.bank * 180 / .pi }
        for side: Float in [-1, 1] {
            d.cover([Float2(0.12, -0.020), Float2(0.52, -0.020), Float2(0.52, 0.026), Float2(0.16, 0.026)].map { Float2($0.x * side, $0.y) }, 0xF2EFE2)
        }
        d.cover([Float2(-0.13, -0.02), Float2(0, -0.10), Float2(0.13, -0.02), Float2(0.10, 0.0), Float2(0, -0.062), Float2(-0.10, 0.0)], 0xF2EFE2)
        d.cover([Float2(-0.05, -0.98), Float2(0.05, -0.98), Float2(0.03, -0.80), Float2(-0.03, -0.80)], 0x2A2B2D)
        return d
    }

    /// The attitude as the ball has to show it when its middle is seen `angle` above its axis.
    private static func leaning(_ r: PanelReadings, by angle: Double) -> (pitch: Double, roll: Double, heading: Double) {
        let bank = simd_double3x3(rows: [SIMD3(cos(r.bank), sin(r.bank), 0), SIMD3(-sin(r.bank), cos(r.bank), 0), SIMD3(0, 0, 1)])
        let nod = simd_double3x3(rows: [SIMD3(1, 0, 0), SIMD3(0, cos(r.pitch), sin(r.pitch)), SIMD3(0, -sin(r.pitch), cos(r.pitch))])
        let lean = simd_double3x3(rows: [SIMD3(1, 0, 0), SIMD3(0, cos(angle), -sin(angle)), SIMD3(0, sin(angle), cos(angle))])
        let m = nod * bank * lean
        return (asin(m[2][1].clamped(-1, 1)), atan2(-m[0][1], m[1][1]), atan2(m[2][0], m[2][2]))
    }

    /// A gyro that a compass in the wing keeps true: one hand over a rose that stands still.
    static func slavedCompassKorea(ink: UInt32 = Ink.cream) -> Dial {
        var d = large()
        d.ink = ink
        d.rose()
        d.word("MAGNETIC", 0, 0.26, size: 0.062)
        d.word("COMPASS", 0, -0.26, size: 0.062)
        d.hand(.outline([Float2(-0.03, -0.60), Float2(0.03, -0.60), Float2(0.03, 0.44), Float2(0.10, 0.44), Float2(0, 0.80), Float2(-0.10, 0.44), Float2(-0.03, 0.44)]), hub: 0.10, turns: true) { $0.heading * 180 / .pi }
        d.hand(.outline([Float2(-0.10, -0.60), Float2(0.10, -0.60), Float2(0.03, -0.46), Float2(-0.03, -0.46)]), hub: 0.09, turns: true) { $0.heading * 180 / .pi }
        return d
    }

    /// Navy pattern: the ring with the course turns under the outline of an aircraft that always flies up the dial.
    static func ringCompassKorea(ink: UInt32 = Ink.lume) -> Dial {
        var d = large()
        let card = Picture(size: Float2(1.92, 1.92)) { p in
            p.fill(0x101112)
            for i in 0..<72 {
                let a = Float(i) * 5
                p.line(Painter.onDial(i % 2 == 0 ? 0.80 : 0.85, a), Painter.onDial(0.93, a), width: i % 6 == 0 ? 0.03 : 0.016, ink)
                if i % 6 == 0 { p.text(["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][i / 6], Painter.onDial(0.68, a), size: i % 18 == 0 ? 0.17 : 0.13, ink, turned: a) }
            }
            p.ring(.zero, 0.53, width: 0.014, ink)
        }
        d.window(0, 0, .disc(0.94), card) { Shift(turned: -$0.heading * 180 / .pi) }
        let half = [Float2(0, 0.44), Float2(0.045, 0.34), Float2(0.045, 0.16), Float2(0.36, 0.02), Float2(0.36, -0.06), Float2(0.045, -0.04), Float2(0.035, -0.26), Float2(0.14, -0.34), Float2(0.14, -0.40), Float2(0, -0.38)]
        d.cover(half + half.dropFirst().dropLast().reversed().map { Float2(-$0.x, $0.y) }, 0xEDEADF)
        d.cover([Float2(-0.045, 0.99), Float2(0, 0.86), Float2(0.045, 0.99)], 0xEDEADF)
        return d
    }

    /// Points to a beacon, here one that lies toward `beacon`, degrees. The rose is fixed and the nose on top.
    static func radioCompassKorea(beacon: Double) -> Dial {
        var d = large()
        d.rose()
        d.word("RADIO", 0, 0.24, size: 0.075)
        d.word("COMPASS", 0, -0.24, size: 0.075)
        for x: Float in [-0.05, 0.05] {
            d.hand(.outline([Float2(x - 0.016, -0.74), Float2(x + 0.016, -0.74), Float2(x + 0.016, 0.46), Float2(x - 0.016, 0.46)]), hub: 0, turns: true) { beacon - $0.heading * 180 / .pi }
        }
        d.hand(.outline([Float2(-0.13, 0.46), Float2(0.13, 0.46), Float2(0, 0.80)]), hub: 0.11, turns: true) { beacon - $0.heading * 180 / .pi }
        return d
    }

    private mutating func rose() {
        scale([(0, 0), (360, 360)])
        ticks(every: 5, length: 0.08, width: 0.013)
        ticks(every: 10, length: 0.13, width: 0.018)
        ticks(every: 90, length: 0.16, width: 0.034)
        names([(0, "N"), (90, "E"), (180, "S"), (270, "W")], inset: 0.30, size: 0.18)
        names([(30, "3"), (60, "6"), (120, "12"), (150, "15"), (210, "21"), (240, "24"), (300, "30"), (330, "33")], inset: 0.27, size: 0.125)
    }

    /// The needle shows in a window over the top. One width of it is a full circle in four minutes.
    static func turnAndSlipKorea() -> Dial {
        var d = large()
        d.scale([(-4, -40), (4, 40)], at: Float2(0, -0.30), radius: 1.12)
        d.paint { p in
            p.arc(Float2(0, -0.30), 0.93, from: -46, to: 46, width: 0.44, 0x1B1C1E)
            p.arc(Float2(0, -0.30), 0.93, from: -45, to: 45, width: 0.41, 0x070708)
            for a: Float in [-15, 0, 15] {
                let foot = Painter.onDial(1.14, a), across = Painter.onDial(0.055, a + 90), down = Painter.onDial(0.09, a)
                let middle = Float2(0, -0.30) + foot
                p.shape([middle - across, middle + across, middle + across - down, middle - down * 1.7, middle - across - down], Ink.cream)
            }
            p.text("L", Float2(-0.70, 0.14), size: 0.13, Ink.cream)
            p.text("R", Float2(0.70, 0.14), size: 0.13, Ink.cream)
            p.text("4 MIN. TURN", Float2(0, 0.10), size: 0.080, Ink.cream)
            p.text("DC ELEC.", Float2(0, -0.04), size: 0.052, Ink.cream)
        }
        d.slipTube(y: -0.46, width: 1.16, face: 0xB9C79A)
        d.hand(.outline([Float2(-0.055, 0.74), Float2(0.055, 0.74), Float2(0.055, 1.02), Float2(-0.055, 1.02)]), hub: 0) { $0.turnRate * 180 / .pi }
        return d
    }

    static func machmeterKorea() -> Dial {
        var d = large()
        d.scale([(0.5, 30), (1.5, 330)])
        d.ticks(every: 0.02, length: 0.07, width: 0.012)
        d.ticks(every: 0.1, length: 0.15, width: 0.028)
        d.numbers(every: 0.1, inset: 0.29, size: 0.135, digits: 1)
        d.word("MACH", 0, 0.28, size: 0.10)
        d.word("NUMBER", 0, -0.27, size: 0.070)
        d.hand(.lance, length: 0.86) { $0.mach }
        return d
    }

    /// Three hands: the load now, the most and the least since they were set back.
    static func accelerometerKorea(_ sweep: Sweep, numbers: [Double], limits: (low: Double, high: Double), inches: Float = 1.85) -> Dial {
        var d = Dial(inches: inches, .american, ink: Ink.cream)
        d.scale(sweep)
        d.ticks(every: 0.5, length: 0.08, width: 0.016)
        d.ticks(every: 1, length: 0.14, width: 0.030)
        d.numbers(numbers, inset: 0.30, size: 0.15)
        d.word("G UNITS", 0, -0.34, size: 0.09)
        d.redline(limits.low)
        d.redline(limits.high)
        d.hand(.needle, length: 0.66, width: 0.05, ink: 0x9A978A) { $0.lowestLoad }
        d.hand(.needle, length: 0.66, width: 0.05, ink: 0x9A978A) { $0.highestLoad }
        d.hand(.lance) { $0.loadFactor }
        return d
    }

    /// Hundreds of feet over the ground, as a radio echo measures them.
    static func radioAltimeterKorea() -> Dial {
        var d = large()
        d.ink = Ink.lume
        d.scale([(0, 240), (40, 480)])
        d.ticks(every: 1, length: 0.08, width: 0.014)
        d.ticks(every: 5, length: 0.15, width: 0.028)
        d.numbers([0, 5, 10, 15, 20, 25, 30, 35, 40], inset: 0.29, size: 0.14)
        d.word("ALTITUDE", 0, 0.26, size: 0.075)
        d.word("FEET X 100", 0, -0.30, size: 0.066)
        d.hand(.lance, length: 0.84, width: 0.10) { $0.height.feet / 100 }
        return d
    }

    /// The card of a magnetic compass afloat in its bowl, read from behind.
    static func standbyCompassKorea() -> Dial {
        var d = Dial(radius: 0.0235, .american, face: 0x070707, ink: Ink.cream)
        let perDegree: Float = 0.030
        let card = Picture(size: Float2(430 * perDegree, 0.90)) { p in
            p.fill(0x131415)
            for degrees in stride(from: -215, through: 215, by: 5) {
                let x = -Float(degrees) * perDegree, isTen = degrees % 10 == 0
                p.line(Float2(x, -0.40), Float2(x, isTen ? -0.16 : -0.26), width: 0.022, Ink.cream)
                guard degrees % 30 == 0 else { continue }
                p.text(["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][(degrees + 360) % 360 / 30], Float2(x, 0.12), size: 0.34, Ink.cream)
            }
        }
        d.window(0, 0, .box(1.72, 0.88), card, roller: false) { Shift(x: -remainder($0.heading * 180 / .pi, 360) * Double(perDegree)) }
        d.cover([Float2(-0.018, -0.46), Float2(0.018, -0.46), Float2(0.018, 0.46), Float2(-0.018, 0.46)], 0xE8C9A0)
        return d
    }

    // MARK: Engine

    /// Per cent of full revolutions, with the figures that matter spread round the rim and the start on a ring inside.
    static func tachometerKorea() -> Dial {
        var d = large()
        d.scale([(50, 200), (110, 515)])
        d.ticks(every: 1, length: 0.07, width: 0.012)
        d.ticks(every: 5, length: 0.11, width: 0.018)
        d.ticks(every: 10, length: 0.16, width: 0.030)
        d.numbers(every: 10, inset: 0.27, size: 0.135)
        d.redline(100)
        d.word("% RPM", 0, -0.72, size: 0.068)
        d.scale([(0, 200), (50, 500)], radius: 0.50)
        d.ticks(every: 5, length: 0.05, width: 0.013)
        d.ticks(every: 10, length: 0.09, width: 0.022)
        d.numbers([0, 10, 20, 30, 40], inset: 0.17, size: 0.085)
        d.hand(.leaf, length: 0.84, width: 0.10, tail: 0.10) { $0.rpmShare * 100 }
        d.scale([(50, 200), (110, 515)])
        d.hand(.lance, length: 0.86) { $0.rpmShare * 100 }
        return d
    }

    /// Navy pattern: tens on the rim and the units on a small dial of their own.
    static func tachometerUnitsKorea() -> Dial {
        var d = small()
        d.scale([(0, 0), (100, 330)])
        d.ticks(every: 2, length: 0.08, width: 0.016)
        d.ticks(every: 10, length: 0.15, width: 0.032)
        d.numbers(every: 10, inset: 0.29, size: 0.145)
        d.word("RPM %", 0.0, 0.34, size: 0.095)
        d.redline(100)
        let whole = d.currentScale, spot = Float2(-0.26, -0.16)
        d.paint { p in p.disc(spot, 0.285, 0x060606); p.ring(spot, 0.28, width: 0.014, Ink.cream) }
        d.scale([(0, 0), (10, 360)], at: spot, radius: 0.27)
        d.ticks(every: 1, length: 0.06, width: 0.018)
        d.numbers([0, 2, 4, 6, 8], inset: 0.115, size: 0.075)
        d.hand(.needle, length: 0.80, width: 0.05, tail: 0.05, hub: 0.035, turns: true) { ($0.rpmShare * 100).truncatingRemainder(dividingBy: 10) }
        d.scale(whole)
        d.hand(.lance, length: 0.86, width: 0.10) { $0.rpmShare * 100 }
        return d
    }

    /// Of the gas in the jet pipe, hundreds of degrees. `x` is where the words go when the scale fills one side only.
    static func exhaustKorea(_ sweep: Sweep, numbers: [Double], good: ClosedRange<Double>, redline: Double, wordsAt x: Float = 0) -> Dial {
        var d = large()
        d.scale(sweep)
        d.band(good.lowerBound, good.upperBound, Ink.green, width: 0.06)
        d.ticks(every: 0.2, length: 0.08, width: 0.013)
        d.ticks(every: 1, length: 0.15, width: 0.026)
        d.numbers(numbers, inset: 0.29, size: 0.14)
        d.word("EXHAUST", x, 0.27, size: 0.072)
        d.word("TEMP", x, 0.16, size: 0.072)
        d.word("°C × 100", x, -0.26, size: 0.075)
        d.redline(redline, length: 0.20)
        d.hand(.lance, length: 0.86) { $0.exhaust / 100 }
        return d
    }

    /// Pounds an hour. `full` is what the engine burns at sea level.
    static func fuelFlowKorea(full: Double) -> Dial {
        var d = large()
        d.scale([(0, 210), (12, 510)])
        d.ticks(every: 0.2, length: 0.07, width: 0.012)
        d.ticks(every: 1, length: 0.14, width: 0.026)
        d.numbers(every: 2, inset: 0.29, size: 0.14)
        d.word("FUEL FLOW", 0, 0.28, size: 0.075)
        d.word("1000 LBS/HR", 0, -0.28, size: 0.062)
        d.redline(0.2)
        d.redline(9)
        d.hand(.lance, length: 0.86) { $0.fuelFlow(full: full).pounds / 1_000 }
        return d
    }

    /// `reads` turns kilograms into the unit of the scale.
    static func fuelQuantityKorea(_ sweep: Sweep, every step: Double, numbers: [Double], unit: String, inches: Float = 2.75, low: Double? = nil, _ reads: @escaping Reading) -> Dial {
        var d = Dial(inches: inches, .american, ink: Ink.cream)
        d.scale(sweep)
        d.ticks(every: step, length: 0.09, width: 0.016)
        d.ticks(numbers, length: 0.16, width: 0.030)
        d.numbers(numbers, inset: 0.30, size: 0.13)
        d.word("FUEL", 0, 0.30, size: 0.105)
        d.word("QUANTITY", 0, 0.17, size: 0.068)
        d.word(unit, 0, -0.30, size: 0.070)
        if let low { d.band(sweep[0].0, low, Ink.red, width: 0.05) }
        d.hand(.lance, length: 0.86, reads)
        return d
    }

    /// Gallons that have run through to the engine since the counter was set back, out of `full`.
    static func fuelUsedKorea(full: Double) -> Dial {
        var d = Dial(radius: 0.0175, .american, ink: Ink.cream)
        d.paint { p in p.rect(0, 0.04, 1.34, 0.72, 0x3A3A3C) }
        d.counter(0, 0.04, digits: 3, cell: Float2(0.42, 0.50)) { (1 - $0.fuel) * full }
        d.word("GAL", 0, -0.58, size: 0.20)
        return d
    }

    /// Two short scales back to back, each with a hand of its own.
    static func twinGaugeKorea(
        _ left: (name: String, top: Double, step: Double, read: Reading), _ right: (name: String, top: Double, step: Double, read: Reading), unit: String, inches: Float = 1.85
    ) -> Dial {
        var d = Dial(inches: inches, .american, ink: Ink.cream)
        for (side, half) in [(Float(-1), left), (1, right)] {
            d.scale([(0, Double(side) * 145), (half.top, Double(side) * 25)], at: Float2(side * 0.06, 0))
            d.ticks(every: half.step / 5, length: 0.08, width: 0.018)
            d.ticks(every: half.step, length: 0.15, width: 0.032)
            d.numbers(every: half.step, inset: 0.31, size: 0.13)
            d.word(half.name, side * 0.26, -0.10, size: 0.10)
            d.hand(.needle, length: 0.80, width: 0.075, tail: 0.10, hub: 0.10, half.read)
        }
        d.word(unit, 0, -0.80, size: 0.085)
        d.paint { $0.line(Float2(0, 0.24), Float2(0, 0.80), width: 0.014, Ink.cream) }
        return d
    }

    // MARK: Services

    /// Load on the generator, as a part of what it can carry.
    static func loadmeterKorea() -> Dial {
        var d = small(1.65)
        d.scale([(-0.1, -140), (1.25, 130)])
        d.ticks(every: 0.05, 0...1.25, length: 0.09, width: 0.018)
        d.ticks([-0.1, 0, 0.25, 0.5, 0.75, 1, 1.25], length: 0.16, width: 0.034)
        d.names([(0, "0"), (0.25, ".25"), (0.5, ".5"), (0.75, ".75"), (1, "1.0")], inset: 0.33, size: 0.14)
        d.word("LOAD", 0, -0.30, size: 0.11)
        d.redline(1)
        d.hand(.lance, width: 0.10) { $0.rpmShare > 0.25 ? 0.38 : 0 }
        return d
    }

    /// Thousands of feet that the air in the cabin feels like: outside air low down, held back by the pump above that.
    static func cabinAltimeterKorea() -> Dial {
        var d = small()
        d.scale([(0, 0), (50, 330)])
        d.ticks(every: 1, length: 0.08, width: 0.016)
        d.ticks(every: 5, length: 0.15, width: 0.032)
        d.numbers(every: 10, inset: 0.32, size: 0.16)
        d.word("CABIN ALT", 0, 0.22, size: 0.085)
        d.word("1000 FT", 0, -0.30, size: 0.085)
        d.hand(.lance, width: 0.10) {
            let outside = $0.altitude.feet / 1_000
            return outside < 12.5 ? outside : 12.5 + (outside - 12.5) * 0.4
        }
        return d
    }

    /// The band of a radio compass, kilocycles.
    static func tuningKorea() -> Dial {
        var d = small()
        d.scale([(200, -120), (410, 120)])
        d.ticks(every: 5, length: 0.08, width: 0.016)
        d.ticks(every: 25, length: 0.15, width: 0.030)
        d.names([(200, "20"), (250, "25"), (300, "30"), (350, "35"), (400, "40")], inset: 0.32, size: 0.15)
        d.word("KC X 10", 0, -0.34, size: 0.11)
        d.hand(.needle, length: 0.86, width: 0.07) { _ in 317 }
        return d
    }

    /// Navy pattern: a little picture for each wheel, and the flaps on a scale beside them.
    static func wheelsAndFlapsKorea() -> Dial {
        var d = large()
        d.paint { p in
            p.text("WHEELS", Float2(0.10, 0.74), size: 0.085, Ink.cream)
            p.text("FLAPS", Float2(-0.36, -0.72), size: 0.085, Ink.cream)
            p.line(Float2(-0.30, 0.62), Float2(-0.30, -0.58), width: 0.012, Ink.cream)
        }
        let cell: Float = 0.42
        let faces = Picture(size: Float2(cell, 3 * cell)) { p in
            // Stripes while the wheel is on its way.
            p.fill(0x111213)
            for i in -3...3 {
                let y = Float(i) * 0.12
                p.shape([Float2(-0.21, y - 0.12), Float2(0.21, y), Float2(0.21, y + 0.06), Float2(-0.21, y - 0.06)], Ink.yellow)
            }
            for y in [-cell, cell] { p.rect(0, y, cell, cell, 0x111213) }
            p.text("UP", Float2(0, -cell), size: 0.17, Ink.cream)
            p.ring(Float2(0, cell - 0.04), 0.10, width: 0.055, Ink.cream)
            p.rect(0, cell + 0.12, 0.035, 0.14, Ink.cream)
        }
        for (x, y) in [(Float(0.22), Float(0.38)), (-0.03, -0.18), (0.47, -0.18)] {
            d.paint { $0.rect(x, y, cell + 0.05, cell + 0.05, 0x3A3A3C) }
            d.window(x, y, .box(cell, cell), faces) { Shift(y: Double($0.gear > 0.98 ? cell : $0.gear < 0.02 ? -cell : 0)) }
        }
        d.scale([(0, -58), (1, -122)], at: Float2(0.10, 0), radius: 1.02)
        d.ticks(every: 0.25, length: 0.10, width: 0.024)
        d.names([(0, "UP"), (0.5, "T.O."), (1, "LAND")], inset: 0.26, size: 0.075)
        d.hand(.outline([Float2(-0.05, 0.70), Float2(0.05, 0.70), Float2(0, 0.88)]), hub: 0) { $0.flaps }
        return d
    }
}

private extension PanelReadings {
    /// kg an hour, from how fast the engine turns and how thin the air is. `full` pounds an hour at sea level.
    func fuelFlow(full: Double) -> Double {
        rpmShare < 0.08 ? 0 : full * 0.45359 * (0.10 + 0.90 * pow(min(rpmShare, 1.02), 3.4)) * exp(-altitude / 9_600)
    }
}
