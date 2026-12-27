import Foundation
import SkyCore

/// What the sky is like. It belongs to the picture alone: nobody in the simulation hides in a cloud or loses sight there.
struct Weather: Equatable {
    /// Share of the sky that cumulus covers, 0...1. None at 0.
    var cover: Float = 0
    /// Height above the sea at which the clouds begin, and how far the tallest of them rise, m.
    var base: Float = 1_500
    var depth: Float = 2_400
    /// Picks the arrangement.
    var seed: Float = 0
    /// How thick the haze is. 1 is a dry day after rain.
    var haze: Float = 1
    /// How much ice cloud there is far above everyone.
    var cirrus: Float = 0.35
    /// Of the clouds, m/s to the east and to the south.
    var wind = SIMD2<Float>(5, 2)

    /// Where the sky is kept open, m to the east and to the south: nobody is to start in the middle of a cloud.
    var opening: SIMD2<Double>?

    /// Whether there is so much that one cannot fly round it. Then it lies below the fight or above it.
    var isClosed: Bool { cover > 0.5 }

    static let clear = Weather()
}

extension Weather {
    /// The sky that a sortie happens to meet. `seed` decides it, `amount` settles how much cloud there is: none at 0, and at
    /// 1 a grey sheet with a few holes.
    init(for mission: Mission, amount: Double? = nil, seed: UInt64) {
        // How high the clouds stand over that region, how tall they can grow, and how clear the air is.
        switch mission.region {
        case .normandy: self.init(base: 1_350, depth: 2_300, haze: 1.05)
        case .ardennes: self.init(base: 1_500, depth: 1_700, haze: 0.90)
        case .ruhr: self.init(base: 1_500, depth: 2_200, haze: 1.20)
        case .harz: self.init(base: 1_700, depth: 2_300, haze: 1.00)
        case .rabaul, .leyte: self.init(base: 900, depth: 3_000, haze: 0.90)
        case .marianas, .okinawa: self.init(base: 850, depth: 2_300, haze: 0.80)
        case .kanto: self.init(base: 1_300, depth: 2_000, haze: 0.90)
        case .yalu: self.init(base: 2_500, depth: 1_800, haze: 0.75)
        case .suwon: self.init(base: 1_900, depth: 1_800, haze: 0.90)
        case .hanoi, .thanhHoa: self.init(base: 1_300, depth: 2_900, haze: 1.15)
        }
        var chance = SeededRandom(seed: seed)
        // One day in eight there is not a cloud, and all the rest is equally likely.
        let day = Double.random(in: 0..<1, using: &chance)
        cover = Float(day < 0.125 ? 0 : 0.08 + 0.92 * (day - 0.125) / 0.875)
        // Over the Ardennes they fly because the sky has cleared at last.
        if mission.region == .ardennes { cover *= 0.5 }
        // In the dark clouds are only holes in the stars.
        if !(6...18).contains(mission.hour) { cover *= 0.55 }
        if let amount { cover = Float(amount) }
        base *= Float.random(in: 0.95...1.2, using: &chance)
        makeRoom(for: mission)
        cirrus = Float.random(in: 0.1...0.65, using: &chance)
        self.seed = Float(Int.random(in: 0..<4_096, using: &chance))
    }

    /// The enemy sees through clouds and the player does not.
    private mutating func makeRoom(for mission: Mission) {
        guard isClosed, let lead = mission.flights.first?.start.altitude else { return }
        depth += (1_100 - depth) * min((cover - 0.5) / 0.25, 1)
        let heights = mission.flights.map { Float($0.start.altitude) }, lowest: Float = 700
        if let low = heights.min(), low - depth - 100 >= lowest {
            base = min(base, low - depth - 100)
        } else if let high = heights.max(), high <= 3_800 {
            base = max(base, high + 400)
        } else {
            base = max(min(base, Float(lead) - depth - 300), lowest)
        }
    }
}
