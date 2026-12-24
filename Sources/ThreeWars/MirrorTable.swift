extension CockpitMirror {
    /// What the types carried in service, as standard or on most aircraft. The Bf 109 G, Fw 190 D, A6M5, Ki-84, MiG-15bis,
    /// La-11, Yak-9P and the J-6 had none. Shapes and sizes follow photographs; the heights are brought under the canopies
    /// of the models here, and how far the glass bulges is a guess that gives a useful view.
    static let table: [String: [CockpitMirror]] = [
        // Fitted in the field, on top of the windscreen.
        "p51d": [CockpitMirror(center: SIMD3(0, 0.244, -0.570), size: SIMD2(0.10, 0.10), shape: .round, bulge: 0.5, isOutside: true)],

        "p47d": [CockpitMirror(center: SIMD3(0, 0.11, -0.38), size: SIMD2(0.15, 0.05), shape: .rectangular, bulge: 0.9, taper: 0.2)],

        "f6f5": [CockpitMirror(center: SIMD3(0, 0.113, -0.385), size: SIMD2(0.17, 0.06), bulge: 0.9, taper: 0.25)],

        "f4u1d": [CockpitMirror(center: SIMD3(0, 0.084, -0.315), size: SIMD2(0.13, 0.055), bulge: 0.9, taper: 0.2)],

        "f86f": [CockpitMirror(center: SIMD3(0, 0.135, -0.31), size: SIMD2(0.125, 0.046), bulge: 0.9)],

        "f80c": [CockpitMirror(center: SIMD3(0.181, 0.022, -0.328), size: SIMD2(0.064, 0.192), shape: .round, bulge: 0.8, taper: 0.5, roll: -0.66)],

        "f9f2": [CockpitMirror(center: SIMD3(0, 0.068, -0.29), size: SIMD2(0.148, 0.038), bulge: 0.9)],

        "f4e": [
            CockpitMirror(center: SIMD3(0, 0.075, -0.30), size: SIMD2(0.120, 0.048), bulge: 0.7, taper: -0.40, lift: 0.20),
            CockpitMirror(center: SIMD3(-0.211, -0.007, -0.32), size: SIMD2(0.086, 0.052), bulge: 0.6, aim: SIMD2(-0.12, 0), lift: 0.20),
            CockpitMirror(center: SIMD3(0.211, -0.007, -0.32), size: SIMD2(0.086, 0.052), bulge: 0.6, aim: SIMD2(0.12, 0), lift: 0.20),
        ],

        "f8e": [
            CockpitMirror(center: SIMD3(0, 0.115, -0.36), size: SIMD2(0.11, 0.06), bulge: 0.7),
            CockpitMirror(center: SIMD3(-0.205, 0.035, -0.34), size: SIMD2(0.11, 0.06), bulge: 0.7, aim: SIMD2(-0.12, 0)),
            CockpitMirror(center: SIMD3(0.205, 0.035, -0.34), size: SIMD2(0.11, 0.06), bulge: 0.7, aim: SIMD2(0.12, 0)),
        ],

        "f105d": [
            CockpitMirror(center: SIMD3(-0.198, 0.031, -0.395), size: SIMD2(0.088, 0.196), bulge: 0.8, taper: 0.4, roll: 0.72, aim: SIMD2(-0.08, 0), lift: 0.10),
            CockpitMirror(center: SIMD3(0.198, 0.031, -0.395), size: SIMD2(0.088, 0.196), bulge: 0.8, taper: 0.4, roll: -0.72, aim: SIMD2(0.08, 0), lift: 0.10),
        ],

        // One in the roof of the hood, instead of mirrors.
        "mig17f": [CockpitMirror(center: SIMD3(0, 0.140, -0.34), size: SIMD2(0.09, 0.04), shape: .rectangular, bulge: 0.4, isPeriscope: true, lift: 0.12)],

        "mig21": [CockpitMirror(center: SIMD3(0, 0.128, -0.34), size: SIMD2(0.11, 0.042), shape: .rectangular, bulge: 0.5, isPeriscope: true, lift: 0.12)],
    ]
}
