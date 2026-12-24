import simd

extension AircraftShapes {
    private static let jungle = Livery(
        .blotches, upper: Paint(0xA08A66, gloss: 0.16), second: Paint(0x55653F, gloss: 0.16),
        third: Paint(0x34432F, gloss: 0.16), under: Paint(0xBFC1BB, gloss: 0.2), edge: -0.35, scale: 2.6
    )

    static let vietnam: [Description] = [
        ("f4e", jungle, f4e),
        ("f8e", Livery(.twoTone, upper: Paint(0xA9ADAA, gloss: 0.45), under: Paint(0xE6E6E2, gloss: 0.45), edge: -0.15), f8e),
        ("f105d", jungle, f105d),
        ("mig17f", Livery(.blotches, upper: Paint(0x66704F, gloss: 0.2), second: Paint(0x4A5A3C, gloss: 0.2), third: Paint(0x7D7455, gloss: 0.2),
                          under: Paint(0xA9B4B6, gloss: 0.22), edge: -0.3, scale: 1.8), mig17f),
        ("mig19", Livery(.plain, upper: Paint(0xBCC0C3, gloss: 0.82)), mig19),
        ("mig21", Livery(.plain, upper: Paint(0xC0C3C5, gloss: 0.80)), mig21),
    ]

    // Drooped nose, two seats, side intakes, upturned outer wings, drooped tailplane, tail boom above the jet pipes.
    static func f4e(_ b: inout AirframeBuilder) {
        b.origin = 10.3
        let radome = Paint(0x1C1D1E, gloss: 0.2)
        b.fuselage = b.body([
            Section(0, -0.50, -0.50, 0),
            Section(1.1, -0.08, -0.86, 0.76),
            Section(2.4, 0.22, -1.02, 1.06),
            Section(3.8, 0.48, -1.08, 1.20),
            Section(5.2, 0.68, -1.06, 1.26, square: 2.2),
            Section(7.0, 0.84, -1.00, 1.30, square: 2.3),
            Section(9.0, 0.98, -0.95, 1.40, square: 2.3),
            Section(11.5, 0.98, -0.92, 1.50, square: 2.2),
            Section(13.5, 0.94, -0.72, 1.40, square: 2.1),
            Section(15.2, 0.90, -0.10, 1.05),
            Section(16.8, 0.84, 0.18, 0.66),
            Section(18.6, 0.70, 0.38, 0.26),
        ], front: .tip(0.72), bands: [Band(from: -1, to: 1.25, paint: radome)], around: 36)
        // Gun under the nose.
        b.body([
            Section(1.75, -0.88, -1.12, 0.26), Section(2.4, -0.80, -1.26, 0.38, mid: -1.0), Section(3.8, -0.75, -1.22, 0.42, mid: -1.0), Section(5.2, -0.80, -1.05, 0.30),
        ], front: .open(depth: 0.25, lip: 0.02), around: 18)
        b.canopy([
            Section(3.75, 0.44, 0.44, 0.44), Section(4.55, 1.04, 0.35, 0.84, mid: 0.60, square: 2.5),
            Section(5.3, 1.26, 0.40, 0.94, mid: 0.68, square: 2.3), Section(6.9, 1.36, 0.50, 0.94, mid: 0.80, square: 2.3),
            Section(7.7, 1.26, 0.55, 0.84, mid: 0.84), Section(9.2, 0.96, 0.70, 0.40),
        ], front: .tip(0.95), arches: [4.58, 5.75, 6.05, 7.55], rails: [AirframeBuilder.Rail(degrees: 32, from: 3.85, to: 4.58)],
           frameWidth: 0.10, frame: Paint(0x55653F, gloss: 0.16))
        b.crew(s: 5.45, y: 0.72, width: 0.74, helmet: Paint(0xD9D9D4, gloss: 0.4))
        b.crew(s: 7.15, y: 0.84, width: 0.74, helmet: Paint(0xD9D9D4, gloss: 0.4))
        b.mirrored { b in
            // Intake and engine bay, one long duct from the ramp to the nozzle.
            b.body([
                Section(5.45, 0.52, -0.78, 0.78, square: 4, x: 1.07, rakeX: 0.35, rakeY: 0.18),
                Section(6.6, 0.58, -0.90, 0.98, square: 3.6, x: 1.00),
                Section(8.6, 0.62, -0.95, 1.16, square: 3.2, x: 0.88),
                Section(11.0, 0.62, -0.95, 1.22, square: 2.8, x: 0.80),
                Section(13.2, 0.60, -0.90, 1.24, square: 2.4, x: 0.72),
                Section(15.0, 0.34, -0.82, 1.12, x: 0.64),
            ], front: .open(depth: 0.9, lip: 0.03), around: 28)
            // Splitter ramp that stands off the fuselage.
            b.block(
                [Float3(0.66, -0.72, 4.75), Float3(0.70, -0.72, 4.75), Float3(0.76, -0.80, 6.2), Float3(0.60, -0.80, 6.2)],
                [Float3(0.66, 0.42, 4.95), Float3(0.70, 0.42, 4.95), Float3(0.76, 0.54, 6.2), Float3(0.60, 0.54, 6.2)], b.livery.second
            )
            b.body([Section(14.9, radius: 0.54, x: 0.64, y: -0.25), Section(15.9, radius: 0.46, x: 0.62, y: -0.24)],
                   back: .open(depth: 0.6, lip: 0.03), paint: .hotMetal, around: 24)
            b.burner(x: 0.62, y: -0.24, s: 15.9, radius: 0.43, length: 4.6)
            b.mainWing = b.wing([
                WingStation(0, 6.75, 7.10, -0.84, 0.055), WingStation(1.30, 8.35, 5.75, -0.84, 0.055),
                WingStation(4.20, 11.97, 2.70, -0.80, 0.045), WingStation(4.24, 11.72, 2.96, -0.79, 0.045), WingStation(5.855, 13.72, 1.62, -0.45, 0.04),
            ], tip: .round(0.16, bias: 0.6), camber: 0.004)
            b.wing([
                WingStation(0.30, 15.50, 2.45, 0.38, 0.05), WingStation(2.70, 17.35, 1.15, -0.65, 0.045),
            ], tip: .round(0.12, bias: 0.6), camber: 0)
            b.pylon(x: 2.10, s: 10.35, chord: 1.9, drop: 0.55)
            b.pylon(x: 3.35, s: 12.0, chord: 1.5, drop: 0.45)
            b.gearLeg(top: Float3(2.65, -0.92, 11.4), axle: Float3(2.65, -1.86, 11.6), wheel: 0.38, width: 0.22, fold: .inward, strut: 0.075)
            b.flap(from: 1.4, to: 4.0)
        }
        b.fin([
            WingStation(0.55, 12.0, 6.75, 0, 0.03), WingStation(1.05, 13.95, 4.85, 0, 0.04), WingStation(2.72, 16.55, 2.62, 0, 0.035),
        ], tip: .round(0.18, bias: 0.75))
        b.body([Section(17.1, 2.62, 2.62, 0), Section(17.9, 2.74, 2.50, 0.18), Section(19.2, 2.70, 2.53, 0.13)], front: .tip(0.6), around: 14)
        b.gearLeg(top: Float3(0, -0.95, 4.35), axle: Float3(0, -1.98, 4.45), wheel: 0.24, width: 0.13, fold: .aft, strut: 0.065, wheels: 2)
        b.wingMark(.usStarBarRed, x: -3.4, chord: 0.5, size: 0.42, upper: true)
        b.wingMark(.usStarBarRed, x: 3.4, chord: 0.5, size: 0.42, upper: false)
        for sign: Float in [1, -1] {
            b.marks.append(Mark(kind: .usStarBarRed, center: Float3(sign * 1.42, -0.06, 9.4), u: Float3(0, 0, -sign * 0.30), v: Float3(0, 0.30, 0), depth: 0.4))
        }
    }

