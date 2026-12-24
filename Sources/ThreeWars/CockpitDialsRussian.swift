import Foundation

/// Instruments of Russian aircraft: metric, white on black, small captions. The usual large glass is 72 mm across, the
/// small one 48. Scales of other types go in as value and angle, clockwise from the top.
extension Dial {
    private static func large(_ radius: Float = 0.0365) -> Dial { Dial(radius: radius, .russian, face: 0x101112) }
    private static func small(_ radius: Float = 0.0245) -> Dial { Dial(radius: radius, .russian, face: 0x101112) }

    // MARK: Flight

    /// Hundreds of kilometres an hour. The broad hand shows indicated, the slim one true airspeed.
    static func airspeedRussian(
        _ sweep: Sweep = [(0, 0), (2, 14), (4, 52), (8, 128), (12, 196), (16, 250), (20, 298), (25, 346)], numbers: [Double] = [2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 25],
        redline: Double? = 13, showsTrue: Bool = true
    ) -> Dial {
        var d = large()
        d.scale(sweep)
        d.ticks(every: 0.5, length: 0.08, width: 0.014)
        d.ticks(every: 1, length: 0.13, width: 0.024)
        d.numbers(numbers, inset: 0.29, size: 0.15)
        d.word("СКОРОСТЬ", 0, 0.28, size: 0.075)
        d.word("КМ/ЧАС × 100", 0, -0.30, size: 0.068)
        if let redline { d.redline(redline) }
        if showsTrue { d.hand(.needle, length: 0.80, width: 0.045, tail: 0.18) { $0.trueAirspeed.kmh / 100 } }
        d.hand(.arrow, length: 0.86, width: 0.13, tail: 0.24, ink: Ink.lume) { $0.airspeed.kmh / 100 }
        return d
    }

    /// The long hand goes round once in 1,000 m, the short one shows kilometres on the inner ring.
    static func altimeterRussian(ceiling: Double = 30) -> Dial {
        var d = large()
        d.scale([(0, 0), (1_000, 360)])
        d.ticks(every: 10, length: 0.06, width: 0.011)
        d.ticks(every: 50, length: 0.09, width: 0.016)
        d.ticks(every: 100, length: 0.12, width: 0.026)
        d.numbers(every: 100, factor: 0.01, inset: 0.23, size: 0.145)
        d.word("ВЫСОТА", 0, 0.20, size: 0.062)
        d.paint { p in
            p.rect(0, -0.40, 0.30, 0.13, Ink.white)
            p.text("760", Float2(0, -0.40), size: 0.085, 0x101010)
        }
        d.scale([(0, 0), (ceiling, 360)], radius: 0.52)
        d.ticks(every: ceiling / 30, length: 0.05, width: 0.012, ink: Ink.yellow)
        d.ticks(every: ceiling / 6, length: 0.09, width: 0.022, ink: Ink.yellow)
        d.numbers(every: ceiling / 6, inset: 0.17, size: 0.082, ink: Ink.yellow)
        d.hand(.leaf, length: 0.76, width: 0.16, tail: 0.18, ink: Ink.yellow, turns: true) { $0.altitude / 1_000 }
        d.scale([(0, 0), (1_000, 360)])
        d.hand(.lance, length: 0.88, width: 0.08, turns: true) { $0.altitude }
        return d
    }

