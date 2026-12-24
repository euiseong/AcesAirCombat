import simd

/// Flown by the computer only, and mostly seen from outside gun range: fewer fittings.
extension AircraftShapes {
    static let bombers: [Description] = [
        ("b17g", Livery(.twoTone, upper: Paint(0x4A4833, gloss: 0.12), under: Paint(0x7D8386, gloss: 0.12), edge: -0.35, scale: 3), b17g),
        ("g4m", Livery(.twoTone, upper: Paint(0x33452F, gloss: 0.18), under: Paint(0xA3A79B, gloss: 0.2), edge: -0.25, scale: 3), g4m),
        ("b29", Livery(.plain, upper: .bareMetal), b29),
        ("b52d", Livery(.blotches, upper: Paint(0xA08A66, gloss: 0.16), second: Paint(0x55653F, gloss: 0.16),
                        third: Paint(0x34432F, gloss: 0.16), under: Paint(0x17181A, gloss: 0.45), edge: 0.35, scale: 6.5), b52d),
    ]

    /// Radial engine in a round cowling that fairs into the wing, with its propeller.
    private static func radialNacelle(
        _ b: inout AirframeBuilder, x: Float, y: Float, s: Float, radius: Float, to end: Float,
        prop: Float, blades: Int, chord: Float, chin: Float = 0, drop: Float = 0, tipY: Float? = nil
    ) {
        let length = end - s
        b.body([
            Section(s, y + radius * 0.88, y - radius * 0.88 - chin, radius * 1.76, mid: y, x: x),
            Section(s + radius * 0.6, y + radius, y - radius - chin, radius * 2, mid: y, x: x),
            Section(s + radius * 2.0, y + radius * 0.98, y - radius - chin * 0.9, radius * 1.98, mid: y, x: x),
            Section(s + length * 0.62, y + radius * 0.55, y - radius * 0.85 - drop, radius * 1.5, x: x),
            Section(end, tipY ?? y, tipY ?? y, 0, x: x),
        ], front: .open(depth: 0.5, lip: 0.06), back: .tip(0.8), around: 24, spacing: 0.6)
        b.radialEngine(x: x, y: y, s: s + 0.48, radius: radius * 0.82)
        b.spinner(from: s - 0.38, to: s + 0.05, radius: 0.16, x: x, y: y, paint: .dullMetal)
        b.propeller(x: x, y: y, s: s - 0.12, radius: prop, blades: blades, chord: chord, hub: 0.07)
    }

    /// Low dome with two barrels, seen from above or below.
    private static func turret(_ b: inout AirframeBuilder, s: Float, y: Float, radius: Float, up: Bool, aft: Bool, paint: Paint) {
        b.ball(Float3(0, y, s), radius, paint)
        let height = y + (up ? 1 : -1) * radius * 0.45
        for x: Float in [-0.16, 0.16] {
            b.gun(x: x, y: height, from: s, to: s + (aft ? 1 : -1) * (radius + 0.85), radius: 0.035)
        }
    }

