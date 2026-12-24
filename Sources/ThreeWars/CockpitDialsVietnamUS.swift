import Foundation
import simd

extension PanelReadings {
    /// How hard a jet engine blows, from 0 idling to 1 at full power without afterburner.
    var blow: Double { ((rpmShare - 0.4) / 0.6).clamped(0, 1) }
}

/// Instruments of American jets of the 1960s: white figures on black, square cases for the big ones, tapes in the F-105.
/// `size` is the width over the rim in millimetres, as a drawing of the panel gives it.
extension Dial {
    /// The rim of a round one takes 5 mm on each side.
    private static func jet(_ size: Float) -> Dial { Dial(radius: (size / 2 - 5) / 1_000, .american, face: 0x0E0F10) }

    /// The same instrument in another size.
    func sized(_ size: Float) -> Dial {
        var other = self
        other.radius = (size / 2 - 5) / 1_000
        return other
    }

    // MARK: Flight

    /// The hand shows knots on the fixed scale, and Mach on the disc that turns under it with the height.
    static func airspeedMachUS(_ size: Float, _ sweep: Sweep, numbers: [Double], mach: ClosedRange<Double>, redline: Double) -> Dial {
        var d = jet(size)
        d.scale(sweep)
        d.ticks(every: 10, 80...300, length: 0.07, width: 0.012)
        d.ticks(every: 50, 100...sweep[sweep.count - 1].0, length: 0.12, width: 0.022)
        d.numbers(numbers, inset: 0.23, size: 0.105)
        d.redline(redline, length: 0.14)
        let knots = d.sweepNow
        func place(_ mach: Double) -> Double { 165 * log(mach / 0.4) }
        let disc = Picture(size: Float2(1.18, 1.18)) { p in
            p.fill(0x1B1D1F)
            for i in 0...50 {
                let value = 0.4 + Double(i) * 0.05, a = Float(place(value)), isTenth = i % 2 == 0
                guard value <= mach.upperBound + 0.001 else { break }
                guard isTenth || value < 1.5 else { continue }
                p.line(Painter.onDial(isTenth ? 0.48 : 0.52, a), Painter.onDial(0.57, a), width: isTenth ? 0.018 : 0.011, Ink.white)
                if isTenth, value < 1.05 || [16, 22, 28, 36].contains(i) { p.text(String(format: "%.1f", value), Painter.onDial(0.385, a), size: 0.082, Ink.white, turned: a) }
            }
        }
        d.window(0, 0, .disc(0.57), disc) { r in Shift(turned: angle(r.airspeed.knots, knots) - place(max(r.mach, 0.4))) }
        d.cover((0..<24).map { Painter.onDial(0.235, Float($0) * -15) }, 0x0B0C0D)
        d.hand(.lance, length: 0.88, width: 0.07, tail: 0.20, hub: 0.10) { $0.airspeed.knots }
        d.word("KNOTS", 0, 0.64, size: 0.052)
        return d
    }

    private var sweepNow: [(value: Double, angle: Double)] { currentScale.map { (value: $0.0, angle: $0.1) } }

    /// Rollers for thousands and hundreds of feet, and a hand that goes round once in 1,000.
    static func counterAltimeterUS(_ size: Float) -> Dial {
        var d = jet(size)
        d.thousandFeet()
        d.paint { p in p.rect(-0.02, 0.27, 0.92, 0.33, 0x040404) }
        d.counter(-0.14, 0.27, digits: 3, cell: Float2(0.20, 0.235)) { $0.altitude.feet / 100 }
        d.word("00", 0.30, 0.27, size: 0.15)
        d.word("ALT", 0, 0.50, size: 0.07)
        d.hand(.lance, length: 0.88, width: 0.075, turns: true) { $0.altitude.feet }
        return d
    }

    /// Three hands: hundreds, thousands and tens of thousands of feet.
    static func pointerAltimeterUS(_ size: Float) -> Dial {
        var d = jet(size)
        d.thousandFeet()
        d.word("100 FT", 0, 0.42, size: 0.07)
        d.hand(.outline([Float2(-0.014, 0.10), Float2(0.014, 0.10), Float2(0.014, 0.66), Float2(0.07, 0.80), Float2(-0.07, 0.80), Float2(-0.014, 0.66)]), hub: 0, turns: true) { $0.altitude.feet / 100 }
        d.hand(.leaf, length: 0.52, width: 0.16, tail: 0.14, turns: true) { $0.altitude.feet / 10 }
        d.hand(.lance, length: 0.88, width: 0.075, turns: true) { $0.altitude.feet }
        return d
    }

    private mutating func thousandFeet() {
        scale([(0, 0), (1_000, 360)])
        ticks(every: 20, length: 0.07, width: 0.012)
        ticks(every: 100, length: 0.13, width: 0.026)
        numbers(every: 100, factor: 0.01, inset: 0.25, size: 0.155)
        paint { p in
            p.rect(0, -0.36, 0.42, 0.16, 0x040404)
            p.text("29.92", Float2(0, -0.36), size: 0.092, Ink.white)
            p.text("IN. HG", Float2(0, -0.50), size: 0.05, Ink.white)
        }
    }

    static func climbJetUS(_ size: Float) -> Dial {
        var d = jet(size)
        d.scale([(-6, -270), (-4, -225), (-2, -180), (0, -90), (2, 0), (4, 45), (6, 90)])
        d.ticks(every: 0.2, -2...2, length: 0.08, width: 0.014)
        d.ticks([-6, -5, -4, -3, -2, -1, 0, 1, 2, 3, 4, 5, 6], length: 0.15, width: 0.028)
        d.names([(0, "0"), (1, "1"), (2, "2"), (4, "4"), (6, "6"), (-1, "1"), (-2, "2"), (-4, "4")], inset: 0.30, size: 0.16)
        d.word("VERTICAL SPEED", 0.10, 0.22, size: 0.06)
        d.word("1000 FT PER MIN", 0.10, -0.22, size: 0.055)
        d.word("UP", -0.42, 0.20, size: 0.075)
        d.word("DN", -0.42, -0.20, size: 0.075)
        d.hand(.lance, length: 0.84) { $0.climb.feetPerMinute / 1_000 }
        return d
    }