    /// Climb on the rim, in one dial with the turn needle and the ball.
    static func climbTurnSlipRussian(limit: Double = 200) -> Dial {
        var d = large()
        let half: Sweep = [(0, 0), (0.05, 34), (0.10, 60), (0.25, 104), (0.50, 138), (1, 172)]
        d.scale(half.dropFirst().reversed().map { (-$0.0 * limit, -90 - $0.1) } + half.map { ($0.0 * limit, -90 + $0.1) })
        d.ticks(every: limit / 20, length: 0.09, width: 0.016)
        d.ticks([-1, -0.5, -0.25, -0.1, 0, 0.1, 0.25, 0.5, 1].map { $0 * limit }, length: 0.14, width: 0.028)
        d.names([-1, -0.5, -0.25, -0.1, 0, 0.1, 0.25, 0.5, 1].map { ($0 * limit, String(Int(abs($0 * limit)))) }, inset: 0.27, size: 0.115)
        d.word("М/СЕК", -0.02, 0.36, size: 0.065)
        let climb = d.currentScale
        d.scale([(-6, -34), (6, 34)], at: Float2(0, -0.20), radius: 0.66)
        d.paint { p in for x: Float in [-0.24, 0, 0.24] { p.rect(x, 0.34 - x * x, 0.05, 0.10, Ink.white) } }
        d.slipTube(y: -0.40, width: 0.72, face: 0xD6D9C8)
        d.hand(.bar, length: 0.50, width: 0.07, tail: 0.05, hub: 0.05) { $0.turnRate * 180 / .pi }
        d.scale(climb)
        d.hand(.needle, length: 0.88, width: 0.06, tail: 0.24, ink: Ink.lume) { $0.climb }
        return d
    }

    static func machRussian(_ sweep: Sweep = [(0.4, -156), (0.8, -94), (1.2, -30), (1.6, 36), (2.0, 98), (2.5, 156)], redline: Double = 2.05) -> Dial {
        var d = large()
        d.scale(sweep)
        d.ticks(every: 0.05, length: 0.08, width: 0.014)
        d.ticks(every: 0.1, length: 0.12, width: 0.022)
        d.numbers([0.4, 0.6, 0.8, 1.0, 1.2, 1.4, 1.6, 1.8, 2.0, 2.5], inset: 0.29, size: 0.125, digits: 1)
        d.word("М", 0, 0.30, size: 0.16)
        d.redline(redline)
        d.hand(.arrow, length: 0.86, width: 0.12) { $0.mach }
        return d
    }

    /// The ball only nods; the little aircraft banks over it as the real one does against the ground. `hasBall` adds a slip
    /// indicator, as on the AGI-1.
    static func attitudeRussian(radius: Float = 0.050, sky: UInt32 = 0x8FA9B4, ground: UInt32 = 0x1B1A19, name: String = "АГД", hasBall: Bool = false) -> Dial {
        var d = large(radius)
        d.paint { p in
            for a: Float in [90, 105, 120, 135, 150, 165, 180, 195, 210, 225, 240, 255, 270] {
                let isLong = Int(a) % 45 == 0 || Int(a) % 30 == 0
                p.line(Painter.onDial(0.80, a), Painter.onDial(isLong ? 0.94 : 0.88, a), width: isLong ? 0.03 : 0.018, Ink.white)
            }
            p.text(name, Float2(0, 0.86), size: 0.07, Ink.white)
        }
        d.ball(radius: 0.76, facesPilot: true, paint: { p in
            p.fill(sky)
            p.rect(0, -90, 360, 180, ground)
            p.rect(0, 0, 360, 1.3, 0xF6F4EA)
            for pitch in stride(from: -80, through: 80, by: 10) where pitch != 0 {
                let y = Float(pitch), ink: UInt32 = pitch > 0 ? 0x14181A : 0xF2F0E6
                p.rect(0, y, pitch % 30 == 0 ? 44 : 26, 0.8, ink)
                p.rect(0, y - 5, 12, 0.6, ink)
                for side: Float in [-1, 1] { p.text("\(abs(pitch))", Float2(side * (pitch % 30 == 0 ? 28 : 19), y), size: 4.6, ink) }
            }
        }, turn: { ($0.pitch, 0, 0) })
        d.scale([(-180, -180), (180, 180)])
        let half = [Float2(0.08, -0.05), Float2(0.56, -0.05), Float2(0.56, 0.02), Float2(0.10, 0.045), Float2(0.045, 0.17), Float2(0, 0.17)]
        d.hand(.outline([Float2(0, -0.09)] + half + half.dropLast().reversed().map { Float2(-$0.x, $0.y) }), ink: 0xF0C024, hub: 0.05, turns: true) { $0.bank * 180 / .pi }
        if hasBall {    // of the slip indicator, in a straight tube at the foot
            d.cover([Float2(-0.27, -0.93), Float2(0.27, -0.93), Float2(0.27, -0.80), Float2(-0.27, -0.80)], 0xD6D9C8)
            for x: Float in [-0.08, 0.08] { d.cover([Float2(x - 0.009, -0.93), Float2(x + 0.009, -0.93), Float2(x + 0.009, -0.80), Float2(x - 0.009, -0.80)], 0x0A0A0A) }
            d.bead(0, -0.865, radius: 1.5, size: 0.055) { ($0.slip * 90).clamped(-7, 7) }
        }
        return d
    }

