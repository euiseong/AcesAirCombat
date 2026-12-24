/// Real guns, as fitted. Rates are per barrel.
extension GunMount {
    func placed(_ placement: GunPlacement) -> GunMount {
        var mount = self
        mount.placement = placement
        return mount
    }

    static func browningM2(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "12.7 mm M2", caliber: 12.7, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 800, muzzleVelocity: 890, projectileMass: 0.043)
    }

    /// Velocity and mass are averaged over the usual mix of mine and solid shells.
    static func mg151(count: Int, rounds: Int, synchronized: Bool) -> GunMount {
        GunMount(name: "20 mm MG 151/20", caliber: 20, count: count, roundsPerGun: rounds,
                 roundsPerMinute: synchronized ? 650 : 720, muzzleVelocity: 760, projectileMass: 0.105)
    }

    static func mg131(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "13 mm MG 131", caliber: 13, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 810, muzzleVelocity: 730, projectileMass: 0.036)
    }

    static func type99(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "20 mm Type 99-2", caliber: 20, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 490, muzzleVelocity: 750, projectileMass: 0.128)
    }

    static func type97(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "7.7 mm Type 97", caliber: 7.7, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 650, muzzleVelocity: 745, projectileMass: 0.0113)
    }

    static func ho5(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "20 mm Ho-5", caliber: 20, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 800, muzzleVelocity: 730, projectileMass: 0.085)
    }

    static func ho103(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "12.7 mm Ho-103", caliber: 12.7, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 700, muzzleVelocity: 770, projectileMass: 0.034)
    }

    static func m61(rounds: Int) -> GunMount {
        GunMount(name: "20 mm M61", caliber: 20, count: 1, roundsPerGun: rounds,
                 roundsPerMinute: 6_000, muzzleVelocity: 1_030, projectileMass: 0.100)
    }

    static func coltMk12(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "20 mm Mk 12", caliber: 20, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 1_000, muzzleVelocity: 1_010, projectileMass: 0.110)
    }

    static func nr30(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "30 mm NR-30", caliber: 30, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 900, muzzleVelocity: 780, projectileMass: 0.410)
    }

    static func gsh23(rounds: Int) -> GunMount {
        GunMount(name: "23 mm GSh-23L", caliber: 23, count: 1, roundsPerGun: rounds,
                 roundsPerMinute: 3_200, muzzleVelocity: 715, projectileMass: 0.175)
    }

    static func browningM3(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "12.7 mm M3", caliber: 12.7, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 1_200, muzzleVelocity: 880, projectileMass: 0.042)
    }

    static func hispanoM3(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "20 mm M3", caliber: 20, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 700, muzzleVelocity: 850, projectileMass: 0.130)
    }

    static func n37(rounds: Int) -> GunMount {
        GunMount(name: "37 mm N-37", caliber: 37, count: 1, roundsPerGun: rounds,
                 roundsPerMinute: 400, muzzleVelocity: 690, projectileMass: 0.735)
    }

    static func nr23(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "23 mm NR-23", caliber: 23, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 800, muzzleVelocity: 690, projectileMass: 0.175)
    }

    static func ns23(count: Int, rounds: Int) -> GunMount {
        GunMount(name: "23 mm NS-23", caliber: 23, count: count, roundsPerGun: rounds,
                 roundsPerMinute: 550, muzzleVelocity: 690, projectileMass: 0.175)
    }

    /// `synchronized` guns fire through the propeller and are slowed by it.
    static func b20(count: Int, rounds: Int, synchronized: Bool) -> GunMount {
        GunMount(name: "20 mm B-20", caliber: 20, count: count, roundsPerGun: rounds,
                 roundsPerMinute: synchronized ? 600 : 800, muzzleVelocity: 785, projectileMass: 0.096)
    }
}
