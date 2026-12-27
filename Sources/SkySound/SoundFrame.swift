import SkyCore

/// Four of something, stored in place. An array would live on the heap, which the audio thread must not touch.
public struct Four<Element: Sendable>: Sendable {
    private var a, b, c, d: Element

    public init(repeating value: Element) { a = value; b = value; c = value; d = value }

    public subscript(index: Int) -> Element {
        @inline(__always) get {
            switch index {
            case 0: return a
            case 1: return b
            case 2: return c
            default: return d
            }
        }
        @inline(__always) set {
            switch index {
            case 0: a = newValue
            case 1: b = newValue
            case 2: c = newValue
            default: d = newValue
            }
        }
    }
}

/// How many of your own gun mounts, and how many other aircraft, can be heard at once.
@inline(__always) public var slotCount: Int { 4 }

/// What an engine is doing right now.
public struct EngineSound: Sendable {
    public var tone = EngineTone.silent
    /// False once the engine has stopped: no fuel, or destroyed.
    public var isRunning = false
    /// Engine output after spool-up, 0...1.
    public var power: Float = 0
    /// Emergency power or afterburner, 0...1.
    public var boost: Float = 0
    /// Battle damage, 0 healthy ... 1 about to quit.
    public var roughness: Float = 0

    public init() {}

    public init(tone: EngineTone, power: Float, boost: Float = 0, roughness: Float = 0) {
        self.tone = tone
        self.isRunning = true
        self.power = power
        self.boost = boost
        self.roughness = roughness
    }
}

/// One gun mount: how it sounds and whether it is firing.
public struct GunSound: Sendable, Equatable {
    public var caliber: Float = 0            // mm
    public var roundsPerMinute: Float = 0    // per barrel
    public var barrels: Int32 = 0            // guns in this mount, all firing at once
    public var isFiring = false

    public init() {}

    public init(caliber: Double, roundsPerMinute: Double, barrels: Int, isFiring: Bool = false) {
        self.caliber = Float(caliber)
        self.roundsPerMinute = Float(roundsPerMinute)
        self.barrels = Int32(barrels)
        self.isFiring = isFiring
    }

    public init(_ mount: GunMount, isFiring: Bool = false) {
        self.init(caliber: mount.caliber, roundsPerMinute: mount.roundsPerMinute, barrels: mount.count, isFiring: isFiring)
    }

    /// A single gun this fast has to be a rotary cannon, which needs a moment to spin up.
    var isRotary: Bool { barrels == 1 && roundsPerMinute >= 4_000 }
}

/// Another aircraft close enough to hear.
public struct NearbyAircraft: Sendable {
    /// Which aircraft this is. When it changes, the old sound fades out before the new one begins.
    public var id: Int32 = -1
    public var engine = EngineSound()
    public var gun = GunSound()
    public var distance: Float = .greatestFiniteMagnitude   // m
    public var pan: Float = 0                               // -1 left ... 1 right
    public var doppler: Float = 1                           // heard pitch / true pitch

    public init() {}
}

/// What the seeker of the selected infrared missile hears.
public enum SeekerState: UInt8, Sendable {
    case off, searching, locked
}

/// What the radar warning receiver hears, from harmless to urgent.
public enum RadarWarningState: UInt8, Sendable {
    case silent, search, tracking, launch
}

/// Everything that sounds continuously, described once per picture frame.
public struct SoundFrame: Sendable {
    public var engine = EngineSound()
    public var airspeed: Float = 0          // indicated, m/s
    /// How hard the turn bears on propeller and intake: 0 straight ahead ... 1 as hard as the pilot can stand.
    public var labor: Float = 0
    /// Gear, flaps and airbrake standing in the wind, 0...1.
    public var turbulence: Float = 0
    /// 0 smooth air over the wing ... 1 deep in the stall.
    public var buffet: Float = 0
    /// Holes in the airframe, 0...1.
    public var damage: Float = 0
    /// 0 inside the cockpit ... 1 watching from outside.
    public var exterior: Float = 0
    public var guns = Four(repeating: GunSound())
    public var others = Four(repeating: NearbyAircraft())
    /// Speed over the ground on wheels, and on bare metal, m/s; 0 in the air.
    public var rolling: Float = 0
    public var scraping: Float = 0
    /// 0 smooth runway ... 1 open field.
    public var roughness: Float = 0
    public var gearMoving = false
    public var flapsMoving = false
    public var seeker = SeekerState.off
    public var radarWarning = RadarWarningState.silent

    public init() {}

