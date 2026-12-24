import Foundation

/// Instruments of the Soviet fighters of 1947 to 1960 that CockpitDialsRussian.swift does not have. Captions can be passed
/// in, because the J-6 had Chinese ones.
extension Dial {
    private static let paint: UInt32 = 0xE8E2CC       // white that has yellowed

    private static func soviet(_ radius: Float) -> Dial { Dial(radius: radius, .russian, face: 0x101112, ink: paint) }

    // MARK: Flight

    /// Kilometres an hour, printed in tens or hundreds. The broad hand shows indicated, the thin one true airspeed.
    static func airspeedSoviet(
        _ sweep: Sweep, numbers: [Double], factor: Double = 0.1, ticks: (fine: Double, coarse: Double), showsTrue: Bool = true, redline: Double? = nil,
        name: String = "СКОРОСТЬ", unit: String = "КМ/ЧАС", radius: Float = 0.0365
    ) -> Dial {
        var d = soviet(radius)
        d.scale(sweep)
        d.ticks(every: ticks.fine, length: 0.08, width: 0.014)
        d.ticks(every: ticks.coarse, length: 0.14, width: 0.026)
        d.numbers(numbers, factor: factor, inset: 0.28, size: 0.14)
        d.word(name, 0, 0.27, size: 0.072)
        d.word(unit, 0, -0.30, size: 0.072)
        if let redline { d.redline(redline) }
        if showsTrue { d.hand(.needle, length: 0.80, width: 0.045, tail: 0.18) { $0.trueAirspeed.kmh } }
        d.hand(.arrow, length: 0.86, width: 0.13, tail: 0.24, ink: Ink.lume) { $0.airspeed.kmh }
        return d
    }

    /// The KUS-1200 of the MiG-15 and MiG-17.
    static func airspeedKUS1200() -> Dial {
        airspeedSoviet([(0, 0), (100, 4), (200, 30), (300, 60), (400, 90), (500, 135), (600, 180), (700, 210), (800, 240), (900, 270), (1_000, 306), (1_100, 330), (1_200, 350)],
                       numbers: [200, 300, 400, 500, 600, 700, 800, 900, 1_000, 1_200], ticks: (20, 100))
    }

    /// The long hand goes round once in 1,000 m, the short one once in `turn` kilometres. Up to 10 km both share the outer
    /// figures; `beyond` prints on an inner ring what the short hand shows on its second round.
    static func altimeterSoviet(turn: Double = 10, beyond: Int? = nil, name: String = "ВЫСОТА", unit: String = "КМ", radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.scale([(0, 0), (1_000, 360)])
        d.ticks(every: 10, length: 0.06, width: 0.011)
        d.ticks(every: 50, length: 0.09, width: 0.016)
        d.ticks(every: 100, length: 0.13, width: 0.028)
        d.numbers(every: 100, factor: 0.01, inset: 0.25, size: 0.16)
        d.word(name, 0, 0.17, size: 0.062)
        d.word(unit, 0, -0.17, size: 0.075)
        d.paint { p in
            p.rect(0, -0.38, 0.32, 0.14, paint)
            p.text("760", Float2(0, -0.38), size: 0.09, 0x101010)
        }
        d.scale([(0, 0), (turn, 360)], radius: 0.54)
        if let beyond { d.names((10...beyond).filter { $0 != 15 }.map { (Double($0 - 10), "\($0)") }, inset: 0.05, size: 0.085, ink: Ink.yellow) }
        if turn > 10 {
            d.ticks(every: 1, length: 0.05, width: 0.014, ink: Ink.yellow)
            d.numbers(every: 2, inset: 0.13, size: 0.078, ink: Ink.yellow)
        }
        d.hand(.leaf, length: 0.92, width: 0.16, tail: 0.18, ink: turn > 10 ? Ink.yellow : nil, turns: true) { $0.altitude / 1_000 }
        d.scale([(0, 0), (1_000, 360)])
        d.hand(.lance, length: 0.88, width: 0.08, turns: true) { $0.altitude }
        return d
    }

