import Foundation

/// Instruments of the P-47, F6F and F4U that `CockpitDialsUS` does not have: the Navy's own types, and those of radial
/// engines. Scales were read off photographs of the real dials.
extension Dial {
    /// Even scales of the Pratt & Whitney fighters.
    static let radialManifold: Sweep = [(10, 257), (75, 591)]
    static let radialTachometer: Sweep = [(0, 201), (45, 525)]

    private static func navy(_ inches: Float = 2.75) -> Dial { Dial(inches: inches, .american, ink: Ink.cream) }

    /// The mark on a glass or rim that shows how far one may go. It lies over the scale printed before.
    private mutating func range(_ from: Double, _ to: Double, _ ink: UInt32, every step: Double) {
        band(from, to, ink)
        ticks(every: step, from...to, length: 0.15, width: 0.022)
    }

    // MARK: Flight

    /// Tens of knots. The hand goes round once to 200 and then on along the inner ring.
    static func airspeedNavy() -> Dial {
        var d = navy()
        let outer: Sweep = [(0, 0), (60, 50), (80, 90), (100, 132), (120, 180), (140, 225), (160, 275), (180, 320), (200, 360)]
        let whole = outer + [(250, 435), (300, 507), (350, 575), (400, 640)]
        d.scale(whole)
        d.ticks(every: 10, 40...190, length: 0.10, width: 0.018)
        d.ticks(every: 20, 40...180, length: 0.16, width: 0.030)
        d.numbers(every: 20, 60...180, factor: 0.1, inset: 0.26, size: 0.17)
        d.ticks([0], length: 0.16, width: 0.030)
        d.scale(whole, radius: 0.55)
        d.paint { $0.ring(.zero, 0.55, width: 0.014, Ink.cream) }
        d.ticks(every: 10, 200...400, length: 0.07, width: 0.014)
        d.ticks(every: 50, 200...400, length: 0.11, width: 0.022)
        d.numbers([200, 250, 300, 350, 400], factor: 0.1, inset: 0.20, size: 0.125)
        d.word("KNOTS", 0, 0.12, size: 0.070)
        d.redline(395, length: 0.13)
        d.scale(whole)
        d.hand(.lance, length: 0.84) { $0.airspeed.knots }
        return d
    }

    /// Two thin lines, set to the course that is wanted, cross the rose; the needle is steered into them or across them.
    /// - Parameter course: where the lines point, degrees
    static func remoteCompassNavy(course: Float) -> Dial {
        var d = navy()
        d.scale([(0, 0), (360, 360)])
        d.paint { $0.ring(.zero, 0.92, width: 0.018, Ink.cream) }
        d.ticks(every: 10, length: 0.09, width: 0.016)
        d.ticks(every: 30, length: 0.14, width: 0.026)
        d.names([(0, "N"), (30, "3"), (60, "6"), (90, "E"), (120, "12"), (150, "15"), (180, "S"), (210, "21"), (240, "24"), (270, "W"), (300, "30"), (330, "33")], inset: 0.25, size: 0.135)
        d.word("DIRECTION", 0, 0.42, size: 0.060)
        let a = course * .pi / 180, ahead = Float2(sin(a), cos(a)), side = Float2(cos(a), -sin(a))
        for x: Float in [-0.115, 0.115] {
            d.cover([ahead * 0.60 + side * (x - 0.012), ahead * 0.60 + side * (x + 0.012), ahead * -0.62 + side * (x + 0.012), ahead * -0.62 + side * (x - 0.012)], Ink.cream)
        }
        d.hand(.lance, length: 0.82, width: 0.075, tail: 0.68, hub: 0, turns: true) { $0.heading * 180 / .pi }
        d.cover(CockpitBuilder.circle(0.085, sides: 18), 0xB8322A)
        return d
    }