    /// Close together at the high end; above 5,000 ft the hand hides behind a mask.
    static func radarAltimeterUS(_ size: Float) -> Dial {
        var d = jet(size)
        d.scale([(0, 0), (200, 62), (400, 118), (600, 162), (1_000, 214), (2_000, 262), (5_000, 316), (5_600, 340)])
        d.ticks(every: 20, 0...200, length: 0.07, width: 0.012)
        d.ticks(every: 50, 200...600, length: 0.07, width: 0.012)
        d.ticks([0, 100, 200, 300, 400, 500, 600, 800, 1_000, 1_500, 2_000, 3_000, 4_000, 5_000], length: 0.13, width: 0.024)
        d.numbers([0, 100, 200, 300, 400, 600], inset: 0.27, size: 0.115)
        d.names([(1_000, "1K"), (2_000, "2K"), (5_000, "5K")], inset: 0.27, size: 0.115)
        d.word("RADAR ALT", 0, 0.26, size: 0.07)
        d.word("FEET", 0, -0.28, size: 0.07)
        d.lamp(0, -0.52, size: 0.075, 0xD8281A) { $0.height.feet < 250 && $0.gear < 0.5 }
        d.hand(.lance, length: 0.88, width: 0.08) { $0.height.feet }
        let edge = (0...6).map { 327 + Float($0) * 4 }
        d.cover((edge.map { Painter.onDial(0.98, $0) } + edge.reversed().map { Painter.onDial(0.34, $0) }).reversed(), 0x0E0F10)
        d.cover([Float2(0.28, 0.96), Float2(0.20, 0.99), Float2(0.21, 0.86)].map { Float2($0.x * 0.9, $0.y) }, Ink.yellow)
        return d
    }

    /// The scale runs against the clock. `units` turns the angle in degrees into what the type calls units.
    static func angleOfAttackUS(_ size: Float, _ sweep: Sweep, marks: [(Double, UInt32)], units: @escaping (PanelReadings) -> Double) -> Dial {
        var d = jet(size)
        d.scale(sweep)
        for (value, ink) in marks { d.ticks([value], length: 0.26, width: 0.05, ink: ink) }
        d.ticks(every: 1, length: 0.08, width: 0.016)
        d.ticks(every: 5, length: 0.14, width: 0.028)
        d.numbers(every: 5, inset: 0.29, size: 0.15)
        d.word("ANGLE OF", 0, 0.30, size: 0.08)
        d.word("ATTACK", 0, 0.17, size: 0.08)
        d.word("UNITS", 0, -0.30, size: 0.08)
        d.hand(.lance, length: 0.84, width: 0.09, units)
        return d
    }

    static func accelerometerJetUS(_ size: Float, limits: (low: Double, high: Double)) -> Dial {
        var d = jet(size)
        d.scale([(-4, -216), (1, -90), (10, 137)])
        d.ticks(every: 0.5, length: 0.08, width: 0.016)
        d.ticks(every: 1, length: 0.15, width: 0.030)
        d.numbers([-4, -2, 0, 2, 4, 6, 8, 10], inset: 0.31, size: 0.16)
        d.word("G", 0, 0.24, size: 0.14)
        d.redline(limits.low, length: 0.20)
        d.redline(limits.high, length: 0.20)
        d.hand(.needle, length: 0.68, width: 0.05, ink: 0xA4A296) { $0.lowestLoad }
        d.hand(.needle, length: 0.68, width: 0.05, ink: 0xA4A296) { $0.highestLoad }
        d.hand(.lance, width: 0.10) { $0.loadFactor }
        return d
    }

    // MARK: Attitude and heading