    /// Height over the ground by radio, 0 to 120 m; with `isDouble` the same scale also serves for ten times as much, and
    /// a lamp tells when.
    static func radioAltimeterSoviet(
        _ sweep: Sweep = [(0, -120), (30, -30), (60, 30), (90, 90), (120, 135)], isDouble: Bool = true, name: String = "РВ", unit: String = "МЕТРЫ", tenfold: String = "×10", radius: Float = 0.0365
    ) -> Dial {
        var d = soviet(radius)
        d.scale(sweep)
        d.ticks(every: 5, length: 0.09, width: 0.016)
        d.ticks(every: 10, length: 0.13, width: 0.024)
        d.numbers([0, 10, 20, 30, 40, 50, 60, 80, 100, 120], inset: 0.27, size: 0.115)
        d.word(name, 0, 0.27, size: 0.12)
        d.word(unit, 0, -0.28, size: 0.075)
        if isDouble {
            d.word(tenfold, 0.13, -0.56, size: 0.11, ink: Ink.yellow)
            d.lamp(-0.10, -0.56, size: 0.075, 0xE8A020) { $0.height > 120 }
        }
        d.hand(.arrow, length: 0.86, width: 0.12) { isDouble && $0.height > 120 ? $0.height / 10 : $0.height }
        return d
    }

    /// The horizon stays level behind a little aircraft on the glass; in the same case the turn needle and the ball.
    static func horizonAGK(radius: Float = 0.055, name: String = "АГК-47Б", sky: UInt32 = 0x3C464B, bar: UInt32 = 0xF4F0E0) -> Dial {
        var d = soviet(radius)
        d.paint { p in
            for a: Float in [-90, -60, -45, -30, -15, 0, 15, 30, 45, 60, 90] {
                p.line(Painter.onDial(0.80, a), Painter.onDial(Int(a) % 30 == 0 ? 0.94 : 0.89, a), width: Int(a) % 30 == 0 ? 0.030 : 0.018, paint)
            }
            p.text(name, Float2(-0.64, 0.68), size: 0.042, paint, turned: -43)
        }
        let perDegree = 0.0125
        let picture = Picture(size: Float2(2.2, 3.4)) { p in
            p.fill(sky)
            p.rect(0, -1, 2.2, 2, 0x0C0D0E)
            for pitch in [-30, -20, -10, 10, 20, 30] {
                let y = Float(Double(pitch) * perDegree), wide: Float = pitch % 20 == 0 ? 0.42 : 0.24
                p.rect(0, y, wide, 0.012, paint)
                if pitch % 20 == 0 { for side: Float in [-1, 1] { p.text("\(abs(pitch))", Float2(side * 0.28, y), size: 0.065, paint) } }
            }
            p.rect(0, 0, 2.2, 0.045, bar)
        }
        d.window(0, 0.06, .disc(0.72), picture) { Shift(y: ($0.pitch * 180 / .pi).clamped(-48, 48) * perDegree, turned: -$0.bank * 180 / .pi) }
        d.scale([(-180, 180), (180, -180)], at: Float2(0, 0.06))
        d.hand(.outline([Float2(-0.05, 0.58), Float2(0.05, 0.58), Float2(0, 0.71)]), ink: Ink.orange, hub: 0) { $0.bank * 180 / .pi }
        d.cover([Float2(-0.42, -0.02), Float2(-0.12, -0.02), Float2(-0.06, -0.07), Float2(0.06, -0.07), Float2(0.12, -0.02), Float2(0.42, -0.02), Float2(0.42, 0.025), Float2(0.10, 0.025), Float2(0.04, -0.03), Float2(-0.04, -0.03), Float2(-0.10, 0.025), Float2(-0.42, 0.025)],
                Ink.orange, at: Float2(0, 0.06))
        // A mask over the lower part with the turn needle, and the ball at the foot.
        d.cover([Float2(-0.70, -0.42), Float2(0.70, -0.42), Float2(0.60, -0.93), Float2(-0.60, -0.93)], 0x141516)
        for x: Float in [-0.20, 0, 0.20] { d.cover([Float2(x - 0.028, -0.50), Float2(x + 0.028, -0.50), Float2(x + 0.028, -0.44), Float2(x - 0.028, -0.44)], paint) }
        d.scale([(-6, -40), (6, 40)], at: Float2(0, -0.80), radius: 0.36)
        d.hand(.bar, length: 0.70, width: 0.055, tail: 0, hub: 0.05) { $0.turnRate * 180 / .pi }
        d.cover([Float2(-0.36, -0.87), Float2(0.36, -0.87), Float2(0.36, -0.73), Float2(-0.36, -0.73)], 0xC9CFB4)
        for x: Float in [-0.09, 0.09] { d.cover([Float2(x - 0.010, -0.87), Float2(x + 0.010, -0.87), Float2(x + 0.010, -0.73), Float2(x - 0.010, -0.73)], 0x0A0A0A) }
        d.bead(0, -0.80, radius: 1.5, size: 0.062) { ($0.slip * 90).clamped(-10, 10) }
        d.cover([Float2(0.60, -0.62), Float2(0.70, -0.56), Float2(0.63, -0.42), Float2(0.53, -0.48)], Ink.red)
        return d
    }

