import SkyCore
import simd

/// Lamps along the runways of one's own side at night: white at the edges, green where it begins and red where it ends.
enum RunwayLights {
    static func puffs(on terrain: any TerrainSource, side: Side, seenFrom camera: CameraPose) -> [Puff] {
        let eye = camera.position, ahead = camera.attitude.act(BodyAxis.forward)
        var lamps: [Puff] = []
        for field in terrain.airfields where field.side == side && simd_distance(field.center, eye) < 25_000 {
            let along = Vec3(sin(field.heading), 0, -cos(field.heading)), across = Vec3(-along.z, 0, along.x)
            let half = field.length / 2, edge = field.width / 2 + 1.5
            // Seen along the runway, the near end is the beginning.
            let isReversed = simd_dot(ahead, along) < 0
            func light(_ distance: Double, _ offset: Double, _ color: SIMD3<Float>) {
                let place = field.center + along * distance + across * offset + Vec3(0, 0.6, 0)
                let away = simd_distance(place, eye)
                // Never smaller than about a pixel, but fainter with distance.
                let radius = max(0.4, away * 0.0013)
                lamps.append(Puff(position: place, radius: radius, color: SIMD4(color, Float((6_000 / away).clamped(0.25, 1))), glow: 1, seed: 0.5))
            }
            let count = Int(field.length / 60)
            for step in 0...count {
                let distance = -half + field.length * Double(step) / Double(count)
                for offset in [-edge, edge] { light(distance, offset, SIMD3(1, 0.86, 0.58)) }
            }
            for step in 0..<8 {
                let offset = -edge + 2 * edge * (Double(step) + 0.5) / 8
                light(-half - 3, offset, isReversed ? SIMD3(1, 0.12, 0.06) : SIMD3(0.15, 1, 0.35))
                light(half + 3, offset, isReversed ? SIMD3(0.15, 1, 0.35) : SIMD3(1, 0.12, 0.06))
            }
        }
        return lamps
    }
}