    /// The ball of the flight director in a square case, with a turn needle and a slip tube under it. The steering bars
    /// are parked at the edge while nothing commands them.
    static func attitudeDirectorUS(_ size: Float, ball: Float, showsHeading: Bool = true, showsTurn: Bool = true) -> Dial {
        var d = Dial(radius: (size / 2 - 6) / 1_000, .american, face: 0x141516)
        let r = ball / 2_000 / d.radius, y: Float = showsTurn ? 0.055 : 0
        d.paint { p in
            for a: Float in [-90, -60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60, 90] {
                let isLong = Int(a) % 30 == 0
                p.line(Float2(0, y) + Painter.onDial(r + 0.025, a), Float2(0, y) + Painter.onDial(r + (isLong ? 0.12 : 0.085), a), width: isLong ? 0.032 : 0.018, Ink.white)
            }
        }
        d.ball(0, y, radius: r, facesPilot: true, paint: { p in
            let dark: UInt32 = 0x141516
            p.rect(0, 45, 360, 90, 0xA7ADB0)
            p.rect(0, -45, 360, 90, 0x18191B)
            for heading in showsHeading ? Array(stride(from: -180, through: 180, by: 30)) : [0] {
                let x = Float(heading)
                for pitch in stride(from: -80, through: 80, by: 5) where pitch != 0 {
                    let ink = pitch > 0 ? dark : Ink.white, isTen = pitch % 10 == 0
                    guard abs(pitch) < 65 || heading % 90 == 0 else { continue }
                    p.rect(x, Float(pitch), (isTen ? 15 : 7) / cos(Float(pitch) * .pi / 180), 0.7, ink)
                    if pitch % 30 == 0 { p.text("\(abs(pitch))", Float2(x + 15, Float(pitch)), size: 4.4, ink) }
                }
                guard showsHeading else { continue }
                p.rect(x, 0, 0.6, 130, heading % 90 == 0 ? 0x6F7476 : 0x7D8385)
                p.rect(x, 2.6, 0.9, 5, dark)
                p.text(["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][(heading + 360) % 360 / 30], Float2(x, -5.6), size: 5, Ink.white)
            }
            p.rect(0, 0, 360, 1.3, 0xF6F4EA)
        }, turn: { ($0.pitch, $0.bank, showsHeading ? $0.heading : 0) })
        d.scale([(-180, 180), (180, -180)], at: Float2(0, y))
        d.hand(.outline([Float2(-0.055, r - 0.13), Float2(0.055, r - 0.13), Float2(0, r - 0.01)]), ink: 0xF6F4EA, hub: 0, turns: true) { $0.bank * 180 / .pi }
        // Wings and a dot in the middle, the parked bars.
        for side: Float in [-1, 1] {
            let wing = [Float2(0.14, 0.014), Float2(0.14, -0.10), Float2(0.175, -0.10), Float2(0.175, -0.018), Float2(0.46, -0.018), Float2(0.46, 0.014)]
            d.cover(CockpitBuilder.counterClockwise(wing.map { Float2(side * $0.x, y + $0.y) }), Ink.yellow)
        }
        d.cover(CockpitBuilder.circle(0.022, sides: 12).map { $0 + Float2(0, y) }, Ink.yellow)
        d.cover([Float2(-r * 0.90, y - 0.30), Float2(-r * 0.60, y - 0.30), Float2(-r * 0.60, y - 0.284), Float2(-r * 0.90, y - 0.284)], Ink.yellow)
        if showsTurn {
            d.paint { p in
                for x: Float in [-0.22, 0, 0.22] { p.rect(x, -0.785, 0.075, 0.045, Ink.white) }
                p.rect(0, -0.905, 0.62, 0.135, 0x050505)
                p.rect(0, -0.905, 0.60, 0.115, 0xBFC4B2)
                for x: Float in [-0.075, 0.075] { p.rect(x, -0.905, 0.014, 0.115, 0x101010) }
            }
            d.scale([(-6, -12), (6, 12)], at: Float2(0, -1.90), radius: 1.0)
            d.hand(.outline([Float2(-0.032, 0.995), Float2(0.032, 0.995), Float2(0.032, 1.09), Float2(-0.032, 1.09)]), hub: 0) { $0.turnRate * 180 / .pi }
            d.bead(0, -0.905, radius: 3, size: 0.052) { ($0.slip * 50).clamped(-4.6, 4.6) }
        }
        d.flag(0.80, -0.86, Float2(0.24, 0.14), [("", 0x141516, 0x141516), ("OFF", 0xB02418, 0xF0ECE0)]) { $0.rpmShare < 0.3 ? 1 : 0 }
        return d
    }

    /// Compass card, course arrow and counters. Without a beacon the distance stays covered by its shutter.
    static func horizontalSituationUS(_ size: Float, course: Double = 0) -> Dial {
        var d = Dial(radius: (size / 2 - 6) / 1_000, .american, face: 0x101112)
        let y: Float = -0.06
        d.paint { p in
            for i in 1..<8 { p.line(Float2(0, y) + Painter.onDial(0.77, Float(i) * 45), Float2(0, y) + Painter.onDial(0.86, Float(i) * 45), width: 0.03, Ink.white) }
            for x: Float in [-0.74, 0.74] { p.rect(x, 0.83, 0.42, 0.22, 0x040404) }
            for i in 0..<9 { let x = -0.92 + Float(i) * 0.045; p.shape([Float2(x, 0.74), Float2(x + 0.02, 0.74), Float2(x + 0.06, 0.92), Float2(x + 0.04, 0.92)], 0xB8B4A6) }
            p.text(String(format: "%03.0f", course == 0 ? 360.0 : course), Float2(0.74, 0.83), size: 0.13, Ink.white)
            p.text("MILES", Float2(-0.74, 0.64), size: 0.062, Ink.white)
            p.text("COURSE", Float2(0.74, 0.64), size: 0.062, Ink.white)
            p.text("HDG", Float2(-0.84, -0.66), size: 0.062, Ink.white)
            p.text("CRS", Float2(0.84, -0.66), size: 0.062, Ink.white)
        }
        let card = Picture(size: Float2(1.52, 1.52)) { p in
            p.fill(0x131415)
            for i in 0..<72 {
                let a = Float(i) * 5
                p.line(Painter.onDial(i % 2 == 0 ? 0.65 : 0.69, a), Painter.onDial(0.745, a), width: i % 2 == 0 ? 0.018 : 0.012, Ink.white)
                if i % 6 == 0 { p.text(["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][i / 6], Painter.onDial(0.55, a), size: 0.115, Ink.white, turned: a) }
            }
            p.ring(.zero, 0.44, width: 0.008, 0x55585A)
        }
        d.window(0, y, .disc(0.75), card) { Shift(turned: -$0.heading * 180 / .pi) }
        d.scale([(0, 0), (360, 360)], at: Float2(0, y))
        // Course arrow with its deviation bar in the middle, all turning with the card.
        let bar: [Float2] = [Float2(-0.018, -0.20), Float2(0.018, -0.20), Float2(0.018, 0.20), Float2(-0.018, 0.20)]
        let head: [Float2] = [Float2(-0.022, 0.23), Float2(0.022, 0.23), Float2(0.022, 0.42), Float2(0.075, 0.42), Float2(0, 0.56), Float2(-0.075, 0.42), Float2(-0.022, 0.42)]
        let tail: [Float2] = [Float2(-0.022, -0.54), Float2(0.022, -0.54), Float2(0.022, -0.23), Float2(-0.022, -0.23)]
        for shape in [bar, head, tail] { d.hand(.outline(shape), ink: Ink.yellow, hub: 0, turns: true) { course - $0.heading * 180 / .pi } }
        for x: Float in [-0.24, -0.12, 0.12, 0.24] { d.hand(.outline(CockpitBuilder.circle(0.016, sides: 10).map { $0 + Float2(x, 0) }), hub: 0, turns: true) { course - $0.heading * 180 / .pi } }
        // The aircraft in the middle and the mark on top of the card.
        d.cover([Float2(-0.012, -0.13), Float2(0.012, -0.13), Float2(0.012, 0.13), Float2(-0.012, 0.13)], Ink.white, at: Float2(0, y))
        d.cover([Float2(-0.11, -0.012), Float2(0.11, -0.012), Float2(0.11, 0.012), Float2(-0.11, 0.012)], Ink.white, at: Float2(0, y))
        d.cover([Float2(-0.05, -0.10), Float2(0.05, -0.10), Float2(0.05, -0.08), Float2(-0.05, -0.08)], Ink.white, at: Float2(0, y))
        d.cover([Float2(-0.055, 0.90), Float2(0, 0.72), Float2(0.055, 0.90)], Ink.white, at: Float2(0, y))
        d.flag(0.42, 0.83, Float2(0.18, 0.12), [("", 0x101112, 0x101112), ("OFF", 0xB02418, 0xF0ECE0)]) { $0.rpmShare < 0.3 ? 1 : 0 }
        return d
    }

    /// The compass card turns, two needles point at the beacons tuned in.
    static func radioMagneticUS(_ size: Float, beacons: (Double, Double) = (124, 246)) -> Dial {
        var d = jet(size)
        let card = Picture(size: Float2(1.76, 1.76)) { p in
            p.fill(0x111213)
            for i in 0..<72 {
                let a = Float(i) * 5
                p.line(Painter.onDial(i % 2 == 0 ? 0.74 : 0.79, a), Painter.onDial(0.86, a), width: i % 2 == 0 ? 0.022 : 0.013, Ink.white)
                if i % 6 == 0 { p.text(["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][i / 6], Painter.onDial(0.61, a), size: 0.15, Ink.white, turned: a) }
            }
        }
        d.window(0, 0, .disc(0.87), card) { Shift(turned: -$0.heading * 180 / .pi) }
        d.scale([(0, 0), (360, 360)])
        for x: Float in [-0.045, 0.045] {
            d.hand(.outline([Float2(x - 0.015, -0.48), Float2(x + 0.015, -0.48), Float2(x + 0.015, 0.42), Float2(x - 0.015, 0.42)]), hub: 0, turns: true) { beacons.1 - $0.heading * 180 / .pi }
        }
        d.hand(.arrow, length: 0.50, width: 0.13, tail: 0.50, ink: Ink.yellow, hub: 0.10, turns: true) { beacons.0 - $0.heading * 180 / .pi }
        d.cover([Float2(-0.055, 0.99), Float2(0, 0.80), Float2(0.055, 0.99)], Ink.white)
        return d
    }

    /// Crossed needles over a window for the course; the small hand at the foot shows the heading against it.
    static func courseIndicatorUS(_ size: Float, course: Double = 0) -> Dial {
        var d = jet(size)
        d.paint { p in
            for i in -2...2 where i != 0 {
                p.disc(Float2(Float(i) * 0.17, 0), 0.028, Ink.white)
                p.disc(Float2(0, Float(i) * 0.17), 0.028, Ink.white)
            }
            p.ring(.zero, 0.075, width: 0.02, Ink.white)
            p.rect(0, 0.70, 0.52, 0.24, 0x040404)
            p.rect(-0.62, 0.32, 0.30, 0.16, 0x9A968A)
            p.text(String(format: "%03.0f", course == 0 ? 360.0 : course), Float2(0, 0.70), size: 0.16, Ink.white)
            p.text("TO", Float2(-0.62, 0.32), size: 0.10, 0x101010)
            p.text("COURSE", Float2(0, 0.50), size: 0.07, Ink.white)
            for a in stride(from: Float(135), through: 225, by: 15) { p.line(Painter.onDial(0.78, a), Painter.onDial(0.92, a), width: 0.025, Ink.white) }
        }
        d.scale([(-60, 240), (60, 120)])
        d.hand(.outline([Float2(-0.05, 0.60), Float2(0.05, 0.60), Float2(0, 0.76)]), hub: 0) { remainder(course - $0.heading * 180 / .pi, 360).clamped(-45, 45) }
        d.cover([Float2(-0.012, -0.50), Float2(0.012, -0.50), Float2(0.012, 0.42), Float2(-0.012, 0.42)], Ink.white, at: Float2(-0.10, 0))
        d.cover([Float2(-0.50, -0.012), Float2(0.50, -0.012), Float2(0.50, 0.012), Float2(-0.50, 0.012)], Ink.white, at: Float2(0, -0.06))
        return d
    }

    // MARK: Engine

    /// Any small gauge. Values and angles as elsewhere; the figures are the values times `factor`.
    static func jetGaugeUS(
        _ size: Float, _ name: String, _ unit: String, _ sweep: Sweep, every step: Double, numbers: [Double], factor: Double = 1, digits: Int = 0, figure: Float = 0.16,
        good: ClosedRange<Double>? = nil, redline: Double? = nil, _ read: @escaping Reading
    ) -> Dial {
        var d = jet(size)
        d.scale(sweep)
        if let good { d.band(good.lowerBound, good.upperBound, Ink.green, width: 0.08) }
        d.ticks(every: step, length: 0.09, width: 0.020)
        d.ticks(numbers, length: 0.16, width: 0.034)
        d.numbers(numbers, factor: factor, inset: 0.32, size: figure, digits: digits)
        d.word(name, 0, 0.23, size: 0.095, narrow: min(1, 9 / Float(max(name.count, 1))))
        if !unit.isEmpty { d.word(unit, 0, -0.30, size: 0.085, narrow: min(1, 11 / Float(max(unit.count, 1)))) }
        if let redline { d.redline(redline, length: 0.22) }
        d.hand(.lance, length: 0.84, width: 0.10, hub: 0.11, read)
        return d
    }

    /// Per cent, 100 at nine o'clock; a small dial in the free quarter counts the single ones.
    static func tachometerJetUS(_ size: Float) -> Dial {
        var d = jet(size)
        d.scale([(0, 0), (100, 270), (110, 297)])
        d.ticks(every: 2, length: 0.08, width: 0.016)
        d.ticks(every: 10, length: 0.15, width: 0.032)
        d.numbers(every: 20, 0...100, inset: 0.32, size: 0.15)
        d.word("PERCENT", 0.14, -0.26, size: 0.085)
        d.word("RPM", 0.14, -0.40, size: 0.085)
        d.redline(103, length: 0.22)
        let whole = d.currentScale
        d.scale([(0, 0), (10, 360)], at: Float2(-0.40, 0.40), radius: 0.30)
        d.ticks(every: 1, length: 0.07, width: 0.020)
        d.hand(.needle, length: 0.27, width: 0.06, tail: 0.05, hub: 0.05, turns: true) { $0.rpmShare * 100 }
        d.scale(whole)
        d.hand(.lance, length: 0.84, width: 0.10, hub: 0.11) { $0.rpmShare * 100 }
        return d
    }

    /// Pounds in thousands on a scale like that of the flow meters of the time, drawn out below two.
    static func fuelFlowUS(_ size: Float, _ sweep: Sweep = [(0, 0), (1, 90), (2, 180), (4, 228), (6, 262), (8, 288), (10, 311), (12, 330)], numbers: [Double] = [0, 1, 2, 4, 8, 12], most: Double) -> Dial {
        jetGaugeUS(size, "FUEL FLOW", "PPH × 1000", sweep, every: sweep[1].0 / 5, numbers: numbers) { $0.rpmShare < 0.2 ? 0 : most * (0.12 + 0.88 * $0.blow * $0.blow) }
    }

    /// A tape for what the gauge can see at a glance, and rollers for the whole sum of pounds.
    static func fuelTapeUS(_ size: Float, _ most: Double) -> Dial {
        var d = jet(size)
        d.paint { p in p.rect(0, 0.30, 0.86, 0.92, 0x040404) }
        d.tape(0, 0.30, 0.78, 0.84, 0...most, perUnit: 3, tick: 0.5, number: 1, size: 0.17) { $0.fuelMass.pounds / 1_000 }
        d.cover([Float2(-0.42, 0.285), Float2(0.42, 0.285), Float2(0.42, 0.315), Float2(-0.42, 0.315)], Ink.orange)
        d.counter(0, -0.42, digits: 3, fixed: 2, cell: Float2(0.20, 0.26)) { $0.fuelMass.pounds / 100 }
        d.word("FUEL  LBS", 0, -0.72, size: 0.10)
        return d
    }

    // MARK: Windows and scopes

    /// Three windows for the wheels: UP, stripes on the way, a wheel when it is down and locked. `size` is that of the case.
    static func gearWindowsUS(_ size: Float) -> Dial {
        var d = Dial(radius: (size / 2 - 3) / 1_000, .american, face: 0x141516)
        for (x, name) in [(Float(-0.62), "L"), (0, "N"), (0.62, "R")] {
            d.word(name, x, 0.36, size: 0.13)
            d.positionWindow(x, -0.08, Float2(0.48, 0.52), first: "UP") { p, y in
                p.disc(Float2(0, y), 0.17, 0xE9E6DA)
                p.disc(Float2(0, y), 0.075, 0x141516)
            } read: { $0.gear < 0.02 ? 0 : $0.gear > 0.98 ? 2 : 1 }
        }
        return d
    }

    /// Where the flaps are: UP, stripes on the way, DN; half-way down counts as 1/2.
    static func flapWindowsUS(_ size: Float, names: [String], down: String = "DN") -> Dial {
        var d = Dial(radius: (size / 2 - 3) / 1_000, .american, face: 0x141516)
        for (i, name) in names.enumerated() {
            let x = (Float(i) - Float(names.count - 1) / 2) * (2 / Float(names.count))
            d.word(name, x, 0.36, size: 0.12)
            d.positionWindow(x, -0.08, Float2(0.56, 0.42), first: "UP") { p, y in p.text(down, Float2(0, y), size: 0.20, Ink.white) } read: { $0.flaps < 0.03 ? 0 : abs($0.flaps - $0.flapLever) < 0.03 ? 2 : 1 }
        }
        return d
    }

    private mutating func positionWindow(_ x: Float, _ y: Float, _ size: Float2, first: String, last: @escaping (Painter, Float) -> Void, read: @escaping (PanelReadings) -> Int) {
        let picture = Picture(size: Float2(size.x, size.y * 3)) { p in
            p.fill(0x141516)
            p.text(first, Float2(0, -size.y), size: 0.20, Ink.white)
            for i in -8...8 {
                let left = Float(i) * 0.14
                p.shape([Float2(left, -size.y / 2), Float2(left + 0.07, -size.y / 2), Float2(left + 0.07 + size.y, size.y / 2), Float2(left + size.y, size.y / 2)], Ink.white)
            }
            p.rect(0, size.y, size.x * 1.2, size.y, 0x141516)
            last(p, size.y)
        }
        window(x, y, .box(size.x, size.y), picture) { Shift(y: Double(read($0) - 1) * Double(size.y)) }
    }

    /// The round tube that shows from where an enemy radar looks: a strobe that points at it, and nothing in between.
    static func warningScopeUS(_ size: Float) -> Dial {
        var d = Dial(radius: (size / 2 - 5) / 1_000, .american, face: 0x06130B)
        // The rings turn with the strobe, which nobody sees; the cross lies in front of them and keeps still.
        let tube = Picture(size: Float2(4, 2)) { p in
            p.fill(0x06130B)
            for x: Float in [-1, 1] {
                p.context.saveGState()
                p.context.translateBy(x: CGFloat(x), y: 0)
                for radius: Float in [0.30, 0.60, 0.90] { p.ring(.zero, radius, width: 0.014, 0x2C7A48) }
                if x > 0 { for i in -4...4 { p.line(Painter.onDial(0.06, Float(i) * 2), Painter.onDial(0.86, Float(i) * 2), width: 0.035, 0x9BFFB0) } }
                p.context.restoreGState()
            }
        }
        d.window(0, 0, .disc(0.98), tube) { r in r.threatBearing.map { Shift(x: 1, turned: $0 * 180 / .pi) } ?? Shift(x: -1) }
        for size in [Float2(0.95, 0.007), Float2(0.007, 0.95)] { d.cover([Float2(-size.x, -size.y), Float2(size.x, -size.y), Float2(size.x, size.y), Float2(-size.x, size.y)], 0x2C7A48) }
        return d
    }

    // MARK: The strips of the F-105

    /// A tape that runs up and down behind a window, larger values above. The reading stands in the middle of the window.
    private mutating func tape(
        _ x: Float, _ y: Float, _ width: Float, _ height: Float, _ range: ClosedRange<Double>, perUnit: Double, tick: Double, number: Double, factor: Double = 1, digits: Int = 0,
        size: Float, face: UInt32 = 0x101112, extra: ((Painter, (Double) -> Float) -> Void)? = nil, _ read: @escaping Reading
    ) {
        let middle = (range.lowerBound + range.upperBound) / 2
        func place(_ value: Double) -> Float { Float((value - middle) / perUnit) }
        let picture = Picture(size: Float2(width, 2 * place(range.upperBound) + height)) { p in
            p.fill(face)
            extra?(p, place)
            for i in Int((range.lowerBound / tick).rounded(.up))...Int((range.upperBound / tick).rounded(.down)) {
                let value = Double(i) * tick, isNumber = abs(remainder(value, number)) < tick * 0.01
                p.rect(width / 2 - (isNumber ? 0.07 : 0.045), place(value), isNumber ? 0.14 : 0.09, isNumber ? 0.022 : 0.014, Ink.white)
                if isNumber { p.text(String(format: "%.\(digits)f", value * factor + 1e-9), Float2(-0.06, place(value)), size: size, Ink.white, narrow: min(1, width * 0.62 / max(Painter.width(String(format: "%.\(digits)f", value * factor), p.lettering) * size, 0.01))) }
            }
        }
        window(x, y, .box(width, height), picture) { Shift(y: Double(place(read($0).clamped(range.lowerBound, range.upperBound)))) }
    }

    /// A white mark that climbs and sinks in a slot, `read` units above the middle.
    private mutating func rider(_ x: Float, _ y: Float, _ width: Float, _ height: Float, _ read: @escaping Reading) {
        let picture = Picture(size: Float2(width, height * 2)) { p in
            p.fill(0x050505)
            p.shape([Float2(-width / 2, 0), Float2(width / 2, 0.055), Float2(width / 2, -0.055)], 0xF6F4EA)
        }
        window(x, y, .box(width, height), picture) { Shift(y: -read($0).clamped(-Double(height) / 2, Double(height) / 2)) }
    }

    /// Half the height of the glass of both strips, in units of half its width.
    static let stripHeight: Float = 2.415
    private static let line: Float = 0.30, slot: Float = 3.62

    /// Load, angle of attack, Mach and airspeed from left to right.
    static func airspeedStripUS() -> Dial {
        var d = Dial(radius: 0.041, .american, face: 0x141516)
        d.tape(-0.80, line, 0.30, slot, -4...10, perUnit: 2.2, tick: 0.5, number: 1, size: 0.115) { $0.loadFactor }
        d.tape(-0.46, line, 0.30, slot, -5...30, perUnit: 6, tick: 1, number: 5, size: 0.105) { $0.alpha * 180 / .pi }
        d.tape(-0.02, line, 0.50, slot, 0.1...2.5, perUnit: 0.26, tick: 0.02, number: 0.1, digits: 1, size: 0.155, extra: { p, y in
            p.rect(-0.225, y(2.3), 0.05, 2 * (y(2.5) - y(2.3)), Ink.red)
        }) { $0.mach }
        d.tape(0.61, line, 0.68, slot, 0...1_000, perUnit: 115, tick: 10, number: 50, size: 0.155, extra: { p, y in
            for v in stride(from: 0.0, to: 165, by: 12) { p.shape([Float2(-0.34, y(v)), Float2(-0.25, y(v + 6)), Float2(-0.25, y(v + 12)), Float2(-0.34, y(v + 6))], Ink.red) }
        }) { $0.airspeed.knots }
        d.strip([(-0.80, "G"), (-0.46, "A/A"), (-0.02, "MACH"), (0.61, "KNOTS")], commands: [(-0.02, "0.90"), (0.61, "350")])
        return d
    }

    /// Climb, height, and the whole range at a glance.
    static func altitudeStripUS() -> Dial {
        var d = Dial(radius: 0.041, .american, face: 0x141516)
        // The tape for the height would be 4 m long, so its picture lies in lengths of 10,000 ft side by side.
        let perUnit = 1_100.0, length = 10_000.0, lowest = -1_000.0, count = 9, width: Float = 0.78
        let sheet = Picture(size: Float2(width * Float(count), Float(length / perUnit) + slot)) { p in
            p.fill(0x101112)
            for column in 0..<count {
                let x = (Float(column) - Float(count - 1) / 2) * width, start = lowest + Double(column) * length
                for i in -20..<120 {
                    let feet = start + Double(i) * 100, y = Float((feet - start - length / 2) / perUnit)
                    guard feet >= -1_000, feet <= 80_000 else { continue }
                    let steps = Int(feet) / 100
                    p.rect(x - width / 2 + (steps % 5 == 0 ? 0.07 : 0.045), y, steps % 5 == 0 ? 0.14 : 0.09, steps % 5 == 0 ? 0.022 : 0.013, Ink.white)
                    if steps % 10 == 0 {
                        p.text("\(steps / 10)", Float2(x - 0.03, y), size: 0.17, Ink.white)
                        p.text("000", Float2(x + 0.24, y - 0.02), size: 0.12, Ink.white)
                    } else if steps % 5 == 0 { p.text("500", Float2(x + 0.24, y), size: 0.10, Ink.white) }
                }
            }
        }
        d.window(0.16, line, .box(width, slot), sheet) { r in
            let feet = r.altitude.feet.clamped(lowest, 80_000), column = ((feet - lowest) / length).rounded(.down).clamped(0, Double(count - 1))
            return Shift(x: (column - Double(count - 1) / 2) * Double(width), y: (feet - lowest - column * length - length / 2) / perUnit)
        }
        // Climb: a rider beside a fixed scale up to 1,500 ft a minute, and a short tape for more.
        d.paint { p in
            for i in -6...6 {
                let y = line + Float(i) * 0.205
                p.rect(-0.61, y, i % 2 == 0 ? 0.11 : 0.07, 0.016, Ink.white)
                if i % 2 == 0 { p.text(["0", ".5", "1", "1.5"][abs(i) / 2], Float2(-0.79, y), size: 0.115, Ink.white) }
            }
            p.text("CLIMB", Float2(-0.70, line + 1.42), size: 0.075, Ink.white)
            p.text("DIVE", Float2(-0.70, line - 1.42), size: 0.075, Ink.white)
        }
        d.rider(-0.47, line, 0.14, 2.62) { ($0.climb.feetPerMinute / 1_000).clamped(-1.55, 1.55) * 0.82 }
        for side: Double in [-1, 1] {
            d.tape(-0.66, line + Float(side) * 1.64, 0.50, 0.26, 0...40, perUnit: 6, tick: 1, number: 2, size: 0.13) { side * $0.climb.feetPerMinute / 1_000 }
        }
        // The coarse scale.
        d.paint { p in
            for i in 0...8 {
                p.rect(0.72, line - 1.70 + Float(i) * 0.42, 0.06, 0.018, Ink.white)
                p.text("\(i * 10)", Float2(0.63, line - 1.70 + Float(i) * 0.42 + 0.075), size: 0.075, Ink.white)
            }
        }
        d.rider(0.86, line, 0.16, slot) { $0.altitude.feet / 10_000 * 0.42 - 1.70 }
        d.strip([(-0.62, "V/V"), (0.10, "ALTITUDE FT"), (0.84, "K")], commands: [(0.16, "25 000")])
        return d
    }

    /// What both strips share: captions on top, the level line, and the set values in windows at the foot.
    private mutating func strip(_ names: [(Float, String)], commands: [(Float, String)]) {
        paint { p in
            for (x, name) in names { p.text(name, Float2(x, Self.line + Self.slot / 2 + 0.13), size: 0.088, Ink.white) }
            for (x, value) in commands {
                p.rect(x, -1.92, 0.10 + 0.125 * Float(value.count), 0.27, 0x040404)
                p.text(value, Float2(x, -1.92), size: 0.16, Ink.white)
                p.text("COMMAND", Float2(x, -2.17), size: 0.075, Ink.white)
            }
        }
        cover([Float2(-0.97, Self.line - 0.013), Float2(0.97, Self.line - 0.013), Float2(0.97, Self.line + 0.013), Float2(-0.97, Self.line + 0.013)], 0xF08A2A)
    }
}

// MARK: - What the three share besides dials

extension CockpitBuilder {
    /// An instrument in a rectangular case with flat glass. `size` is that of the case, m; the dial's radius is half the
    /// width of the glass.
    mutating func mount(_ dial: Dial, boxed size: Float2, on place: Place, _ x: Float, _ y: Float, height h: Float = 0.009, screws: Bool = true) {
        let at = place.moved(x, y), r = dial.radius, rim = size.x / 2 - r, inner = size - 2 * rim
        let black = Finish(.paint, 0x17171A, gloss: 0.32, wear: 0.3)
        func ring(_ size: Float2, _ corner: Float, _ z: Float) -> [Float3] { Self.rectangle(size.x, size.y, corner: corner).map { at.point($0.x, $0.y, z) } }
        skin([ring(size, 0.006, 0), ring(size, 0.006, h - 0.0014), ring(size - 0.0020, 0.006, h), ring(inner + 0.0016, 0.004, h), ring(inner, 0.004, h - 0.0010), ring(inner, 0.004, 0)],
             black, wraps: true, crease: 50, edges: [2])
        let dialSize = inner / r, print = dial.prints, face = dial.face
        let id = atlas.add(size: dialSize, metresPerUnit: r, lettering: dial.lettering) { p in
            p.fill(face)
            for one in print { one(p) }
        }
        let outline = Self.rectangle(dialSize.x, dialSize.y, corner: 0.004 / r)
        cover(at.moved(0, 0, 0.0004), with: id, unit: r, outline, gloss: 0.12)
        var level: Float = 0.0009
        let step = min(0.0009, (h - 0.0028) / Float(max(dial.works.count, 1)))
        for work in dial.works {
            install(work, at.moved(0, 0, level), radius: r, lettering: dial.lettering)
            level += step
        }
        glass.flat(outline.map { at.point($0.x * r, $0.y * r, h - 0.0016) }, normal: at.out, Finish(.face, 0xFFFFFF, gloss: 1, wear: 0), part: 0)
        guard screws, rim > 0.0045 else { return }
        for (sx, sy) in [(Float(-1), Float(-1)), (1, -1), (1, 1), (-1, 1)] { screw(at.moved(0, 0, h), sx * (size.x / 2 - rim / 2), sy * (size.y / 2 - rim / 2), size: 0.0042) }
    }

    /// A black control panel as they lie side by side on the consoles, held by quarter-turn fasteners. Returns its face.
    @discardableResult
    mutating func controlPanel(_ place: Place, _ width: Float, _ height: Float, _ title: String, height thick: Float = 0.014, _ finish: Finish = Finish(.paint, 0x1E1F20, gloss: 0.26, wear: 0.45)) -> Place {
        let face = box(place, width, height, thick, corner: 0.003, round: 0.0012, finish)
        for side: Float in [-1, 1] { screw(face, side * (width / 2 - 0.006), side * (height / 2 - 0.007), size: 0.0068) }
        if !title.isEmpty { label(title, face, 0, height / 2 - 0.0075, size: 0.0032) }
        return face
    }

    /// Three lamps one above the other that tell the pilot on his approach: too slow, right, too fast.
    /// `error` is how far the angle of attack is off, in units, above zero when too slow.
    mutating func approachIndexer(_ place: Place, _ finish: Finish, error: @escaping (PanelReadings) -> Double) {
        let face = box(place, 0.026, 0.066, 0.020, corner: 0.004, finish), glow: Float = 0.0006
        func lit(_ isOn: @escaping (Double) -> Bool) -> Mover { { r, _ in CockpitPart(matrix_identity_float4x4, glow: r.gear > 0.5 && !r.isOnWheels && isOn(error(r)) ? 1 : 0) } }
        /// An arrow head with its tip `up` (1) or down (-1), of two strokes.
        func arrow(_ c: inout CockpitBuilder, _ y: Float, _ up: Float, _ ink: UInt32) {
            for side: Float in [-1, 1] {
                let stroke = [Float2(0, up * 0.0075), Float2(0, up * 0.0025), Float2(side * 0.0085, -up * 0.0070), Float2(side * 0.0085, -up * 0.0020)]
                c.slab(face.moved(0, y, 0.0004), stroke, height: 0.0012, round: 0.0003, Finish(.lamp, ink, gloss: 0.6, wear: 0))
            }
        }
        painted(face, Self.rectangle(0.022, 0.061, corner: 0.002), 0x08090A)
        driven(by: lit { $0 > 0.6 }) { arrow(&$0, 0.0205, -1, 0x35C04A) }
        driven(by: lit { abs($0) < 1.6 }) { c in
            c.turned(face.moved(0, 0, glow), [(0.0078, 0), (0.0078, 0.0012), (0.0045, 0.0012), (0.0045, 0)], sides: 26, Finish(.lamp, 0xF0A020, gloss: 0.6, wear: 0), wornEdges: false)
        }
        driven(by: lit { $0 < -0.6 }) { arrow(&$0, -0.0205, 1, 0xE03020) }
    }

    /// The small whisky compass on the frame of the windscreen, read from behind: figures grow toward the left.
    mutating func standbyCompass(_ place: Place, _ finish: Finish) {
        let body = box(place, 0.056, 0.050, 0.030, corner: 0.012, round: 0.005, finish)
        var d = Dial(radius: 0.0215, .american, face: 0x0B0C0D)
        let perDegree: Float = 0.026
        let card = Dial.Picture(size: Float2(420 * perDegree, 0.80)) { p in
            p.fill(0x0F1011)
            for degrees in stride(from: -210, through: 210, by: 5) {
                let x = -Float(degrees) * perDegree
                p.line(Float2(x, -0.36), Float2(x, degrees % 10 == 0 ? -0.12 : -0.22), width: 0.022, Ink.white)
                if degrees % 30 == 0 { p.text(["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][(degrees + 360) % 360 / 30], Float2(x, 0.14), size: 0.27, Ink.white) }
            }
        }
        d.window(0, 0, .box(1.80, 0.80), card, roller: false) { Dial.Shift(x: -remainder($0.heading * 180 / .pi, 360) * Double(perDegree)) }
        d.cover([Float2(-0.018, -0.40), Float2(0.018, -0.40), Float2(0.018, 0.40), Float2(-0.018, 0.40)], 0xF0ECE0)
        mount(d, boxed: Float2(0.047, 0.026), on: body, 0, 0.002, height: 0.004, screws: false)
        label("STBY COMPASS", body, 0, -0.0165, size: 0.0024)
    }

    /// Handles that are dangerous to pull: yellow and black by turns along the way.
    mutating func stripedTube(_ points: [Float3], radius: Float, every step: Float = 0.012) {
        let path = Self.rounded(points, steps: 14)
        var piece = [path[0]], run: Float = 0, isYellow = true
        for (a, b) in zip(path, path.dropFirst()) {
            piece.append(b)
            run += simd_distance(a, b)
            guard run >= step || b == path[path.count - 1] else { continue }
            tube(piece, radius: radius, sides: 12, isYellow ? .yellow : Finish(.paint, 0x141414, gloss: 0.35, wear: 0.3))
            (piece, run, isYellow) = ([b], 0, !isYellow)
        }
    }

    /// A box along the wall from `front` to `back` with a black deck for the control panels. Returns its deck like `console`,
    /// which rounds every edge and costs ten times as much.
    mutating func plainConsole(_ side: Float, inner: Float, outer: Float, top: Float, bottom: Float, from front: Float, to back: Float, _ finish: Finish, deck: Finish) -> Place {
        let edge: Float = 0.003
        func at(_ x: Float, _ y: Float, _ z: Float) -> Float3 { Float3(side * x, y, z) }
        func face(_ corners: [Float3], _ normal: Float3, _ finish: Finish) { solid.flat(corners, normal: simd_normalize(normal), finish, part: part) }
        face([at(inner + edge, top, front + edge), at(outer, top, front + edge), at(outer, top, back), at(inner + edge, top, back)], Float3(0, 1, 0), deck)
        face([at(inner, bottom, front), at(inner, top - edge, front), at(inner, top - edge, back), at(inner, bottom, back)], Float3(-side, 0, 0), finish)
        face([at(inner, bottom, front), at(outer, bottom, front), at(outer, top - edge, front), at(inner, top - edge, front)], Float3(0, 0, -1), finish)
        let worn = finish.dyed(0x989B9D)
        face([at(inner, top - edge, front), at(inner + edge, top, front + edge), at(inner + edge, top, back), at(inner, top - edge, back)], Float3(-side, 1, 0), worn)
        face([at(inner, top - edge, front), at(outer, top - edge, front), at(outer, top, front + edge), at(inner + edge, top, front + edge)], Float3(0, 1, -1), worn)
        return .flat(side * (inner + outer) / 2, top, (front + back) / 2)
    }

    /// The wall behind the seat in the outline of `arch`, with upright ribs at the places `ribs`. Its corners stand in columns
    /// along the ribs, so that the dirt beside these lies straight.
    mutating func ribbedBulkhead(z: Float, half: Float, sill: Float, top: Float, square: Float, ribs: [Float], _ finish: Finish, rib: Finish) {
        func height(_ x: Float) -> Float { sill + (top - sill) * pow(max(1 - pow(abs(x) / half, square), 0), 1 / square) }
        var columns: [Float] = []
        for part: Float in [0.999, 0.985, 0.94, 0.86] { columns += [-part * half, part * half] }
        for x in ribs { columns += [x - 0.034, x - 0.012, x + 0.012, x + 0.034] }
        let rows = columns.sorted().map { x in
            (0...8).map { Float3(x, simd_mix(sill, height(x), Float($0) / 8), z) }
        }
        skin(rows, finish, side: .pilot)
        for x in ribs { bar([Float3(x, sill + 0.005, z - 0.004), Float3(x, height(x) - 0.012, z - 0.004)], width: 0.024, depth: 0.012, screws: 0.11, rib) }
    }

    // Panels that all three carried on their consoles and walls, each in its own place and size.

    mutating func radioPanel(_ place: Place, _ width: Float, _ height: Float, _ title: String, _ frequency: String, knobs: [String]) {
        let face = controlPanel(place, width, height, title), black = Finish(.paint, 0x1A1B1C, gloss: 0.3, wear: 0.4)
        placard(face, 0, height * 0.23, 0.070, 0.020) { p in
            p.fill(0x060606)
            p.text(frequency.map(String.init).joined(separator: " "), .zero, size: 0.0105, Ink.white)
        }
        for i in 0..<4 { knob(face, -0.033 + Float(i) * 0.022, height * 0.045, radius: 0.0072, at: Float(i) * 70, black) }
        let apart = width * 0.36
        for (i, name) in knobs.enumerated() { knob(face, (Float(i) - Float(knobs.count - 1) / 2) * apart, -height * 0.23, radius: 0.012, at: Float(i) * 60 - 50, caption: name, capSize: 0.0028, marks: 5, black) }
        lamp(face, width / 2 - 0.018, height * 0.23, radius: 0.0045, 0x3FBF50) { $0.rpmShare > 0.3 }
    }

    /// Identification: who asks by radar gets these four figures back.
    mutating func transponderPanel(_ place: Place, _ width: Float, _ height: Float) {
        let face = controlPanel(place, width, height, "IFF / SIF")
        knob(face, -width * 0.33, 0.004, radius: 0.014, at: -30, caption: "MASTER", capSize: 0.0028, marks: 5)
        toggles(face, -width * 0.10, 0.012, apart: width * 0.125, ["M-1", "M-2", "M-3/A", "M-C"], capSize: 0.0028)
        for i in 0..<4 {
            placard(face, -width * 0.02 + Float(i) * 0.017, -height * 0.27, 0.013, 0.015) { p in
                p.fill(0x060606)
                p.text("\([3, 1, 0, 0][i])", .zero, size: 0.0090, Ink.white)
            }
        }
    }

    mutating func lightsPanel(_ place: Place, _ width: Float, _ height: Float) {
        let face = controlPanel(place, width, height, "INTERIOR LIGHTS")
        for i in 0..<3 { knob(face, Float(i - 1) * width * 0.31, height * 0.08, radius: 0.0135, at: Float(i) * 60 - 100, caption: ["FLT INST", "ENG INST", "CONSOLE"][i], capSize: 0.0028, marks: 7) }
        toggles(face, -width * 0.31, -height * 0.28, apart: width * 0.31, ["FLOOD", "WARN TEST", "STBY COMP"], capSize: 0.0028)
    }

    mutating func breakerPanel(_ place: Place, columns: Int, rows: Int, red: Int = -1) {
        let width = Float(columns) * 0.031 + 0.012, height = Float(rows) * 0.024 + 0.018
        let face = box(place, width, height, 0.012, Finish(.paint, 0x1E1F20, gloss: 0.26, wear: 0.45))
        for i in 0..<columns * rows {
            button(face, (Float(i % columns) - Float(columns - 1) / 2) * 0.031, height / 2 - 0.021 - Float(i / columns) * 0.024, radius: 0.0052, collar: false, i == red ? .red : .bakelite)
        }
        label("CIRCUIT BREAKERS", face, 0, height / 2 - 0.0055, size: 0.0026)
    }

    /// The block of small captions that light up when something is wrong, two in a row from `top` down.
    mutating func cautionLights(_ face: Place, top: Float, _ rows: [(name: String, ink: UInt32, isOn: (PanelReadings) -> Bool)]) {
        for (i, row) in rows.enumerated() { signal(face, i % 2 == 0 ? -0.0245 : 0.0245, top - Float(i / 2) * 0.0245, 0.046, 0.0215, row.name, row.ink, capSize: 0.0037, isOn: row.isOn) }
    }

    /// A table of limits, screwed to the wall.
    mutating func limitsCard(_ place: Place, _ title: String, _ rows: [String]) {
        let height = 0.017 + Float(rows.count) * 0.0098
        placard(place, 0, 0, 0.110, height) { p in
            p.fill(0x171717)
            p.text(title, Float2(0, height / 2 - 0.0085), size: 0.0042, Ink.white)
            for (i, row) in rows.enumerated() { p.text(row, Float2(0, height / 2 - 0.0195 - Float(i) * 0.0096), size: 0.0042, Ink.white) }
        }
    }

    /// The two loops on top of a Martin-Baker seat that pull the curtain over the face. Takes the figures given to `ejectionSeat`.
    mutating func curtainLoops(y: Float, z: Float, back: Float = 0.62, lean: Float, head: Float2) {
        let top = Place.behind(0, y, z, tilt: lean).moved(0, back + head.y - 0.014, -0.030)
        for side: Float in [-1, 1] {
            let at = top.moved(side * head.x * 0.23, 0)
            stripedTube([at.point(-0.040, -0.006, -0.02), at.point(-0.038, 0.032, 0.010), at.point(0, 0.040, 0.020), at.point(0.038, 0.032, 0.010), at.point(0.040, -0.006, -0.02)], radius: 0.0085)
        }
    }
}
