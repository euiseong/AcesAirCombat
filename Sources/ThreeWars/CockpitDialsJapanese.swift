import Foundation
import simd

/// Instruments of Japanese aircraft of 1943 to 1945, white on black: the names in the characters of the time, the units
/// metric, but knots for the airspeed of the Navy. Large faces measure 74 mm, small ones about 50.
extension Dial {
    private static func large(_ radius: Float = 0.037) -> Dial { Dial(radius: radius, .japanese, face: 0x141414, ink: 0xE8E8E0) }

    // MARK: Flight

    /// Navy: tens of knots on two turns. The hand passes the bottom at 200 and is then read on the inner figures.
    static func airspeedNavyJapan() -> Dial {
        let sweep: Sweep = [(40, 195), (60, 235), (80, 285), (100, 335), (120, 380), (140, 425), (160, 468), (180, 511), (200, 555), (360, 911)]
        var d = large()
        d.scale(sweep, radius: 0.50)
        d.ticks(every: 10, 200...340, length: 0.05, width: 0.014)
        d.numbers([200, 220, 240, 260, 280, 300, 320, 340], factor: 0.1, inset: 0.15, size: 0.095)
        d.scale(sweep)
        d.ticks(every: 5, 40...195, length: 0.07, width: 0.013)
        d.ticks(every: 10, 40...190, length: 0.12, width: 0.022)
        d.ticks(every: 20, 40...180, length: 0.15, width: 0.034)
        d.numbers(every: 20, 40...180, factor: 0.1, inset: 0.27, size: 0.150)
        d.word("節", 0, 0.12, size: 0.10)
        d.word("×10", 0, -0.14, size: 0.075)
        d.hand(.lance, length: 0.88) { $0.airspeed.knots }
        return d
    }

    /// Army: kilometres an hour from the top, once round.
    static func airspeedArmyJapan() -> Dial {
        var d = large()
        d.scale([(0, 0), (100, 24), (800, 338)])
        d.ticks(every: 10, 100...800, length: 0.06, width: 0.012)
        d.ticks(every: 50, 100...800, length: 0.11, width: 0.022)
        d.ticks(every: 100, length: 0.16, width: 0.036)
        d.numbers(every: 100, 0...700, inset: 0.30, size: 0.130)
        d.word("速度計", 0, 0.28, size: 0.095)
        d.word("粁/時", 0, -0.30, size: 0.095)
        d.hand(.lance, length: 0.88) { $0.airspeed.kmh }
        return d
    }

    /// Kilometres. The hand goes round in `turn` kilometres; on its second time round it is read on the inner figures.
    static func altimeterJapan(turn: Double, zero: Double) -> Dial {
        var d = large()
        d.scale([(0, zero), (turn * 1_000, zero + 360)])
        d.ticks(every: turn * 10, length: 0.06, width: 0.012)
        d.ticks(every: 500, length: 0.11, width: 0.022)
        d.ticks(every: 1_000, length: 0.16, width: 0.038)
        d.numbers(every: 1_000, factor: 0.001, inset: 0.29, size: 0.175)
        if turn < 10 { d.names((0..<Int(turn)).map { (Double($0) * 1_000, "\($0 + Int(turn))") }, inset: 0.50, size: 0.095) }
        d.word("高度計", 0, 0.22, size: 0.085)
        d.word("粁", 0, -0.20, size: 0.095)
        d.hand(.lance, length: 0.88, turns: true) { $0.altitude }
        return d
    }

