import simd

/// What each fighter brings to its simple cockpit: the paint of the real one, its sight and a choice of its instruments.
extension SimpleCockpit {
    static func of(_ id: String) -> SimpleCockpit? { table[id]?() }

    private static let table: [String: () -> SimpleCockpit] = [
        "p51d": p51d, "p47d": p47d, "f6f5": f6f5, "f4u1d": f4u1d,
        "bf109g": bf109g, "fw190d9": fw190d9, "a6m5": a6m5, "ki84": ki84,
        "f86f": f86f, "f80c": f80c, "f9f2": f9f2,
        "la11": la11, "yak9p": yak9p, "mig15bis": mig15bis,
        "f4e": f4e, "f8e": f8e, "f105d": f105d,
        "mig17f": mig17f, "mig19": mig19, "mig21": mig21,
    ]

    private static func paint(_ rgb: UInt32, _ gloss: Float = 0.26, _ wear: Float = 0.42) -> Finish { Finish(.paint, rgb, gloss: gloss, wear: wear) }
    private static func crackle(_ rgb: UInt32) -> Finish { Finish(.crackle, rgb, gloss: 0.22, wear: 0.45) }

    // MARK: The United States, 1943 to 1945

    private static func p51d() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x67714A), frame: paint(0x3A4030, 0.30, 0.5), panel: crackle(0x202021), lip: Finish(.leather, 0x33322F, gloss: 0.24, wear: 0.15), shell: paint(0x3E4A30, 0.25, 0.6),
            half: 0.355, square: 2.5,
            dials: [.manifoldUS(), .altimeterUS(), .airspeedUS(), .gyroHorizonUS(), .remoteCompassUS(), .climbUS(), .tachometerUS()],
            small: [.clockUS(), .temperatureUS("COOLANT", good: 100...110, redline: 121) { $0.coolant }, .turnAndBankUS(), .engineUnitUS(), .fuelUS(92, 0.35...1)],
            sight: { $0.k14(ahead: 0.52) })
    }

    private static func p47d() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x858F48, 0.26, 0.40), frame: paint(0x4B4A33, 0.18, 0.45), panel: crackle(0x1E1F21), lip: Finish(.rubber, 0x1C1C1C, gloss: 0.2, wear: 0), shell: paint(0x6B7440, 0.24, 0.5),
            half: 0.385, strut: (0.185, 0.220), square: 2.35,
            dials: [.radialManifoldUS(good: 30...40, redline: 64), .altimeterUS(), .airspeedUS(), .gyroHorizonUS(), .directionalGyroUS(), .climbUS(), .radialTachometerUS(good: 15...25, redline: 27.5)],
            small: [.clockUS(), .cylinderHeadUS([(0, -68), (100, -31), (200, 0), (300, 38), (350, 62)]), .turnAndBankUS(), .engineUnitUS(), .turboUS()],
            sight: { $0.mark8(ahead: 0.520, top: -0.066, glass: .round(0.104), tail: 0.100, fork: Finish(.paint, 0x7E8280, gloss: 0.35, wear: 0.4)) })
    }

    private static func f6f5() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x5F6B3A, 0.24, 0.40), frame: paint(0x2A2D2E, 0.26, 0.5), panel: crackle(0x1B1C1D), lip: Finish(.rubber, 0x1A1A1A, gloss: 0.2, wear: 0), shell: paint(0x59643A, 0.24, 0.5),
            half: 0.378, strut: (0.180, 0.215),
            dials: [.radialManifoldUS(good: 30...40, redline: 60), .altimeterUS(), .airspeedNavy(), .gyroHorizonNavy(inches: 3.6, isMarkedCaged: false), .remoteCompassNavy(course: 0), .climbUS(), .radialTachometerUS(good: 20...25, redline: 27)],
            small: [.clockNavy(hours: 12), .cylinderHeadUS([(0, -62), (100, -35), (200, 0), (300, 40), (350, 58)]), .turnAndBankUS(), .engineUnitUS(), .wheelsAndFlapsNavy()],
            sight: { $0.mark8(ahead: 0.520, top: -0.066, glass: .plate(0.092, 0.120), elbow: Float3(0, -0.5, -1), tail: 0.100) })
    }

    private static func f4u1d() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x6F7436, 0.26, 0.40), frame: paint(0x2C2C2A, 0.28, 0.5), panel: crackle(0x1E1D1B), lip: Finish(.leather, 0x201E1C, gloss: 0.22, wear: 0.05), shell: paint(0x565C30, 0.24, 0.5),
            half: 0.380, strut: (0.170, 0.210), hoops: [0.08], hasSpine: true,
            dials: [.radialManifoldUS(good: 30...40, redline: 53.5), .altimeterUS(), .airspeedNavy(), .gyroHorizonNavy(inches: 3.3, isMarkedCaged: true), .remoteCompassNavy(course: 90), .climbUS(), .radialTachometerUS(good: 20...25, redline: 27)],
            small: [.clockNavy(hours: 12), .cylinderHeadUS([(0, -62), (100, -35), (200, 0), (300, 40), (350, 58)]), .turnAndBankUS(), .engineUnitUS(), .directionalGyroUS()],
            sight: { $0.mark8(ahead: 0.530, top: -0.066, glass: .loose(0.150, 0.118), elbow: Float3(1, 0.10, -0.55), hasPad: false, tail: 0.100) })
    }

    // MARK: Germany and Japan

    private static func bf109g() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x494D51, 0.24, 0.46), frame: paint(0x3C4043, 0.26, 0.55), panel: paint(0x33373A, 0.26, 0.5), lip: Finish(.rubber, 0x222325, gloss: 0.2, wear: 0), shell: paint(0x34373A, 0.28, 0.6),
            cushion: Finish(.leather, 0x3B3128, gloss: 0.2, wear: 0.3), bezel: .german(),
            half: 0.330, strut: (0.150, 0.190), square: 3.4, hoops: [-0.12, 0.26], hasSpine: true, stick: .german,
            dials: [.boostGerman([(0.6, 195), (0.8, 262), (1.0, 330), (1.2, 360), (1.4, 405), (1.6, 450), (1.8, 510)], numbers: [0.6, 0.8, 1.0, 1.2, 1.4, 1.6, 1.8], limit: 1.42),
                    .altimeterGerman(), .airspeedGerman(), .horizonGerman(), .compassGerman(), .climbGerman(),
                    .tachometerGerman([(4, 212), (6, 240), (10, 285), (14, 330), (18, 360), (22, 390), (26, 465), (30, 510), (34, 535)], numbers: [6, 10, 14, 18, 22, 26, 30], limit: 28)],
            small: [.clockGerman(), .homingGerman(), .propellerGerman(diameter: 3.0, gear: 0.593), .pressuresGerman(oil: 15), .oxygenFlowGerman()],
            sight: { $0.revi16(ahead: 0.500, body: 0.085, Finish(.paint, 0x2A2C2F, gloss: 0.30, wear: 0.50)) },
            words: ["FAHRWERK", "KLAPPEN", "KRAFTST", "FEUER"])
    }

    private static func fw190d9() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x494D51, 0.24, 0.42), frame: paint(0x44484C, 0.26, 0.5), panel: paint(0x2A2D2F, 0.28, 0.45), lip: Finish(.leather, 0x3C2A1F, gloss: 0.26, wear: 0.25), shell: paint(0x5F7078, 0.28, 0.55),
            cushion: Finish(.leather, 0x4A3426, gloss: 0.24, wear: 0.3), bezel: .german(),
            half: 0.345, strut: (0.165, 0.200), square: 3.0, stick: .german,
            dials: [.boostGerman([(0.5, 195), (0.7, 228), (0.9, 270), (1.5, 360), (1.9, 440), (2.5, 515)], numbers: [0.7, 0.9, 1.1, 1.3, 1.5, 1.7, 1.9, 2.1, 2.5], limit: 1.8),
                    .altimeterGerman(), .airspeedGerman(), .horizonGerman(), .compassGerman(), .climbGerman(),
                    .tachometerGerman([(0, 210), (36, 510)], numbers: [0, 6, 12, 18, 24, 30, 36], limit: 32.5)],
            small: [.clockGerman(), .homingGerman(), .propellerGerman(diameter: 3.5, gear: 0.42), .pressuresGerman(oil: 15), .oxygenFlowGerman()],
            sight: { $0.revi16(ahead: 0.500, body: 0.085, Finish(.paint, 0x3E3A35, gloss: 0.28, wear: 0.45)) },
            words: ["FAHRWERK", "KLAPPEN", "KRAFTST", "FEUER"])
    }

    private static func a6m5() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x5E6340), frame: paint(0x3A3D2C, 0.24, 0.5), panel: paint(0x1C1D1B, 0.30, 0.42), lip: Finish(.leather, 0x2A2019, gloss: 0.24, wear: 0.2), shell: Finish(.metal, 0xA3A79C, gloss: 0.42),
            cushion: Finish(.leather, 0x3A2F22, gloss: 0.22, wear: 0.3), bezel: .japanese,
            half: 0.345, strut: (0.150, 0.180), square: 2.75, hoops: [-0.20, 0.08, 0.32], stick: .plain,
            dials: [.boostJapan(rated: 20, most: 35), .altimeterJapan(turn: 5, zero: 180), .airspeedNavyJapan(), .horizonJapan(radius: 0.0375), .compassJapan(radius: 0.040), .climbJapan(),
                    .tachometerJapan([(5, -148), (10, -92), (15, -18), (20, 62), (25, 118), (30, 162)], numbers: [5, 10, 15, 20, 25, 30], limit: 27.5)],
            small: [.clockJapan(), .turnJapan(), .pressuresJapan(), .gaugeJapan("筒溫計", unit: "度", [(0, -90), (350, 90)], every: 10, numbers: [0, 50, 100, 150, 200, 250, 300, 350], limit: 260, radius: 0.037) { $0.cylinderHeat }, .homingJapan()],
            sight: { $0.type98(ahead: 0.500) },
            words: ["脚", "フラップ", "燃料", "火災"])
    }

    private static func ki84() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x4F5238, 0.26, 0.45), frame: paint(0x3A3D2B, 0.26, 0.5), panel: paint(0x1C1D1B, 0.30, 0.42), lip: Finish(.leather, 0x241F1A, gloss: 0.24, wear: 0.2), shell: paint(0x5A5E44, 0.26, 0.55),
            cushion: Finish(.leather, 0x3A2A1E, gloss: 0.22, wear: 0.3), bezel: .japanese,
            half: 0.345, strut: (0.155, 0.185), square: 2.6, hoops: [-0.16, 0.20], stick: .plain,
            dials: [.boostJapan(rated: 25, most: 45), .altimeterJapan(turn: 10, zero: 0), .airspeedArmyJapan(), .horizonJapan(radius: 0.0420), .compassJapan(radius: 0.037, type: "九八式"), .climbJapan(),
                    .tachometerJapan([(5, -140), (35, 140)], numbers: [5, 10, 15, 20, 25, 30, 35], limit: 30)],
            small: [.clockJapan(), .turnJapan(), .pressuresJapan(), .gaugeJapan("筒溫計", unit: "度", [(0, -90), (350, 90)], every: 10, numbers: [0, 50, 100, 150, 200, 250, 300, 350], limit: 260, radius: 0.037) { $0.cylinderHeat }],
            sight: { $0.type3(ahead: 0.500) },
            words: ["脚", "フラップ", "燃料", "火災"])
    }

    // MARK: Korea

    private static func f86f() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x34373B, 0.24, 0.50), frame: paint(0x3A3D41, 0.32, 0.75), panel: crackle(0x1E1F21), lip: Finish(.leather, 0x1E1E1E, gloss: 0.18, wear: 0.1), shell: paint(0x3B3E41, 0.30, 0.7),
            half: 0.372, strut: (0.180, 0.225), square: 2.1, night: NightLight(flood: SIMD3(0.070, 0.012, 0.006), glow: SIMD3(0.36, 0.44, 0.15)), ejects: [.arms],
            dials: [.machmeterKorea(), .altimeterKorea(),
                    .airspeedKorea([(50, 8), (100, 30), (200, 90), (300, 150), (400, 210), (500, 256), (600, 300), (650, 324)], numbers: [100, 200, 300, 400, 500, 600], caution: 185, redline: 600),
                    .attitudeKorea(inches: 2.75), .slavedCompassKorea(), .climbUS(), .tachometerKorea()],
            small: [.accelerometerKorea([(-5, -110), (0, -8), (10, 214)], numbers: [-4, -2, 0, 2, 4, 6, 8, 10], limits: (-3, 7)), .clockUS(), .turnAndSlipKorea(),
                    .exhaustKorea([(0, 153), (10, 453)], numbers: [0, 2, 4, 6, 8, 10], good: 2...6.9, redline: 6.9),
                    .fuelQuantityKorea([(0, 240), (32, 480)], every: 1, numbers: [0, 8, 16, 24, 32], unit: "LBS × 100", low: 3) { $0.fuelMass.pounds / 100 }],
            sight: { $0.a4(top: -0.100, front: -0.480, glass: .facing(0, 0, -0.640, tilt: -48)) })
    }

    private static func f80c() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x66703B, 0.22, 0.55), frame: paint(0x2E3032, 0.34, 0.60), panel: crackle(0x1C1C1E), lip: Finish(.rubber, 0x1A1A1A, gloss: 0.16, wear: 0), shell: paint(0x54585B, 0.30, 0.7),
            half: 0.362, strut: (0.175, 0.215), square: 2.05, night: .ultraviolet, ejects: [.arms],
            dials: [.machmeterKorea(), .altimeterKorea(),
                    .airspeedKorea([(50, 15), (100, 30), (200, 90), (300, 150), (400, 180), (500, 225), (600, 270), (700, 330)], numbers: [100, 200, 300, 400, 500, 600, 700], unit: "M.P.H.", redline: 580, hasDrum: false, limitHand: 580),
                    .attitudeKorea(inches: 2.75, seen: 26), .slavedCompassKorea(ink: 0xCFE0F2), .climbUS(), .tachometerKorea()],
            small: [.accelerometerKorea([(-5, -128), (0, -5), (12, 290)], numbers: [-4, -2, 0, 2, 4, 6, 8, 10], limits: (-3, 7.33)), .clockUS(), .turnAndSlipKorea(),
                    .exhaustKorea([(0, 0), (10, -175)], numbers: [0, 2, 4, 6, 8, 10], good: 4...6.5, redline: 7.4, wordsAt: 0.34),
                    .fuelQuantityKorea([(0, 200), (240, 520)], every: 10, numbers: [0, 40, 80, 120, 160, 200, 240], unit: "U.S. GAL", inches: 1.95, low: 40) { min($0.fuelMass.pounds / 6.5, 207) }],
            sight: { $0.k14Jet(ahead: 0.52, foot: 0.080) })
    }

    private static func f9f2() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x6C7E48, 0.24, 0.55), frame: paint(0x34373A, 0.34, 0.70), panel: crackle(0x19191B), lip: paint(0x3F4A30, 0.22, 0.5), shell: paint(0x4B4E52, 0.34, 0.7),
            half: 0.365, strut: (0.180, 0.220), square: 2.2, night: .red, ejects: [.faceCurtain],
            dials: [.accelerometerKorea([(-4, -118), (0, -8), (2, 55), (4, 90), (6, 135), (8, 172)], numbers: [-4, -2, 0, 2, 4, 6, 8], limits: (-3, 7.5), inches: 2.75), .altimeterKorea(ink: Ink.lume),
                    .airspeedKorea([(50, 10), (100, 30), (200, 90), (300, 150), (400, 195), (500, 240), (600, 300), (650, 330)], numbers: [100, 200, 300, 400, 500, 600], caution: 220, redline: 500),
                    .attitudeKorea(inches: 2.75, seen: 17), .ringCompassKorea(), .climbUS(), .tachometerUnitsKorea()],
            small: [.radioAltimeterKorea(), .clockUS(), .turnAndSlipKorea(), .exhaustKorea([(0, -100), (10, 100)], numbers: [0, 2, 4, 6, 8, 10], good: 3...6.8, redline: 7.2),
                    .fuelQuantityKorea([(0, 210), (40, 510)], every: 1, numbers: [0, 5, 10, 15, 20, 25, 30, 35, 40], unit: "LBS × 100", low: 8) { min($0.fuelMass.pounds / 100, 40.98) }],
            sight: { $0.k14Jet(ahead: 0.52, foot: 0.080) })
    }

    private static let russian = ["ШАССИ", "ЗАКРЫЛКИ", "ТОПЛИВО", "ПОЖАР"]

    private static func la11() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x6F7E82, 0.26, 0.40), frame: paint(0x56646A, 0.28, 0.5), panel: paint(0x1D1E20, 0.28, 0.48), lip: Finish(.leather, 0x4E3426, gloss: 0.26, wear: 0.4), shell: paint(0x5A686C, 0.30, 0.5),
            bezel: .russian, half: 0.345, strut: (0.160, 0.195), square: 2.3, hoops: [0.10], stick: .soviet(Finish(.rubber, 0x1A1A1B, gloss: 0.25, wear: 0.1), hasGuard: false),
            dials: [.boostSoviet(redline: 120), .altimeterSoviet(),
                    .airspeedSoviet([(0, 0), (100, 10), (150, 60), (200, 90), (250, 120), (300, 180), (400, 210), (500, 240), (600, 270), (700, 300), (800, 330)], numbers: [100, 150, 200, 250, 300, 400, 500, 600, 700, 800], ticks: (10, 50)),
                    .horizonAGK(radius: 0.0500), .roseCompassSoviet(), .climbSoviet(30, every: 10, fine: 2), .tachometerTwoHands(redline: 2_600)],
            small: [.turnSlipSoviet(), .engineUnitSoviet(top: .heatOfPiston, left: .oilOfPiston, right: .fuelOfPiston), .radioCompassSoviet(), .halfSoviet("ВА", unit: "ВОЛЬТ", 0, 30, every: 2, numbers: [0, 10, 20, 30], radius: 0.0255) { $0.rpm > 900 ? 28.1 : 24 }],
            sight: { $0.aspRussian(ahead: 0.500, box: Float3(0.118, 0.074, 0.16), glass: Float2(0.100, 0.090)) },
            words: russian)
    }

    private static func yak9p() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x66757D), frame: paint(0x55636A, 0.28, 0.5), panel: paint(0x2A2D2F, 0.30, 0.45), lip: Finish(.leather, 0x4A3222, gloss: 0.25, wear: 0.3), shell: paint(0x55636A, 0.30, 0.6),
            bezel: .russian, half: 0.335, strut: (0.155, 0.185), square: 2.3, hoops: [0.14], stick: .soviet(Finish(.leather, 0x8A5A3C, gloss: 0.22, wear: 0.4)),
            dials: [.boostSoviet(redline: 114), .altimeterSoviet(),
                    .airspeedSoviet([(0, 0), (100, 45), (150, 75), (200, 105), (250, 135), (300, 180), (400, 210), (500, 240), (600, 270), (700, 300), (800, 330)], numbers: [100, 150, 200, 250, 300, 400, 500, 600, 700, 800], ticks: (10, 50)),
                    .horizonKEAG(radius: 0.0460), .roseCompassSoviet(), .climbSoviet(30, every: 10, fine: 2), .tachometerTwoHands(redline: 3_200)],
            small: [.turnSlipSoviet(), .engineUnitSoviet(top: .heatOfPiston, left: .oilOfPiston, right: .fuelOfPiston), .radioCompassSoviet(), .halfSoviet("АМПЕРЫ", unit: "", -10, 40, every: 5, numbers: [0, 20, 40], radius: 0.0255) { $0.rpm > 900 ? 18 : -4 }],
            sight: { $0.aspRussian(ahead: 0.500, box: Float3(0.110, 0.070, 0.16), glass: Float2(0.095, 0.088)) },
            words: russian)
    }

    private static func mig15bis() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x7E9499, 0.28, 0.36), frame: paint(0x63777C, 0.30, 0.45), panel: paint(0x1F2123, 0.30, 0.50), lip: Finish(.leather, 0x2A211A, gloss: 0.24, wear: 0.2), shell: paint(0x59676B, 0.30, 0.5),
            bezel: .russian, half: 0.368, strut: (0.170, 0.210), square: 2.1, ejects: [.arms], stick: .soviet(.bakelite),
            dials: [.machSoviet([(0.3, -120), (0.5, -30), (0.6, 30), (0.7, 60), (0.95, 138)], numbers: [0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9], redline: 0.92), .altimeterSoviet(beyond: 17), .airspeedKUS1200(),
                    .horizonAGK(), .roseCompassSoviet(), .climbSoviet(75, every: 15, fine: 5), .tachometerSoviet()],
            small: [.turnSlipSoviet(), .exhaustSoviet([(0, -90), (400, -60), (600, 0), (900, 90)], numbers: [0, 400, 500, 600, 700, 800, 900], arcs: (680, 700)), .engineUnitSoviet(top: .fuelOfJet, left: .oil, right: .heat), .radioCompassSoviet(),
                    .gaugeSoviet("ТОПЛИВО", unit: "ЛИТРЫ", [(0, -120), (1_050, 120)], ticks: (50, 150), numbers: [0, 150, 300, 450, 600, 750, 900, 1_050], redline: 300) { $0.fuelMass / 0.83 }],
            sight: { $0.aspBall(ahead: 0.520, drop: 0.110) { CockpitBuilder.brokenRing(58) + CockpitBuilder.eightDiamonds($0, atRest: 34, widest: 52) } },
            words: russian)
    }

    // MARK: Vietnam

    private static let gull = paint(0x8A8D8F, 0.26, 0.36)

    private static func f4e() -> SimpleCockpit {
        SimpleCockpit(
            wall: gull, frame: paint(0x2F3132, 0.20, 0.40), panel: paint(0x55585A, 0.24, 0.32), shelf: Finish(.crackle, 0x171717, gloss: 0.08, wear: 0.10), lip: Finish(.leather, 0x1C1C1C, gloss: 0.16, wear: 0.1), shell: paint(0x26282A, 0.26, 0.45),
            cushion: Finish(.leather, 0x33362E, gloss: 0.14, wear: 0.1), half: 0.392, strut: (0.190, 0.235), square: 2.2, night: .red, ejects: [.faceCurtain, .knees],
            dials: [.accelerometerJetUS(62, limits: (-3, 8)), .pointerAltimeterUS(74),
                    .airspeedMachUS(85, [(0, 6), (80, 30), (150, 90), (200, 130), (250, 163), (300, 190), (400, 230), (500, 262), (600, 288), (700, 312), (850, 340)], numbers: [80, 100, 150, 200, 250, 300, 400, 500, 600, 700, 800], mach: 0.4...2.5, redline: 750),
                    .attitudeDirectorUS(130, ball: 92), .horizontalSituationUS(130), .climbJetUS(62), .tachometerJetUS(50)],
            small: [.radarAltimeterUS(80), .fuelFlowUS(50, most: 9), .jetGaugeUS(50, "EXH TEMP", "°C × 100", [(0, 120), (12, 405)], every: 1, numbers: [0, 2, 4, 6, 8, 10], redline: 6.75) { $0.exhaust / 100 }, .fuelTapeUS(56, 13), .warningScopeUS(62)],
            sight: { $0.k14Jet(ahead: 0.52, foot: 0.080) })
    }

    private static func f8e() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x8A8D8F, 0.26, 0.38), frame: paint(0x242525, 0.20, 0.38), panel: paint(0x1F2021, 0.26, 0.42), shelf: Finish(.crackle, 0x171717, gloss: 0.08, wear: 0.10), lip: Finish(.leather, 0x1C1C1C, gloss: 0.16, wear: 0.1), shell: paint(0x2A2C2D, 0.26, 0.5),
            cushion: Finish(.leather, 0x33362E, gloss: 0.14, wear: 0.1), half: 0.375, strut: (0.180, 0.225), square: 2.1, hasSpine: true, night: .red, ejects: [.faceCurtain],
            dials: [.accelerometerJetUS(50, limits: (-3, 6.4)), .pointerAltimeterUS(74),
                    .airspeedMachUS(74, [(0, -52), (80, -30), (100, 0), (150, 90), (200, 138), (250, 172), (300, 200), (400, 238), (500, 263), (600, 283), (700, 299), (850, 318)], numbers: [100, 150, 200, 250, 300, 400, 500, 600, 800], mach: 0.4...1.8, redline: 725),
                    .attitudeDirectorUS(130, ball: 102, showsHeading: false, showsTurn: false), .radioMagneticUS(74), .climbJetUS(50), .tachometerJetUS(50)],
            small: [.courseIndicatorUS(62), .jetGaugeUS(50, "PRESS", "RATIO", [(1.2, 90), (2.0, 225), (3.0, 360), (3.4, 405)], every: 0.1, numbers: [1.2, 1.6, 2.0, 2.4, 3.0, 3.4], digits: 1, figure: 0.14) { 1.2 + 1.25 * $0.blow },
                    .jetGaugeUS(50, "EXH TEMP", "°C × 100", [(0, 30), (10, 330)], every: 0.5, numbers: [0, 2, 4, 6, 8, 10], redline: 6.5) { $0.exhaust / 100 }, .fuelFlowUS(50, most: 9), .warningScopeUS(62)],
            sight: { $0.k14Jet(ahead: 0.52, foot: 0.080) })
    }

    private static func f105d() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x8F9496, 0.26, 0.36), frame: paint(0x2C2E30, 0.20, 0.38), panel: paint(0x4A4D4F, 0.24, 0.36), shelf: Finish(.crackle, 0x171717, gloss: 0.08, wear: 0.10), lip: Finish(.leather, 0x1C1C1C, gloss: 0.16, wear: 0.1), shell: paint(0x6E7375, 0.26, 0.45),
            cushion: Finish(.leather, 0x33362E, gloss: 0.14, wear: 0.1), half: 0.378, strut: (0.165, 0.215), square: 2.3, hasSpine: true, night: .red, ejects: [.arms],
            dials: [.accelerometerJetUS(50, limits: (-3, 7.3)), .pointerAltimeterUS(74),
                    .jetGaugeUS(74, "KNOTS", "", [(50, 20), (100, 60), (200, 150), (300, 212), (400, 252), (600, 300), (850, 340)], every: 10, numbers: [100, 200, 300, 400, 600, 850]) { max($0.airspeed.knots, 50) },
                    .attitudeDirectorUS(130, ball: 100), .horizontalSituationUS(116), .climbJetUS(50), .tachometerJetUS(50)],
            small: [.jetGaugeUS(60, "PRESS", "RATIO", [(1.2, 90), (2.0, 225), (3.0, 360), (3.4, 405)], every: 0.1, numbers: [1.2, 1.6, 2.0, 2.4, 3.0, 3.4], digits: 1, figure: 0.14) { 1.2 + 1.15 * $0.blow },
                    .jetGaugeUS(50, "EXH TEMP", "°C × 100", [(0, 30), (10, 330)], every: 0.2, numbers: [0, 2, 4, 6, 8, 10], redline: 6.1) { $0.exhaust / 100 },
                    .fuelFlowUS(50, [(0, 0), (4, 110), (8, 190), (12, 240), (16, 280), (24, 335)], numbers: [0, 4, 8, 12, 16, 24], most: 13.6), .radarAltimeterUS(80), .warningScopeUS(62)],
            sight: { $0.k14Jet(ahead: 0.52, foot: 0.080) })
    }

    private static func mig17f() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x9AA3A6, 0.28, 0.36), frame: paint(0x747E82, 0.30, 0.45), panel: paint(0x222426, 0.30, 0.50), lip: Finish(.leather, 0x211C18, gloss: 0.24, wear: 0.2), shell: paint(0x5C666A, 0.30, 0.5),
            bezel: .russian, half: 0.368, strut: (0.170, 0.210), square: 2.1, ejects: [.arms], stick: .soviet(.bakelite),
            dials: [.machSoviet([(0.3, -120), (0.5, -30), (0.6, 30), (0.7, 60), (0.95, 138)], numbers: [0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9], redline: 0.92), .altimeterSoviet(beyond: 17), .airspeedKUS1200(),
                    .attitudeRussian(radius: 0.0465, sky: 0x3E8E92, ground: 0x1D1A17, name: "АГИ-1", hasBall: true), .roseCompassSoviet(name: "ГИК"), .climbSoviet(75, every: 15, fine: 5), .tachometerSoviet(hasArcs: false)],
            small: [.turnSlipSoviet(), .exhaustSoviet([(300, -120), (600, 0), (900, 120)], numbers: [300, 400, 500, 600, 700, 800, 900]), .engineUnitSoviet(top: .fuelOfJet, left: .oil, right: .heat), .radioCompassSoviet(),
                    .gaugeSoviet("ТОПЛИВО", unit: "ЛИТРЫ", [(0, -120), (1_050, 120)], ticks: (50, 150), numbers: [0, 150, 300, 450, 600, 750, 900, 1_050], redline: 300) { $0.fuelMass / 0.83 }],
            sight: { $0.aspBall(ahead: 0.520, width: 0.140, drop: 0.105, glass: Float2(0.112, 0.090), pad: 0.040, color: 0xFFB347) { CockpitBuilder.eightDiamonds($0, atRest: 38, widest: 56) } },
            words: russian)
    }

    private static func mig19() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x9FB0A6, 0.28, 0.34), frame: paint(0x6E7F78, 0.30, 0.45), panel: paint(0x202325, 0.30, 0.48), lip: Finish(.leather, 0x211C18, gloss: 0.24, wear: 0.2), shell: paint(0x66756E, 0.30, 0.5),
            bezel: .russian, half: 0.362, strut: (0.170, 0.210), square: 2.1, ejects: [.arms], stick: .russian,
            dials: [.machSoviet([(0.4, -140), (0.8, -30), (1.0, 34), (1.5, 140)], numbers: [0.4, 0.6, 0.8, 1.0, 1.2, 1.4]), .altimeterSoviet(turn: 20, name: "高度", unit: "公里"),
                    .airspeedSoviet([(0, 0), (200, 14), (400, 60), (600, 108), (800, 152), (1_000, 192), (1_200, 228), (1_400, 260), (1_600, 290), (2_000, 344)], numbers: [200, 400, 600, 800, 1_000, 1_200, 1_400, 1_600, 2_000], factor: 0.01, ticks: (50, 100), name: "空速", unit: "公里/小时"),
                    .attitudeRussian(radius: 0.0455, sky: 0x3E8E92, ground: 0x1D1A17, name: "地平仪", hasBall: true), .compassRussian(quarters: ["0", "9", "18", "27"]),
                    .climbSoviet(300, every: 50, fine: 10, name: "米/秒", up: "上升", down: "下降"), .tachometerSoviet(engines: 2, hasArcs: false, unit: "转/分 × 1000")],
            small: [.radioAltimeterSoviet(name: "无线电高度", unit: "米"), .exhaustTwinSoviet(), .accelerometerRussian(limit: 8),
                    .gaugeSoviet("油量", unit: "升", [(0, -130), (2_100, 130)], ticks: (100, 300), numbers: [0, 300, 600, 900, 1_200, 1_500, 1_800, 2_100], redline: 550) { $0.fuelMass / 0.83 }],
            sight: { $0.aspRussian(ahead: 0.500, box: Float3(0.126, 0.076, 0.17), glass: Float2(0.108, 0.094)) },
            words: ["起落架", "襟翼", "油量", "火警"])
    }

    private static func mig21() -> SimpleCockpit {
        SimpleCockpit(
            wall: paint(0x6A938D, 0.28, 0.32), frame: paint(0x48685F, 0.30, 0.42), panel: paint(0x4C7670, 0.26, 0.40), lip: Finish(.leather, 0x1D1C1B, gloss: 0.22, wear: 0.15), shell: paint(0x4A5A58, 0.30, 0.5),
            bezel: .russian, half: 0.360, strut: (0.150, 0.200), square: 2.15, hasSpine: true, night: .red, ejects: [.knees], stick: .russian,
            dials: [.machRussian(), .altimeterRussian(), .airspeedRussian(), .attitudeRussian(), .compassRussian(), .climbTurnSlipRussian(), .tachometerRussian()],
            small: [.accelerometerRussian(), .radioAltimeterRussian(), .clockRussian(), .gaugeRussian("ТВГ", unit: "°C × 100", [(4, -120), (9, 105)], every: 0.5, numbers: [4, 5, 6, 7, 8, 9], redline: 7.2) { $0.exhaust / 100 },
                    .gaugeRussian("ТОПЛИВО", unit: "Л × 1000", [(0, -165), (3, 0), (3.4, 22)], every: 0.2, numbers: [0, 1, 2, 3], nameAcross: 0.24) { $0.fuelMass / 780 }],
            sight: { $0.aspRussian(ahead: 0.500, box: Float3(0.136, 0.080, 0.17), glass: Float2(0.116, 0.098)) },
            words: russian)
    }
}
