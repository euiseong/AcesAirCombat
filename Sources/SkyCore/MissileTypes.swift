/// Real missiles. Seeker, motor and warhead figures are published ones.
/// Turning limits come from enthusiast sources, and low-altitude ranges are estimates:
/// published maximum ranges are best cases at great height.
/// `reliability` is kinder than history. In 1965-68 more than half of all AIM-9B launches failed outright.
public extension MissileSpec {
    static let aim9b = MissileSpec(
        id: "aim9b", name: "AIM-9B Sidewinder", guidance: .infrared, rearAspectOnly: true,
        launchMass: 70, burnoutMass: 53, motorThrust: 16_600, motorBurnTime: 2.2, dragArea: 0.0065,
        maxG: 11, maxLaunchG: 2, trackingRate: 11, seekerHalfAngle: 2, gimbalLimit: 25,
        minRange: 900, maxRange: 2_600, fuzeRadius: 9, warheadMass: 4.5, reliability: 0.60
    )

    static let aim9d = MissileSpec(
        id: "aim9d", name: "AIM-9D Sidewinder", guidance: .infrared, rearAspectOnly: true,
        launchMass: 88, burnoutMass: 60, motorThrust: 12_800, motorBurnTime: 5, dragArea: 0.0062,
        maxG: 18, maxLaunchG: 2.5, trackingRate: 12, seekerHalfAngle: 1.25, gimbalLimit: 30,
        minRange: 300, maxRange: 4_000, fuzeRadius: 9, warheadMass: 11, reliability: 0.70
    )

    static let aim9j = MissileSpec(
        id: "aim9j", name: "AIM-9J Sidewinder", guidance: .infrared, rearAspectOnly: true,
        launchMass: 77, burnoutMass: 59, motorThrust: 18_600, motorBurnTime: 2.2, dragArea: 0.0065,
        maxG: 22, maxLaunchG: 7, trackingRate: 16.5, seekerHalfAngle: 1.25, gimbalLimit: 40,
        minRange: 400, maxRange: 3_300, fuzeRadius: 9, warheadMass: 4.5, reliability: 0.70
    )

    static let aim7e2 = MissileSpec(
        id: "aim7e2", name: "AIM-7E-2 Sparrow", guidance: .semiActiveRadar, rearAspectOnly: false,
        launchMass: 194.5, burnoutMass: 153, motorThrust: 33_800, motorBurnTime: 2.9, dragArea: 0.018,
        maxG: 25, maxLaunchG: 5, trackingRate: 15, seekerHalfAngle: 20, gimbalLimit: 45,
        minRange: 700, maxRange: 5_500, fuzeRadius: 9, warheadMass: 30, reliability: 0.50
    )

    static let r3s = MissileSpec(
        id: "r3s", name: "R-3S", guidance: .infrared, rearAspectOnly: true,
        launchMass: 75.3, burnoutMass: 54.8, motorThrust: 15_900, motorBurnTime: 2.4, dragArea: 0.0065,
        maxG: 12, maxLaunchG: 2, trackingRate: 10, seekerHalfAngle: 1.75, gimbalLimit: 25,
        minRange: 1_000, maxRange: 2_600, fuzeRadius: 9, warheadMass: 11.3, reliability: 0.65
    )

    /// Ground-launched, after the upgrades that began in late 1966. Seen as one long burn: booster, then sustainer.
    static let sa2 = MissileSpec(
        id: "sa2", name: "SA-2", guidance: .command, rearAspectOnly: false,
        launchMass: 2_287, burnoutMass: 1_000, motorThrust: 90_000, motorBurnTime: 22, dragArea: 0.16,
        maxG: 7, maxLaunchG: 9, trackingRate: 8, seekerHalfAngle: 60, gimbalLimit: 70,
        minRange: 9_000, maxRange: 30_000, fuzeRadius: 45, warheadMass: 195, reliability: 0.70
    )
}
