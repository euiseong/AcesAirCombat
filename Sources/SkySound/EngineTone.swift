import SkyCore

/// The fixed character of an engine: what separates a V-12 from a radial, or an early jet from a late one.
public struct EngineTone: Sendable, Equatable {
    public enum Kind: UInt8, Sendable { case none, piston, jet }

    public var kind = Kind.none
    public var engines: Int32 = 1

    // Piston.
    public var cylinders: Int32 = 12
    public var idleRPM: Float = 700
    public var ratedRPM: Float = 3_000          // crankshaft, at military power
    public var propGearing: Float = 0.5         // propeller turns per crankshaft turn
    public var blades: Int32 = 3
    public var supercharger: Float = 0.3        // how much blower whine is heard, 0...1

    // Jet.
    public var whineHertz: Float = 3_000        // compressor whine at full spool
    public var idleSpool: Float = 0.5           // fraction of full spool at idle
    public var whineLevel: Float = 0.5
    public var roarHertz: Float = 500           // a bigger engine roars lower
    /// How much the jet crackles, 0...1. Only a very fast one does: a strong engine with its afterburner lit. The first
    /// jets roar evenly, and a crackle in them sounds like a bad loudspeaker.
    public var crackle: Float = 0

    /// Computed, because the audio thread uses it: a stored global is initialized lazily, behind a lock.
    public static var silent: EngineTone { EngineTone() }

    public static func piston(
        cylinders: Int, ratedRPM: Double, propGearing: Double, blades: Int,
        supercharger: Double = 0.3, idleRPM: Double = 700, engines: Int = 1
    ) -> EngineTone {
        var tone = EngineTone()
        tone.kind = .piston
        tone.engines = Int32(engines)
        tone.cylinders = Int32(cylinders)
        tone.idleRPM = Float(idleRPM)
        tone.ratedRPM = Float(ratedRPM)
        tone.propGearing = Float(propGearing)
        tone.blades = Int32(blades)
        tone.supercharger = Float(supercharger)
        return tone
    }

    public static func jet(
        whineHertz: Double, idleSpool: Double, whineLevel: Double, roarHertz: Double, crackle: Double = 0, engines: Int = 1
    ) -> EngineTone {
        var tone = EngineTone()
        tone.kind = .jet
        tone.engines = Int32(engines)
        tone.whineHertz = Float(whineHertz)
        tone.idleSpool = Float(idleSpool)
        tone.whineLevel = Float(whineLevel)
        tone.roarHertz = Float(roarHertz)
        tone.crackle = Float(crackle)
        return tone
    }

    /// Crankshaft speed. Emergency power overspeeds the engine a little.
    public func rpm(power: Float, boost: Float) -> Float {
        mix(idleRPM, ratedRPM, clamp(power, 0, 1)) * (1 + 0.04 * clamp(boost, 0, 1))
    }

    /// Compressor speed as a fraction of full.
    func spool(power: Float) -> Float { mix(idleSpool, 1, clamp(power, 0, 1)) }

    /// Each cylinder of a four-stroke engine fires every second turn of the crankshaft.
    func firingRate(rpm: Float) -> Float { rpm / 120 * Float(cylinders) }

    /// Only the liquid-cooled engines here have twelve cylinders, in two banks. The others are stars.
    var isRadial: Bool { cylinders != 12 }

    /// Blades passing per second.
    func bladeRate(rpm: Float) -> Float { rpm / 60 * propGearing * Float(blades) }
}

