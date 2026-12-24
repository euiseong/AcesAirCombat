import SkyCore
import simd

/// The simulation rolls on the points in `GearPlan`, the picture shows the wheels of the model. If they differed, the
/// aircraft would float above the runway or sink into it.
extension AircraftSheet {
    static func checkWheels(_ models: [AircraftModel]) -> Bool {
        let tolerance: Float = 0.03
        var isGood = true, widest: Float = 0, count = 0
        for model in models {
            guard let plan = GearPlan.plan(for: model.id) else { continue }
            count += 1
            let gear = model.layers[AirframeBuilder.Layer.gear.rawValue].vertices.map { SIMD3<Float>($0.px, $0.py, $0.pz) }
            let pairs = [("main wheel", plan.main, lowest(gear.filter { $0.x > 0.6 })), ("nose or tail wheel", plan.third, lowest(gear.filter { abs($0.x) < 0.5 }))]
            for (name, planned, drawn) in pairs {
                let error = simd_distance(SIMD3<Float>(planned), drawn)
                widest = max(widest, error)
                guard error > tolerance else { continue }
                print("\(model.id): \(name) drawn at \(drawn), simulated at \(planned)")
                isGood = false
            }
        }
        print(String(format: "wheels: drawn and simulated ones of %d types agree within %.1f mm", count, widest * 1_000))
        return isGood && count == 20
    }

    /// Where a wheel touches the ground: the middle of its lowest vertices.
    private static func lowest(_ points: [SIMD3<Float>]) -> SIMD3<Float> {
        let height = points.map(\.y).min() ?? 0
        let touching = points.filter { $0.y < height + 0.004 }
        return touching.reduce(.zero, +) / Float(max(touching.count, 1))
    }
}