    /// The bar stays level while the aircraft turns round it; sky blue above, black below.
    static func horizonJapan(radius: Float) -> Dial {
        var d = Dial(radius: radius, .japanese, face: 0x141414, ink: 0xE8E8E0)
        d.paint { p in
            for a: Float in [-60, -30, 0, 30, 60] { p.line(Painter.onDial(0.80, a), Painter.onDial(a == 0 ? 0.96 : 0.90, a), width: a == 0 ? 0.040 : 0.026, 0xE8E8E0) }
            for side: Float in [-1, 1] { p.line(Float2(side * 0.80, 0), Float2(side * 0.94, 0), width: 0.034, 0xE8E8E0) }
        }
        let world = Picture(size: Float2(2.2, 3.4)) { p in
            p.fill(0x3C6E9E)
            p.rect(0, -1, 2.2, 2, 0x0E0E0E)
            p.rect(0, 0, 2.2, 0.050, 0xF1EFE4)
            for y: Float in [-0.40, -0.20, 0.20, 0.40] { p.rect(0, y, 0.30, 0.020, 0xE8E8E0) }
            p.shape([Float2(-0.055, 0.60), Float2(0.055, 0.60), Float2(0, 0.76)], 0xF1EFE4)
        }
        d.window(0, 0, .disc(0.78), world) { Shift(y: ($0.pitch * 180 / .pi).clamped(-50, 50) * 0.0135, turned: -$0.bank * 180 / .pi) }
        let wing: [Float2] = [Float2(-0.50, -0.024), Float2(-0.13, -0.024), Float2(-0.13, 0.024), Float2(-0.50, 0.024)]
        d.cover(wing, 0xE9A92A)
        d.cover(wing.map { Float2(-$0.x, $0.y) }.reversed(), 0xE9A92A)
        d.cover((0..<20).map { Painter.onDial(0.050, -Float($0) * 18) }, 0xE9A92A)
        d.word("水平儀", 0, -0.88, size: 0.080)
        return d
    }

    /// Needle and ball.
    static func turnJapan() -> Dial {
        var d = large()
        d.paint { p in for a: Float in [-26, 0, 26] { p.line(Painter.onDial(0.76, a), Painter.onDial(0.93, a), width: 0.055, 0xE8E8E0) } }
        d.word("左", -0.62, 0.30, size: 0.14)
        d.word("右", 0.62, 0.30, size: 0.14)
        d.word("旋囘計", 0, -0.82, size: 0.090)
        d.ballTube(y: -0.46, width: 0.98, face: 0x141414)
        d.scale([(-6, -52), (6, 52)])
        d.hand(.lance, length: 0.74, width: 0.10, tail: 0.10, hub: 0.10) { $0.turnRate * 180 / .pi }
        return d
    }

    /// Ten metres a second each way, zero at nine o'clock.
    static func climbJapan() -> Dial {
        var d = large()
        d.scale([(-10, -268), (10, 88)])
        d.ticks(every: 0.5, length: 0.06, width: 0.012)
        d.ticks(every: 1, length: 0.11, width: 0.022)
        d.ticks([-10, -5, 0, 5, 10], length: 0.16, width: 0.038)
        d.names([(-5, "5"), (0, "0"), (5, "5"), (9.9, "10")], inset: 0.30, size: 0.160)
        d.names([(2.5, "上昇"), (-2.5, "下降")], inset: 0.36, size: 0.090)
        d.word("米/秒", 0.30, -0.30, size: 0.090)
        d.hand(.lance, length: 0.88) { $0.climb }
        return d
    }

    /// A magnetic compass: the card swims in alcohol behind a window and is read against a line on the glass.
    static func compassJapan(radius: Float, type: String = "九二式") -> Dial {
        var d = Dial(radius: radius, .japanese, face: 0x141414, ink: 0xE8E8E0)
        let perDegree: Float = 0.0215, length = 360 * perDegree + 1.7
        d.word("羅針儀", 0, 0.62, size: 0.120)
        d.word(type, 0, -0.62, size: 0.090)
        let card = Picture(size: Float2(length, 0.62)) { p in
            p.fill(0xE6DDB8)
            for value in stride(from: -40, through: 400, by: 5) {
                // Seen from behind, the card counts from right to left.
                let x = Float(180 - value) * perDegree, whole = (value + 360) % 360
                p.line(Float2(x, -0.31), Float2(x, value % 10 == 0 ? -0.15 : -0.22), width: value % 30 == 0 ? 0.030 : 0.016, 0x1A1A1A)
                if value % 30 == 0 { p.text(["北", "3", "6", "東", "12", "15", "南", "21", "24", "西", "30", "33"][whole / 30], Float2(x, 0.06), size: 0.24, whole == 0 ? 0xA82418 : 0x1A1A1A) }
            }
        }
        d.window(0, 0, .box(1.50, 0.60), card) { Shift(x: -remainder($0.heading * 180 / .pi - 180, 360) * Double(perDegree)) }
        d.cover([Float2(-0.012, -0.30), Float2(0.012, -0.30), Float2(0.012, 0.30), Float2(-0.012, 0.30)], 0xC0281C)
        return d
    }