    // Tail that sweeps up from a huge dorsal fin, low wing, turrets above, below and in the chin.
    static func b17g(_ b: inout AirframeBuilder) {
        b.origin = 8.0
        b.fuselage = b.body([
            Section(0.95, 0.66, -0.80, 1.46), Section(2.0, 0.92, -1.05, 1.84), Section(3.4, 1.12, -1.20, 2.10),
            Section(6.0, 1.24, -1.28, 2.26), Section(9.0, 1.26, -1.28, 2.28), Section(12.0, 1.20, -1.16, 2.18),
            Section(15.0, 1.04, -0.86, 1.80), Section(18.0, 0.84, -0.46, 1.26), Section(21.0, 0.62, -0.12, 0.78),
            Section(22.66, 0.48, 0.02, 0.44),
        ], around: 36, spacing: 0.8)
        b.canopy([Section(0, -0.08, -0.08, 0), Section(1.0, 0.68, -0.82, 1.48), Section(1.2, 0.60, -0.70, 1.30)],
                 front: .tip(0.52), back: .flat, arches: [0.55], rails: [AirframeBuilder.Rail(degrees: 0, from: 0.1, to: 1.0)], frame: Paint(0x4A4833))
        b.topPatch(from: 0.95, to: 1.06, y: 0.6, width: 1.5, .cockpit)
        // Stepped cockpit.
        b.canopy([
            Section(3.05, 1.06, 1.06, 0.9), Section(3.75, 1.74, 0.8, 1.45, mid: 1.10, square: 3), Section(4.75, 1.80, 0.8, 1.50, mid: 1.10, square: 2.8),
            Section(4.95, 1.70, 0.8, 1.40, mid: 1.10, square: 2.6),
        ], front: .tip(0.9), back: .flat, arches: [3.78, 4.3], rails: [AirframeBuilder.Rail(degrees: 0, from: 3.2, to: 4.8), AirframeBuilder.Rail(degrees: 40, from: 3.2, to: 4.8)],
           frameWidth: 0.09, frame: Paint(0x4A4833, gloss: 0.12))
        b.body([Section(4.55, 1.80, 0.8, 1.48, mid: 1.12, square: 2.6), Section(6.4, 1.62, 0.8, 1.30, mid: 1.10), Section(9.5, 1.26, 0.8, 0.9)], around: 24, spacing: 0.8)
        turret(&b, s: 5.35, y: 1.72, radius: 0.46, up: true, aft: false, paint: Paint(0x39444A, gloss: 0.6))
        turret(&b, s: 11.3, y: -1.36, radius: 0.55, up: false, aft: true, paint: Paint(0x6A7073, gloss: 0.3))
        b.body([Section(0.75, -0.72, -1.18, 0.62), Section(1.3, -0.70, -1.42, 0.86, mid: -1.1), Section(2.0, -0.8, -1.30, 0.70)],
               front: .tip(0.5), around: 20)
        for x: Float in [-0.2, 0.2] { b.gun(x: x, y: -1.16, from: 1.2, to: 0.12, radius: 0.03) }
        for x: Float in [-0.12, 0.12] { b.gun(x: x, y: 0.22, from: 22.3, to: 23.2, radius: 0.03) }
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 5.35, 6.10, -0.66, 0.17), WingStation(1.1, 5.55, 5.80, -0.60, 0.17), WingStation(15.81, 7.95, 2.35, 0.55, 0.11),
            ], tip: .round(1.7, bias: 0.45))
            b.wing([WingStation(0, 17.15, 3.70, 0.36, 0.11), WingStation(6.55, 18.35, 1.75, 0.36, 0.09)], tip: .round(1.2), camber: 0)
            radialNacelle(&b, x: 3.35, y: -0.34, s: 4.05, radius: 0.70, to: 11.0, prop: 1.77, blades: 3, chord: 0.36, drop: 0.25, tipY: -0.45)
            radialNacelle(&b, x: 6.95, y: -0.08, s: 4.70, radius: 0.70, to: 10.2, prop: 1.77, blades: 3, chord: 0.36, tipY: -0.12)
            b.probe(Float3(0.85, 0.30, 13.5), Float3(1.45, 0.26, 13.95), 0.03, 0.03, .gunMetal)   // waist gun
            b.gearLeg(top: Float3(3.35, -0.75, 6.2), axle: Float3(3.35, -2.75, 6.0), wheel: 0.70, width: 0.42, fold: .forward, strut: 0.10)
            b.flap(from: 1.4, to: 6.2)
        }
        b.fin([
            WingStation(0.30, 15.0, 6.60, 0, 0.03), WingStation(1.02, 13.4, 8.30, 0, 0.03), WingStation(1.45, 15.4, 6.25, 0, 0.05),
            WingStation(2.2, 17.05, 4.55, 0, 0.08), WingStation(4.45, 18.55, 2.45, 0, 0.08),
        ], tip: .round(1.0, bias: 0.45))
        b.gearLeg(top: Float3(0, -0.30, 18.4), axle: Float3(0, -1.15, 18.9), wheel: 0.33, width: 0.22, fold: .aft, strut: 0.06, door: 0)
        b.wingMark(.usStarBar, x: -11.0, size: 0.95, upper: true)
        b.wingMark(.usStarBar, x: 11.0, size: 0.95, upper: false)
        b.sideMarks(.usStarBar, s: 14.9, y: 0.10, size: 0.62)
    }

    // Fat cigar with glass at both ends, two engines, mid wing.
    static func g4m(_ b: inout AirframeBuilder) {
        b.origin = 7.0
        b.fuselage = b.body([
            Section(1.55, 0.70, -0.86, 1.48), Section(3.0, 1.00, -1.16, 1.92), Section(5.0, 1.16, -1.30, 2.14),
            Section(8.0, 1.20, -1.32, 2.18), Section(11.0, 1.16, -1.16, 2.06), Section(14.0, 1.04, -0.82, 1.72),
            Section(16.5, 0.92, -0.42, 1.30), Section(18.35, 0.82, -0.12, 0.96),
        ], around: 36, spacing: 0.7)
        let frame = Paint(0x33452F, gloss: 0.18)
        b.canopy([Section(0, -0.16, -0.16, 0), Section(1.6, 0.72, -0.88, 1.50), Section(1.8, 0.6, -0.7, 1.30)],
                 front: .tip(0.55), back: .flat, arches: [0.45, 1.0],
                 rails: [0, 45, 90, 135].map { AirframeBuilder.Rail(degrees: $0, from: 0.1, to: 1.6) }, frame: frame)
        b.canopy([Section(18.2, 0.7, 0.0, 0.8), Section(18.35, 0.83, -0.13, 0.97), Section(19.97, 0.36, 0.36, 0)],
                 front: .flat, back: .tip(0.6), arches: [18.9, 19.4],
                 rails: [0, 60, 120].map { AirframeBuilder.Rail(degrees: $0, from: 18.35, to: 19.85) }, frame: frame)
        b.canopy([
            Section(2.75, 0.92, 0.92, 0.7), Section(3.5, 1.52, 0.6, 1.26, mid: 0.95, square: 2.8), Section(4.8, 1.60, 0.6, 1.28, mid: 0.95, square: 2.6),
            Section(6.4, 1.16, 0.8, 0.8),
        ], front: .tip(0.9), arches: [3.5, 4.1, 4.8, 5.4],
           rails: [AirframeBuilder.Rail(degrees: 0, from: 2.95, to: 6.2), AirframeBuilder.Rail(degrees: 50, from: 2.95, to: 6.0)], frameWidth: 0.07, frame: frame)
        b.crew(s: 4.2, y: 1.02, width: 1.1, length: 2.4)
        // Dorsal blister.
        b.canopy([Section(8.0, 1.10, 1.10, 0.5), Section(8.9, 1.62, 0.8, 0.84, mid: 1.1), Section(10.0, 1.12, 1.0, 0.5)],
                 front: .tip(0.6), back: .tip(0.6), arches: [8.6, 9.2], frame: frame)
        b.gun(x: 0, y: 0.36, from: 19.6, to: 20.7, radius: 0.035)
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 5.05, 4.85, -0.30, 0.155), WingStation(1.05, 5.18, 4.62, -0.24, 0.155), WingStation(12.445, 6.50, 1.75, 0.68, 0.10),
            ], tip: .round(1.3, bias: 0.42))
            b.wing([WingStation(0, 15.75, 2.55, 0.84, 0.10), WingStation(4.55, 16.55, 1.15, 0.84, 0.08)], tip: .round(0.85), camber: 0)
            radialNacelle(&b, x: 3.0, y: -0.10, s: 3.75, radius: 0.70, to: 10.3, prop: 1.70, blades: 3, chord: 0.34, drop: 0.12, tipY: -0.05)
            b.body([Section(11.6, 0.30, 0.30, 0.3, x: 0.92), Section(12.3, 0.62, -0.05, 0.5, x: 0.96), Section(13.1, 0.30, 0.30, 0.3, x: 0.86)],
                   front: .tip(0.6), back: .tip(0.6), paint: Paint(0x39444A, gloss: 0.6), around: 16)
            b.gearLeg(top: Float3(3.0, -0.70, 6.0), axle: Float3(3.0, -2.35, 5.7), wheel: 0.62, width: 0.36, fold: .aft, strut: 0.09)
            b.flap(from: 1.3, to: 6.0)
        }
        b.fin([
            WingStation(0.40, 14.6, 4.70, 0, 0.03), WingStation(0.98, 14.6, 4.80, 0, 0.03), WingStation(1.45, 16.0, 3.45, 0, 0.08),
            WingStation(3.75, 17.45, 1.75, 0, 0.08),
        ], tip: .round(0.8, bias: 0.45))
        b.gearLeg(top: Float3(0, -0.50, 15.6), axle: Float3(0, -1.05, 15.9), wheel: 0.24, width: 0.16, fold: .aft, strut: 0.05, door: 0)
        for x: Float in [-8.6, 8.6] {
            b.wingMark(.japaneseDiscWhite, x: x, size: 0.95, upper: true)
            b.wingMark(.japaneseDisc, x: x, size: 0.90, upper: false)
        }
        b.sideMarks(.japaneseDiscWhite, s: 13.9, y: 0.12, size: 0.62)
    }

    // Smooth tube with a glazed hemispherical nose, long slender wing, tall rounded fin.
    static func b29(_ b: inout AirframeBuilder) {
        b.origin = 11.3
        b.fuselage = b.body([
            Section(1.75, 1.18, -1.22, 2.38), Section(3.2, 1.40, -1.42, 2.82), Section(5.0, 1.46, -1.46, 2.92),
            Section(18.5, 1.46, -1.46, 2.92), Section(21.5, 1.44, -1.14, 2.56), Section(24.5, 1.34, -0.62, 1.90),
            Section(27.5, 1.16, -0.06, 1.16), Section(29.3, 1.02, 0.20, 0.86), Section(30.18, 0.84, 0.32, 0.60),
        ], around: 40, spacing: 0.9)
        b.canopy([Section(0, -0.10, -0.10, 0), Section(1.8, 1.20, -1.24, 2.42), Section(2.0, 1.1, -1.1, 2.2)],
                 front: .tip(0.5), back: .flat, arches: [0.25, 0.75, 1.3, 1.8],
                 rails: [0, 30, 60, 90, 125].map { AirframeBuilder.Rail(degrees: $0, from: 0.12, to: 1.8) }, frameWidth: 0.06, frame: Paint(0x8F9496, gloss: 0.5))
        // Panes over the flight deck.
        b.canopy([Section(1.80, 1.10, 0.6, 1.9, mid: 0.72), Section(2.5, 1.38, 0.6, 2.2, mid: 0.75), Section(3.4, 1.40, 0.6, 2.4, mid: 0.75), Section(3.8, 1.36, 0.7, 2.3, mid: 0.75)],
                 front: .flat, back: .flat, arches: [2.4, 3.0], rails: [AirframeBuilder.Rail(degrees: 25, from: 1.95, to: 3.4)], frameWidth: 0.07)
        for (s, up, aft) in [(5.6, true, false), (18.2, true, true), (6.4, false, false), (20.6, false, true)] as [(Float, Bool, Bool)] {
            let y = up ? b.fuselage.shape(at: s)[0] : b.fuselage.shape(at: s)[1]
            turret(&b, s: s, y: y - (up ? 0.12 : -0.12), radius: 0.50, up: up, aft: aft, paint: Paint(0x4A4833, gloss: 0.25))
        }
        for x: Float in [-0.14, 0.14] { b.gun(x: x, y: 0.55, from: 29.9, to: 30.9, radius: 0.035) }
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 8.95, 5.75, -0.55, 0.20), WingStation(1.4, 9.15, 5.45, -0.44, 0.19), WingStation(8.9, 10.10, 4.05, 0.14, 0.15),
                WingStation(21.525, 11.55, 2.25, 1.12, 0.10),
            ], tip: .round(1.5, bias: 0.42))
            b.wing([WingStation(0, 23.35, 3.75, 0.62, 0.11), WingStation(6.55, 24.35, 1.95, 0.62, 0.09)], tip: .round(1.1), camber: 0)
            radialNacelle(&b, x: 4.45, y: -0.42, s: 6.55, radius: 0.82, to: 15.9, prop: 2.52, blades: 4, chord: 0.42, chin: 0.42, drop: 0.45, tipY: -0.30)
            radialNacelle(&b, x: 8.90, y: -0.08, s: 7.25, radius: 0.82, to: 13.9, prop: 2.52, blades: 4, chord: 0.42, chin: 0.42, drop: 0.20, tipY: 0.10)
            b.gearLeg(top: Float3(4.45, -1.20, 11.6), axle: Float3(4.45, -2.80, 11.8), wheel: 0.71, width: 0.40, fold: .forward, strut: 0.13, wheels: 2, door: 0.6)
            b.flap(from: 1.7, to: 9.6)
        }
        b.fin([
            WingStation(0.80, 18.4, 10.50, 0, 0.02), WingStation(1.40, 18.8, 10.05, 0, 0.02), WingStation(2.10, 21.9, 6.95, 0, 0.05),
            WingStation(3.00, 23.5, 5.30, 0, 0.09), WingStation(5.30, 24.95, 3.10, 0, 0.09),
        ], tip: .round(1.3, bias: 0.42))
        b.gearLeg(top: Float3(0, -1.30, 3.9), axle: Float3(0, -3.05, 3.7), wheel: 0.46, width: 0.26, fold: .aft, strut: 0.10, wheels: 2, door: 0.5)
        b.wingMark(.usStarBarRed, x: -15.0, size: 1.05, upper: true)
        b.wingMark(.usStarBarRed, x: 15.0, size: 1.05, upper: false)
        b.sideMarks(.usStarBarRed, s: 22.6, y: 0.25, size: 0.70)
    }

    // Slab-sided, shoulder wing swept 35 degrees, eight jets in four twin pods, very tall fin.
    static func b52d(_ b: inout AirframeBuilder) {
        b.origin = 21.0
        b.fuselage = b.body([
            Section(0, -0.35, -0.35, 0), Section(1.6, 0.62, -1.25, 1.86, square: 2.1), Section(3.6, 1.35, -1.68, 2.62, square: 2.3),
            Section(6.0, 1.78, -1.82, 2.94, square: 2.7), Section(10.0, 1.88, -1.88, 3.02, square: 3.2), Section(31.0, 1.88, -1.86, 3.02, square: 3.2),
            Section(36.0, 1.84, -1.42, 2.76, square: 2.9), Section(41.0, 1.74, -0.68, 2.20, square: 2.6), Section(45.6, 1.58, 0.08, 1.52, square: 2.4),
            Section(47.0, 1.46, 0.28, 1.24), Section(47.73, 1.22, 0.52, 0.84),
        ], front: .tip(0.55), bands: [Band(from: -1, to: 1.3, paint: Paint(0x1C1D1E, gloss: 0.3))], around: 40, spacing: 1.2)
        // Flight deck windows, almost flush.
        b.canopy([Section(2.3, 0.92, 0.92, 0.4), Section(3.1, 1.36, 0.5, 1.96, mid: 0.80, square: 2.4), Section(4.6, 1.72, 0.4, 2.56, mid: 0.72, square: 2.6),
                  Section(4.9, 1.70, 0.5, 2.5, mid: 0.72, square: 2.6)],
                 front: .tip(0.85), back: .flat, arches: [3.1, 3.75, 4.5], rails: [AirframeBuilder.Rail(degrees: 0, from: 2.5, to: 4.6), AirframeBuilder.Rail(degrees: 35, from: 2.5, to: 4.6)],
                 frameWidth: 0.14, frame: Paint(0x34432F, gloss: 0.16))
        b.topPatch(from: 2.4, to: 4.85, y: 1.2, width: 2.5, depth: 0.7, .cockpit)
        for (x, y) in [(-0.16, 0.75), (0.16, 0.75), (-0.16, 1.02), (0.16, 1.02)] as [(Float, Float)] { b.gun(x: x, y: y, from: 47.5, to: 48.5, radius: 0.04) }
        let pod = Paint(0x17181A, gloss: 0.4)
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 11.20, 9.70, 1.38, 0.14), WingStation(1.5, 12.40, 9.05, 1.38, 0.13), WingStation(16.0, 23.25, 5.85, 1.62, 0.10),
                WingStation(28.195, 32.45, 3.55, 2.05, 0.08),
            ], tip: .round(0.7, bias: 0.6), camber: 0.01)
            b.wing([WingStation(0, 38.10, 6.00, 0.95, 0.10), WingStation(7.92, 43.85, 2.30, 0.95, 0.08)], tip: .round(0.4, bias: 0.6), camber: 0)
            for x: Float in [10.3, 18.2] {
                let le = b.mainWing.at(x).s, y = b.mainWing.at(x).y - 1.62
                for side: Float in [-0.66, 0.66] {
                    b.body([
                        Section(le - 4.3, y + 0.52, y - 0.54, 1.06, x: x + side), Section(le - 3.6, y + 0.62, y - 0.68, 1.28, x: x + side),
                        Section(le - 1.8, y + 0.60, y - 0.66, 1.26, x: x + side), Section(le + 0.5, y + 0.36, y - 0.38, 0.76, x: x + side),
                    ], front: .open(depth: 0.8, lip: 0.06), back: .open(depth: 0.5, lip: 0.03), paint: pod, around: 22, spacing: 0.8)
                }
                b.fin([WingStation(y + 1.60, le + 0.1, 4.2, x, 0.06), WingStation(y + 0.05, le - 3.1, 4.4, x, 0.08)], tip: .square, paint: pod)
            }
            // The large outboard tanks of this model.
            b.tank(x: 23.6, y: b.mainWing.at(23.6).y - 1.25, from: 23.9, to: 34.0, radius: 0.72, paint: pod)
            b.fin([WingStation(b.mainWing.at(23.6).y, 29.6, 2.6, 23.6, 0.06), WingStation(b.mainWing.at(23.6).y - 0.9, 28.4, 3.0, 23.6, 0.06)], tip: .square, paint: pod)
            for s: Float in [14.2, 29.4] {
                b.gearLeg(top: Float3(0.75, -1.55, s), axle: Float3(1.30, -3.05, s), wheel: 0.70, width: 0.40, fold: s < 20 ? .aft : .forward, strut: 0.15, wheels: 2, door: 0.7)
            }
            b.flap(from: 1.8, to: 14.5)
        }
        b.fin([
            WingStation(1.20, 33.5, 11.6, 0, 0.03), WingStation(2.10, 35.8, 9.5, 0, 0.08), WingStation(11.15, 42.3, 4.85, 0, 0.07),
        ], tip: .round(0.35, bias: 0.6))
        b.wingMark(.usStarBarRed, x: -21.0, size: 1.2, upper: true)
        b.sideMarks(.usStarBarRed, s: 35.0, y: 0.35, size: 0.80)
    }
}
