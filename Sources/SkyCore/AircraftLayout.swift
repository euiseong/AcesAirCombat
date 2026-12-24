/// Where the body frame's origin sits along the fuselage. The hit boxes, the guns and the drawn models
/// all measure from it, so what the player sees struck is what the simulation strikes.
extension AircraftSpec {
    /// Metres from the nose back to the origin, which is near the centre of gravity.
    public var noseStation: Double { Self.noseStations[id] ?? 0.45 * length }

    // Must agree with `origin` of the models in AircraftShapes*.swift.
    private static let noseStations: [String: Double] = [
        "p51d": 3.05, "p47d": 3.75, "bf109g": 2.55, "fw190d9": 3.45, "f6f5": 3.55, "f4u1d": 3.40, "a6m5": 2.70, "ki84": 2.95,
        "f86f": 5.35, "f80c": 4.75, "f9f2": 5.00, "mig15bis": 4.70, "la11": 2.75, "yak9p": 2.65,
        "f4e": 10.30, "f8e": 8.90, "f105d": 10.90, "mig17f": 5.05, "mig19": 6.15, "mig21": 7.39,
        "b17g": 8.00, "g4m": 7.00, "b29": 11.30, "b52d": 21.00,
    ]
}
