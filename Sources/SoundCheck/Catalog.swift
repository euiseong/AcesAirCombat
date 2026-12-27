import Foundation
import SkyCore
@_spi(Checks) import SkySound

/// Renders a synthesizer into memory, step by step.
final class Studio {
    let core: SynthCore
    private(set) var tape = Clip(left: [], right: [])
    /// Frames asked for at a time, as an audio device would.
    let chunk: Int

    init(seed: UInt64 = 1, chunk: Int = 512, mixing: MixSettings = .open) {
        core = SynthCore(seed: seed)
        self.chunk = chunk
        core.post(mixing)
        roll(0.1)          // let the volume open
        tape = Clip(left: [], right: [])
    }

    @discardableResult
    func roll(_ seconds: Double) -> Clip {
        let total = Int(seconds * Clip.rate)
        var left = [Float](repeating: 0, count: total), right = left
        left.withUnsafeMutableBufferPointer { l in
            right.withUnsafeMutableBufferPointer { r in
                var done = 0
                while done < total {
                    let count = min(chunk, total - done)
                    core.render(left: l.baseAddress! + done, right: r.baseAddress! + done, frames: count)
                    done += count
                }
            }
        }
        tape.left += left
        tape.right += right
        return Clip(left: left, right: right)
    }
}

extension MixSettings {
    static var open: MixSettings {
        var mixing = MixSettings()
        mixing.isOpen = true
        return mixing
    }
}

// Engines with round figures that are easy to work out by hand.
let plainV12 = EngineTone.piston(cylinders: 12, ratedRPM: 3_000, propGearing: 0.5, blades: 3, idleRPM: 600)
let plainRadial = EngineTone.piston(cylinders: 18, ratedRPM: 2_700, propGearing: 0.5, blades: 4, idleRPM: 700)
let plainJet = EngineTone.jet(whineHertz: 2_500, idleSpool: 0.6, whineLevel: 0.5, roarHertz: 400)

extension EngineTone {
    /// Strokes per second at full power: every cylinder on every second turn.
    var firing: Double { Double(ratedRPM) / 120 * Double(cylinders) }
}

func soundFrame(_ change: (inout SoundFrame) -> Void) -> SoundFrame {
    var frame = SoundFrame()
    change(&frame)
    return frame
}

func neighbor(_ tone: EngineTone, distance: Float, pan: Float = 0, doppler: Float = 1, id: Int32 = 7) -> NearbyAircraft {
    var other = NearbyAircraft()
    other.id = id
    other.engine = EngineSound(tone: tone, power: 1)
    other.distance = distance
    other.pan = pan
    other.doppler = doppler
    return other
}

