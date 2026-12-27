import SkyCore
import simd

/// Everything the renderer needs for one picture. The simulation fills it; the renderer only reads it.
struct SceneFrame {
    var camera: CameraPose
    var time: Double
    var aircraft: [AircraftInstance] = []
    var tracers: [Tracer] = []
    var puffs: [Puff] = []
    var chutes: [DragChute] = []
    var hud = HUDCanvas()
    var sun = simd_normalize(Vec3(0.45, 0.55, -0.70))   // toward it
    var darkness = 0.0          // 0 day ... 1 night
    var weather = Weather.clear
    var terrain: any TerrainSource = OpenSea(theater: .europe)
    /// The camera that looks back for the mirrors, or nil when none can be seen.
    var rear: CameraPose?
    var map: MapPicture?
    /// The cockpit round the camera, when the player sits in the real one.
    var cockpit: CockpitView?
}

/// A picture made on the CPU. Each is copied to the GPU once, the first time a frame shows it.
final class MapPicture: Sendable {
    let width: Int
    let height: Int
    let pixels: [UInt8]         // sRGB red, green, blue and opacity, row by row from the top left

    init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height * 4)
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

struct AircraftInstance {
    var specID: String
    var position: Vec3
    var attitude: Quat
    var power: Double = 0       // 0...1, spins the propeller
    var boost: Double = 0       // 0...1, afterburner flame
    var gear: Double = 0
    var flaps: Double = 0
    /// The camera sits in it: no canopy, seat or pilot, and an opening where the cockpit is.
    var isCockpitView = false
    var isOnGround = false      // no airstream to turn a dead propeller
}

struct Tracer {
    var tail: Vec3
    var head: Vec3
    var color: SIMD3<Float>     // linear RGB
}

/// One piece of smoke, fire, flak or an explosion.
struct Puff {
    enum Kind: Float {
        case cloud      // faces the camera
        case flash      // light alone, with rays
        case spark      // a line along `streak`
        case shard      // a torn piece of sheet metal that tumbles
        case ring       // lies flat: foam round a splash, dust that runs along the ground
        case pool       // lies flat: light on the ground
    }


    var position: Vec3
    var radius: Double          // m
    var color: SIMD4<Float>     // linear RGB and opacity
    var glow: Float             // 0 lit by the sun ... 1 gives off its own light
    var seed: Float = 0         // 0...1, picks the shape; keep it the same for the life of the puff
    var kind = Kind.cloud
    /// Of burning gas: above 1 white, 0.5 orange, 0.2 the last red before it is smoke.
    var heat: Float = 0
    var spin: Float = 0         // rad turned so far
    var streak = Vec3.zero      // m, from the tail to the head of a spark
}