    // Slab-sided, intake under a pointed nose, high wing with a saw tooth, low tailplane.
    static func f8e(_ b: inout AirframeBuilder) {
        b.origin = 8.9
        let white = Paint(0xE6E6E2, gloss: 0.45)
        b.fuselage = b.body([
            Section(1.35, 0.12, -0.74, 0.92, square: 2.6, rakeY: 0.12),
            Section(2.2, 0.42, -0.94, 1.12, square: 2.6),
            Section(3.4, 0.68, -1.04, 1.24, square: 2.7),
            Section(5.0, 0.90, -1.08, 1.34, square: 2.8),
            Section(7.0, 1.00, -1.08, 1.42, square: 3),
            Section(9.5, 1.00, -1.04, 1.44, square: 3),
            Section(12.0, 0.92, -0.92, 1.40, square: 2.8),
            Section(14.0, 0.80, -0.74, 1.26, square: 2.4),
            Section(16.2, 0.62, -0.42, 1.02),
        ], front: .open(depth: 1.0, lip: 0.04), back: .open(depth: 0.7, lip: 0.04),
           bands: [Band(from: 15.5, to: 17, paint: .hotMetal)], around: 36)
        b.body([
            Section(0, 0.14, 0.14, 0), Section(1.0, 0.40, -0.18, 0.60), Section(1.9, 0.54, -0.20, 0.82), Section(3.2, 0.62, -0.10, 0.90),
        ], front: .tip(0.72), bands: [Band(from: -1, to: 0.95, paint: Paint(0x1C1D1E, gloss: 0.25))], around: 28)
        b.canopy([
            Section(2.65, 0.56, 0.56, 0.38), Section(3.35, 1.10, 0.40, 0.76, mid: 0.70, square: 2.4),
            Section(3.95, 1.34, 0.45, 0.84, mid: 0.78), Section(4.8, 1.30, 0.50, 0.78, mid: 0.84), Section(6.1, 0.98, 0.70, 0.36),
        ], front: .tip(0.95), arches: [3.40, 5.0], rails: [AirframeBuilder.Rail(degrees: 32, from: 2.75, to: 3.40)], frameWidth: 0.07)
        b.crew(s: 4.45, y: 0.82, width: 0.70, helmet: Paint(0xD9D9D4, gloss: 0.4))
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 6.05, 5.15, 0.99, 0.06), WingStation(0.70, 6.68, 4.68, 0.99, 0.06),
                WingStation(3.10, 8.84, 3.06, 0.78, 0.055), WingStation(3.14, 8.56, 3.36, 0.775, 0.055), WingStation(5.435, 10.62, 1.72, 0.57, 0.05),
            ], tip: .round(0.14, bias: 0.6), camber: 0.005)
            b.wing([
                WingStation(0.4, 12.75, 2.75, -0.06, 0.05), WingStation(2.77, 15.35, 0.98, 0.18, 0.045),
            ], tip: .round(0.12, bias: 0.6), camber: 0)
            // Four cannon, two ports on each side of the nose.
            b.gun(x: 0.62, y: -0.28, from: 4.4, to: 3.05, radius: 0.045)
            b.gun(x: 0.60, y: -0.52, from: 4.4, to: 3.15, radius: 0.045)
            b.fin([WingStation(-0.72, 12.3, 1.9, 0.42, 0.04), WingStation(-1.22, 12.75, 1.25, 0.62, 0.05)], tip: .square, paint: white)
            // Missile rail on the cheek.
            b.block(
                [Float3(0.62, 0.0, 5.2), Float3(1.0, 0.02, 5.4), Float3(1.0, 0.02, 7.0), Float3(0.62, 0.0, 7.2)],
                [Float3(0.62, 0.10, 5.2), Float3(1.0, 0.08, 5.4), Float3(1.0, 0.08, 7.0), Float3(0.62, 0.10, 7.2)], b.livery.upper
            )
            b.gearLeg(top: Float3(0.72, -0.80, 9.4), axle: Float3(1.42, -1.62, 9.6), wheel: 0.33, width: 0.20, fold: .aft, strut: 0.07)
            b.flap(from: 0.8, to: 3.0)
        }
        b.fin([
            WingStation(0.45, 9.8, 6.0, 0, 0.03), WingStation(1.05, 11.35, 4.35, 0, 0.045), WingStation(3.05, 13.55, 1.95, 0, 0.04),
        ], tip: .round(0.16, bias: 0.6))
        b.body([Section(15.3, 0.58, -0.38, 0.98), Section(16.61, 0.46, -0.28, 0.76)], back: .open(depth: 0.6, lip: 0.03), paint: .hotMetal, around: 24)
        b.burner(y: 0.09, s: 16.61, radius: 0.36, length: 4.2)
        b.gearLeg(top: Float3(0, -0.98, 3.8), axle: Float3(0, -1.78, 3.9), wheel: 0.24, width: 0.13, fold: .aft, strut: 0.06, wheels: 2)
        b.wingMark(.usStarBarRed, x: -3.9, chord: 0.5, size: 0.48, upper: true)
        b.wingMark(.usStarBarRed, x: 3.9, chord: 0.5, size: 0.48, upper: false)
        b.sideMarks(.usStarBarRed, s: 10.8, y: 0.0, size: 0.42)
    }

    // Very long, small swept wing with forward-swept root intakes, waisted fuselage, tall fin and a ventral fin.
    static func f105d(_ b: inout AirframeBuilder) {
        b.origin = 10.9
        b.fuselage = b.body([
            Section(0, -0.10, -0.10, 0),
            Section(1.6, 0.26, -0.44, 0.74),
            Section(3.2, 0.54, -0.72, 1.08),
            Section(5.0, 0.76, -0.94, 1.30),
            Section(7.0, 0.96, -1.02, 1.42),
            Section(9.0, 1.02, -1.02, 1.42),
            Section(11.0, 1.00, -1.00, 1.34),
            Section(13.0, 0.98, -0.96, 1.40),
            Section(15.0, 0.92, -0.88, 1.52),
            Section(17.0, 0.82, -0.74, 1.42),
            Section(18.5, 0.70, -0.62, 1.24),
        ], front: .tip(0.75), bands: [Band(from: -1, to: 1.5, paint: Paint(0x1C1D1E, gloss: 0.25))], around: 36)
        // Four-petal nozzle that doubles as the airbrake.
        b.body([Section(18.4, 0.72, -0.64, 1.30), Section(19.55, 0.56, -0.50, 1.02)], back: .open(depth: 0.7, lip: 0.05), paint: .hotMetal, around: 28)
        b.burner(y: 0.03, s: 19.5, radius: 0.46, length: 4.8)
        b.canopy([
            Section(3.75, 0.58, 0.58, 0.40), Section(4.75, 1.14, 0.45, 0.76, mid: 0.72, square: 2.4),
            Section(5.4, 1.36, 0.50, 0.84, mid: 0.80), Section(6.3, 1.32, 0.55, 0.78, mid: 0.86), Section(8.2, 1.02, 0.75, 0.40),
        ], front: .tip(0.95), arches: [4.80, 6.35], rails: [AirframeBuilder.Rail(degrees: 32, from: 3.9, to: 4.80)], frameWidth: 0.08,
           frame: Paint(0x55653F, gloss: 0.16))
        b.body([Section(6.35, 1.30, 0.6, 0.74, mid: 0.86), Section(8.0, 1.20, 0.6, 0.62, mid: 0.86), Section(13.5, 0.90, 0.5, 0.36, mid: 0.7)], around: 36)
        b.crew(s: 5.85, y: 0.82, width: 0.70, helmet: Paint(0xD9D9D4, gloss: 0.4))
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 7.95, 4.90, 0.10, 0.055), WingStation(1.40, 9.55, 3.95, 0.02, 0.055), WingStation(5.325, 13.95, 1.75, -0.22, 0.04),
            ], tip: .round(0.14, bias: 0.6), camber: 0.004)
            // Swept-forward intake: the outer lip leads.
            b.body([
                Section(9.05, 0.34, -0.34, 0.92, square: 3, x: 1.16, rakeX: -1.05), Section(10.2, 0.36, -0.40, 0.96, square: 2.8, x: 1.10, rakeX: -0.3),
                Section(12.0, 0.32, -0.40, 0.80, square: 2.6, x: 0.92), Section(13.8, 0.16, -0.26, 0.36, square: 2.4, x: 0.44),
            ], front: .open(depth: 0.9, lip: 0.03), around: 24)
            b.wing([
                WingStation(0.45, 15.35, 2.45, -0.38, 0.05), WingStation(2.66, 17.60, 1.10, -0.38, 0.045),
            ], tip: .round(0.12, bias: 0.6), camber: 0)
            b.pylon(x: 1.95, s: 10.9, chord: 1.9, drop: 0.54)
            b.pylon(x: 3.60, s: 12.6, chord: 1.4, drop: 0.44)
            b.gearLeg(top: Float3(2.15, -0.08, 12.2), axle: Float3(2.15, -2.05, 12.4), wheel: 0.40, width: 0.24, fold: .inward, strut: 0.08)
            b.flap(from: 1.5, to: 3.9)
        }
        b.gun(x: -0.34, y: 0.18, from: 3.0, to: 1.9, radius: 0.07)
        b.fin([
            WingStation(0.55, 11.6, 6.6, 0, 0.03), WingStation(1.15, 13.65, 4.65, 0, 0.045), WingStation(3.55, 16.55, 2.15, 0, 0.04),
        ], tip: .round(0.18, bias: 0.6))
        b.fin([WingStation(-0.70, 14.2, 3.0, 0, 0.03), WingStation(-1.32, 15.0, 1.9, 0, 0.04)], tip: .square)
        b.gearLeg(top: Float3(0, -0.90, 5.2), axle: Float3(0, -2.18, 5.0), wheel: 0.28, width: 0.17, fold: .forward, strut: 0.07)
        b.wingMark(.usStarBarRed, x: -3.6, chord: 0.5, size: 0.40, upper: true)
        b.wingMark(.usStarBarRed, x: 3.6, chord: 0.5, size: 0.40, upper: false)
        b.sideMarks(.usStarBarRed, s: 14.3, y: 0.10, size: 0.32)
    }

    // Long flat-sided oval rear fuselage with two jet pipes, thin wing swept 55 degrees with one big fence each.
    static func mig19(_ b: inout AirframeBuilder) {
        b.origin = 6.15
        b.fuselage = b.body([
            Section(0, 0.38, -0.40, 0.78),
            Section(0.9, 0.51, -0.55, 1.10),
            Section(2.2, 0.62, -0.68, 1.32),
            Section(3.8, 0.70, -0.73, 1.44),
            Section(5.8, 0.70, -0.72, 1.50),
            Section(7.8, 0.66, -0.66, 1.70),
            Section(9.6, 0.56, -0.56, 1.84, square: 2.3),
            Section(10.7, 0.48, -0.47, 1.74, square: 2.7),
        ], front: .open(depth: 1.0, lip: 0.05), around: 38)
        if b.isFine { b.box(Float3(0, 0, 0.6), Float3(0.05, 0.82, 1.0), .dullMetal) }
        b.canopy([
            Section(1.98, 0.60, 0.60, 0.40), Section(2.60, 1.06, 0.40, 0.74, mid: 0.70, square: 2.4),
            Section(3.2, 1.20, 0.40, 0.80, mid: 0.74), Section(3.95, 1.10, 0.45, 0.70, mid: 0.74), Section(5.0, 0.74, 0.55, 0.28),
        ], front: .tip(0.95), arches: [2.62, 4.15], rails: [AirframeBuilder.Rail(degrees: 34, from: 2.06, to: 2.62)])
        b.crew(s: 3.55, y: 0.72, width: 0.66, helmet: Paint(0xD9D9D4, gloss: 0.4))
        b.mirrored { b in
            b.body([Section(10.3, radius: 0.39, x: 0.42, y: 0), Section(11.15, radius: 0.36, x: 0.42, y: 0)],
                   back: .open(depth: 0.5, lip: 0.03), paint: .hotMetal, around: 22)
            b.burner(x: 0.42, y: 0, s: 11.15, radius: 0.33, length: 3.4)
            b.mainWing = b.wing([
                WingStation(0, 2.70, 5.05, 0.02, 0.08), WingStation(0.75, 3.88, 4.25, -0.04, 0.08), WingStation(4.50, 9.55, 1.55, -0.33, 0.07),
            ], tip: .round(0.20, bias: 0.65), camber: 0.004)
            b.fence(x: 2.35, height: 0.32, from: 0.02, to: 0.90)
            b.wing([
                WingStation(0.80, 9.95, 1.55, -0.02, 0.06), WingStation(2.50, 11.86, 0.68, -0.10, 0.055),
            ], tip: .round(0.12, bias: 0.6), camber: 0)
            // Wing root cannon.
            b.gun(x: 1.02, y: -0.06, from: 5.4, to: 3.70, radius: 0.045)
            b.gearLeg(top: Float3(1.95, -0.20, 6.9), axle: Float3(1.95, -1.18, 7.0), wheel: 0.34, width: 0.18, fold: .inward)
            b.flap(from: 0.9, to: 2.6)
        }
        b.gun(x: 0.32, y: -0.60, from: 2.6, to: 1.20, radius: 0.045)
        b.fin([
            WingStation(0.40, 5.40, 5.70, 0, 0.025), WingStation(0.80, 7.65, 3.70, 0, 0.055), WingStation(2.32, 10.20, 1.72, 0, 0.05),
        ], tip: .round(0.18, bias: 0.65))
        b.fin([WingStation(-0.45, 8.60, 2.3, 0, 0.04), WingStation(-0.86, 9.20, 1.40, 0, 0.05)], tip: .square)
        b.probe(Float3(0, -0.44, 0.50), Float3(0, -0.62, -1.75), 0.03, 0.014)
        b.gearLeg(top: Float3(0, -0.58, 1.65), axle: Float3(0, -1.36, 1.45), wheel: 0.25, width: 0.16, fold: .forward, strut: 0.05)
        for x: Float in [-3.2, 3.2] {
            b.wingMark(.vietnameseStar, x: x, chord: 0.5, size: 0.36, upper: true)
            b.wingMark(.vietnameseStar, x: x, chord: 0.5, size: 0.36, upper: false)
        }
        b.sideMarks(.vietnameseStar, s: 9.35, y: 0.20, size: 0.26)
    }

    // Tube with a shock cone in the nose, clipped delta wing plus tailplane, dorsal spine, deep ventral fin.
    static func mig21(_ b: inout AirframeBuilder) {
        b.origin = 7.39
        b.fuselage = b.body([
            Section(0.42, radius: 0.45),
            Section(1.2, radius: 0.52),
            Section(2.6, radius: 0.60),
            Section(4.2, radius: 0.63),
            Section(9.64, radius: 0.63),
            Section(11.24, radius: 0.60),
            Section(12.74, radius: 0.48),
        ], front: .open(depth: 1.1, lip: 0.035), back: .open(depth: 0.6, lip: 0.04),
           bands: [Band(from: 12.14, to: 13.6, paint: .hotMetal)], around: 36)
        b.body([Section(0, 0, 0, 0), Section(0.60, radius: 0.24), Section(1.4, radius: 0.30), Section(1.6, radius: 0.30)], front: .tip(0.95), paint: Paint(0x4C5B4C, gloss: 0.3), around: 24)
        b.canopy([
            Section(3.35, 0.54, 0.54, 0.40), Section(4.15, 0.92, 0.35, 0.72, mid: 0.60, square: 2.4),
            Section(4.75, 1.04, 0.35, 0.80, mid: 0.64), Section(5.4, 1.02, 0.35, 0.78, mid: 0.64), Section(6.4, 0.88, 0.45, 0.50),
        ], front: .tip(0.95), arches: [4.18, 5.42], rails: [AirframeBuilder.Rail(degrees: 34, from: 3.45, to: 4.18)])
        b.body([
            Section(5.42, 1.00, 0.3, 0.74, mid: 0.60), Section(6.4, 0.96, 0.3, 0.66, mid: 0.60),
            Section(8.64, 0.88, 0.3, 0.50, mid: 0.55), Section(10.64, 0.57, 0.2, 0.24, mid: 0.40),
        ], around: 36)
        b.crew(s: 5.05, y: 0.62, head: 1.00, width: 0.64, helmet: Paint(0xD9D9D4, gloss: 0.4))
        b.mirrored { b in
            b.mainWing = b.wing([
                WingStation(0, 4.39, 5.80, 0.0, 0.05), WingStation(0.62, 5.34, 4.86, -0.03, 0.05), WingStation(3.575, 9.78, 0.52, -0.13, 0.045),
            ], tip: .round(0.06, bias: 0.8), camber: 0.002)
            b.fence(x: 2.85, height: 0.12, from: 0.05, to: 0.75)
            b.wing([
                WingStation(0.45, 10.69, 1.95, -0.02, 0.05), WingStation(1.87, 12.74, 0.80, -0.02, 0.045),
            ], tip: .round(0.08, bias: 0.6), camber: 0)
            b.pylon(x: 1.95, s: 8.24, chord: 1.35, drop: 0.35)
            b.gearLeg(top: Float3(1.45, -0.12, 8.34), axle: Float3(1.45, -1.32, 8.44), wheel: 0.36, width: 0.16, fold: .inward)
            b.flap(from: 0.75, to: 2.1)
        }
        b.fin([
            WingStation(0.35, 8.34, 4.75, 0, 0.03), WingStation(0.78, 9.69, 3.70, 0, 0.05), WingStation(2.45, 12.49, 1.65, 0, 0.045),
        ], tip: .round(0.10, bias: 0.6))
        b.fin([WingStation(-0.45, 9.54, 3.0, 0, 0.03), WingStation(-1.05, 10.54, 1.85, 0, 0.035)], tip: .square)
        b.burner(y: 0, s: 12.74, radius: 0.40, length: 4.0)
        b.probe(Float3(0, 0.52, 1.2), Float3(0, 0.60, -1.35), 0.035, 0.014)
        b.gearLeg(top: Float3(0, -0.50, 3.0), axle: Float3(0, -1.42, 2.75), wheel: 0.25, width: 0.14, fold: .forward, strut: 0.05)
        for x: Float in [-1.85, 1.85] {
            b.wingMark(.vietnameseStar, x: x, chord: 0.55, size: 0.34, upper: true)
            b.wingMark(.vietnameseStar, x: x, chord: 0.55, size: 0.34, upper: false)
        }
        b.sideMarks(.vietnameseStar, s: 10.34, y: 0.14, size: 0.28)
    }
}