    /// The Navy's gyro horizon: black above and below, and all that counts in orange.
    static func gyroHorizonNavy(inches: Float, isMarkedCaged: Bool) -> Dial {
        var d = navy(inches)
        let orange: UInt32 = 0xE0A04A
        d.paint { p in
            for a: Float in [-90, -60, -30, -20, -10, 10, 20, 30, 60, 90] { p.line(Painter.onDial(abs(a) < 30 ? 0.86 : 0.81, a), Painter.onDial(0.93, a), width: abs(a) < 30 ? 0.016 : 0.028, orange) }
            p.shape([Float2(-0.055, 0.95), Float2(0.055, 0.95), Float2(0, 0.80)], orange)
            guard isMarkedCaged else { return }
            p.arc(.zero, 0.86, from: 40, to: 80, width: 0.15, 0x8E1D18)
            for (i, letter) in "CAGED".enumerated() {
                let a = 45 + Float(i) * 7.5
                p.text(String(letter), Painter.onDial(0.86, a), size: 0.10, Ink.cream, turned: a)
            }
        }
        let perDegree = 0.0125
        let bar = Picture(size: Float2(2.2, 3.4)) { p in
            p.fill(0x1C1F21)
            p.rect(0, -1, 2.2, 2, 0x0D0E0F)
            p.rect(0, 0, 2.2, 0.055, orange)
        }
        d.window(0, 0, .disc(0.77), bar) { Shift(y: ($0.pitch * 180 / .pi).clamped(-52, 52) * perDegree, turned: -$0.bank * 180 / .pi) }
        d.scale([(-180, 180), (180, -180)])
        d.hand(.outline([Float2(-0.035, 0.60), Float2(0.035, 0.60), Float2(0.012, 0.76), Float2(-0.012, 0.76)]), ink: orange, hub: 0) { $0.bank * 180 / .pi }
        // The little aircraft on its post, and the plate that hides the works.
        d.cover([Float2(-0.62, -0.50), Float2(-0.36, -0.42), Float2(0.36, -0.42), Float2(0.62, -0.50), Float2(0.46, -0.64), Float2(0.24, -0.735), Float2(0, -0.77), Float2(-0.24, -0.735), Float2(-0.46, -0.64)], 0x232425)
        d.cover([Float2(-0.022, -0.44), Float2(0.022, -0.44), Float2(0.022, -0.10), Float2(-0.022, -0.10)], 0x9A968A)
        d.cover([Float2(-0.52, -0.016), Float2(-0.20, -0.016), Float2(-0.10, -0.12), Float2(0.10, -0.12), Float2(0.20, -0.016), Float2(0.52, -0.016), Float2(0.52, 0.020), Float2(0.17, 0.020),
                 Float2(0.075, -0.075), Float2(-0.075, -0.075), Float2(-0.17, 0.020), Float2(-0.52, 0.020)], orange)
        return d
    }