    /// The card turns under a fixed mark; the yellow arrow holds the course that was set.
    static func compassRussian(course: Double = 0, quarters: [String] = ["С", "В", "Ю", "З"]) -> Dial {
        var d = large()
        let card = Picture(size: Float2(1.9, 1.9)) { p in
            p.fill(0x101112)
            for i in 0..<72 {
                let a = Float(i) * 5
                p.line(Painter.onDial(i % 2 == 0 ? 0.67 : 0.72, a), Painter.onDial(0.80, a), width: i % 6 == 0 ? 0.03 : 0.016, Ink.white)
                if i % 6 == 0 { p.text(i % 18 == 0 ? quarters[i / 18] : "\(i / 2)", Painter.onDial(0.54, a), size: 0.13, i % 18 == 0 ? Ink.yellow : Ink.white, turned: a) }
            }
        }
        d.window(0, 0, .disc(0.82), card) { Shift(turned: -$0.heading * 180 / .pi) }
        d.scale([(0, 0), (360, 360)])
        d.hand(.outline([Float2(-0.025, -0.40), Float2(0.025, -0.40), Float2(0.025, 0.28), Float2(0.07, 0.28), Float2(0, 0.42), Float2(-0.07, 0.28), Float2(-0.025, 0.28)]), ink: Ink.yellow, hub: 0.06, turns: true) {
            course - $0.heading * 180 / .pi
        }
        d.cover([Float2(-0.05, 0.98), Float2(0, 0.78), Float2(0.05, 0.98)], Ink.white)
        d.cover([Float2(-0.02, -0.98), Float2(0.02, -0.98), Float2(0.02, -0.82), Float2(-0.02, -0.82)], Ink.white)
        return d
    }

    static func radioAltimeterRussian(limit: Double = 600) -> Dial {
        var d = large()
        d.scale([(0, -120), (limit / 12, -52), (limit / 6, 8), (limit / 3, 58), (limit / 2, 84), (limit, 124)])
        d.ticks(every: limit / 60, 0...(limit / 3), length: 0.08, width: 0.014)
        d.ticks(every: limit / 6, length: 0.14, width: 0.028)
        d.numbers([0, limit / 12, limit / 6, limit / 3, limit], inset: 0.29, size: 0.13)
        d.word("РВ", 0, 0.30, size: 0.13)
        d.word("МЕТРЫ", 0, -0.30, size: 0.07)
        d.lamp(0, -0.55, size: 0.08, 0xE8A020) { $0.height < 60 && $0.gear < 0.5 }
        d.hand(.arrow, length: 0.86, width: 0.12) { $0.height }
        return d
    }

