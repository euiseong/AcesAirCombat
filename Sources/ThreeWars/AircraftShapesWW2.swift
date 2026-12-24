import simd

/// Heights are measured from the thrust line, stations in metres from the tip of the spinner.
extension AircraftShapes {
    static let secondWorldWar: [Description] = [
        ("p51d", Livery(.plain, upper: .bareMetal), p51d),
        ("p47d", Livery(.twoTone, upper: Paint(0x4A4833, gloss: 0.12), under: Paint(0x7D8386, gloss: 0.12), edge: -0.35), p47d),
        ("bf109g", luftwaffe, bf109g),
        ("fw190d9", Livery(.splinter, upper: Paint(0x59683F, gloss: 0.16), second: Paint(0x3A4733, gloss: 0.16),
                           third: Paint(0x4B5A3E, gloss: 0.16), under: Paint(0xA9B7BC, gloss: 0.18), scale: 2.1), fw190d9),
        ("f6f5", Livery(.graded, upper: Paint(0x24364C, gloss: 0.22), second: Paint(0x58738C, gloss: 0.18),
                        under: Paint(0xDCDDD9, gloss: 0.2), edge: -0.55), f6f5),
        ("f4u1d", Livery(.plain, upper: Paint(0x1D2F49, gloss: 0.5)), f4u1d),
        ("a6m5", Livery(.twoTone, upper: Paint(0x2B4231, gloss: 0.2), under: Paint(0xA9AEA2, gloss: 0.2), edge: -0.2), a6m5),
        ("ki84", Livery(.twoTone, upper: Paint(0x4A4C31, gloss: 0.15), under: Paint(0xA3A897, gloss: 0.18), edge: -0.25), ki84),
    ]

    private static let luftwaffe = Livery(
        .splinter, upper: Paint(0x5C6166, gloss: 0.16), second: Paint(0x43494A, gloss: 0.16),
        third: Paint(0x6A7174, gloss: 0.16), under: Paint(0xA5B4BB, gloss: 0.18), scale: 1.9
    )