// Piston figures are the usual published ones for each engine, written down from memory: cylinders,
// maximum rpm, reduction gearing and blade count. The jet numbers are not measurements. They are
// chosen so that types can be told apart by ear. Nothing here affects flight.
public extension EngineTone {
    static let merlin = piston(cylinders: 12, ratedRPM: 3_000, propGearing: 0.479, blades: 4, supercharger: 0.6)
    static let allison = piston(cylinders: 12, ratedRPM: 3_000, propGearing: 0.5, blades: 3, supercharger: 0.4)
    static let twinAllison = piston(cylinders: 12, ratedRPM: 3_000, propGearing: 0.5, blades: 3, supercharger: 0.3, engines: 2)
    static let doubleWasp = piston(cylinders: 18, ratedRPM: 2_700, propGearing: 0.5, blades: 4, supercharger: 0.25)
    static let doubleWaspThreeBlade = piston(cylinders: 18, ratedRPM: 2_700, propGearing: 0.5, blades: 3, supercharger: 0.25)
    static let twinWasp = piston(cylinders: 14, ratedRPM: 2_700, propGearing: 0.667, blades: 3, supercharger: 0.2)
    static let duplexCyclone = piston(cylinders: 18, ratedRPM: 2_800, propGearing: 0.4375, blades: 4, supercharger: 0.15)
    static let daimler = piston(cylinders: 12, ratedRPM: 2_800, propGearing: 0.594, blades: 3, supercharger: 0.5)
    static let bmwRadial = piston(cylinders: 14, ratedRPM: 2_700, propGearing: 0.542, blades: 3, supercharger: 0.35)
    static let jumoInline = piston(cylinders: 12, ratedRPM: 3_250, propGearing: 0.417, blades: 3, supercharger: 0.5)
    static let sakae = piston(cylinders: 14, ratedRPM: 2_750, propGearing: 0.583, blades: 3, supercharger: 0.15)
    static let homare = piston(cylinders: 18, ratedRPM: 3_000, propGearing: 0.5, blades: 4, supercharger: 0.2)
    static let klimov = piston(cylinders: 12, ratedRPM: 3_200, propGearing: 0.5, blades: 3, supercharger: 0.45)
    // Bombers. One voice stands for all their engines; two trains of pulses give the beat between them.
    static let cyclones = piston(cylinders: 9, ratedRPM: 2_500, propGearing: 0.5625, blades: 3, supercharger: 0.1, engines: 2)
    static let kaseis = piston(cylinders: 14, ratedRPM: 2_450, propGearing: 0.684, blades: 3, supercharger: 0.1, engines: 2)
    static let duplexCyclones = piston(cylinders: 18, ratedRPM: 2_800, propGearing: 0.35, blades: 4, supercharger: 0.1, engines: 2)
    static let shvetsov = piston(cylinders: 14, ratedRPM: 2_500, propGearing: 0.5625, blades: 3, supercharger: 0.2)

    static let earlyAxialJet = jet(whineHertz: 1_900, idleSpool: 0.40, whineLevel: 0.55, roarHertz: 520)
    static let centrifugalJet = jet(whineHertz: 2_300, idleSpool: 0.35, whineLevel: 0.75, roarHertz: 430)
    static let sabreJet = jet(whineHertz: 2_900, idleSpool: 0.42, whineLevel: 0.50, roarHertz: 460)
    static let centuryJet = jet(whineHertz: 2_600, idleSpool: 0.58, whineLevel: 0.35, roarHertz: 360, crackle: 0.9)
    static let phantomJets = jet(whineHertz: 2_450, idleSpool: 0.62, whineLevel: 0.45, roarHertz: 330, crackle: 1, engines: 2)
    static let lightAxialJets = jet(whineHertz: 3_300, idleSpool: 0.50, whineLevel: 0.45, roarHertz: 480, crackle: 0.7, engines: 2)
    static let stratofortressJets = jet(whineHertz: 2_100, idleSpool: 0.55, whineLevel: 0.45, roarHertz: 280, engines: 2)
    static let fishbedJet = jet(whineHertz: 2_750, idleSpool: 0.60, whineLevel: 0.40, roarHertz: 390, crackle: 0.9)