    /// A German horizon with turn needle, as captured stocks went into the Yak: a white cross that banks and climbs behind the
    /// fixed wings.
    static func horizonKEAG(radius: Float = 0.0480) -> Dial {
        var d = soviet(radius)
        d.paint { p in
            for a: Float in [-90, -60, -30, 0, 30, 60, 90] { p.line(Painter.onDial(0.82, a), Painter.onDial(0.94, a), width: a == 0 ? 0.040 : 0.026, paint) }
        }
        let perDegree = 0.0115
        let cross = Picture(size: Float2(2.2, 2.6)) { p in
            p.fill(0x16181A)
            p.rect(0, -0.65, 2.2, 1.30, 0x0A0A0B)
            p.rect(0, 0, 1.30, 0.055, paint)
            p.rect(0, 0.17, 0.045, 0.34, paint)
        }
        d.window(0, 0.10, .disc(0.76), cross) { Shift(y: ($0.pitch * 180 / .pi).clamped(-45, 45) * perDegree, turned: -$0.bank * 180 / .pi) }
        for side: Float in [-1, 1] { d.cover([Float2(side * 0.20, 0.075), Float2(side * 0.56, 0.075), Float2(side * 0.56, 0.125), Float2(side * 0.20, 0.125)], paint) }
        d.cover((0..<16).map { Painter.onDial(0.045, -Float($0) * 22.5) }, paint, at: Float2(0, 0.10))
        // Over the foot of the dial the turn needle and the ball.
        d.cover([Float2(-0.66, -0.44), Float2(0.66, -0.44), Float2(0.55, -0.80), Float2(0.25, -0.95), Float2(-0.25, -0.95), Float2(-0.55, -0.80)], 0x141516)
        for x: Float in [-0.20, 0, 0.20] { d.cover([Float2(x - 0.028, -0.52), Float2(x + 0.028, -0.52), Float2(x + 0.028, -0.46), Float2(x - 0.028, -0.46)], paint) }
        d.scale([(-6, -40), (6, 40)], at: Float2(0, -0.82), radius: 0.36)
        d.hand(.bar, length: 0.70, width: 0.055, tail: 0, hub: 0.05) { $0.turnRate * 180 / .pi }
        d.cover([Float2(-0.32, -0.89), Float2(0.32, -0.89), Float2(0.32, -0.76), Float2(-0.32, -0.76)], 0xC9CFB4)
        d.bead(0, -0.825, radius: 1.5, size: 0.060) { ($0.slip * 90).clamped(-9, 9) }
        return d
    }

    static func machSoviet(_ sweep: Sweep, numbers: [Double], redline: Double? = nil, radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.scale(sweep)
        d.ticks(every: 0.01, length: 0.07, width: 0.013)
        d.ticks(every: 0.1, length: 0.15, width: 0.030)
        d.numbers(numbers, inset: 0.30, size: 0.13, digits: 1)
        d.word("М", 0, 0.26, size: 0.16)
        if let redline { d.redline(redline) }
        d.hand(.lance, length: 0.86, width: 0.09) { $0.mach }
        return d
    }

    /// Nothing at nine o'clock, climb over the top and descent below, both ending at three.
    static func climbSoviet(_ limit: Double, every step: Double, fine: Double, name: String = "М/СЕК", up: String = "ПОДЪЕМ", down: String = "СПУСК", radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.scale([(-limit, -270), (limit, 90)])
        d.ticks(every: fine, length: 0.08, width: 0.016)
        d.ticks(every: step, length: 0.14, width: 0.028)
        d.names(stride(from: -limit + step, through: limit, by: step).map { ($0, "\(Int(abs($0)))") }, inset: 0.28, size: 0.13)
        d.word(up, -0.08, 0.26, size: 0.060)
        d.word(name, 0.10, 0.13, size: 0.070)
        d.word(down, -0.08, -0.26, size: 0.060)
        d.hand(.lance, length: 0.86, width: 0.085, ink: Ink.lume) { $0.climb }
        return d
    }