    // Bubble canopy, belly scoop behind the wing, square tips.
    static func p51d(_ b: inout AirframeBuilder) {
        b.origin = 3.05
        b.spinner(to: 0.62, radius: 0.36, paint: Paint(0x4A4833, gloss: 0.3))
        b.propeller(s: 0.36, radius: 1.70, blades: 4, chord: 0.34)
        b.fuselage = b.body([
            Section(0.63, 0.36, -0.42, 0.72),
            Section(1.2, 0.44, -0.55, 0.80, square: 2.3),
            Section(2.2, 0.52, -0.64, 0.86, square: 2.4),
            Section(3.0, 0.58, -0.66, 0.90, square: 2.3),
            Section(4.2, 0.60, -0.68, 0.90, square: 2.2),
            Section(5.4, 0.60, -0.66, 0.82, square: 2.1),
            Section(6.8, 0.52, -0.52, 0.62),
            Section(8.2, 0.42, -0.24, 0.38),
            Section(9.3, 0.34, 0.02, 0.14),
        ])
        // Carburettor intake in the chin.
        b.body([Section(0.68, -0.36, -0.56, 0.26), Section(1.2, -0.30, -0.61, 0.32), Section(2.0, -0.25, -0.58, 0.24)], front: .open(depth: 0.25, lip: 0.02))
        // Radiator scoop: its lip stands clear of the belly.
        b.body([
            Section(4.25, -0.72, -1.08, 0.52, square: 3, rakeY: -0.25), Section(4.55, -0.55, -1.14, 0.60, mid: -0.86, square: 3),
            Section(5.0, -0.20, -1.16, 0.66, mid: -0.80, square: 2.8), Section(5.9, -0.15, -1.03, 0.66, mid: -0.65, square: 2.6),
            Section(6.9, -0.10, -0.72, 0.48, mid: -0.45, square: 2.6),
        ], front: .open(depth: 0.5, lip: 0.025), back: .open(depth: 0.3, lip: 0.02))
        b.canopy([
            Section(2.88, 0.50, 0.50, 0.30), Section(3.35, 0.98, 0.30, 0.66, mid: 0.50, square: 2.4),
            Section(3.85, 1.10, 0.30, 0.74, mid: 0.56), Section(4.5, 1.03, 0.30, 0.68, mid: 0.56), Section(5.45, 0.60, 0.40, 0.22),
        ], front: .tip(0.85), arches: [3.42], rails: [AirframeBuilder.Rail(degrees: 32, from: 2.98, to: 3.42)])
        b.crew(s: 4.05, y: 0.58)
        b.topPatch(from: 0.65, to: 2.92, y: 0.5, width: 0.62, Paint(0x4A4833, gloss: 0.1))
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 2.10, 3.05, -0.56, 0.145), WingStation(0.55, 2.22, 2.83, -0.52, 0.145),
                WingStation(1.35, 2.52, 2.32, -0.45, 0.145), WingStation(5.64, 2.86, 1.24, -0.07, 0.12),
            ], tip: .round(0.16))
            b.wing([WingStation(0, 7.70, 1.30, 0.30, 0.10), WingStation(2.0, 8.02, 0.76, 0.30, 0.09)], tip: .round(0.12), camber: 0)
            b.stacks(x: 0.40, y: 0.24, from: 1.15, to: 2.25, count: 6)
            for x: Float in [2.15, 2.38, 2.61] { b.gun(x: x, y: b.mainWing.at(x).y, from: 3.0, to: b.mainWing.at(x).s - 0.10, radius: 0.025) }
            b.gearLeg(top: Float3(1.80, -0.50, 2.85), axle: Float3(1.80, -1.75, 2.62), wheel: 0.34, width: 0.22, fold: .inward)
            b.flap(from: 0.75, to: 3.1)
        }
        b.fin([
            WingStation(0.0, 9.00, 0.72, 0, 0.09), WingStation(0.42, 6.30, 3.53, 0, 0.05),
            WingStation(0.64, 7.75, 2.06, 0, 0.08), WingStation(1.78, 8.42, 1.06, 0, 0.08),
        ], tip: .round(0.10))
        b.gearLeg(top: Float3(0, -0.10, 7.7), axle: Float3(0, -0.78, 7.95), wheel: 0.16, width: 0.12, fold: .forward, strut: 0.035, door: 0)
        b.wingMark(.usStarBar, x: -4.0, size: 0.50, upper: true)
        b.wingMark(.usStarBar, x: 4.0, size: 0.50, upper: false)
        b.sideMarks(.usStarBar, s: 6.45, y: 0.08, size: 0.34)
    }

    // Deep oval cowling, elliptical wing, broad and heavy.
    static func p47d(_ b: inout AirframeBuilder) {
        b.origin = 3.75
        b.spinner(to: 0.45, radius: 0.17, paint: .dullMetal)
        b.propeller(s: 0.42, radius: 1.98, blades: 4, chord: 0.40, hub: 0.09)
        b.fuselage = b.body([
            Section(0.62, 0.68, -0.88, 1.24, mid: 0.0),
            Section(1.1, 0.78, -1.06, 1.42, mid: -0.02),
            Section(2.2, 0.80, -1.16, 1.42, mid: -0.05),
            Section(3.3, 0.80, -1.18, 1.32, mid: -0.05),
            Section(4.6, 0.76, -1.16, 1.24, mid: -0.05),
            Section(6.0, 0.68, -1.02, 1.12, mid: 0.0),
            Section(7.6, 0.58, -0.72, 0.84),
            Section(9.2, 0.48, -0.28, 0.46),
            Section(10.4, 0.40, 0.04, 0.16),
        ], front: .open(depth: 0.55, lip: 0.05), around: 36)
        b.radialEngine(y: 0.0, s: 1.05, radius: 0.58)
        // Turbo-supercharger waste gate under the tail.
        b.body([Section(6.7, -0.70, -1.02, 0.42), Section(7.35, -0.62, -1.00, 0.40)], front: .tip(0.6), back: .open(depth: 0.2, lip: 0.02))
        b.canopy([
            Section(3.35, 0.72, 0.72, 0.36), Section(3.85, 1.20, 0.50, 0.74, mid: 0.72, square: 2.3),
            Section(4.4, 1.32, 0.50, 0.82, mid: 0.76), Section(5.1, 1.24, 0.50, 0.76, mid: 0.76), Section(6.15, 0.68, 0.55, 0.24),
        ], front: .tip(0.85), arches: [3.92], rails: [AirframeBuilder.Rail(degrees: 30, from: 3.45, to: 3.92)])
        b.crew(s: 4.65, y: 0.76, width: 0.66)
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 2.62, 3.02, -0.72, 0.145), WingStation(1.0, 2.66, 2.92, -0.66, 0.145),
                WingStation(2.5, 2.74, 2.66, -0.55, 0.14), WingStation(3.8, 2.86, 2.28, -0.45, 0.13),
                WingStation(4.9, 3.02, 1.80, -0.37, 0.12), WingStation(5.7, 3.22, 1.26, -0.31, 0.11),
                WingStation(6.21, 3.42, 0.80, -0.27, 0.10),
            ], tip: .round(0.55, bias: 0.5), isSmooth: true)
            b.wing([
                WingStation(0, 8.35, 1.72, 0.36, 0.10), WingStation(1.4, 8.56, 1.34, 0.36, 0.09),
                WingStation(2.45, 8.86, 0.80, 0.36, 0.08),
            ], tip: .round(0.5), camber: 0, isSmooth: true)
            for (i, x) in [Float(2.35), 2.55, 2.75, 2.95].enumerated() {
                let le = b.mainWing.at(x).s
                b.gun(x: x, y: b.mainWing.at(x).y, from: 3.2, to: le - 0.42 + Float(i) * 0.10, radius: 0.028)
            }
            b.gearLeg(top: Float3(2.0, -0.62, 3.15), axle: Float3(2.0, -2.16, 2.85), wheel: 0.40, width: 0.26, fold: .inward)
            b.flap(from: 0.75, to: 3.3)
        }
        b.fin([
            WingStation(-0.05, 9.90, 0.72, 0, 0.10), WingStation(0.46, 7.10, 3.85, 0, 0.05),
            WingStation(0.75, 8.45, 2.57, 0, 0.08), WingStation(1.55, 8.92, 2.02, 0, 0.08), WingStation(2.18, 9.42, 1.30, 0, 0.08),
        ], tip: .round(0.45, bias: 0.5))
        b.gearLeg(top: Float3(0, -0.30, 8.7), axle: Float3(0, -0.98, 9.0), wheel: 0.18, width: 0.13, fold: .aft, strut: 0.04, door: 0)
        b.wingMark(.usStarBar, x: -4.25, size: 0.55, upper: true)
        b.wingMark(.usStarBar, x: 4.25, size: 0.55, upper: false)
        b.sideMarks(.usStarBar, s: 7.35, y: 0.0, size: 0.42)
    }

    // Small, angular; framed canopy, shallow radiators under the wing, tailplane halfway up the fin.
    static func bf109g(_ b: inout AirframeBuilder) {
        b.origin = 2.55
        b.spinner(to: 0.62, radius: 0.35, power: 0.5, paint: Paint(0x2F3B33, gloss: 0.25))
        b.propeller(s: 0.36, radius: 1.50, blades: 3, chord: 0.36, paint: Paint(0x2F3B33, gloss: 0.2), tip: Paint(0x2F3B33))
        b.fuselage = b.body([
            Section(0.63, 0.33, -0.38, 0.72),
            Section(1.1, 0.42, -0.62, 0.80, square: 2.4),
            Section(1.9, 0.52, -0.68, 0.84, square: 2.4),
            Section(2.7, 0.60, -0.66, 0.84, square: 2.3),
            Section(3.6, 0.62, -0.62, 0.80, square: 2.2),
            Section(4.7, 0.66, -0.54, 0.72),
            Section(6.0, 0.56, -0.36, 0.54),
            Section(7.4, 0.44, -0.10, 0.30),
            Section(8.35, 0.36, 0.10, 0.10),
        ], around: 30)
        // Oil cooler in the chin, gun bulges on the cowling, supercharger intake on the left.
        b.body([Section(0.95, -0.50, -0.78, 0.46, square: 3), Section(1.4, -0.45, -0.82, 0.50, square: 3), Section(1.9, -0.45, -0.68, 0.40, square: 3)],
               front: .open(depth: 0.25, lip: 0.02), back: .open(depth: 0.15, lip: 0.02))
        b.body([Section(1.55, 0.02, -0.26, 0.28, x: -0.52), Section(2.0, 0.04, -0.26, 0.30, x: -0.46), Section(2.35, -0.03, -0.19, 0.12, x: -0.33)],
               front: .open(depth: 0.25, lip: 0.02))
        b.canopy([
            Section(2.72, 0.56, 0.56, 0.40), Section(3.12, 0.92, 0.30, 0.60, mid: 0.52, square: 3.6),
            Section(3.8, 0.98, 0.30, 0.62, mid: 0.52, square: 3.6), Section(4.35, 0.94, 0.30, 0.58, mid: 0.52, square: 3.2),
            Section(4.95, 0.64, 0.45, 0.30),
        ], front: .tip(0.95), arches: [3.12, 3.72, 4.32],
           rails: [AirframeBuilder.Rail(degrees: 40, from: 2.80, to: 4.6), AirframeBuilder.Rail(degrees: 88, from: 2.9, to: 4.6)],
           frame: Paint(0x4A5254, gloss: 0.15))
        b.crew(s: 4.05, y: 0.56, width: 0.52, helmet: Paint(0x3A2E26))
        b.mirrored { b in
            b.body([Section(1.75, 0.46, 0.36, 0.05, x: 0.26), Section(2.15, 0.70, 0.36, 0.24, x: 0.25), Section(2.6, 0.62, 0.42, 0.10, x: 0.24)],
                   front: .tip(0.6), back: .tip(0.6), around: 14)
            b.mainWing = b.wing([
                WingStation(0, 1.98, 2.26, -0.50, 0.142), WingStation(0.45, 2.00, 2.20, -0.47, 0.142),
                WingStation(4.96, 2.30, 1.06, 0.03, 0.115),
            ], tip: .round(0.36))
            b.wing([WingStation(0, 7.28, 1.02, 0.66, 0.09), WingStation(1.50, 7.50, 0.66, 0.66, 0.08)], tip: .round(0.22), camber: 0)
            // Radiators.
            b.body([Section(3.05, -0.50, -0.66, 0.96, square: 4, x: 1.35), Section(3.5, -0.42, -0.68, 0.98, square: 4, x: 1.35),
                    Section(4.05, -0.38, -0.54, 0.96, square: 4, x: 1.35)],
                   front: .open(depth: 0.3, lip: 0.015), back: .open(depth: 0.2, lip: 0.015), around: 20)
            b.stacks(x: 0.40, y: 0.02, from: 1.05, to: 2.0, count: 6)
            // The legs hinge at the fuselage and splay outward.
            b.gearLeg(top: Float3(0.62, -0.46, 2.35), axle: Float3(1.02, -1.66, 2.02), wheel: 0.33, width: 0.18, fold: .outward, degrees: 72)
            b.flap(from: 0.6, to: 2.5)
        }
        b.gun(x: 0.08, y: 0.50, from: 2.0, to: 1.25, radius: 0.02)
        b.gun(x: -0.08, y: 0.50, from: 2.0, to: 1.25, radius: 0.02)
        b.fin([
            WingStation(0.0, 8.10, 0.50, 0, 0.10), WingStation(0.48, 7.00, 1.93, 0, 0.06),
            WingStation(0.66, 7.40, 1.55, 0, 0.09), WingStation(1.28, 7.85, 0.98, 0, 0.08),
        ], tip: .round(0.30))
        b.gearLeg(top: Float3(0, -0.02, 7.0), axle: Float3(0, -0.55, 7.25), wheel: 0.15, width: 0.11, fold: .aft, strut: 0.035, door: 0)
        b.hoodMast(Float3(0, 0.94, 4.35), Float3(0, 1.28, 4.42), 0.018, 0.008, Paint(0x4A5254))
        for x: Float in [-3.55, 3.55] {
            b.wingMark(.germanCross, x: x, size: 0.42, upper: true)
            b.wingMark(.germanCross, x: x, size: 0.42, upper: false)
        }
        b.sideMarks(.germanCross, s: 5.75, y: 0.12, size: 0.34)
    }

    // Long cylindrical nose with an annular radiator, long tail, square-cut fin.
    static func fw190d9(_ b: inout AirframeBuilder) {
        b.origin = 3.45
        b.spinner(to: 0.72, radius: 0.35, power: 0.5, paint: Paint(0x22262A, gloss: 0.25))
        b.propeller(s: 0.42, radius: 1.75, blades: 3, chord: 0.46, paint: Paint(0x2F3B33, gloss: 0.2), tip: Paint(0x2F3B33))
        b.fuselage = b.body([
            Section(0.70, 0.47, -0.52, 0.98),
            Section(1.0, 0.53, -0.58, 1.08),
            Section(1.9, 0.56, -0.62, 1.10),
            Section(2.9, 0.58, -0.68, 1.06, square: 2.3),
            Section(3.8, 0.60, -0.70, 1.00, square: 2.3),
            Section(5.0, 0.66, -0.66, 0.92, square: 2.2),
            Section(6.6, 0.54, -0.48, 0.70),
            Section(8.2, 0.44, -0.24, 0.44),
            Section(9.6, 0.34, 0.02, 0.14),
        ], front: .open(depth: 0.22, lip: 0.05), around: 32)
        b.body([Section(2.05, -0.02, -0.34, 0.32, x: 0.62), Section(2.5, 0.0, -0.32, 0.34, x: 0.52), Section(2.95, -0.06, -0.26, 0.16, x: 0.46)],
               front: .open(depth: 0.25, lip: 0.02))
        b.canopy([
            Section(3.25, 0.56, 0.56, 0.40), Section(3.78, 0.96, 0.40, 0.66, mid: 0.60, square: 2.8),
            Section(4.35, 1.08, 0.40, 0.70, mid: 0.62, square: 2.3), Section(5.0, 0.98, 0.40, 0.60, mid: 0.62), Section(5.95, 0.60, 0.45, 0.20),
        ], front: .tip(0.95), arches: [3.80], rails: [AirframeBuilder.Rail(degrees: 38, from: 3.32, to: 3.80)], frame: Paint(0x3A4733, gloss: 0.15))
        b.crew(s: 4.60, y: 0.62, width: 0.60, helmet: Paint(0x3A2E26))
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 2.72, 2.44, -0.50, 0.15), WingStation(0.55, 2.74, 2.36, -0.45, 0.15),
                WingStation(5.25, 3.06, 1.22, -0.02, 0.10),
            ], tip: .round(0.24))
            b.wing([WingStation(0, 8.12, 1.24, 0.34, 0.09), WingStation(1.83, 8.30, 0.84, 0.34, 0.08)], tip: .round(0.22), camber: 0)
            b.stacks(x: 0.54, y: -0.06, from: 1.30, to: 2.45, count: 6)
            b.gun(x: 0.86, y: b.mainWing.at(0.86).y, from: 3.0, to: 2.32, radius: 0.026)
            b.gearLeg(top: Float3(1.80, -0.38, 2.98), axle: Float3(1.72, -1.72, 2.60), wheel: 0.36, width: 0.20, fold: .inward)
            b.flap(from: 0.7, to: 2.9)
        }
        b.fin([
            WingStation(-0.02, 9.10, 0.78, 0, 0.10), WingStation(0.44, 7.80, 2.34, 0, 0.06),
            WingStation(0.72, 8.38, 1.81, 0, 0.09), WingStation(1.62, 8.82, 1.28, 0, 0.08),
        ], tip: .round(0.16))
        b.gearLeg(top: Float3(0, -0.12, 8.5), axle: Float3(0, -0.72, 8.8), wheel: 0.18, width: 0.12, fold: .aft, strut: 0.04, door: 0)
        for x: Float in [-3.7, 3.7] {
            b.wingMark(.germanCross, x: x, size: 0.44, upper: true)
            b.wingMark(.germanCross, x: x, size: 0.44, upper: false)
        }
        b.sideMarks(.germanCross, s: 6.75, y: 0.05, size: 0.36)
    }

    // Hunched: the nose slopes down from a high cockpit; broad square-tipped wing with a flat center section.
    static func f6f5(_ b: inout AirframeBuilder) {
        b.origin = 3.55
        b.spinner(to: 0.42, radius: 0.16, paint: .dullMetal)
        b.propeller(s: 0.40, radius: 2.00, blades: 3, chord: 0.42, hub: 0.09)
        b.fuselage = b.body([
            Section(0.62, 0.60, -0.76, 1.22, mid: -0.02),
            Section(1.1, 0.72, -0.94, 1.42, mid: -0.04),
            Section(2.1, 0.82, -1.06, 1.46, mid: -0.08),
            Section(3.0, 0.98, -1.10, 1.40, mid: -0.10),
            Section(4.0, 1.04, -1.10, 1.30, mid: -0.08),
            Section(5.0, 1.10, -1.04, 1.20, mid: -0.04),
            Section(6.2, 0.98, -0.86, 1.00, mid: 0.0),
            Section(7.6, 0.72, -0.56, 0.70, mid: 0.05),
            Section(9.0, 0.52, -0.18, 0.36),
            Section(9.75, 0.44, 0.02, 0.14),
        ], front: .open(depth: 0.55, lip: 0.05), around: 36)
        b.radialEngine(y: 0.0, s: 1.05, radius: 0.56)
        b.canopy([
            Section(2.85, 0.96, 0.96, 0.44), Section(3.42, 1.46, 0.70, 0.76, mid: 0.96, square: 2.5),
            Section(4.0, 1.54, 0.70, 0.80, mid: 0.98, square: 2.3), Section(4.75, 1.46, 0.70, 0.74, mid: 0.98, square: 2.2),
            Section(6.2, 0.98, 0.80, 0.34),
        ], front: .tip(0.85), arches: [3.42, 4.10, 4.78], rails: [AirframeBuilder.Rail(degrees: 34, from: 2.95, to: 3.42)],
           frame: Paint(0x24364C, gloss: 0.2))
        // The spine carries on behind the hood.
        b.body([
            Section(4.78, 1.42, 0.7, 0.70, mid: 0.96), Section(5.6, 1.24, 0.7, 0.62, mid: 0.9), Section(6.7, 0.86, 0.5, 0.34, mid: 0.70),
        ], around: 36)
        b.crew(s: 4.25, y: 1.00, width: 0.66)
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 2.62, 3.00, -0.62, 0.15), WingStation(1.45, 2.66, 2.92, -0.62, 0.15),
                WingStation(6.53, 3.02, 1.66, 0.04, 0.09),
            ], tip: .round(0.30))
            b.wing([WingStation(0, 7.75, 1.62, 0.56, 0.10), WingStation(2.82, 8.18, 1.00, 0.56, 0.08)], tip: .round(0.26), camber: 0)
            for (i, x) in [Float(2.72), 2.95, 3.18].enumerated() {
                b.gun(x: x, y: b.mainWing.at(x).y, from: 3.2, to: b.mainWing.at(x).s - 0.24 + Float(i) * 0.05, radius: 0.03)
            }
            b.gearLeg(top: Float3(1.68, -0.62, 3.10), axle: Float3(1.68, -1.98, 2.95), wheel: 0.41, width: 0.24, fold: .aft)
            b.flap(from: 0.8, to: 3.6)
        }
        b.fin([
            WingStation(0.0, 9.40, 0.50, 0, 0.10), WingStation(0.62, 7.20, 3.00, 0, 0.05),
            WingStation(0.88, 8.02, 2.22, 0, 0.08), WingStation(2.02, 8.72, 1.42, 0, 0.08),
        ], tip: .round(0.34, bias: 0.4))
        b.gearLeg(top: Float3(0, -0.20, 8.4), axle: Float3(0, -0.92, 8.75), wheel: 0.15, width: 0.12, fold: .aft, strut: 0.04, door: 0)
        b.wingMark(.usStarBar, x: -4.5, size: 0.60, upper: true)
        b.wingMark(.usStarBar, x: 4.5, size: 0.60, upper: false)
        b.sideMarks(.usStarBar, s: 6.7, y: 0.10, size: 0.40)
    }

    // Inverted gull wing, very long nose, cockpit far back.
    static func f4u1d(_ b: inout AirframeBuilder) {
        b.origin = 3.40
        b.spinner(to: 0.42, radius: 0.16, paint: .dullMetal)
        b.propeller(s: 0.40, radius: 2.00, blades: 3, chord: 0.42, hub: 0.09)
        b.fuselage = b.body([
            Section(0.62, 0.60, -0.62, 1.22),
            Section(1.0, 0.68, -0.70, 1.36),
            Section(2.2, 0.70, -0.72, 1.36),
            Section(3.4, 0.72, -0.72, 1.24, square: 2.2),
            Section(4.4, 0.76, -0.72, 1.12, square: 2.2),
            Section(5.4, 0.78, -0.68, 1.02, square: 2.1),
            Section(6.8, 0.66, -0.54, 0.82),
            Section(8.2, 0.48, -0.32, 0.54),
            Section(9.4, 0.32, -0.08, 0.26),
            Section(10.14, 0.19, 0.07, 0.05),
        ], front: .open(depth: 0.55, lip: 0.05), around: 36)
        b.radialEngine(s: 1.05, radius: 0.55)
        b.canopy([
            Section(3.75, 0.72, 0.72, 0.40), Section(4.25, 1.16, 0.45, 0.72, mid: 0.74, square: 2.4),
            Section(4.8, 1.25, 0.45, 0.78, mid: 0.76, square: 2.2), Section(5.5, 1.13, 0.45, 0.68, mid: 0.76), Section(6.3, 0.72, 0.55, 0.30),
        ], front: .tip(0.85), arches: [4.28, 5.42], rails: [AirframeBuilder.Rail(degrees: 32, from: 3.85, to: 4.28)],
           frame: Paint(0x1D2F49, gloss: 0.4))
        b.body([Section(5.42, 1.10, 0.5, 0.64, mid: 0.72), Section(6.2, 0.92, 0.5, 0.52, mid: 0.68), Section(7.3, 0.55, 0.3, 0.26)], around: 36)
        b.crew(s: 5.05, y: 0.76, width: 0.66)
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 2.34, 2.72, -0.06, 0.16), WingStation(0.62, 2.36, 2.70, -0.26, 0.16),
                WingStation(1.85, 2.40, 2.66, -0.80, 0.16), WingStation(2.25, 2.42, 2.62, -0.86, 0.155),
                WingStation(2.65, 2.45, 2.55, -0.80, 0.15), WingStation(6.25, 2.82, 1.62, -0.24, 0.10),
            ], tip: .round(0.75, bias: 0.42))
            // Air intakes in the wing roots.
            b.body([Section(2.36, -0.18, -0.50, 0.62, square: 3.5, x: 0.98), Section(2.9, -0.10, -0.56, 0.66, square: 3.5, x: 0.98)],
                   front: .open(depth: 0.3, lip: 0.02), around: 20)
            b.wing([WingStation(0, 8.42, 1.30, 0.28, 0.10), WingStation(2.51, 8.74, 0.86, 0.28, 0.08)], tip: .round(0.42), camber: 0)
            b.gearLeg(top: Float3(2.15, -0.92, 2.95), axle: Float3(2.15, -2.08, 2.80), wheel: 0.40, width: 0.22, fold: .aft)
            for x: Float in [2.95, 3.18, 3.41] { b.gun(x: x, y: b.mainWing.at(x).y, from: 3.0, to: b.mainWing.at(x).s - 0.03, radius: 0.028) }
            b.flap(from: 0.75, to: 1.85)
            b.flap(from: 2.6, to: 4.0)
        }
        b.fin([
            WingStation(0.05, 8.60, 1.20, 0, 0.09), WingStation(0.52, 7.20, 2.65, 0, 0.06),
            WingStation(0.68, 7.86, 2.02, 0, 0.09), WingStation(1.72, 8.40, 1.36, 0, 0.08),
        ], tip: .round(0.46, bias: 0.5))
        b.gearLeg(top: Float3(0, -0.20, 8.2), axle: Float3(0, -0.98, 8.55), wheel: 0.16, width: 0.13, fold: .aft, strut: 0.04, door: 0)
        b.wingMark(.usStarBar, x: -4.5, size: 0.55, upper: true)
        b.wingMark(.usStarBar, x: 4.5, size: 0.55, upper: false)
        b.sideMarks(.usStarBar, s: 7.05, y: 0.05, size: 0.38)
    }

    // Light and slender: small round cowling, long framed canopy, pointed tail cone behind the rudder.
    static func a6m5(_ b: inout AirframeBuilder) {
        b.origin = 2.70
        b.spinner(to: 0.66, radius: 0.27, power: 0.6, paint: Paint(0x5A2A22, gloss: 0.3))
        b.propeller(s: 0.45, radius: 1.52, blades: 3, chord: 0.28, paint: Paint(0x5A2A22, gloss: 0.3), tip: Paint(0xD8B32A))
        b.fuselage = b.body([
            Section(0.62, 0.44, -0.48, 0.92),
            Section(0.9, 0.53, -0.58, 1.10),
            Section(1.7, 0.56, -0.62, 1.14),
            Section(2.05, 0.54, -0.60, 1.08),
            Section(2.9, 0.58, -0.64, 1.04),
            Section(4.0, 0.58, -0.62, 0.98),
            Section(5.4, 0.54, -0.50, 0.80),
            Section(7.0, 0.40, -0.26, 0.50),
            Section(8.3, 0.24, -0.06, 0.22),
            Section(9.12, 0.08, 0.08, 0.0),
        ], front: .open(depth: 0.45, lip: 0.04), back: .tip(0.9),
           bands: [Band(from: 0.3, to: 1.95, paint: Paint(0x23272B, gloss: 0.3))], around: 32)
        b.radialEngine(s: 1.0, radius: 0.45, cylinders: 7)
        b.canopy([
            Section(2.55, 0.52, 0.52, 0.42), Section(3.05, 1.00, 0.30, 0.66, mid: 0.58, square: 2.6),
            Section(3.7, 1.10, 0.30, 0.72, mid: 0.60, square: 2.3), Section(4.6, 1.02, 0.30, 0.66, mid: 0.58, square: 2.2),
            Section(5.7, 0.52, 0.40, 0.30),
        ], front: .tip(0.85), arches: [3.05, 3.42, 3.80, 4.18, 4.60, 5.02],
           rails: [AirframeBuilder.Rail(degrees: 0, from: 2.65, to: 5.4), AirframeBuilder.Rail(degrees: 55, from: 2.75, to: 5.3)],
           frameWidth: 0.035, frame: Paint(0x2B4231, gloss: 0.2))
        b.crew(s: 3.95, y: 0.56, width: 0.62)
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 1.98, 2.52, -0.46, 0.145), WingStation(0.6, 2.02, 2.42, -0.41, 0.14),
                WingStation(5.50, 2.34, 1.14, 0.08, 0.10),
            ], tip: .round(0.72))
            b.wing([WingStation(0, 7.02, 1.26, 0.22, 0.09), WingStation(2.10, 7.32, 0.76, 0.22, 0.08)], tip: .round(0.40), camber: 0)
            b.stacks(x: 0.52, y: -0.05, from: 1.85, to: 2.05, count: 2, drop: 0.35)
            b.gun(x: 2.15, y: b.mainWing.at(2.15).y, from: 2.6, to: 1.72, radius: 0.026)
            b.gun(x: 2.42, y: b.mainWing.at(2.42).y, from: 2.6, to: 1.92, radius: 0.018)
            b.gearLeg(top: Float3(1.75, -0.36, 2.35), axle: Float3(1.75, -1.72, 2.12), wheel: 0.30, width: 0.17, fold: .inward)
            b.flap(from: 0.6, to: 2.3)
        }
        b.fin([
            WingStation(0.10, 7.95, 0.68, 0, 0.09), WingStation(0.42, 6.55, 2.20, 0, 0.05),
            WingStation(0.58, 7.12, 1.66, 0, 0.09), WingStation(1.50, 7.72, 1.00, 0, 0.08),
        ], tip: .round(0.42, bias: 0.5))
        b.hoodMast(Float3(0, 0.90, 4.50), Float3(0, 1.65, 4.75), 0.022, 0.010, Paint(0x2B4231))
        b.gearLeg(top: Float3(0, -0.10, 7.2), axle: Float3(0, -0.62, 7.5), wheel: 0.12, width: 0.10, fold: .aft, strut: 0.03, door: 0)
        for x: Float in [-3.9, 3.9] {
            b.wingMark(.japaneseDiscWhite, x: x, size: 0.56, upper: true)
            b.wingMark(.japaneseDisc, x: x, size: 0.50, upper: false)
        }
        b.sideMarks(.japaneseDiscWhite, s: 6.0, y: 0.06, size: 0.36)
    }

    // Straight leading edge, tapered trailing edge, small wing for the size of the engine, four blades.
    static func ki84(_ b: inout AirframeBuilder) {
        b.origin = 2.95
        b.spinner(to: 0.74, radius: 0.30, power: 0.58, paint: Paint(0x4A4C31, gloss: 0.25))
        b.propeller(s: 0.48, radius: 1.55, blades: 4, chord: 0.30, paint: Paint(0x4A2F24, gloss: 0.3))
        b.fuselage = b.body([
            Section(0.70, 0.52, -0.54, 1.04),
            Section(1.0, 0.60, -0.64, 1.20),
            Section(2.0, 0.62, -0.70, 1.24),
            Section(2.5, 0.60, -0.70, 1.16),
            Section(3.4, 0.62, -0.72, 1.06),
            Section(4.6, 0.64, -0.66, 0.96),
            Section(6.2, 0.56, -0.50, 0.76),
            Section(7.8, 0.44, -0.26, 0.48),
            Section(9.45, 0.30, 0.02, 0.14),
        ], front: .open(depth: 0.45, lip: 0.04), around: 32)
        b.radialEngine(s: 1.05, radius: 0.50)
        // Oil cooler under the cowling, supercharger intake above it.
        b.body([Section(1.55, -0.52, -0.86, 0.46), Section(2.1, -0.45, -0.88, 0.48), Section(2.8, -0.45, -0.74, 0.34)],
               front: .open(depth: 0.3, lip: 0.02), back: .open(depth: 0.2, lip: 0.02), around: 20)
        b.body([Section(1.0, 0.76, 0.50, 0.22), Section(1.5, 0.76, 0.45, 0.26), Section(2.3, 0.62, 0.45, 0.16)], front: .open(depth: 0.25, lip: 0.02), around: 16)
        b.canopy([
            Section(3.05, 0.58, 0.58, 0.40), Section(3.55, 1.06, 0.35, 0.68, mid: 0.62, square: 2.5),
            Section(4.15, 1.16, 0.35, 0.74, mid: 0.64, square: 2.2), Section(4.9, 1.05, 0.35, 0.64, mid: 0.64), Section(5.8, 0.60, 0.45, 0.26),
        ], front: .tip(0.85), arches: [3.58, 4.70], rails: [AirframeBuilder.Rail(degrees: 34, from: 3.15, to: 3.58)], frame: Paint(0x4A4C31, gloss: 0.15))
        b.crew(s: 4.40, y: 0.64, width: 0.62)
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 2.32, 2.58, -0.52, 0.15), WingStation(0.6, 2.34, 2.46, -0.46, 0.15),
                WingStation(5.62, 2.52, 1.12, 0.06, 0.095),
            ], tip: .round(0.58, bias: 0.38))
            b.wing([WingStation(0, 7.60, 1.18, 0.30, 0.09), WingStation(2.15, 7.86, 0.72, 0.30, 0.08)], tip: .round(0.38), camber: 0)
            b.stacks(x: 0.58, y: 0.02, from: 1.90, to: 2.35, count: 4, drop: 0.2)
            b.gun(x: 2.05, y: b.mainWing.at(2.05).y, from: 2.9, to: 1.90, radius: 0.03)
            b.gearLeg(top: Float3(1.72, -0.40, 2.75), axle: Float3(1.72, -1.72, 2.45), wheel: 0.33, width: 0.18, fold: .inward)
            b.flap(from: 0.65, to: 2.7)
        }
        b.fin([
            WingStation(0.0, 9.00, 0.62, 0, 0.10), WingStation(0.44, 7.50, 2.38, 0, 0.05),
            WingStation(0.64, 8.10, 1.82, 0, 0.09), WingStation(1.64, 8.72, 1.12, 0, 0.08),
        ], tip: .round(0.36, bias: 0.5))
        b.gearLeg(top: Float3(0, -0.12, 8.0), axle: Float3(0, -0.68, 8.3), wheel: 0.14, width: 0.11, fold: .aft, strut: 0.035, door: 0)
        for x: Float in [-3.8, 3.8] {
            b.wingMark(.japaneseDiscWhite, x: x, size: 0.55, upper: true)
            b.wingMark(.japaneseDisc, x: x, size: 0.50, upper: false)
        }
        b.sideMarks(.japaneseDiscWhite, s: 6.6, y: 0.06, size: 0.36)
    }
}
