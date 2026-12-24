import Foundation

/// Instruments of American aircraft, mostly the common Army and Navy types of 1940 to 1955. Large ones have a glass of 2 3/4
/// inches, small ones of 1 3/4. Where an aircraft had its own scale, give it: value and angle, clockwise from the top.
extension Dial {
    typealias Sweep = [(Double, Double)]

    private static func large(_ inches: Float = 2.75) -> Dial { Dial(inches: inches, .american, ink: Ink.cream) }
    private static func small() -> Dial { Dial(inches: 1.75, .american, ink: Ink.cream) }

    // MARK: Flight

    /// The usual 700 mph dial, drawn out below 300. For knots pass `unit` and a scale of your own.
    static func airspeedUS(
        _ sweep: Sweep = [(0, 0), (50, 30), (100, 90), (300, 210), (400, 255), (500, 278), (600, 304), (700, 330)],
        numbers: [Double] = [50, 100, 150, 200, 250, 300, 400, 500, 600, 700], unit: String = "MPH", redline: Double = 505
    ) -> Dial {
        var d = large()
        let inKnots = unit != "MPH"
        d.scale(sweep)
        d.ticks(every: 10, 0...300, length: 0.08, width: 0.013)
        d.ticks(every: 50, length: 0.15, width: 0.026)
        d.numbers(numbers, inset: 0.29, size: 0.118)
        d.word("AIRSPEED", 0, 0.30, size: 0.075)
        d.word(unit, 0, 0.17, size: 0.085)
        d.redline(redline)
        d.hand(.lance, length: 0.84) { inKnots ? $0.airspeed.knots : $0.airspeed.mph }
        return d
    }

    /// Three hands: hundreds, thousands and tens of thousands of feet.
    static func altimeterUS() -> Dial {
        var d = large()
        d.scale([(0, 0), (1_000, 360)])
        d.ticks(every: 20, length: 0.08, width: 0.013)
        d.ticks(every: 100, length: 0.15, width: 0.028)
        d.numbers(every: 100, factor: 0.01, inset: 0.28, size: 0.17)
        d.word("100 FEET", 0, 0.36, size: 0.062)
        d.word("ALTITUDE", 0, 0.24, size: 0.075)
        d.paint { p in
            p.rect(0.42, 0, 0.27, 0.13, 0x050505)
            p.rect(0.42, 0, 0.25, 0.11, Ink.cream)
            p.text("29.92", Float2(0.42, 0), size: 0.075, 0x101010, narrow: 0.9)
        }
        d.hand(.arrow, length: 0.42, width: 0.09, tail: 0.12, turns: true) { $0.altitude.feet / 100 }
        d.hand(.leaf, length: 0.56, width: 0.17, tail: 0.14, turns: true) { $0.altitude.feet / 10 }
        d.hand(.lance, length: 0.88, width: 0.075, turns: true) { $0.altitude.feet }
        return d
    }

    static func climbUS() -> Dial {
        var d = large()
        // Zero at nine o'clock, climb over the top, both ends at three.
        d.scale([(-6, -270), (-4, -225), (-2, -180), (0, -90), (2, 0), (4, 45), (6, 90)])
        d.ticks(every: 0.2, -2...2, length: 0.08, width: 0.013)
        d.ticks([-6, -5, -4, -3, -2, -1, 0, 1, 2, 3, 4, 5, 6], length: 0.15, width: 0.026)
        d.names([(0, "0"), (1, "1"), (2, "2"), (4, "4"), (6, "6"), (-1, "1"), (-2, "2"), (-4, "4")], inset: 0.29, size: 0.15)
        d.word("RATE OF CLIMB", 0.06, 0.24, size: 0.062)
        d.word("1000 FT PER MIN", 0.06, -0.24, size: 0.058)
        d.word("UP", -0.44, 0.17, size: 0.07)
        d.word("DOWN", -0.42, -0.17, size: 0.07)
        d.hand(.lance, length: 0.84) { $0.climb.feetPerMinute / 1_000 }
        return d
    }