    /// The needle and the ball alone.
    static func turnSlipSoviet(name: String = "ЭУП", left: String = "Л", right: String = "П", radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.scale([(-6, -38), (6, 38)], at: Float2(0, -0.22), radius: 1.06)
        d.paint { p in
            for x: Float in [-0.42, 0, 0.42] { p.rect(x, 0.74 - x * x * 0.4, 0.10, 0.17, paint) }
            p.text(left, Float2(-0.72, 0.36), size: 0.13, paint)
            p.text(right, Float2(0.72, 0.36), size: 0.13, paint)
            p.text(name, Float2(0, 0.08), size: 0.085, paint)
        }
        d.slipTube(y: -0.52, face: 0xC9CFB4)
        d.hand(.bar, length: 0.80, width: 0.10, tail: 0.06, ink: Ink.lume, hub: 0.07) { $0.turnRate * 180 / .pi }
        return d
    }

    /// An aircraft seen from above that turns over a fixed rose.
    static func roseCompassSoviet(name: String = "ДГМК", radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.rose()
        d.word(name, 0, -0.40, size: 0.060)
        let half: [Float2] = [Float2(0.03, 0.40), Float2(0.045, 0.16), Float2(0.40, -0.02), Float2(0.40, -0.11), Float2(0.04, -0.06), Float2(0.035, -0.30), Float2(0.15, -0.38), Float2(0.15, -0.44), Float2(0, -0.41)]
        d.hand(.outline([Float2(0, 0.62)] + half + half.dropLast().reversed().map { Float2(-$0.x, $0.y) }), ink: Ink.lume, hub: 0.045, turns: true) { $0.heading * 180 / .pi }
        return d
    }

    /// Where the needle of the radio compass finds its beacon. The simulation has none, so it stands far to the north-west.
    private static let beacon = 320.0

    static func radioCompassSoviet(name: String = "АРК-5", radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.rose()
        d.word(name, 0, 0.30, size: 0.080)
        d.word("КУР", 0, -0.32, size: 0.080)
        d.hand(.lance, length: 0.80, width: 0.10, tail: 0.46, ink: Ink.yellow, turns: true) { beacon - $0.heading * 180 / .pi }
        return d
    }

    /// Fixed figures all round in tens of degrees.
    private mutating func rose() {
        scale([(0, 0), (360, 360)])
        ticks(every: 5, length: 0.07, width: 0.013)
        ticks(every: 10, length: 0.11, width: 0.018)
        ticks(every: 30, length: 0.15, width: 0.028)
        numbers(every: 30, factor: 0.1, inset: 0.26, size: 0.13)
    }

    /// Only whether the beacon lies to the left or to the right.
    static func beaconSoviet(aircraft: UInt32 = 0xC23A28, face: UInt32 = 0x101112, radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.face = face
        d.scale([(-60, -60), (60, 60)], at: Float2(0, -0.42), radius: 1.18)
        d.ticks(every: 10, length: 0.10, width: 0.020)
        d.ticks([-60, -30, 0, 30, 60], length: 0.17, width: 0.034)
        d.paint { p in
            for side: Float in [-1, 1] {
                let at = Float2(side * 0.40, -0.20)
                p.shape([Float2(0, 0.17), Float2(0.03, 0.05), Float2(0.17, 0), Float2(0.17, -0.05), Float2(0.03, -0.03), Float2(0.07, -0.13), Float2(-0.07, -0.13), Float2(-0.03, -0.03), Float2(-0.17, -0.05), Float2(-0.17, 0), Float2(-0.03, 0.05)].map { at + $0 }, aircraft)
            }
            p.line(Float2(0, -0.62), Float2(0, -0.40), width: 0.03, paint)
            p.arc(Float2(0, -0.40), 0.10, from: -60, to: 60, width: 0.02, paint)
            p.arc(Float2(0, -0.40), 0.17, from: -60, to: 60, width: 0.02, paint)
            p.text("ЛЕВО", Float2(-0.52, 0.10), size: 0.075, paint)
            p.text("ПРАВО", Float2(0.52, 0.10), size: 0.075, paint)
        }
        d.hand(.needle, length: 0.80, width: 0.08, tail: 0.10, hub: 0.09) { remainder(beacon - $0.heading * 180 / .pi, 360) }
        return d
    }

