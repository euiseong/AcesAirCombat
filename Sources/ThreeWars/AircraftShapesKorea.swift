import simd

extension AircraftShapes {
    static let korea: [Description] = [
        ("f86f", Livery(.plain, upper: .bareMetal), f86f),
        ("f80c", Livery(.plain, upper: Paint(0xB4B8BC, gloss: 0.80)), f80c),
        ("f9f2", Livery(.plain, upper: Paint(0x1D2F49, gloss: 0.5)), f9f2),
        ("mig15bis", Livery(.plain, upper: Paint(0xBCC0C3, gloss: 0.82)), mig15bis),
        ("la11", Livery(.twoTone, upper: Paint(0x66737A, gloss: 0.25), under: Paint(0x93B2C6, gloss: 0.25), edge: -0.2), la11),
        ("yak9p", Livery(.twoTone, upper: Paint(0x4C5A41, gloss: 0.22), under: Paint(0x93B2C6, gloss: 0.25), edge: -0.2), yak9p),
    ]

    // Nose intake with a long upper lip, bubble canopy, low 35-degree wing, all-moving tailplane with dihedral.
    static func f86f(_ b: inout AirframeBuilder) {
        b.origin = 5.35
        b.fuselage = b.body([
            Section(0.10, 0.13, -0.53, 0.68, rakeY: -0.36),
            Section(0.6, 0.30, -0.62, 0.90, rakeY: -0.15),
            Section(1.4, 0.45, -0.72, 1.08),
            Section(2.3, 0.56, -0.79, 1.18),
            Section(3.6, 0.66, -0.85, 1.26),
            Section(5.0, 0.78, -0.87, 1.30),
            Section(6.6, 0.78, -0.80, 1.28),
            Section(8.2, 0.72, -0.58, 1.12),
            Section(9.6, 0.62, -0.32, 0.92),
            Section(10.75, 0.50, -0.14, 0.68),
        ], front: .open(depth: 1.0, lip: 0.05), back: .open(depth: 0.5, lip: 0.03),
           bands: [Band(from: 10.35, to: 10.8, paint: .hotMetal)], around: 36)
        b.canopy([
            Section(2.05, 0.50, 0.50, 0.36), Section(2.75, 1.04, 0.35, 0.72, mid: 0.62, square: 2.4),
            Section(3.35, 1.24, 0.35, 0.82, mid: 0.68), Section(4.1, 1.18, 0.40, 0.76, mid: 0.72), Section(5.2, 0.80, 0.55, 0.28),
        ], front: .tip(0.9), arches: [2.80], rails: [AirframeBuilder.Rail(degrees: 34, from: 2.15, to: 2.80)])
        b.crew(s: 3.70, y: 0.70, width: 0.68, helmet: Paint(0xD9D9D4, gloss: 0.4))
        b.topPatch(from: 0.35, to: 2.15, y: 0.4, width: 0.66, Paint(0x4A4833, gloss: 0.1))
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 3.05, 3.50, -0.62, 0.11), WingStation(0.6, 3.52, 3.16, -0.59, 0.11), WingStation(5.655, 7.42, 1.76, -0.33, 0.10),
            ], tip: .round(0.22, bias: 0.62), camber: 0.006)
            b.wing([WingStation(0, 9.05, 1.50, 0.52, 0.09), WingStation(1.945, 10.62, 0.78, 0.86, 0.08)], tip: .round(0.12, bias: 0.6), camber: 0)
            // Three machine guns stacked on each side of the nose.
            for (i, y) in [Float(0.08), -0.10, -0.28].enumerated() {
                b.gun(x: 0.47 + Float(i) * 0.02, y: y, from: 1.9, to: 1.18 - Float(i) * 0.04, radius: 0.035)
            }
            b.gearLeg(top: Float3(1.25, -0.58, 5.55), axle: Float3(1.25, -1.45, 5.70), wheel: 0.34, width: 0.22, fold: .inward)
            b.flap(from: 0.8, to: 3.0)
        }
        b.fin([
            WingStation(0.45, 6.90, 3.70, 0, 0.04), WingStation(0.95, 8.05, 2.55, 0, 0.09), WingStation(2.58, 9.52, 1.42, 0, 0.08),
        ], tip: .round(0.14, bias: 0.6))
        b.gearLeg(top: Float3(0, -0.60, 1.95), axle: Float3(0, -1.52, 1.75), wheel: 0.26, width: 0.17, fold: .aft, strut: 0.045)
        b.wingMark(.usStarBarRed, x: -3.6, size: 0.50, upper: true)
        b.wingMark(.usStarBarRed, x: 3.6, size: 0.50, upper: false)
        b.sideMarks(.usStarBarRed, s: 7.2, y: 0.10, size: 0.42)
    }

    // Straight wing, solid pointed nose, small intakes on the fuselage sides just ahead of the wing.
    static func f80c(_ b: inout AirframeBuilder) {
        b.origin = 4.75
        b.fuselage = b.body([
            Section(0, -0.12, -0.12, 0),
            Section(0.9, 0.20, -0.46, 0.66),
            Section(2.0, 0.44, -0.66, 1.00),
            Section(3.0, 0.58, -0.76, 1.16),
            Section(4.4, 0.70, -0.82, 1.24),
            Section(6.0, 0.70, -0.76, 1.20),
            Section(7.6, 0.58, -0.58, 1.04),
            Section(9.2, 0.42, -0.36, 0.76),
            Section(10.49, 0.30, -0.24, 0.52),
        ], front: .tip(0.62), back: .open(depth: 0.6, lip: 0.03), bands: [Band(from: 10.1, to: 10.6, paint: .hotMetal)], around: 36)
        b.canopy([
            Section(2.45, 0.46, 0.46, 0.34), Section(3.05, 1.00, 0.35, 0.70, mid: 0.60, square: 2.4),
            Section(3.6, 1.16, 0.35, 0.78, mid: 0.66), Section(4.3, 1.08, 0.40, 0.72, mid: 0.68), Section(5.3, 0.72, 0.50, 0.26),
        ], front: .tip(0.9), arches: [3.08], rails: [AirframeBuilder.Rail(degrees: 32, from: 2.55, to: 3.08)])
        b.crew(s: 3.95, y: 0.64, width: 0.66, helmet: Paint(0xD9D9D4, gloss: 0.4))
        b.topPatch(from: 0.25, to: 2.6, y: 0.35, width: 0.60, Paint(0x4A4833, gloss: 0.1))
        b.mirrored { b in
            b.body([
                Section(3.15, 0.02, -0.56, 0.34, square: 2.6, x: 0.70, rakeY: -0.2), Section(3.9, 0.12, -0.62, 0.50, square: 2.6, x: 0.60),
                Section(5.2, 0.16, -0.62, 0.52, square: 2.6, x: 0.52), Section(6.8, 0.06, -0.42, 0.26, square: 2.4, x: 0.36),
            ], front: .open(depth: 0.6, lip: 0.03), around: 24)
            b.mainWing = b.wing([
                WingStation(0, 3.62, 2.98, -0.50, 0.13), WingStation(0.7, 3.74, 2.72, -0.46, 0.13), WingStation(5.905, 4.62, 1.02, -0.12, 0.12),
            ], tip: .round(0.20, bias: 0.5), camber: 0.01)
            b.wing([WingStation(0, 8.05, 1.52, 0.42, 0.09), WingStation(2.38, 8.55, 0.78, 0.42, 0.08)], tip: .round(0.18), camber: 0)
            for (i, x) in [Float(0.16), 0.26, 0.35].enumerated() {
                b.gun(x: x, y: -0.30 + Float(i) * 0.075, from: 1.4, to: 0.52 + Float(i) * 0.10, radius: 0.03)
            }
            b.gearLeg(top: Float3(1.55, -0.46, 5.15), axle: Float3(1.55, -1.28, 5.30), wheel: 0.33, width: 0.20, fold: .inward)
            b.flap(from: 0.8, to: 3.1)
        }
        b.fin([
            WingStation(0.30, 7.10, 3.00, 0, 0.05), WingStation(0.78, 7.92, 2.12, 0, 0.09), WingStation(1.86, 8.62, 1.16, 0, 0.08),
        ], tip: .round(0.22, bias: 0.5))
        b.gearLeg(top: Float3(0, -0.60, 2.15), axle: Float3(0, -1.38, 2.0), wheel: 0.23, width: 0.15, fold: .aft, strut: 0.045)
        b.wingMark(.usStarBarRed, x: -4.0, size: 0.48, upper: true)
        b.wingMark(.usStarBarRed, x: 4.0, size: 0.48, upper: false)
        b.sideMarks(.usStarBarRed, s: 7.0, y: 0.05, size: 0.38)
    }

    // Stout, straight wing with fixed tip tanks, root intakes, jet pipe under a raised tail boom.
    static func f9f2(_ b: inout AirframeBuilder) {
        b.origin = 5.0
        b.fuselage = b.body([
            Section(0, -0.10, -0.10, 0),
            Section(0.8, 0.30, -0.50, 0.82),
            Section(1.8, 0.52, -0.72, 1.22),
            Section(3.0, 0.68, -0.86, 1.46),
            Section(4.6, 0.80, -0.92, 1.56),
            Section(6.2, 0.80, -0.88, 1.50),
            Section(7.4, 0.76, -0.70, 1.28),
            Section(8.5, 0.70, -0.18, 0.94),
            Section(9.6, 0.62, 0.08, 0.62),
            Section(11.0, 0.52, 0.28, 0.24),
        ], front: .tip(0.55), around: 36)
        b.body([Section(6.6, 0.10, -0.80, 0.90), Section(7.9, 0.06, -0.74, 0.86), Section(8.75, 0.02, -0.66, 0.70)],
               back: .open(depth: 0.5, lip: 0.03), bands: [Band(from: 8.4, to: 8.8, paint: .hotMetal)], around: 28)
        b.canopy([
            Section(2.45, 0.56, 0.56, 0.36), Section(3.05, 1.06, 0.40, 0.72, mid: 0.70, square: 2.4),
            Section(3.6, 1.22, 0.40, 0.80, mid: 0.74), Section(4.3, 1.14, 0.45, 0.72, mid: 0.76), Section(5.3, 0.82, 0.60, 0.28),
        ], front: .tip(0.9), arches: [3.08], rails: [AirframeBuilder.Rail(degrees: 32, from: 2.55, to: 3.08)], frame: Paint(0x1D2F49, gloss: 0.4))
        b.crew(s: 3.95, y: 0.74, width: 0.68, helmet: Paint(0xD9D9D4, gloss: 0.4))
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 3.95, 2.90, -0.42, 0.13), WingStation(0.75, 4.00, 2.80, -0.40, 0.13),
                WingStation(1.60, 4.22, 2.46, -0.35, 0.12), WingStation(5.30, 4.52, 1.70, -0.10, 0.11),
            ], tip: .square, camber: 0.01)
            // Wedge-shaped intakes in the thickened wing root.
            b.body([
                Section(3.82, -0.20, -0.56, 0.80, square: 3, x: 1.08, rakeX: 0.85), Section(4.5, -0.16, -0.60, 0.92, square: 2.8, x: 1.04, rakeX: 0.4),
                Section(5.6, -0.24, -0.56, 0.86, square: 2.4, x: 0.98), Section(6.5, -0.36, -0.44, 0.7, x: 0.90),
            ], front: .open(depth: 0.6, lip: 0.03), around: 24)
            b.tank(x: 5.45, y: -0.08, from: 2.80, to: 6.95, radius: 0.34, paint: Paint(0x1D2F49, gloss: 0.5))
            b.wing([WingStation(0, 9.22, 1.42, 1.02, 0.09), WingStation(2.62, 9.72, 0.86, 1.02, 0.08)], tip: .round(0.22), camber: 0)
            for (x, y) in [(0.16, -0.30), (0.30, -0.18)] as [(Float, Float)] { b.gun(x: x, y: y, from: 1.3, to: 0.42, radius: 0.035) }
            b.gearLeg(top: Float3(1.60, -0.42, 5.55), axle: Float3(1.60, -1.22, 5.70), wheel: 0.32, width: 0.20, fold: .inward)
            b.flap(from: 1.7, to: 3.4)
        }
        b.fin([
            WingStation(0.25, 7.60, 3.45, 0, 0.05), WingStation(0.62, 7.45, 3.85, 0, 0.05), WingStation(0.90, 8.50, 2.85, 0, 0.09), WingStation(2.08, 9.45, 1.72, 0, 0.08),
        ], tip: .round(0.34, bias: 0.5))
        b.gearLeg(top: Float3(0, -0.62, 1.75), axle: Float3(0, -1.38, 1.60), wheel: 0.22, width: 0.15, fold: .aft, strut: 0.045)
        b.wingMark(.usStarBarRed, x: -3.6, size: 0.50, upper: true)
        b.wingMark(.usStarBarRed, x: 3.6, size: 0.50, upper: false)
        b.sideMarks(.usStarBarRed, s: 6.6, y: 0.18, size: 0.42)
    }

    /// Barrel fuselage, split nose intake and bubble hood shared by the MiG-15 and MiG-17.
    private static func migNose(_ b: inout AirframeBuilder, tail: [Section], nozzle: Float) {
        b.fuselage = b.body([
            Section(0, 0.37, -0.39, 0.76, rakeY: -0.06),
            Section(0.7, 0.50, -0.53, 1.04),
            Section(1.8, 0.62, -0.65, 1.28),
            Section(3.1, 0.70, -0.73, 1.43),
        ] + tail, front: .open(depth: 0.9, lip: 0.05), back: .open(depth: 0.5, lip: 0.03),
           bands: [Band(from: nozzle, to: 20, paint: .hotMetal)], around: 36)
        if b.isFine { b.box(Float3(0, 0, 0.55), Float3(0.05, 0.80, 0.90), .dullMetal) }
        b.canopy([
            Section(1.88, 0.60, 0.60, 0.40), Section(2.42, 1.10, 0.40, 0.76, mid: 0.70, square: 2.5),
            Section(2.95, 1.25, 0.40, 0.84, mid: 0.74), Section(3.6, 1.14, 0.40, 0.74, mid: 0.72), Section(4.45, 0.74, 0.50, 0.30),
        ], front: .tip(0.95), arches: [2.45, 3.95], rails: [AirframeBuilder.Rail(degrees: 34, from: 1.96, to: 2.45)])
        b.crew(s: 3.30, y: 0.70, width: 0.68, helmet: Paint(0x4A3426))
        // One 37 mm cannon on the right, two 23 mm on the left, under the nose.
        b.gun(x: 0.30, y: -0.56, from: 2.2, to: 0.62, radius: 0.045)
        b.gun(x: -0.24, y: -0.60, from: 2.2, to: 0.95, radius: 0.035)
        b.gun(x: -0.40, y: -0.50, from: 2.2, to: 0.95, radius: 0.035)
    }

    // Stubby, mid wing swept 35 degrees, tall fin with the tailplane high on it, reaching well past the jet pipe.
    static func mig15bis(_ b: inout AirframeBuilder) {
        b.origin = 4.70
        migNose(&b, tail: [
            Section(4.5, 0.73, -0.75, 1.47), Section(5.7, 0.68, -0.69, 1.36), Section(7.0, 0.54, -0.54, 1.08), Section(8.08, 0.39, -0.38, 0.78),
        ], nozzle: 7.82)
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 2.55, 3.00, -0.05, 0.11), WingStation(0.7, 3.12, 2.72, -0.075, 0.11), WingStation(5.04, 6.42, 1.42, -0.23, 0.10),
            ], tip: .round(0.22, bias: 0.6), camber: 0.006)
            b.fence(x: 1.85, height: 0.10)
            b.fence(x: 3.35, height: 0.10)
            b.wing([WingStation(0, 7.72, 1.36, 1.62, 0.09), WingStation(1.575, 9.18, 0.86, 1.62, 0.08)], tip: .round(0.14, bias: 0.6), camber: 0)
            b.gearLeg(top: Float3(1.90, -0.18, 5.15), axle: Float3(1.90, -1.18, 5.30), wheel: 0.33, width: 0.18, fold: .inward)
            b.flap(from: 0.8, to: 2.8)
        }
        // The foot of the fin ends ahead of the jet pipe, or it would show inside it.
        b.fin([
            WingStation(0.30, 4.90, 2.20, 0, 0.04), WingStation(0.74, 5.70, 2.62, 0, 0.09),
            WingStation(1.62, 7.02, 1.98, 0, 0.09), WingStation(2.38, 8.16, 1.32, 0, 0.08),
        ], tip: .round(0.16, bias: 0.6))
        b.gearLeg(top: Float3(0, -0.56, 1.45), axle: Float3(0, -1.32, 1.25), wheel: 0.24, width: 0.16, fold: .forward, strut: 0.045)
        // Between the fences.
        for x: Float in [-2.6, 2.6] {
            b.wingMark(.koreanStar, x: x, size: 0.48, upper: true)
            b.wingMark(.koreanStar, x: x, size: 0.48, upper: false)
        }
        b.sideMarks(.koreanStar, s: 6.75, y: 0.10, size: 0.36)
    }

    // Tight radial cowling around a big spinner, square-cut laminar wing, bubble-like hood over a cut-down rear fuselage.
    static func la11(_ b: inout AirframeBuilder) {
        b.origin = 2.75
        b.spinner(to: 0.62, radius: 0.40, power: 0.55, paint: Paint(0x66737A, gloss: 0.3))
        b.propeller(s: 0.40, radius: 1.55, blades: 3, chord: 0.36)
        b.fuselage = b.body([
            Section(0.60, 0.54, -0.58, 1.10),
            Section(0.95, 0.63, -0.68, 1.26),
            Section(1.9, 0.65, -0.72, 1.26),
            Section(2.5, 0.63, -0.70, 1.14, square: 2.2),
            Section(3.4, 0.64, -0.70, 1.00, square: 2.3),
            Section(4.6, 0.62, -0.62, 0.88, square: 2.2),
            Section(6.0, 0.52, -0.44, 0.66),
            Section(7.2, 0.42, -0.22, 0.42),
            Section(8.15, 0.34, 0.02, 0.14),
        ], front: .open(depth: 0.25, lip: 0.05), around: 32)
        b.body([Section(1.75, -0.55, -0.88, 0.46), Section(2.2, -0.45, -0.90, 0.48), Section(2.9, -0.45, -0.74, 0.34)],
               front: .open(depth: 0.3, lip: 0.02), back: .open(depth: 0.2, lip: 0.02), around: 20)
        b.canopy([
            Section(2.75, 0.60, 0.60, 0.40), Section(3.18, 1.02, 0.35, 0.66, mid: 0.64, square: 2.6),
            Section(3.7, 1.12, 0.35, 0.72, mid: 0.64, square: 2.3), Section(4.4, 1.02, 0.35, 0.62, mid: 0.64), Section(5.3, 0.60, 0.45, 0.26),
        ], front: .tip(0.95), arches: [3.20, 4.10], rails: [AirframeBuilder.Rail(degrees: 36, from: 2.82, to: 3.20)], frame: Paint(0x66737A, gloss: 0.2))
        b.crew(s: 3.90, y: 0.64, head: 1.06, width: 0.60, helmet: Paint(0x4A3426))
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 1.98, 2.46, -0.54, 0.15), WingStation(0.55, 2.02, 2.36, -0.52, 0.15),
                WingStation(1.45, 2.10, 2.16, -0.50, 0.14), WingStation(4.90, 2.42, 1.20, -0.12, 0.10),
            ], tip: .round(0.12))
            b.wing([WingStation(0, 6.62, 1.18, 0.30, 0.09), WingStation(1.75, 6.86, 0.78, 0.30, 0.08)], tip: .round(0.16), camber: 0)
            b.stacks(x: 0.62, y: -0.05, from: 1.95, to: 2.2, count: 3, drop: 0.25)
            b.gearLeg(top: Float3(1.55, -0.48, 2.50), axle: Float3(1.55, -1.66, 2.22), wheel: 0.33, width: 0.18, fold: .inward)
            b.flap(from: 0.65, to: 2.6)
        }
        b.gun(x: 0.16, y: 0.56, from: 1.6, to: 0.78, radius: 0.03)
        b.gun(x: -0.16, y: 0.56, from: 1.6, to: 0.78, radius: 0.03)
        b.gun(x: -0.34, y: 0.46, from: 1.6, to: 0.80, radius: 0.03)
        b.fin([
            WingStation(0.0, 7.65, 0.62, 0, 0.10), WingStation(0.40, 6.35, 2.18, 0, 0.05),
            WingStation(0.64, 6.92, 1.68, 0, 0.09), WingStation(1.60, 7.48, 1.06, 0, 0.08),
        ], tip: .round(0.24, bias: 0.45))
        b.gearLeg(top: Float3(0, -0.12, 6.6), axle: Float3(0, -0.68, 6.9), wheel: 0.14, width: 0.11, fold: .aft, strut: 0.035, door: 0)
        for x: Float in [-3.4, 3.4] {
            b.wingMark(.chineseStar, x: x, size: 0.46, upper: true)
            b.wingMark(.chineseStar, x: x, size: 0.46, upper: false)
        }
        b.sideMarks(.chineseStar, s: 5.5, y: 0.04, size: 0.34)
    }

    // Pointed inline nose, belly radiator behind the cockpit, small rounded wing.
    static func yak9p(_ b: inout AirframeBuilder) {
        b.origin = 2.65
        b.spinner(to: 0.60, radius: 0.30, power: 0.62, paint: Paint(0x4C5A41, gloss: 0.3))
        b.propeller(s: 0.36, radius: 1.55, blades: 3, chord: 0.32)
        b.fuselage = b.body([
            Section(0.61, 0.30, -0.34, 0.62),
            Section(1.1, 0.40, -0.48, 0.74, square: 2.3),
            Section(1.9, 0.50, -0.58, 0.82, square: 2.4),
            Section(2.7, 0.55, -0.62, 0.82, square: 2.4),
            Section(3.7, 0.58, -0.62, 0.80, square: 2.3),
            Section(4.8, 0.58, -0.56, 0.72, square: 2.2),
            Section(6.0, 0.50, -0.42, 0.56),
            Section(7.2, 0.40, -0.20, 0.36),
            Section(8.10, 0.32, 0.02, 0.12),
        ], around: 30)
        b.body([
            Section(3.70, -0.60, -0.82, 0.44, square: 2.8, rakeY: -0.5), Section(4.1, -0.30, -0.88, 0.50, mid: -0.66, square: 2.8),
            Section(4.8, -0.20, -0.82, 0.48, mid: -0.56, square: 2.6), Section(5.7, -0.15, -0.55, 0.34, mid: -0.38, square: 2.4),
        ], front: .open(depth: 0.35, lip: 0.02), back: .open(depth: 0.2, lip: 0.02), around: 20)
        b.canopy([
            Section(2.55, 0.52, 0.52, 0.38), Section(3.0, 0.94, 0.30, 0.62, mid: 0.56, square: 2.6),
            Section(3.55, 1.04, 0.30, 0.66, mid: 0.56, square: 2.4), Section(4.2, 0.98, 0.30, 0.60, mid: 0.56, square: 2.2), Section(5.25, 0.56, 0.42, 0.26),
        ], front: .tip(0.95), arches: [3.02, 3.95, 4.05], rails: [AirframeBuilder.Rail(degrees: 36, from: 2.62, to: 3.02)], frame: Paint(0x4C5A41, gloss: 0.2))
        b.crew(s: 3.70, y: 0.57, head: 0.99, width: 0.56, helmet: Paint(0x4A3426))
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 1.85, 2.62, -0.50, 0.15), WingStation(0.45, 2.00, 2.38, -0.48, 0.15), WingStation(4.87, 2.52, 1.06, 0.0, 0.10),
            ], tip: .round(0.62, bias: 0.45))
            // Oil cooler intake in the wing root.
            b.body([Section(1.96, -0.36, -0.56, 0.30, square: 3, x: 0.56), Section(2.5, -0.34, -0.62, 0.34, square: 3, x: 0.54)],
                   front: .open(depth: 0.25, lip: 0.02), around: 16)
            b.wing([WingStation(0, 6.62, 1.20, 0.30, 0.09), WingStation(1.70, 6.92, 0.76, 0.30, 0.08)], tip: .round(0.34), camber: 0)
            b.stacks(x: 0.38, y: 0.20, from: 1.05, to: 2.0, count: 6)
            b.gearLeg(top: Float3(1.35, -0.44, 2.45), axle: Float3(1.35, -1.58, 2.18), wheel: 0.31, width: 0.17, fold: .inward)
            b.flap(from: 0.6, to: 2.4)
        }
        b.gun(x: 0.16, y: 0.44, from: 1.8, to: 1.0, radius: 0.022)
        b.gun(x: -0.16, y: 0.44, from: 1.8, to: 1.0, radius: 0.022)
        b.fin([
            WingStation(0.0, 7.55, 0.66, 0, 0.10), WingStation(0.38, 6.30, 2.16, 0, 0.05),
            WingStation(0.60, 6.88, 1.66, 0, 0.09), WingStation(1.52, 7.46, 0.98, 0, 0.08),
        ], tip: .round(0.34, bias: 0.5))
        b.gearLeg(top: Float3(0, -0.12, 6.6), axle: Float3(0, -0.62, 6.9), wheel: 0.14, width: 0.11, fold: .aft, strut: 0.035, door: 0)
        for x: Float in [-3.3, 3.3] {
            b.wingMark(.koreanStar, x: x, size: 0.42, upper: true)
            b.wingMark(.koreanStar, x: x, size: 0.42, upper: false)
        }
        b.sideMarks(.koreanStar, s: 5.75, y: 0.04, size: 0.28)
    }

    // The MiG-15 stretched, with a thinner wing swept 45 degrees inboard, three fences and an afterburner.
    static func mig17f(_ b: inout AirframeBuilder) {
        b.origin = 5.05
        migNose(&b, tail: [
            Section(4.5, 0.73, -0.75, 1.47), Section(5.9, 0.71, -0.72, 1.42), Section(7.4, 0.60, -0.60, 1.20), Section(8.95, 0.43, -0.42, 0.86),
        ], nozzle: 8.40)
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 2.40, 3.62, -0.05, 0.09), WingStation(0.7, 3.20, 3.18, -0.09, 0.09),
                WingStation(2.45, 5.18, 2.42, -0.18, 0.085), WingStation(4.815, 7.42, 1.86, -0.30, 0.08),
            ], tip: .round(0.42, bias: 0.62), camber: 0.005)
            for x: Float in [1.55, 2.60, 3.65] { b.fence(x: x, height: 0.08) }
            b.wing([WingStation(0, 8.52, 1.50, 1.66, 0.08), WingStation(1.58, 10.20, 0.96, 1.66, 0.07)], tip: .round(0.16, bias: 0.6), camber: 0)
            b.gearLeg(top: Float3(1.95, -0.20, 5.75), axle: Float3(1.95, -1.18, 5.90), wheel: 0.33, width: 0.18, fold: .inward)
            b.flap(from: 0.8, to: 2.7)
        }
        b.fin([
            WingStation(0.30, 5.20, 2.75, 0, 0.04), WingStation(0.74, 6.12, 3.02, 0, 0.09),
            WingStation(1.66, 7.66, 2.26, 0, 0.09), WingStation(2.45, 8.98, 1.52, 0, 0.08),
        ], tip: .round(0.16, bias: 0.6))
        b.fin([WingStation(-0.45, 6.90, 1.90, 0, 0.04), WingStation(-0.80, 7.45, 1.20, 0, 0.05)], tip: .square)
        b.burner(y: 0, s: 8.95, radius: 0.36, length: 3.2)
        b.gearLeg(top: Float3(0, -0.56, 1.45), axle: Float3(0, -1.32, 1.25), wheel: 0.24, width: 0.16, fold: .forward, strut: 0.045)
        for x: Float in [-3.12, 3.12] {
            b.wingMark(.vietnameseStar, x: x, size: 0.36, upper: true)
            b.wingMark(.vietnameseStar, x: x, size: 0.36, upper: false)
        }
        b.sideMarks(.vietnameseStar, s: 7.45, y: 0.12, size: 0.30)
    }
}