    /// The best match for an aircraft. Unknown ones get a plausible engine for their time.
    static func suggested(for spec: AircraftSpec) -> EngineTone {
        if let known = named(spec.name) ?? named(spec.id), known.kind == Self.kind(of: spec.engine) { return known }
        switch spec.engine {
        case .piston(let engine):
            // A bigger engine is more likely to be an eighteen-cylinder radial.
            if engine.militaryPower(0) > 1_400_000 { return .doubleWasp }
            return spec.theater == .pacific ? .sakae : .allison
        case .jet(let engine):
            if engine.afterburnerThrust > engine.dryThrust * 1.05 { return .centuryJet }
            return spec.theater.era == .ww2 ? .earlyAxialJet : .centrifugalJet
        }
    }

    private static func kind(of engine: Powerplant) -> Kind {
        switch engine {
        case .piston: return .piston
        case .jet: return .jet
        }
    }

    /// Looks for a type designation such as "P-51" in a name, ignoring hyphens and spaces.
    static func named(_ name: String) -> EngineTone? {
        let letters = Array(name.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
        for (key, tone) in designations {
            let wanted = Array(key)
            guard letters.count >= wanted.count else { continue }
            for start in 0...(letters.count - wanted.count) where Array(letters[start..<(start + wanted.count)]) == wanted {
                // "F8" must not match "F86", but "F4U1" may well be followed by a letter.
                let end = start + wanted.count
                if end < letters.count, letters[end].isNumber, wanted.last?.isNumber == true { continue }
                return tone
            }
        }
        return nil
    }

    /// Longer and more specific designations come first.
    private static let designations: [(String, EngineTone)] = [
        ("P51", .merlin), ("F51", .merlin), ("SPITFIRE", .merlin),
        ("P47", .doubleWasp), ("F4U1", .doubleWaspThreeBlade), ("F4U", .doubleWasp), ("F6F", .doubleWaspThreeBlade), ("F7F", .doubleWasp),
        ("F8F", .doubleWasp), ("P38", .twinAllison), ("P40", .allison), ("P39", .allison), ("P63", .allison),
        ("F4F", .twinWasp), ("FM2", .twinWasp), ("AD4", .duplexCyclone), ("A1H", .duplexCyclone), ("A1E", .duplexCyclone),
        ("SKYRAIDER", .duplexCyclone),
        ("BF109", .daimler), ("ME109", .daimler), ("FW190D", .jumoInline), ("TA152", .jumoInline), ("FW190", .bmwRadial),
        ("KI61", .daimler), ("A6M", .sakae), ("ZERO", .sakae), ("KI43", .sakae), ("KI84", .homare), ("N1K", .homare),
        ("KI100", .sakae), ("KI44", .sakae), ("J2M", .sakae),
        ("YAK9", .klimov), ("YAK3", .klimov), ("LA5", .shvetsov), ("LA7", .shvetsov), ("LA9", .shvetsov),
        ("LA11", .shvetsov), ("IL10", .klimov),
        ("B17", .cyclones), ("G4M", .kaseis), ("B29", .duplexCyclones), ("B52", .stratofortressJets),
        ("ME262", .earlyAxialJet), ("HE162", .earlyAxialJet),
        ("F80", .centrifugalJet), ("P80", .centrifugalJet), ("F9F", .centrifugalJet), ("F94", .centrifugalJet),
        ("F2H", .lightAxialJets), ("F84", .sabreJet), ("F86", .sabreJet), ("FJ4", .sabreJet),
        ("YAK15", .earlyAxialJet), ("YAK23", .centrifugalJet), ("LA15", .centrifugalJet),
        ("MIG15", .centrifugalJet), ("MIG17", .centrifugalJet), ("MIG19", .lightAxialJets), ("J6", .lightAxialJets),
        ("MIG21", .fishbedJet),
        ("F100", .centuryJet), ("F104", .centuryJet), ("F105", .centuryJet), ("F102", .centuryJet), ("F8", .centuryJet),
        ("F5", .lightAxialJets), ("A4", .sabreJet), ("A7", .centuryJet), ("F4", .phantomJets), ("PHANTOM", .phantomJets),
    ]
}
