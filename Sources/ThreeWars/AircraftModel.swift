import Foundation
import simd

/// Size of each type, metres: span and length as in the simulation's roster, height from memory. Span is over the wing tips, or over the
/// tanks where those are fixed (F9F). Length is without nose or fin probes, which matters for the
/// MiG-19 and MiG-21. Height is parked, so it depends on gear and stance and is not checked.
enum AircraftDimensions {
    static let table: [(id: String, span: Float, length: Float, height: Float)] = [
        ("p51d",     11.28,  9.83,  4.08),
        ("p47d",     12.43, 11.02,  4.47),
        ("bf109g",    9.92,  8.95,  2.60),
        ("fw190d9",  10.51, 10.19,  3.36),
        ("f6f5",     13.06, 10.24,  3.99),
        ("f4u1d",    12.50, 10.16,  4.90),
        ("a6m5",     11.00,  9.12,  3.57),
        ("ki84",     11.24,  9.92,  3.39),
        ("f86f",     11.31, 11.43,  4.50),
        ("f80c",     11.81, 10.49,  3.43),
        ("f9f2",     11.58, 11.41,  3.45),
        ("mig15bis", 10.09, 10.10,  3.70),
        ("la11",      9.80,  8.62,  3.47),
        ("yak9p",     9.74,  8.55,  3.00),
        ("f4e",      11.71, 19.20,  5.02),
        ("f8e",      10.87, 16.61,  4.80),
        ("f105d",    10.65, 19.63,  5.97),
        ("mig17f",    9.63, 11.26,  3.80),
        ("mig19",     9.00, 12.54,  3.89),
        ("mig21",     7.15, 14.10,  4.13),
        ("b17g",     31.62, 22.66,  5.82),
        ("g4m",      24.89, 19.97,  6.00),
        ("b29",      43.05, 30.18,  8.46),
        ("b52d",     56.39, 47.70, 14.73),
    ]

    static let tolerance: Float = 0.03
}

/// One type, ready to be copied to the GPU.
struct AircraftModel {
    let id: String
    /// One mesh per `AirframeBuilder.Layer`.
    let layers: [AirframeMesh]
    /// Opaque parts only, for use at a distance.
    let coarse: AirframeMesh
    let hinges: [Hinge]
    let marks: [Mark]
    let livery: Livery
    let seat: PilotSeat?     // bombers may have none
    let radius: Float        // of a sphere around the airframe, centered on the origin, m
    let reach: Float         // the same around everything, with the wheels down and flames at full length
    let span: Float
    let length: Float
    let height: Float        // wheels down, thrust line level
    let middle: Float        // z halfway between nose and tail

    init(id: String, livery: Livery, describe: (inout AirframeBuilder) -> Void) {
        var fine = AirframeBuilder(livery: livery, isFine: true)
        describe(&fine)
        fine.finish()
        var coarse = AirframeBuilder(livery: livery, isFine: false)
        describe(&coarse)
        coarse.finish()
        self.id = id
        self.livery = livery
        layers = fine.meshes
        self.coarse = coarse.meshes[AirframeBuilder.Layer.solid.rawValue] + coarse.meshes[AirframeBuilder.Layer.cockpit.rawValue]
        seat = fine.seat
        hinges = fine.hinges
        marks = fine.marks
        span = fine.halfSpan * 2
        length = fine.lastStation - fine.firstStation
        middle = (fine.lastStation + fine.firstStation) / 2 - fine.origin
        let wheels = fine.meshes[AirframeBuilder.Layer.gear.rawValue].vertices.map(\.py).min() ?? fine.lowest
        height = fine.highest - min(wheels, fine.lowest)
        func farthest(_ mesh: AirframeMesh) -> Float { mesh.vertices.reduce(0) { max($0, simd_length($1.position)) } }
        radius = farthest(fine.meshes[AirframeBuilder.Layer.solid.rawValue])
        reach = fine.meshes.map(farthest).max() ?? radius
    }

    /// All types at once, spread over the processor cores.
    static func buildAll() -> [AircraftModel] {
        let types = AircraftShapes.all
        var models = [AircraftModel?](repeating: nil, count: types.count)
        models.withUnsafeMutableBufferPointer { slots in
            let output = UncheckedSlots(slots)
            DispatchQueue.concurrentPerform(iterations: types.count) { i in
                output.slots[i] = AircraftModel(id: types[i].id, livery: types[i].livery, describe: types[i].describe)
            }
        }
        return models.compactMap { $0 }
    }

    /// Each iteration writes its own slot, so sharing the buffer is safe.
    private struct UncheckedSlots: @unchecked Sendable {
        let slots: UnsafeMutableBufferPointer<AircraftModel?>
        init(_ slots: UnsafeMutableBufferPointer<AircraftModel?>) { self.slots = slots }
    }
}

/// The list of descriptions. Each lives in the file of its war.
enum AircraftShapes {
    typealias Description = (id: String, livery: Livery, describe: (inout AirframeBuilder) -> Void)

    static let fighters: [Description] = secondWorldWar + korea + vietnam
    static let all: [Description] = fighters + bombers

    /// Drawn for an id that is not in the list, so that a mistake shows up as a wrong
    /// aircraft rather than an invisible one.
    static let fallback = "f86f"
}