    static func turnAndBankUS() -> Dial {
        var d = large()
        d.scale([(-6, -36), (6, 36)], at: Float2(0, -0.30), radius: 1.12)
        d.paint { p in
            for (x, text) in [(Float(-0.62), "L"), (0.62, "R")] { p.text(text, Float2(x, 0.42), size: 0.16, Ink.cream) }
            // The house under which the needle stands in level flight, and one for a turn of 3 degrees a second to each side.
            for x: Float in [-0.40, 0, 0.40] {
                let y = 0.80 - x * x * 0.45
                p.shape([Float2(x - 0.055, y), Float2(x + 0.055, y), Float2(x + 0.055, y - 0.10), Float2(x, y - 0.17), Float2(x - 0.055, y - 0.10)], Ink.cream)
            }
            p.text("TURN INDICATOR", Float2(0, 0.02), size: 0.055, Ink.cream)
        }
        d.slipTube(y: -0.52, face: 0xB9C79A)
        d.hand(.bar, length: 0.86, width: 0.10, tail: 0, hub: 0) { $0.turnRate * 180 / .pi }
        return d
    }

    /// The bent glass tube with its ball, at the foot of turn indicators everywhere.
    mutating func slipTube(y: Float, width: Float = 1.0, face: UInt32) {
        let radius: Float = 1.5, half = asin(width / 2 / radius) * 180 / .pi
        paint { p in
            p.arc(Float2(0, y + radius), radius, from: 180 + half, to: 180 - half, width: 0.24, 0x050505)
            p.arc(Float2(0, y + radius), radius, from: 180 + half - 0.6, to: 180 - half + 0.6, width: 0.20, face)
            for x: Float in [-0.115, 0.115] { p.line(Float2(x, y - 0.10), Float2(x, y + 0.11), width: 0.022, 0x0A0A0A) }
        }
        bead(0, y, radius: radius, size: 0.088) { ($0.slip * 90).clamped(-Double(half) + 3.5, Double(half) - 3.5) }
    }