    /// The needle of the homing set, which swings to the side the beacon is on.
    static func homingJapan() -> Dial {
        var d = large()
        d.paint { p in
            for a: Float in [-40, -20, 20, 40] { p.line(Painter.onDial(0.80, a), Painter.onDial(0.92, a), width: 0.030, 0xE8E8E0) }
            p.shape([Float2(-0.07, 0.94), Float2(0.07, 0.94), Float2(0, 0.78)], 0xE8E8E0)
        }
        d.word("左", -0.66, 0.24, size: 0.15)
        d.word("右", 0.66, 0.24, size: 0.15)
        d.word("歸投方位計", 0, -0.42, size: 0.105)
        d.scale([(-1, -50), (1, 50)])
        d.hand(.needle, length: 0.80, width: 0.075, tail: 0.18, hub: 0.12) { sin($0.flightTime * 0.23) * 0.12 }
        return d
    }

    static func clockJapan(radius: Float = 0.0275) -> Dial {
        var d = Dial(radius: radius, .japanese, face: 0x141414, ink: 0xE8E8E0)
        for y: Float in [0.36, -0.36] {
            d.scale([(0, 0), (60, 360)], at: Float2(0, y), radius: 0.21)
            d.paint { p in p.ring(Float2(0, y), 0.22, width: 0.014, 0xE8E8E0) }
            d.ticks(every: 15, length: 0.07, width: 0.020)
            d.hand(.needle, length: 0.18, width: 0.045, tail: 0.05, hub: 0.03, turns: true) { y < 0 ? $0.clock.truncatingRemainder(dividingBy: 60).rounded(.down) : $0.flightTime / 60 }
        }
        d.scale([(0, 0), (12, 360)])
        d.ticks(every: 0.2, length: 0.05, width: 0.014)
        d.ticks(every: 1, length: 0.11, width: 0.036)
        d.names((1...12).map { (Double($0 % 12), "\($0)") }, inset: 0.25, size: 0.155, ink: Ink.lume)
        d.hand(.leaf, length: 0.52, width: 0.15, tail: 0.12, ink: Ink.lume, turns: true) { $0.clock / 3_600 }
        d.hand(.lance, length: 0.82, width: 0.09, tail: 0.15, ink: Ink.lume, turns: true) { $0.clock / 300 }
        return d
    }

    // MARK: Engine

    /// Centimetres of mercury above or below the pressure at sea level. Beyond `rated` only for take-off and in danger.
    static func boostJapan(rated: Double, most: Double) -> Dial {
        var d = large()
        d.scale([(-40, -158), (0, 0), (most, most * 3.8)])
        d.band(rated, most, Ink.red, width: 0.13)
        d.ticks(every: 1, length: 0.06, width: 0.012)
        d.ticks(every: 5, length: 0.11, width: 0.024)
        d.ticks(every: 10, length: 0.16, width: 0.038)
        d.names(stride(from: -40, through: most, by: 10).map { ($0, $0 > 0 ? "+\(Int($0))" : $0 < 0 ? "−\(Int(-$0))" : "0") }, inset: 0.31, size: 0.120)
        d.word("吸入壓力計", 0, 0.24, size: 0.075)
        d.word("糎", 0, -0.30, size: 0.095)
        d.hand(.lance, length: 0.88) { ($0.manifold - 101_325) / 1_333.22 }
        return d
    }

    /// Hundreds of revolutions a minute.
    static func tachometerJapan(_ sweep: Sweep, numbers: [Double], limit: Double) -> Dial {
        var d = large()
        d.scale(sweep)
        d.ticks(every: 0.5, length: 0.06, width: 0.012)
        d.ticks(every: 1, length: 0.10, width: 0.020)
        d.ticks(every: 5, length: 0.16, width: 0.038)
        d.numbers(numbers, inset: 0.30, size: 0.155)
        d.word("回轉計", 0, 0.27, size: 0.090)
        d.word("×100", 0, -0.27, size: 0.090)
        d.redline(limit)
        d.hand(.lance, length: 0.88) { $0.rpm / 100 }
        return d
    }

