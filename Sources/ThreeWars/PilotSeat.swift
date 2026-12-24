import simd
import SkyCore

/// What the views from inside need to know of a model: where the pilot's eyes are and where the fuselage is open.
/// In stations while the model is being built, in body axes afterwards.
struct PilotSeat {
    /// Of the opening and of the hull. Must match `Opening` in the aircraft shaders.
    static let samples = 16

    /// Of the pilot sitting upright, looking through the middle of the gunsight.
    var eye: Float3
    /// Height of the edge of the cockpit.
    let sill: Float
    /// The opening runs from the foot of the windscreen to just behind the seat.
    var front: Float
    var back: Float
    /// Half its width, evenly spaced from `front` to `back`.
    let halfWidths: [Float]
    /// The fuselage from the nose to half a metre behind `back`: middle, half the height and half the width of its sections.
    var hullFront: Float
    let hull: [Float3]

    /// `s` is the station of the seat back, `head` the top of the helmet.
    init(s: Float, sill: Float, head: Float, hood: Hull, fuselage: Hull) {
        eye = Float3(0, head - 0.12, s - 0.24)
        self.sill = sill
        // The glass starts inside the fuselage and comes out of it a little farther back.
        // What lies ahead of the instrument panel is deck, even under the windscreen.
        let stations = stride(from: max(hood.start, eye.z - 0.85), to: eye.z, by: 0.02)
        let front = stations.first { hood.shape(at: $0)[0] > fuselage.shape(at: $0)[0] + 0.05 } ?? hood.start
        let back = min(s + 0.30, hood.end)
        self.front = front
        self.back = back
        halfWidths = (0..<Self.samples).map { i in
            hood.shape(at: front + (back - front) * Float(i) / Float(Self.samples - 1))[2] / 2 - 0.025
        }
        hullFront = fuselage.start
        hull = (0..<Self.samples).map { i in
            let shape = fuselage.shape(at: fuselage.start + (back + 0.5 - fuselage.start) * Float(i) / Float(Self.samples - 1))
            return Float3((shape[0] + shape[1]) / 2, (shape[0] - shape[1]) / 2, shape[2] / 2)
        }
    }

    mutating func move(aft distance: Float) {
        eye.z += distance
        front += distance
        hullFront += distance
        back += distance
    }

    // MARK: For everyone

    /// The pilot's eyes in the body axes of the simulation, m.
    static func eye(in id: String) -> Vec3 { Vec3(of(id).eye) }

    static func of(_ id: String) -> PilotSeat { all[id] ?? all[AircraftShapes.fallback]! }

    private static let all: [String: PilotSeat] = {
        var seats: [String: PilotSeat] = [:]
        for shape in AircraftShapes.fighters {
            var builder = AirframeBuilder(livery: shape.livery, isFine: false)
            shape.describe(&builder)
            builder.finish()
            seats[shape.id] = builder.seat
        }
        return seats
    }()
}