    /// The card is read from behind, as on a magnetic compass: figures grow toward the left.
    static func directionalGyroUS() -> Dial {
        var d = large()
        let perDegree: Float = 0.0175, wide = 1.24 as Float
        d.word("DIRECTIONAL GYRO", 0, -0.30, size: 0.062)
        d.paint { p in
            p.rect(0, 0.17, wide + 0.10, 0.66, 0x050505)
            p.disc(Float2(0, -0.68), 0.17, 0x050505)
        }
        let card = Picture(size: Float2(420 * perDegree, 0.56)) { p in
            p.fill(0x101112)
            for degrees in stride(from: -210, through: 210, by: 5) {
                let x = -Float(degrees) * perDegree, isTen = degrees % 10 == 0
                p.line(Float2(x, -0.26), Float2(x, isTen ? -0.10 : -0.16), width: 0.014, Ink.cream)
                guard degrees % 30 == 0 else { continue }
                let heading = (degrees + 360) % 360
                p.text(["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][heading / 30], Float2(x, 0.09), size: 0.19, Ink.cream)
            }
        }
        d.window(0, 0.17, .box(wide, 0.56), card) { Shift(x: -remainder($0.heading * 180 / .pi, 360) * Double(perDegree)) }
        d.cover([Float2(-0.012, -0.13), Float2(0.012, -0.13), Float2(0.012, 0.47), Float2(-0.012, 0.47)], Ink.cream)
        d.cover((0..<20).map { Painter.onDial(0.13, -Float($0) * 18) }, 0x2A2A2C, at: Float2(0, -0.68))
        return d
    }

    /// The horizon bar stays level behind a little aircraft that is fixed to the glass.
    static func gyroHorizonUS(inches: Float = 3.1) -> Dial {
        var d = large(inches)
        d.paint { p in
            for a: Float in [-90, -60, -30, 0, 30, 60, 90] { p.line(Painter.onDial(0.79, a), Painter.onDial(a == 0 ? 0.95 : 0.91, a), width: a == 0 ? 0.04 : 0.024, Ink.cream) }
            for a: Float in [-20, -10, 10, 20] { p.line(Painter.onDial(0.79, a), Painter.onDial(0.86, a), width: 0.014, Ink.cream) }
        }
        let perDegree = 0.0125
        let bar = Picture(size: Float2(2.2, 3.4)) { p in
            p.fill(0x24282C)
            p.rect(0, -1, 2.2, 2, 0x101112)
            p.rect(0, 0, 2.2, 0.05, 0xF4EFD8)
        }
        d.window(0, 0, .disc(0.76), bar) { Shift(y: ($0.pitch * 180 / .pi).clamped(-52, 52) * perDegree, turned: -$0.bank * 180 / .pi) }
        d.scale([(-180, 180), (180, -180)])
        d.hand(.outline([Float2(-0.05, 0.62), Float2(0.05, 0.62), Float2(0, 0.745)]), hub: 0) { $0.bank * 180 / .pi }
        // The little aircraft, and the mask that hides the works below.
        let wing: [Float2] = [Float2(-0.46, -0.018), Float2(-0.13, -0.018), Float2(-0.06, -0.085), Float2(0.06, -0.085), Float2(0.13, -0.018), Float2(0.46, -0.018), Float2(0.46, 0.022), Float2(0.10, 0.022), Float2(0.04, -0.045), Float2(-0.04, -0.045), Float2(-0.10, 0.022), Float2(-0.46, 0.022)]
        d.cover(wing, 0xF2EFE2)
        d.cover([Float2(-0.03, -0.76), Float2(0.03, -0.76), Float2(0.012, -0.08), Float2(-0.012, -0.08)], 0xF2EFE2)
        return d
    }

    /// A compass whose sensing part sits far back in the tail: a needle of two lines over a fixed rose.
    static func remoteCompassUS() -> Dial {
        var d = large()
        d.scale([(0, 0), (360, 360)])
        d.ticks(every: 5, length: 0.08, width: 0.013)
        d.ticks(every: 10, length: 0.13, width: 0.018)
        d.names([(0, "N"), (30, "3"), (60, "6"), (90, "E"), (120, "12"), (150, "15"), (180, "S"), (210, "21"), (240, "24"), (270, "W"), (300, "30"), (330, "33")], inset: 0.26, size: 0.135)
        for x: Float in [-0.055, 0.055] {
            d.hand(.outline([Float2(x - 0.018, -0.62), Float2(x + 0.018, -0.62), Float2(x + 0.018, 0.60), Float2(x - 0.018, 0.60)]), hub: 0.13, turns: true) { $0.heading * 180 / .pi }
        }
        d.hand(.outline([Float2(-0.10, 0.58), Float2(0.10, 0.58), Float2(0, 0.80)]), hub: 0.12, turns: true) { $0.heading * 180 / .pi }
        return d
    }

    static func accelerometerUS(_ limits: (low: Double, high: Double) = (-4, 8)) -> Dial {
        var d = small()
        d.scale([(-5, -93), (12, 224)])
        d.ticks(every: 1, length: 0.13, width: 0.028)
        d.numbers([-4, -2, 0, 2, 4, 6, 8, 10, 12], inset: 0.30, size: 0.14)
        d.word("G UNITS", 0, -0.36, size: 0.09)
        d.redline(limits.low)
        d.redline(limits.high)
        d.hand(.needle, length: 0.66, width: 0.05, ink: 0x9A978A) { $0.lowestLoad }
        d.hand(.needle, length: 0.66, width: 0.05, ink: 0x9A978A) { $0.highestLoad }
        d.hand(.lance) { $0.loadFactor }
        return d
    }

    static func clockUS() -> Dial {
        var d = small()
        d.scale([(0, 0), (12, 360)])
        d.ticks(every: 0.2, length: 0.06, width: 0.014)
        d.ticks(every: 1, length: 0.12, width: 0.03)
        d.names((1...12).map { (Double($0 % 12), "\($0)") }, inset: 0.27, size: 0.17)
        d.word("8 DAYS", 0, -0.30, size: 0.07)
        d.hand(.leaf, length: 0.52, width: 0.15, tail: 0.12, turns: true) { $0.clock / 3_600 }
        d.hand(.lance, length: 0.80, width: 0.09, tail: 0.15, turns: true) { $0.clock / 300 }
        d.hand(.bar, length: 0.84, width: 0.022, tail: 0.25, hub: 0.05, turns: true) { ($0.clock / 5).rounded(.down) }
        return d
    }

    // MARK: Engine

    static func manifoldUS(
        _ sweep: Sweep = [(10, 280), (20, 315), (30, 360), (40, 405), (50, 450), (60, 495), (70, 532), (80, 570), (90, 610), (100, 640)],
        good: ClosedRange<Double>? = 26...36, redline: Double = 61
    ) -> Dial {
        var d = large()
        d.scale(sweep)
        if let good { d.band(good.lowerBound, good.upperBound, Ink.green) }
        d.ticks(every: 1, length: 0.07, width: 0.011)
        d.ticks(every: 5, length: 0.11, width: 0.016)
        d.ticks(every: 10, length: 0.15, width: 0.026)
        d.numbers(every: 10, inset: 0.29, size: 0.14)
        d.word("MANIFOLD", 0, 0.30, size: 0.07)
        d.word("PRESSURE", 0, 0.19, size: 0.07)
        d.word("IN.HG.ABS.", 0, -0.28, size: 0.065)
        d.redline(redline)
        d.hand(.lance, length: 0.84) { $0.manifold.inHg }
        return d
    }

    /// Hundreds of revolutions a minute.
    static func tachometerUS(
        _ sweep: Sweep = [(0, 187), (5, 225), (10, 270), (15, 307), (20, 345), (25, 375), (30, 412), (35, 450), (40, 487), (45, 525)],
        good: ClosedRange<Double>? = 24...27, redline: Double = 30
    ) -> Dial {
        var d = large()
        d.scale(sweep)
        if let good { d.band(good.lowerBound, good.upperBound, Ink.green) }
        d.ticks(every: 1, length: 0.09, width: 0.014)
        d.ticks(every: 5, length: 0.15, width: 0.026)
        d.numbers(every: 5, inset: 0.29, size: 0.14)
        d.word("R.P.M.", 0, 0.28, size: 0.08)
        d.word("HUNDREDS", 0, -0.28, size: 0.065)
        d.redline(redline)
        d.hand(.lance, length: 0.84) { $0.rpm / 100 }
        return d
    }

    /// A small thermometer from -50 to 150 degrees over the top of the dial.
    static func temperatureUS(_ name: String, good: ClosedRange<Double>? = nil, redline: Double? = nil, _ read: @escaping Reading) -> Dial {
        var d = small()
        d.scale([(-50, -118), (150, 118)])
        if let good { d.band(good.lowerBound, good.upperBound, Ink.green, width: 0.09) }
        d.ticks(every: 10, length: 0.11, width: 0.022)
        d.ticks(every: 50, length: 0.19, width: 0.036)
        d.numbers(every: 50, inset: 0.36, size: 0.15)
        d.words(name, y: -0.36, size: 0.10)
        d.word("°C", 0, 0.22, size: 0.12)
        if let redline { d.redline(redline, length: 0.22) }
        d.hand(.lance, length: 0.84, width: 0.10, hub: 0.12, read)
        return d
    }

    /// Any small gauge with an even scale. The figures are printed at the values given.
    static func gaugeUS(
        _ name: String, unit: String, _ sweep: Sweep, every step: Double, numbers: [Double], good: ClosedRange<Double>? = nil, redline: Double? = nil, _ read: @escaping Reading
    ) -> Dial {
        var d = small()
        d.scale(sweep)
        if let good { d.band(good.lowerBound, good.upperBound, Ink.green, width: 0.09) }
        d.ticks(every: step, length: 0.10, width: 0.020)
        d.ticks(numbers, length: 0.17, width: 0.034)
        d.numbers(numbers, inset: 0.34, size: 0.15)
        d.words(name, y: 0.24, size: 0.09)
        d.word(unit, 0, -0.32, size: 0.09)
        if let redline { d.redline(redline, length: 0.22) }
        d.hand(.lance, length: 0.82, width: 0.10, hub: 0.12, read)
        return d
    }

    /// Oil temperature above, oil pressure on the left, fuel pressure on the right.
    static func engineUnitUS() -> Dial {
        var d = large()
        d.paint { p in
            p.line(Float2(-0.92, -0.02), Float2(0.92, -0.02), width: 0.012, Ink.cream)
            p.line(Float2(0, -0.02), Float2(0, -0.92), width: 0.012, Ink.cream)
            p.text("OIL °C", Float2(0, 0.36), size: 0.075, Ink.cream)
            for (x, text) in [(Float(-1), "OIL"), (1, "FUEL")] {
                p.text(text, Float2(x * 0.14, -0.13), size: 0.07, Ink.cream)
                p.text("PSI", Float2(x * 0.16, -0.74), size: 0.07, Ink.cream)
            }
        }
        d.scale([(-50, -68), (150, 68)], at: Float2(0, 0.04), radius: 0.86)
        d.band(70, 80, Ink.green, width: 0.06)
        d.ticks(every: 10, length: 0.07, width: 0.014)
        d.ticks(every: 50, length: 0.12, width: 0.024)
        d.numbers(every: 50, inset: 0.21, size: 0.095)
        d.redline(90, length: 0.13)
        d.hand(.needle, length: 0.60, width: 0.07, tail: 0.0, hub: 0.10) { $0.oilHeat }
        d.scale([(0, 190), (200, 330)], at: Float2(-0.24, -0.38), radius: 0.56)
        d.band(70, 80, Ink.green, width: 0.05)
        d.ticks(every: 50, length: 0.10, width: 0.018)
        d.numbers([0, 100, 200], inset: 0.19, size: 0.085)
        d.hand(.needle, length: 0.48, width: 0.06, tail: 0.0, hub: 0.08) { $0.oilPressure.psi }
        d.scale([(0, 170), (25, 30)], at: Float2(0.24, -0.38), radius: 0.56)
        d.band(16, 19, Ink.green, width: 0.05)
        d.ticks(every: 5, length: 0.10, width: 0.018)
        d.numbers([0, 10, 20], inset: 0.19, size: 0.085)
        d.hand(.needle, length: 0.48, width: 0.06, tail: 0.0, hub: 0.08) { $0.oilPressure > 1e5 ? 17.5 : 0 }
        return d
    }

    /// The eyelids of the oxygen blinker open and shut as the pilot breathes.
    static func oxygenBlinkerUS() -> Dial {
        var d = small()
        d.paint { p in
            p.disc(.zero, 0.72, 0x1B1B1B)
            p.text("OXYGEN FLOW", Float2(0, 0.46), size: 0.10, Ink.cream)
        }
        let lids = Picture(size: Float2(1.2, 1.7)) { p in
            p.fill(0xE6E2D2)
            p.rect(0, -0.60, 1.2, 0.50, 0x101010)
        }
        d.window(0, 0, .box(0.95, 0.42), lids) { Shift(y: sin($0.flightTime * 1.7) > -0.1 ? 0.35 : -0.60) }
        return d
    }

    /// Gallons in one tank, printed on a float gauge on the cockpit floor.
    static func fuelUS(_ gallons: Int, _ tank: ClosedRange<Double>) -> Dial {
        var d = small()
        d.scale([(0, -120), (1, 120)])
        d.ticks(every: 0.125, length: 0.12, width: 0.03)
        d.names([(0, "0"), (0.5, "\(gallons / 2)"), (1, "\(gallons)")], inset: 0.32, size: 0.16)
        d.word("FUEL", 0, 0.22, size: 0.11)
        d.word("U.S. GAL.", 0, -0.40, size: 0.10)
        d.redline(0.0, length: 0.2)
        d.hand(.lance, length: 0.82, width: 0.10) { $0.tank(tank) }
        return d
    }

    /// Lines one under the other, parted by \n, around `y`.
    private mutating func words(_ text: String, y: Float, size: Float) {
        let lines = text.split(separator: "\n").map(String.init)
        for (i, line) in lines.enumerated() { word(line, 0, y + (Float(lines.count - 1) / 2 - Float(i)) * size * 1.45, size: size) }
    }
}