    /// The magnetic compass: a card on a float, seen from behind through a small window in a round case.
    static func magneticCompassUS() -> Dial {
        var d = navy()
        let perDegree: Float = 0.016, half: Float = 0.52
        d.paint { p in
            p.fill(0x131314)
            p.ring(.zero, 0.84, width: 0.05, 0x1F1F20)
            p.rect(0, 0.02, 2 * half + 0.16, 0.92, 0x050505)
            for a: Float in [45, 135, 225, 315] { p.disc(Painter.onDial(0.86, a), 0.045, 0x3C3D3E) }
        }
        let card = Picture(size: Float2(440 * perDegree, 0.80)) { p in
            p.fill(0x17191A)
            for degrees in stride(from: -220, through: 220, by: 5) {
                let x = -Float(degrees) * perDegree
                p.line(Float2(x, -0.34), Float2(x, degrees % 10 == 0 ? -0.12 : -0.22), width: 0.016, Ink.cream)
                guard degrees % 30 == 0 else { continue }
                p.text(["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][(degrees + 360) % 360 / 30], Float2(x, 0.12), size: 0.24, Ink.cream)
            }
        }
        d.window(0, 0.02, .box(2 * half, 0.78), card) { Shift(x: -remainder($0.heading * 180 / .pi, 360) * Double(perDegree)) }
        d.cover([Float2(-0.014, -0.37), Float2(0.014, -0.37), Float2(0.014, 0.41), Float2(-0.014, 0.41)], Ink.cream)
        return d
    }

    // MARK: Clocks

    /// The clock with a day of 24 hours, a small dial for the time since take-off and one for a stop watch.
    static func clockNavy(hours: Int) -> Dial {
        var d = navy(2.9)
        d.scale([(0, 0), (60, 360)])
        d.ticks(every: 1, length: 0.06, width: 0.016)
        d.ticks(every: 5, length: 0.11, width: 0.030)
        let step = hours / 12
        d.scale([(0, 0), (Double(hours), 360)])
        d.names((1...12).map { hour in (Double(hour * step % hours), "\(hour * step)") }, inset: 0.25, size: 0.15)
        /// One of the small dials, `full` units of time round.
        func inset(_ x: Float, _ y: Float, _ radius: Float, _ full: Double, _ read: @escaping Reading) {
            let at = Float2(x, y)
            d.paint { p in
                p.disc(at, radius, 0x080808)
                p.ring(at, radius, width: 0.014, Ink.cream)
            }
            d.scale([(0, 0), (full, 360)], at: at, radius: radius)
            d.ticks(every: full / 12, length: radius * 0.24, width: 0.016)
            d.hand(.needle, length: radius * 2.6, width: 0.05, tail: 0.04, hub: 0.035, turns: true, read)
        }
        if hours == 24 {
            inset(0, 0.42, 0.27, 12) { $0.flightTime / 3_600 }
            inset(0.45, 0, 0.21, 60) { $0.clock.rounded(.down) }
            inset(0, -0.42, 0.27, 60) { $0.flightTime / 60 }
        } else {
            inset(0, -0.36, 0.28, 60) { $0.flightTime / 60 }
        }
        d.scale([(0, 0), (Double(hours), 360)])
        d.hand(.leaf, length: 0.50, width: 0.14, tail: 0.12, turns: true) { $0.clock / 3_600 }
        d.scale([(0, 0), (60, 360)])
        d.hand(.lance, length: 0.80, width: 0.075, tail: 0.18, turns: true) { $0.clock / 60 }
        return d
    }

    // MARK: Engine

    static func radialManifoldUS(good: ClosedRange<Double>? = nil, redline: Double) -> Dial {
        var d = manifoldUS(radialManifold, good: nil, redline: redline)
        d.numbers([65, 75], inset: 0.27, size: 0.095)
        if let good { d.range(good.lowerBound, good.upperBound, Ink.blue, every: 5) }
        return d
    }

    static func radialTachometerUS(good: ClosedRange<Double>? = nil, redline: Double) -> Dial {
        var d = tachometerUS(radialTachometer, good: nil, redline: redline)
        if let good { d.range(good.lowerBound, good.upperBound, Ink.blue, every: 5) }
        return d
    }

    /// Air-cooled engines have no coolant: the heads run hotter than it would, and the more so the harder they work.
    static func headHeat(_ r: PanelReadings) -> Double { r.coolant * 1.9 - 25 }

    /// A long arc over the top; the hand is hinged below the middle.
    static func cylinderHeadUS(_ sweep: Sweep, redline: Double = 260) -> Dial {
        var d = navy()
        d.scale(sweep, at: Float2(0, -0.24), radius: 1.04)
        d.ticks(every: 10, length: 0.07, width: 0.014)
        d.ticks(every: 50, length: 0.13, width: 0.026)
        d.paint { $0.arc(Float2(0, -0.24), 1.03, from: Float(sweep[0].1), to: Float(sweep[sweep.count - 1].1), width: 0.016, Ink.cream) }
        d.numbers(every: 100, inset: 0.27, size: 0.15)
        d.word("CYL. TEMP.", 0, 0.12, size: 0.075)
        d.word("°C", 0, -0.02, size: 0.10)
        d.redline(redline, length: 0.16)
        d.paint { p in
            p.shape([Float2(-0.92, -0.34)] + (0...20).map { Painter.onDial(0.98, 110 + Float($0) * 7) }.reversed() + [Float2(0.92, -0.34)], 0x151516)
            p.line(Float2(-0.92, -0.34), Float2(0.92, -0.34), width: 0.014, 0x343536)
        }
        d.hand(.needle, length: 0.80, width: 0.085, tail: 0, hub: 0.10, headHeat)
        return d
    }

    /// Thousands of revolutions of the turbo-supercharger, which works harder the thinner the air is.
    static func turboSpeed(_ r: PanelReadings) -> Double {
        let load = ((r.manifold.inHg - 12) / 40).clamped(0, 1.2)
        return r.rpm < 400 ? 0 : 1.5 + load * (4 + (r.altitude / 9_500).clamped(0, 1.05) * 10.5) + (r.onFire ? 17 : 0)
    }

    static func turboUS() -> Dial {
        var d = navy()
        d.scale([(0, 232), (5, 270), (10, 307), (15, 352), (20, 382), (25, 420), (30, 450), (35, 495)])
        d.ticks(every: 1, length: 0.08, width: 0.016)
        d.ticks(every: 5, length: 0.15, width: 0.030)
        d.numbers(every: 5, inset: 0.29, size: 0.15)
        d.word("TURBO", 0, -0.36, size: 0.10)
        d.word("R.P.M.", 0, -0.52, size: 0.085)
        d.word("THOUSANDS", 0, 0.24, size: 0.058)
        d.redline(22)
        d.hand(.lance, length: 0.84, turboSpeed)
        return d
    }

    /// Two float gauges in one case: the smaller tank on the left, the main one on the right, both filling upward.
    static func fuelTwoTanksUS(auxiliary: Int, main: Int) -> Dial {
        var d = navy()
        let share = Double(main) / Double(main + auxiliary)
        d.paint { p in
            p.rect(0, 0, 1.24, 1.50, 0x080809)
            p.rect(-0.80, 0, 0.36, 2, 0x19191A)
            p.rect(0.80, 0, 0.36, 2, 0x19191A)
            p.text("FUEL", Float2(0, 0.76), size: 0.12, Ink.cream)
            p.text("U.S. GAL.", Float2(0, -0.80), size: 0.075, Ink.cream)
            for (x, name) in [(Float(-0.80), "AUX"), (0.80, "MAIN")] {
                for (i, letter) in name.enumerated() { p.text(String(letter), Float2(x, (Float(name.count - 1) / 2 - Float(i)) * 0.18), size: 0.11, Ink.cream) }
            }
        }
        for (side, full, marks, tank) in [(-1.0, Double(auxiliary), [0.0, 25, 50, 75, 100], share...1), (1, Double(main), [0.0, 50, 100, 150, 200, 270], 0...share)] {
            d.scale([(0, side * 148), (full, side * 32)], at: Float2(Float(side) * 0.06, 0), radius: 0.60)
            d.ticks(marks, length: 0.10, width: 0.026)
            d.numbers(marks, inset: 0.22, size: 0.095)
            d.hand(.needle, length: 0.80, width: 0.07, tail: 0, ink: 0xE2822A, hub: 0.06) { $0.tank(tank) * full }
        }
        return d
    }

    /// Three tanks drawn on the face, each with a hand of its own: left and right in the wing roots, the reserve behind.
    static func fuelThreeTanksUS(wing: Double, reserve: Double) -> Dial {
        var d = navy(2.95)
        let share = reserve / (2 * wing + reserve)
        d.paint { p in
            p.text("FUEL", Float2(0, 0.80), size: 0.11, Ink.cream)
            p.text("U.S. GAL.", Float2(0, -0.86), size: 0.07, Ink.cream)
        }
        for (at, name, full, tank) in [(Float2(-0.42, 0.28), "L", wing, share...1), (Float2(0.42, 0.28), "R", wing, share...1), (Float2(0, -0.42), "RES", reserve, 0...share)] {
            d.paint { p in
                let outline = CockpitBuilder.rectangle(0.76, 0.66, corner: 0.18).map { $0 + at }
                p.shape(outline, Ink.cream)
                p.shape(CockpitBuilder.rectangle(0.73, 0.63, corner: 0.17).map { $0 + at }, Ink.dial)
                p.text(name, at + Float2(0, -0.21), size: 0.085, Ink.cream)
            }
            d.scale([(0, -100), (full, 100)], at: at + Float2(0, -0.04), radius: 0.31)
            d.ticks(every: full / 4, length: 0.07, width: 0.020)
            d.names([(0, "0"), (full / 2, "\(Int(full / 2))"), (full, "\(Int(full))")], inset: 0.13, size: 0.070)
            d.hand(.needle, length: 0.84, width: 0.05, tail: 0.03, hub: 0.04) { $0.tank(tank) * full }
        }
        return d
    }

    // MARK: Wheels, flaps, guns

    /// The aircraft from the front with legs that swing out of the wing, and from the side with flaps that droop.
    static func wheelsAndFlapsNavy() -> Dial {
        var d = navy()
        d.paint { p in
            p.disc(Float2(0, 0.36), 0.15, Ink.cream)
            p.shape([Float2(-0.80, 0.42), Float2(-0.10, 0.33), Float2(0.10, 0.33), Float2(0.80, 0.42), Float2(0.80, 0.46), Float2(0.10, 0.40), Float2(-0.10, 0.40), Float2(-0.80, 0.46)], Ink.cream)
            p.shape([Float2(-0.02, 0.48), Float2(0.02, 0.48), Float2(0.012, 0.70), Float2(-0.012, 0.70)], Ink.cream)
            p.shape([Float2(-0.74, -0.38), Float2(-0.50, -0.29), Float2(0.10, -0.30), Float2(0.62, -0.36), Float2(0.72, -0.18), Float2(0.80, -0.18), Float2(0.78, -0.42), Float2(0.20, -0.52), Float2(-0.50, -0.52), Float2(-0.74, -0.46)], Ink.cream)
            p.shape([Float2(-0.26, -0.29), Float2(-0.16, -0.19), Float2(0.02, -0.21), Float2(0.16, -0.30)], 0x7C98A0)
            p.shape([Float2(-0.40, -0.46), Float2(0.10, -0.44), Float2(0.10, -0.485), Float2(-0.36, -0.51)], 0x141414)
            for (text, y) in [("WHEELS", Float(0.04)), ("FLAPS", -0.74)] { p.text(text, Float2(0, y), size: 0.085, Ink.cream) }
            p.line(Float2(-0.86, -0.08), Float2(0.86, -0.08), width: 0.012, Ink.cream)
        }
        let leg: [Float2] = [Float2(-0.022, 0), Float2(0.022, 0), Float2(0.022, 0.16), Float2(0.055, 0.17), Float2(0.055, 0.30), Float2(-0.055, 0.30), Float2(-0.055, 0.17), Float2(-0.022, 0.16)]
        for side in [-1.0, 1] {
            d.scale([(0, side * 92), (1, side * 178)], at: Float2(Float(side) * 0.34, 0.36))
            d.hand(.outline(leg), ink: Ink.orange, hub: 0) { $0.gear }
        }
        d.scale([(0, 91), (1, 141)], at: Float2(0.10, -0.462))
        d.hand(.outline([Float2(-0.022, 0), Float2(0.022, 0), Float2(0.008, 0.26), Float2(-0.008, 0.26)]), ink: Ink.orange, hub: 0) { $0.flaps }
        return d
    }

    /// Rounds left for each gun.
    static func roundsUS(guns: Double, full: Double) -> Dial {
        var d = Dial(inches: 2.0, .american, ink: Ink.cream)
        d.scale([(0, -150), (full, 150)])
        d.ticks(every: full / 40, length: 0.08, width: 0.018)
        d.ticks(every: full / 8, length: 0.15, width: 0.032)
        d.numbers(every: full / 4, inset: 0.32, size: 0.14)
        d.word("ROUNDS", 0, 0.26, size: 0.09)
        d.word("EACH GUN", 0, -0.40, size: 0.075)
        d.redline(0)
        d.hand(.lance, length: 0.82, width: 0.10, hub: 0.10) { Double($0.rounds ?? 0) / guns }
        return d
    }
}