    /// Without the tones that the pilot has switched off.
    @_spi(Checks) public func hearing(_ tones: CockpitTones) -> SoundFrame {
        var frame = self
        if tones != .all { frame.seeker = .off }
        if tones == .none { frame.radarWarning = .silent }
        return frame
    }

    /// One NaN would stay in the filters for good, so none may get in.
    var madeFinite: SoundFrame {
        var frame = self
        frame.engine.makeFinite()
        finite(&frame.airspeed)
        finite(&frame.labor)
        finite(&frame.turbulence)
        finite(&frame.buffet)
        finite(&frame.damage)
        finite(&frame.exterior)
        finite(&frame.rolling)
        finite(&frame.scraping)
        finite(&frame.roughness)
        for i in 0..<slotCount {
            frame.guns[i].makeFinite()
            frame.others[i].engine.makeFinite()
            frame.others[i].gun.makeFinite()
            finite(&frame.others[i].distance, otherwise: .greatestFiniteMagnitude)
            finite(&frame.others[i].pan)
            finite(&frame.others[i].doppler, otherwise: 1)
        }
        return frame
    }
}

private func finite(_ value: inout Float, otherwise fallback: Float = 0) {
    if !value.isFinite { value = fallback }
}

private extension EngineSound {
    mutating func makeFinite() {
        finite(&power)
        finite(&boost)
        finite(&roughness)
        power = clamp(power, 0, 1)
        boost = clamp(boost, 0, 1)
        roughness = clamp(roughness, 0, 1)
        // Converting NaN to a whole number would crash, and phases are converted all the time.
        let numbers = SIMD8(tone.idleRPM, tone.ratedRPM, tone.propGearing, tone.supercharger,
                            tone.whineHertz, tone.idleSpool, tone.whineLevel, tone.roarHertz)
        let isPlausible = numbers.sum().isFinite && numbers.min() >= 0 && max(tone.idleRPM, tone.ratedRPM) <= 20_000
            && (1...64).contains(tone.cylinders)
        if !isPlausible { tone = .silent }
    }
}

private extension GunSound {
    mutating func makeFinite() {
        finite(&caliber)
        finite(&roundsPerMinute)
        // No gun is faster than this, and an endless rate would never finish a block.
        roundsPerMinute = clamp(roundsPerMinute, 0, 12_000)
        barrels = max(0, barrels)
    }
}

/// Sounds that happen once.
public enum Cue: Sendable, Equatable {
    case hit(caliber: Float)                // a shell striking your own aircraft
    case explosion(size: Float)             // 1 is a fighter blowing up, 0.3 a missile warhead
    case flakBurst
    case missileLaunch
    case ejection
    case gearLocked                         // end of travel
    case flapsStopped
    case touchdown(force: Float, chirps: Bool) // 1 is an ordinary landing; tyres chirp on a hard runway
    case chuteOpens
    case menuMove, menuSelect, menuBack, menuDenied

    /// Menu sounds keep working while the game is paused.
    var isInterface: Bool {
        switch self {
        case .menuMove, .menuSelect, .menuBack, .menuDenied: return true
        default: return false
        }
    }

    /// The size decides how long a sound lasts, and NaN cannot be converted to a number of samples.
    var isFinite: Bool {
        switch self {
        case .hit(let size), .explosion(let size), .touchdown(let size, _): return size.isFinite
        default: return true
        }
    }
}

/// Where a one-time sound happens, as seen from the listener.
public struct SoundPlace: Sendable, Equatable {
    public var distance: Float   // m
    public var pan: Float        // -1 left ... 1 right

    public init(distance: Float, pan: Float) {
        self.distance = distance
        self.pan = pan
    }

    /// In or on your own aircraft.
    public static let here = SoundPlace(distance: 0, pan: 0)
}

public enum MusicPiece: Int, CaseIterable, Sendable {
    case menu, briefing, success, failure
}

/// Volumes and switches. Volumes are slider positions, 0...1.
@_spi(Checks) public struct MixSettings: Sendable {
    public var master: Float = 1
    public var effects: Float = 1
    public var music: Float = 1
    public var isMuted = false
    public var isOpen = false            // between start and stop
    public var gamePaused = false
    public var musicPaused = false

    public init() {}

    /// Sliders feel even when gain grows with the square of their position.
    static func gain(slider: Float) -> Float {
        let position = clamp(slider, 0, 1)
        return position * position
    }
}

enum SoundCommand: Sendable {
    case cue(Cue, SoundPlace)
    case music(score: Int32)
    case endMusic
    case endFlight
}