    static func accelerometerRussian(limit: Double = 8.5) -> Dial {
        var d = small(0.026)
        d.scale([(-5, -222), (1, -90), (10, 108)])
        d.ticks(every: 0.5, length: 0.09, width: 0.02)
        d.ticks(every: 1, length: 0.15, width: 0.034)
        d.numbers([-4, -2, 0, 2, 4, 6, 8, 10], inset: 0.32, size: 0.17)
        d.word("g", 0, 0.24, size: 0.18)
        d.redline(limit)
        d.hand(.needle, length: 0.70, width: 0.05, ink: Ink.red) { $0.lowestLoad }
        d.hand(.needle, length: 0.70, width: 0.05, ink: Ink.red) { $0.highestLoad }
        d.hand(.lance, width: 0.10) { $0.loadFactor }
        return d
    }

    /// Time of day, with time of flight above and a stop watch below.
    static func clockRussian() -> Dial {
        var d = large(0.031)
        d.scale([(0, 0), (12, 360)])
        d.ticks(every: 0.2, length: 0.05, width: 0.012)
        d.ticks(every: 1, length: 0.10, width: 0.028)
        d.names((1...12).map { (Double($0 % 12), "\($0)") }, inset: 0.21, size: 0.13)
        for y: Float in [0.36, -0.36] {
            d.paint { p in
                p.disc(Float2(0, y), 0.255, 0x060606)
                p.ring(Float2(0, y), 0.25, width: 0.014, Ink.white)
            }
            d.scale([(0, 0), (12, 360)], at: Float2(0, y), radius: 0.24)
            d.ticks(every: 1, length: 0.05, width: 0.014)
            d.hand(.needle, length: 0.21, width: 0.04, tail: 0.05, hub: 0.03, turns: true) { y > 0 ? $0.flightTime / 3_600 : $0.flightTime / 300 }
        }
        d.scale([(0, 0), (12, 360)])
        d.hand(.leaf, length: 0.56, width: 0.13, tail: 0.12, ink: Ink.lume, turns: true) { $0.clock / 3_600 }
        d.hand(.lance, length: 0.82, width: 0.08, tail: 0.15, ink: Ink.lume, turns: true) { $0.clock / 300 }
        return d
    }

    // MARK: Engine

    /// Per cent of full revolutions; the two shafts of the engine have a hand each.
    static func tachometerRussian(shafts: Int = 2) -> Dial {
        var d = small()
        d.scale([(0, 35), (40, 150), (80, 270), (100, 345), (110, 376)])
        d.ticks(every: 2, 40...110, length: 0.09, width: 0.018)
        d.ticks(every: 10, length: 0.15, width: 0.032)
        d.numbers([0, 20, 40, 60, 80, 100], inset: 0.32, size: 0.15)
        d.word("% ОБ", 0, 0.24, size: 0.11)
        d.redline(103)
        if shafts > 1 { d.hand(.lance, length: 0.80, width: 0.09, ink: Ink.yellow) { $0.rpmShare * 100 - 5 * (1 - $0.throttle) - 1.5 } }
        d.hand(.lance, length: 0.84, width: 0.09) { $0.rpmShare * 100 }
        return d
    }

    /// Any small gauge with an even scale.
    static func gaugeRussian(
        _ name: String, unit: String, _ sweep: Sweep, every step: Double, numbers: [Double], digits: Int = 0, good: ClosedRange<Double>? = nil, redline: Double? = nil,
        radius: Float = 0.0245, nameAcross: Float = 0, _ read: @escaping Reading
    ) -> Dial {
        var d = small(radius)
        d.scale(sweep)
        if let good { d.band(good.lowerBound, good.upperBound, Ink.green, width: 0.09) }
        d.ticks(every: step, length: 0.10, width: 0.02)
        d.ticks(numbers, length: 0.17, width: 0.034)
        d.numbers(numbers, inset: 0.35, size: 0.17, digits: digits)
        d.word(name, nameAcross, 0.22, size: 0.12)
        d.word(unit, 0, -0.32, size: 0.10)
        if let redline { d.redline(redline, length: 0.22) }
        d.hand(.lance, length: 0.84, width: 0.10, hub: 0.10, read)
        return d
    }
}