    /// Any gauge with one hand and a scale of its own.
    static func gaugeJapan(
        _ name: String, unit: String, _ sweep: Sweep, every step: Double, numbers: [Double], factor: Double = 1, digits: Int = 0, good: ClosedRange<Double>? = nil, limit: Double? = nil,
        radius: Float = 0.0255, _ read: @escaping Reading
    ) -> Dial {
        var d = Dial(radius: radius, .japanese, face: 0x141414, ink: 0xE8E8E0)
        let isLarge = radius > 0.03
        d.scale(sweep)
        if let good { d.band(good.lowerBound, good.upperBound, Ink.green, width: 0.06) }
        d.ticks(every: step, length: 0.10, width: 0.020)
        d.ticks(numbers, length: 0.16, width: 0.038)
        d.numbers(numbers, factor: factor, inset: 0.32, size: isLarge ? 0.135 : 0.160, digits: digits)
        d.word(name, 0, isLarge ? -0.28 : -0.30, size: isLarge ? 0.100 : 0.120)
        d.word(unit, 0, isLarge ? -0.52 : -0.56, size: isLarge ? 0.095 : 0.110)
        if let limit { d.redline(limit, length: 0.20) }
        d.hand(.lance, length: 0.86, width: 0.095, hub: 0.10, read)
        return d
    }

    /// One gauge for three tanks. `inUse` tells which part of all the fuel the tank on the selector holds, and how many
    /// litres it takes; a lamp in the dial warns when it is nearly dry.
    static func fuelJapan(most: Double, _ inUse: @escaping (PanelReadings) -> (share: ClosedRange<Double>, litres: Double)) -> Dial {
        var d = large()
        func litres(_ r: PanelReadings) -> Double { inUse(r).litres * r.tank(inUse(r).share) }
        d.scale([(0, -120), (most, 120)])
        d.ticks(every: 10, length: 0.07, width: 0.014)
        d.ticks(every: 50, length: 0.15, width: 0.036)
        d.numbers(every: 50, inset: 0.30, size: 0.125)
        d.word("燃料計", 0, 0.24, size: 0.095)
        d.word("立", 0, -0.26, size: 0.100)
        d.lamp(0, -0.58, size: 0.13, 0xE02A18) { litres($0) < 11 }
        d.hand(.lance, length: 0.88, litres)
        return d
    }

    /// Oil on the left, fuel on the right, both from the bottom up. Kilogrammes on a square centimetre.
    static func pressuresJapan() -> Dial {
        var d = Dial(radius: 0.0275, .japanese, face: 0x141414, ink: 0xE8E8E0)
        d.word("油壓", -0.24, 0.24, size: 0.115)
        d.word("燃壓", 0.24, 0.24, size: 0.115)
        d.word("瓩/糎²", 0, -0.42, size: 0.095)
        d.scale([(0, 205), (10, 340)])
        d.ticks(every: 1, length: 0.10, width: 0.020)
        d.ticks(every: 5, length: 0.17, width: 0.038)
        d.numbers(every: 5, inset: 0.32, size: 0.150)
        d.hand(.lance, length: 0.84, width: 0.095, hub: 0.10) { $0.oilPressure / 98_066 }
        d.scale([(0, 155), (1, 20)])
        d.ticks(every: 0.1, length: 0.10, width: 0.020)
        d.ticks(every: 0.5, length: 0.17, width: 0.038)
        d.numbers(every: 0.5, inset: 0.32, size: 0.140, digits: 1)
        d.hand(.lance, length: 0.84, width: 0.095, hub: 0.10) { $0.oilPressure > 1e5 ? 0.3 : 0 }
        return d
    }
}

/// Temperatures of an engine cooled by air. The simulation has none of its own for piston engines, so they follow its
/// revolutions and the heat of the engine, which rises when it is hit.
extension PanelReadings {
    /// Of the hottest cylinder head, degrees Celsius: 180 at low power, 230 at full.
    var cylinderHeat: Double { coolant * 1.95 }
    /// Of the exhaust, degrees Celsius.
    var exhaustHeat: Double { rpm < 300 ? 20 : 470 + 235 * rpmShare }
}