/// Every continuous sound, alone.
let continuousSounds: [(name: String, frame: SoundFrame)] = [
    ("piston engine, idle", soundFrame { $0.engine = EngineSound(tone: .merlin, power: 0) }),
    ("piston engine, full power", soundFrame { $0.engine = EngineSound(tone: .merlin, power: 1) }),
    ("piston engine, emergency power", soundFrame { $0.engine = EngineSound(tone: .doubleWasp, power: 1, boost: 1) }),
    ("piston engine, damaged", soundFrame { $0.engine = EngineSound(tone: .daimler, power: 0.8, roughness: 1) }),
    ("two piston engines, outside", soundFrame { $0.engine = EngineSound(tone: .twinAllison, power: 1); $0.exterior = 1 }),
    ("jet engine, idle", soundFrame { $0.engine = EngineSound(tone: .sabreJet, power: 0) }),
    ("jet engine, full power", soundFrame { $0.engine = EngineSound(tone: .centrifugalJet, power: 1) }),
    ("jet engine, afterburner", soundFrame { $0.engine = EngineSound(tone: .phantomJets, power: 1, boost: 1) }),
    ("jet engine, damaged", soundFrame { $0.engine = EngineSound(tone: .centuryJet, power: 0.7, roughness: 1) }),
    ("wind, 60 m/s", soundFrame { $0.airspeed = 60 }),
    ("wind, 250 m/s", soundFrame { $0.airspeed = 250 }),
    ("wind over gear and flaps", soundFrame { $0.airspeed = 70; $0.turbulence = 0.9 }),
    ("stall buffet", soundFrame { $0.airspeed = 70; $0.buffet = 1 }),
    ("damaged airframe", soundFrame { $0.airspeed = 150; $0.damage = 1 }),
    ("six .50 machine guns", soundFrame { $0.guns[0] = GunSound(caliber: 12.7, roundsPerMinute: 800, barrels: 6, isFiring: true) }),
    ("two 7.7 mm machine guns", soundFrame { $0.guns[0] = GunSound(caliber: 7.7, roundsPerMinute: 900, barrels: 2, isFiring: true) }),
    ("20 mm cannon", soundFrame { $0.guns[0] = GunSound(caliber: 20, roundsPerMinute: 700, barrels: 1, isFiring: true) }),
    ("37 mm cannon", soundFrame { $0.guns[0] = GunSound(caliber: 37, roundsPerMinute: 400, barrels: 1, isFiring: true) }),
    ("20 mm rotary cannon", soundFrame { $0.guns[0] = GunSound(caliber: 20, roundsPerMinute: 6_000, barrels: 1, isFiring: true) }),
    ("piston aircraft at 80 m", soundFrame { $0.others[0] = neighbor(.bmwRadial, distance: 80, pan: 0.5) }),
    ("jet aircraft at 80 m", soundFrame { $0.others[0] = neighbor(.fishbedJet, distance: 80, pan: -0.5) }),
    ("guns of an aircraft at 150 m", soundFrame {
        $0.others[0] = neighbor(.silent, distance: 150)
        $0.others[0].gun = GunSound(caliber: 20, roundsPerMinute: 750, barrels: 2, isFiring: true)
    }),
    ("seeker searching", soundFrame { $0.seeker = .searching }),
    ("seeker locked", soundFrame { $0.seeker = .locked }),
    ("radar warning, search", soundFrame { $0.radarWarning = .search }),
    ("radar warning, tracking", soundFrame { $0.radarWarning = .tracking }),
    ("radar warning, launch", soundFrame { $0.radarWarning = .launch }),
    ("rolling on a runway, 10 m/s", soundFrame { $0.rolling = 10 }),
    ("rolling on a runway, 60 m/s", soundFrame { $0.rolling = 60 }),
    ("rolling over a field, 40 m/s", soundFrame { $0.rolling = 40; $0.roughness = 1 }),
    ("scraping along on the belly", soundFrame { $0.scraping = 45 }),
    ("gear motor", soundFrame { $0.gearMoving = true }),
    ("flap motor", soundFrame { $0.flapsMoving = true }),
]

/// Every one-time sound, alone.
let singleSounds: [(name: String, cue: Cue, place: SoundPlace)] = [
    ("hit by 7.7 mm", .hit(caliber: 7.7), .here),
    ("hit by 20 mm", .hit(caliber: 20), .here),
    ("hit by 37 mm", .hit(caliber: 37), .here),
    ("explosion at 60 m", .explosion(size: 1), SoundPlace(distance: 60, pan: 0.4)),
    ("explosion at 2 km", .explosion(size: 1), SoundPlace(distance: 2_000, pan: -0.4)),
    ("warhead at 30 m", .explosion(size: 0.35), SoundPlace(distance: 30, pan: 0)),
    ("flak at 80 m", .flakBurst, SoundPlace(distance: 80, pan: -0.3)),
    ("missile launch", .missileLaunch, .here),
    ("ejection", .ejection, .here),
    ("gear locks", .gearLocked, .here),
    ("flaps stop", .flapsStopped, .here),
    ("gentle touchdown", .touchdown(force: 0.5, chirps: true), .here),
    ("heavy touchdown", .touchdown(force: 3, chirps: true), .here),
    ("touchdown on grass", .touchdown(force: 1.5, chirps: false), .here),
    ("drag chute opens", .chuteOpens, .here),
    ("menu move", .menuMove, .here),
    ("menu select", .menuSelect, .here),
    ("menu back", .menuBack, .here),
    ("menu denied", .menuDenied, .here),
]