    /// A directional gyro: the drum shows through a window, its figures growing toward the left.
    static func gyroDrumSoviet(name: String = "ГПК", letters: [String] = ["N", "E", "S", "W"], radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        let perDegree: Float = 0.0175, wide: Float = 1.30
        d.word(name, 0, -0.34, size: 0.09)
        d.paint { p in
            p.rect(0, 0.14, wide + 0.10, 0.62, 0x050505)
            p.disc(Float2(0, -0.68), 0.17, 0x050505)
        }
        let card = Picture(size: Float2(420 * perDegree, 0.52)) { p in
            p.fill(0x17181A)
            for degrees in stride(from: -210, through: 210, by: 5) {
                let x = -Float(degrees) * perDegree
                p.line(Float2(x, -0.24), Float2(x, degrees % 10 == 0 ? -0.09 : -0.15), width: 0.014, paint)
                guard degrees % 30 == 0 else { continue }
                let mark = (degrees + 360) % 360 / 30
                p.text(mark % 3 == 0 ? letters[mark / 3] : "\(mark * 3)", Float2(x, 0.08), size: 0.19, paint)
            }
        }
        d.window(0, 0.14, .box(wide, 0.52), card) { Shift(x: -remainder($0.heading * 180 / .pi, 360) * Double(perDegree)) }
        d.cover([Float2(-0.012, -0.14), Float2(0.012, -0.14), Float2(0.012, 0.42), Float2(-0.012, 0.42)], Ink.orange)
        d.cover((0..<20).map { Painter.onDial(0.13, -Float($0) * 18) }, 0x2A2A2C, at: Float2(0, -0.68))
        return d
    }

    // MARK: Engine

    /// Thousands of revolutions on one turn and a half: ten at the top. A second hand for a second engine.
    static func tachometerSoviet(engines: Int = 1, hasArcs: Bool = true, unit: String = "ОБ/МИН × 1000", radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.scale([(0, 0), (15_000, 540)])
        if hasArcs {
            d.band(5_000, 11_200, Ink.blue, width: 0.05)
            d.band(11_200, 11_600, Ink.yellow, width: 0.05)
            d.band(11_600, 12_200, Ink.red, width: 0.05)
        }
        d.ticks(every: 200, 0...10_000, length: 0.08, width: 0.013)
        d.ticks(every: 1_000, 0...10_000, length: 0.14, width: 0.026)
        d.numbers([6_000, 7_000, 8_000, 9_000, 10_000, 11_000, 12_000, 13_000, 14_000, 15_000], factor: 0.001, inset: 0.26, size: 0.145)
        d.numbers([1_000, 2_000, 3_000, 4_000, 5_000], factor: 0.001, inset: 0.43, size: 0.085)
        d.word(unit, 0, 0.26, size: 0.060)
        if engines > 1 {
            d.word("1  2", 0, -0.28, size: 0.10)
            d.hand(.lance, length: 0.80, width: 0.075, ink: Ink.yellow, turns: true) { $0.rpm > 100 ? $0.rpm - 90 : 0 }
        }
        d.hand(.lance, length: 0.86, width: 0.085, ink: Ink.lume, turns: true) { $0.rpm }
        return d
    }

    /// The tachometer of piston engines: the short hand counts thousands, the long one hundreds.
    static func tachometerTwoHands(redline: Double? = nil, radius: Float = 0.0265) -> Dial {
        var d = soviet(radius)
        d.scale([(0, 0), (1_000, 360)])
        d.ticks(every: 20, length: 0.08, width: 0.018)
        d.ticks(every: 100, length: 0.15, width: 0.034)
        d.numbers(every: 100, factor: 0.01, inset: 0.30, size: 0.18)
        d.word("ОБ/МИН", 0, 0.24, size: 0.085)
        d.scale([(0, 0), (10_000, 360)])
        if let redline { d.redline(redline, length: 0.10) }
        d.hand(.leaf, length: 0.52, width: 0.19, tail: 0.12, ink: Ink.yellow, turns: true) { $0.rpm }
        d.scale([(0, 0), (1_000, 360)])
        d.hand(.lance, length: 0.84, width: 0.09, turns: true) { $0.rpm }
        return d
    }