extension Bezel {
    /// A black flange with four screws.
    static let japanese = Bezel(width: 0.0050, height: 0.0060, finish: Finish(.paint, 0x191A19, gloss: 0.34, wear: 0.38))
}

extension CockpitBuilder {
    /// Lamps of the undercarriage, one column for each leg. Red is up here, as the manuals of the time have it.
    mutating func gearLampsJapan(_ place: Place, hasMiddle: Bool, _ finish: Finish) {
        let front = box(place, 0.066, 0.078, 0.014, corner: 0.006, finish)
        label("脚", front, 0, 0.031, size: 0.0054)
        for (x, name) in [(Float(-0.019), "左"), (0.019, "右")] {
            label(name, front, x, 0.024, size: 0.0040)
            lamp(front, x, 0.011, radius: 0.0052, 0xE02A18) { $0.gear < 0.02 }
            if hasMiddle { lamp(front, x, -0.007, radius: 0.0052, 0xE8A020) { $0.gear >= 0.02 && $0.gear <= 0.98 } }
            lamp(front, x, -0.025, radius: 0.0052, 0x37C84A) { $0.gear > 0.98 }
        }
        for (y, name) in [(Float(0.011), "上"), (-0.025, "下")] { label(name, front, 0, y, size: 0.0044) }
    }

    /// The paper on which the errors of the compass are noted.
    mutating func compassCardJapan(_ place: Place, _ width: Float, _ height: Float) {
        placard(place, 0, 0, width, height) { p in
            p.fill(0xD8CC9E)
            p.text("羅針儀自差表", Float2(0, height * 0.36), size: height * 0.115, 0x22201A)
            p.line(Float2(-width * 0.44, height * 0.24), Float2(width * 0.44, height * 0.24), width: 0.0004, 0x22201A)
            for (i, row) in [["北", "東", "南", "西"], ["+1", "−2", "0", "+2"], ["45", "135", "225", "315"], ["0", "−1", "+1", "+3"]].enumerated() {
                for (k, text) in row.enumerated() { p.text(text, Float2((Float(k) - 1.5) * width * 0.23, height * (0.11 - Float(i) * 0.155)), size: height * 0.105, i % 2 == 0 ? 0x22201A : 0x9A2A1C) }
            }
        }
    }

    /// A bar that turns on a post, with a foot rest and a strap at each end. `z` is the post. Toe brakes hang on the rests.
    mutating func rudderBarJapan(z: Float, toeBrakes: Bool = false) {
        let metal = Finish(.metal, 0xA9ADA8, gloss: 0.45), hub = Float3(0, -0.860, z)
        turned(.flat(0, -0.955, z), [(0.050, 0), (0.050, 0.006), (0.022, 0.012), (0.022, 0.085), (0.0001, 0.085)], sides: 24, .gunMetal)
        moving(.turn(hub, Float3(0, 1, 0)) { $0.pedals * 14 }) { c in
            c.bar([hub + Float3(-0.215, 0, 0), hub + Float3(0.215, 0, 0)], width: 0.036, depth: 0.020, metal)
            for side: Float in [-1, 1] {
                let rest = Place.facing(side * 0.165, -0.800, z + 0.020, tilt: 24)
                c.box(rest, 0.092, 0.150, 0.007, corner: 0.018, round: 0.002, metal)
                for i in -2...2 { c.tube([rest.point(-0.036, Float(i) * 0.026, 0.008), rest.point(0.036, Float(i) * 0.026, 0.008)], radius: 0.0024, sides: 6, .gunMetal) }
                c.strap([rest.point(-0.048, 0.022, 0.004), rest.point(-0.032, 0.036, 0.056), rest.point(0.032, 0.036, 0.056), rest.point(0.048, 0.022, 0.004)], normal: rest.up, width: 0.030, .brownLeather)
                if toeBrakes {
                    c.box(rest.moved(0, 0.094, 0.004).leaned(-16), 0.076, 0.034, 0.008, corner: 0.010, round: 0.002, metal)
                    c.tube([rest.point(0, 0.094, -0.004), rest.point(0, 0.060, -0.040), rest.point(0, -0.060, -0.050)], radius: 0.006, sides: 10, .steel)
                }
            }
        }
    }
}