    /// Exhaust temperature. Blue is allowed for good, yellow for minutes.
    static func exhaustSoviet(_ sweep: Sweep, numbers: [Double], arcs: (Double, Double)? = nil, name: String = "ТГЗ", unit: String = "°C × 100", radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.scale(sweep)
        if let arcs {
            d.band(sweep[0].0, arcs.0, Ink.blue, width: 0.06)
            d.band(arcs.0, arcs.1, Ink.yellow, width: 0.06)
            d.band(arcs.1, sweep[sweep.count - 1].0, Ink.red, width: 0.06)
        }
        d.ticks(every: 20, 400...sweep[sweep.count - 1].0, length: 0.08, width: 0.015)
        d.ticks(every: 100, length: 0.15, width: 0.030)
        d.numbers(numbers, factor: 0.01, inset: 0.30, size: 0.16)
        d.word(name, 0, 0.22, size: 0.085)
        d.word(unit, 0, -0.30, size: 0.090)
        d.hand(.lance, length: 0.86, width: 0.09, hub: 0.08) { $0.exhaust }
        return d
    }

    /// The same for two engines: a small dial for each in one case.
    static func exhaustTwinSoviet(unit: String = "°C × 100", radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        for (i, y) in [Float(0.42), -0.46].enumerated() {
            d.paint { p in p.ring(Float2(0, y), 0.47, width: 0.012, paint) }
            d.scale([(0, -110), (300, -80), (900, 110)], at: Float2(0, y), radius: 0.45)
            d.ticks(every: 50, 300...900, length: 0.05, width: 0.012)
            d.ticks(every: 100, 300...900, length: 0.09, width: 0.022)
            d.numbers([300, 500, 700, 900], factor: 0.01, inset: 0.17, size: 0.095)
            d.redline(730, length: 0.11)
            d.word("\(i + 1)", 0, y - 0.24, size: 0.11)
            d.hand(.lance, length: 0.42, width: 0.06, tail: 0.10, hub: 0.05) { $0.exhaust - (i == 0 ? 0 : 12) }
        }
        d.word(unit, 0.60, -0.02, size: 0.055)
        return d
    }

    /// One of the three small scales of the engine unit EMI-3.
    struct Fan {
        var name: String
        var scale: (low: Double, high: Double)
        var every: Double
        var numbers: [Double]
        var good: ClosedRange<Double>
        var read: Reading

        static let fuelOfJet = Fan(name: "ТОПЛИВО", scale: (0, 100), every: 10, numbers: [0, 50, 100], good: 10...70) { $0.rpm > 1_000 ? 12 + 56 * $0.rpmShare * $0.rpmShare : 0 }
        static let oil = Fan(name: "МАСЛО", scale: (0, 10), every: 1, numbers: [0, 5, 10], good: 1.8...3.5) { $0.oilPressure.ata * 0.55 }
        static let heat = Fan(name: "°C", scale: (-50, 150), every: 25, numbers: [-50, 50, 150], good: -40...90) { $0.oilHeat }
        static let heatOfPiston = Fan(name: "МАСЛО °C", scale: (0, 125), every: 25, numbers: [0, 50, 100], good: 55...85) { $0.oilHeat }
        static let oilOfPiston = Fan(name: "МАСЛО", scale: (0, 15), every: 3, numbers: [0, 6, 15], good: 6...8) { $0.oilPressure.ata * 1.35 }
        static let fuelOfPiston = Fan(name: "БЕНЗИН", scale: (0, 1), every: 0.2, numbers: [0, 1], good: 0.3...0.5) { $0.oilPressure > 1e5 ? 0.41 : 0 }

        func named(_ name: String) -> Fan {
            var other = self
            other.name = name
            return other
        }
    }

    static func engineUnitSoviet(top: Fan, left: Fan, right: Fan, radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        for (fan, at, reach, half) in [(top, Float2(0, 0.06), Float(0.84), 112.0), (left, Float2(-0.37, -0.66), 0.40, 78), (right, Float2(0.37, -0.66), 0.40, 78)] {
            let isLarge = reach > 0.5, small: Float = isLarge ? 1 : 0.68
            d.scale([(fan.scale.low, -half), (fan.scale.high, half)], at: at, radius: reach)
            d.band(fan.good.lowerBound, fan.good.upperBound, Ink.green, width: 0.05)
            d.ticks(every: fan.every, length: 0.10 * small, width: 0.020)
            d.ticks(fan.numbers, length: 0.15 * small, width: 0.030)
            d.numbers(fan.numbers, inset: isLarge ? 0.26 : 0.145, size: isLarge ? 0.115 : 0.080)
            d.word(fan.name, at.x, at.y + (isLarge ? 0.26 : -0.13), size: isLarge ? 0.075 : 0.060)
            d.hand(.needle, length: isLarge ? 0.72 : 0.90, width: isLarge ? 0.08 : 0.065, tail: 0.05, hub: isLarge ? 0.08 : 0.06, fan.read)
        }
        return d
    }

    /// Manifold pressure in centimetres of mercury.
    static func boostSoviet(redline: Double, radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.scale([(30, -128), (40, -105), (80, 0), (120, 118), (160, 216)])
        d.ticks(every: 2, length: 0.08, width: 0.013)
        d.ticks(every: 10, length: 0.14, width: 0.026)
        d.numbers([40, 60, 80, 100, 120, 140, 160], inset: 0.28, size: 0.13)
        d.word("НАДДУВ", 0, 0.26, size: 0.075)
        d.word("ММ РТ.СТ. × 10", 0, -0.28, size: 0.058)
        d.redline(redline)
        d.hand(.lance, length: 0.86, width: 0.09) { $0.manifold.mmHg / 10 }
        return d
    }

    /// Any gauge whose scale is only the upper half of the dial.
    static func halfSoviet(
        _ name: String, unit: String, _ low: Double, _ high: Double, every step: Double, numbers: [Double], good: ClosedRange<Double>? = nil, redline: Double? = nil, center: UInt32 = 0x1B1B1C,
        radius: Float = 0.0265, _ read: @escaping Reading
    ) -> Dial {
        var d = soviet(radius)
        d.scale([(low, -72), (high, 72)], at: Float2(0, -0.30), radius: 1.08)
        if let good { d.band(good.lowerBound, good.upperBound, Ink.green, width: 0.08) }
        d.ticks(every: step, length: 0.12, width: 0.022)
        d.ticks(numbers, length: 0.19, width: 0.036)
        d.numbers(numbers, inset: 0.35, size: 0.15)
        d.word(name, 0, -0.62, size: 0.12)
        d.word(unit, 0, -0.80, size: 0.10)
        if let redline { d.redline(redline, length: 0.22) }
        d.hand(.lance, length: 0.80, width: 0.10, tail: 0.10, hub: 0, read)
        d.cover((0..<24).map { Painter.onDial(0.15, -Float($0) * 15) }, center, at: Float2(0, -0.30))
        return d
    }

    /// Any large gauge with an even scale.
    static func gaugeSoviet(_ name: String, unit: String, _ sweep: Sweep, ticks: (fine: Double, coarse: Double), numbers: [Double], digits: Int = 0, redline: Double? = nil, radius: Float = 0.0365, _ read: @escaping Reading) -> Dial {
        var d = soviet(radius)
        d.scale(sweep)
        d.ticks(every: ticks.fine, length: 0.09, width: 0.018)
        d.ticks(every: ticks.coarse, length: 0.15, width: 0.030)
        d.numbers(numbers, inset: 0.29, size: 0.125, digits: digits)
        d.word(name, 0, 0.27, size: 0.078)
        d.word(unit, 0, -0.32, size: 0.078)
        if let redline { d.redline(redline, length: 0.20) }
        d.hand(.lance, length: 0.86, width: 0.09, hub: 0.075, read)
        return d
    }

    // MARK: Cabin

    /// How high the air in the cabin feels, km, and in its lower part how much the cabin holds above the air outside.
    static func cabinSoviet(limit: Double = 8, name: String = "КАБИНА", unit: String = "КМ", colours: (UInt32, UInt32)? = nil, radius: Float = 0.0365) -> Dial {
        var d = soviet(radius)
        d.scale([(0, -115), (limit, 115)], at: Float2(0, 0.08), radius: 0.86)
        if let colours {
            d.band(0, limit * 0.6, colours.0, width: 0.12)
            d.band(limit * 0.6, limit, colours.1, width: 0.12)
        }
        d.ticks(every: limit / 16, length: 0.08, width: 0.016)
        d.ticks(every: limit > 10 ? 3 : 1, length: 0.14, width: 0.028)
        d.numbers(every: limit > 10 ? 3 : 2, inset: 0.27, size: 0.14)
        d.word(name, 0, 0.32, size: 0.070)
        d.word(unit, 0, -0.10, size: 0.080)
        d.hand(.lance, length: 0.80, width: 0.09, hub: 0.07) { cabinHeight($0.altitude) / 1_000 }
        d.scale([(0, -70), (0.4, 70)], at: Float2(0, -0.80), radius: 0.50)
        d.ticks(every: 0.1, length: 0.09, width: 0.022)
        d.numbers([0, 0.2, 0.4], inset: 0.17, size: 0.085, digits: 1)
        d.hand(.needle, length: 0.62, width: 0.07, tail: 0.04, ink: Ink.yellow, hub: 0.07) { ((cabinHeight($0.altitude) - $0.altitude) / -28_000).clamped(0, 0.3) }
        return d
    }

    /// Air is let in from 2,000 m on; above, the cabin climbs about half as fast as the aircraft.
    private static func cabinHeight(_ altitude: Double) -> Double { altitude < 2_000 ? max(altitude, 0) : 2_000 + (altitude - 2_000) * 0.42 }

    /// Two shutters that open as the pilot breathes in.
    static func breathSoviet(name: String = "КИСЛОРОД", shutter: UInt32 = 0xE2DCC4, radius: Float = 0.0265) -> Dial {
        var d = soviet(radius)
        d.paint { p in
            p.disc(.zero, 0.80, 0x1D1E20)
            p.text(name, Float2(0, 0.56), size: 0.11, paint)
        }
        let lid = Picture(size: Float2(1.3, 1.5)) { p in
            p.fill(0x0B0B0C)
            p.rect(0, 0.40, 1.3, 0.70, shutter)
        }
        d.window(0, 0, .box(1.10, 0.62), lid) { Shift(y: sin($0.flightTime * 1.7) > -0.1 ? 0.40 : -0.40) }
        d.cover([Float2(-0.04, -0.33), Float2(0.04, -0.33), Float2(0.04, 0.33), Float2(-0.04, 0.33)], 0x1D1E20)
        return d
    }

    /// The rounds left, on a tape in an upright window that ends in red.
    static func roundsTapeSoviet(_ name: String, full: Int, radius: Float = 0.0160, _ read: @escaping Reading) -> Dial {
        var d = soviet(radius)
        let perRound: Float = 0.050
        d.word(name, 0, -0.76, size: 0.20)
        d.paint { p in p.rect(0, 0.12, 0.78, 1.36, 0x050505) }
        let tape = Picture(size: Float2(0.70, Float(full + 20) * perRound)) { p in
            p.fill(paint)
            p.rect(0, -Float(full + 20) / 2 * perRound, 0.70, 30 * perRound, Ink.red)
            for left in stride(from: 0, through: full, by: 5) {
                let y = (Float(left) - Float(full) / 2) * perRound
                p.line(Float2(-0.35, y), Float2(-0.20, y), width: 0.03, 0x101010)
                if left % 10 == 0 { p.text("\(left)", Float2(0.08, y), size: 0.22, 0x101010) }
            }
        }
        d.window(0, 0.12, .box(0.70, 1.28), tape) { Shift(y: (read($0) - Double(full) / 2) * Double(perRound)) }
        d.cover([Float2(-0.38, 0.10), Float2(-0.24, 0.12), Float2(-0.38, 0.14)], Ink.red)
        return d
    }

    /// The rounds left to one gun or a pair, in figures.
    static func roundsSoviet(_ name: String, radius: Float = 0.020, _ read: @escaping Reading) -> Dial {
        var d = soviet(radius)
        d.word(name, 0, 0.52, size: 0.17)
        d.counter(0, -0.05, digits: 3, cell: Float2(0.36, 0.46), read)
        return d
    }
}
