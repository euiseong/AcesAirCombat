import Dispatch
import Foundation
import simd
import SkyCore

/// Checks of the ground in every theater. Called from main.swift before the summary.
func checkTerrain() {
    for theater in Theater.allCases {
        let name = theater.rawValue
        let start = DispatchTime.now().uptimeNanoseconds
        let terrain = TheaterTerrain(theater: theater)
        let setup = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        let again = TheaterTerrain(theater: theater)
        var random = SeededRandom(seed: 7)
        func anywhere(_ reach: Double) -> SIMD2<Double> {
            SIMD2(.random(in: -reach...reach, using: &random), .random(in: -reach...reach, using: &random))
        }

        // The same input gives the same answer, also from another instance and beyond the map.
        var same = true, sane = true, agrees = true
        var low = Double.infinity, high = -Double.infinity
        for _ in 0..<60_000 {
            let p = anywhere(260_000)
            let h = terrain.height(x: p.x, z: p.y)
            same = same && h == terrain.height(x: p.x, z: p.y) && h == again.height(x: p.x, z: p.y)
            sane = sane && h.isFinite && h >= 0 && h < 6_000
            let ground = terrain.relief(x: p.x, z: p.y)
            agrees = agrees && ground.height == h
            low = min(low, h)
            high = max(high, h)
        }
        check("terrain \(name): repeatable", same)
        check("terrain \(name): heights are finite, not below the sea and not absurd", sane, "\(text(low)) to \(text(high)) m")
        check("terrain \(name): relief agrees with height", agrees)

        // A lost aircraft or shell must not bring the game down. Reaching the next line is most of this check.
        var holds = true
        for odd in [1e7, -1e10, 1e15, 1e19, .infinity, -.infinity, .nan, .greatestFiniteMagnitude] {
            for p in [SIMD2(odd, 0), SIMD2(0, odd), SIMD2(odd, odd)] {
                let h = terrain.height(x: p.x, z: p.y)
                _ = terrain.surface(x: p.x, z: p.y)
                holds = holds && h.isFinite && h >= 0 && h < 9_000
            }
        }
        check("terrain \(name): absurd coordinates give an ordinary height", holds)

        // No cliffs steeper than the steepest rock, and no jumps at all when the step shrinks to a centimetre.
        var steepest = 0.0, jump = 0.0, jumpAt = SIMD2<Double>.zero
        func probe(_ p: SIMD2<Double>, _ direction: SIMD2<Double>) {
            let here = terrain.height(x: p.x, z: p.y)
            let near = p + direction * 0.01, far = p + direction * 4
            let leap = abs(terrain.height(x: near.x, z: near.y) - here)
            if leap > jump { jump = leap; jumpAt = p }
            steepest = max(steepest, abs(terrain.height(x: far.x, z: far.y) - here) / 4)
        }
        for _ in 0..<200_000 {
            let angle = Double.random(in: 0...(2 * .pi), using: &random)
            probe(anywhere(130_000), SIMD2(cos(angle), sin(angle)))
        }
        check("terrain \(name): no steps between neighbouring points", jump < 0.06, "largest over 1 cm: \(String(format: "%.3f", jump)) m at \(jumpAt)")
        check("terrain \(name): slopes stay below 6 in 1", steepest < 6, "steepest over 4 m: \(text(steepest))")

        // A continuous line across the whole map finds jumps that scattered points would miss.
        var walkJump = 0.0, walkAt = SIMD2<Double>.zero
        for line in 0..<12 {
            let angle = Double(line) / 12 * .pi, along = SIMD2(cos(angle), sin(angle))
            let offset = SIMD2(-along.y, along.x) * (Double(line) - 6) * 9_000
            var previous = terrain.height(x: offset.x - along.x * 110_000, z: offset.y - along.y * 110_000)
            for step in 1...110_000 {
                let p = offset + along * (Double(step) * 2 - 110_000)
                let h = terrain.height(x: p.x, z: p.y)
                if abs(h - previous) > walkJump { walkJump = abs(h - previous); walkAt = p }
                previous = h
            }
        }
        check("terrain \(name): no steps along twelve lines across the map", walkJump < 12, "largest over 2 m: \(text(walkJump)) m at \(walkAt)")

        // The renderer draws a grid of 8 m near the camera; it must show what the simulation collides with.
        var gap = 0.0, total = 0.0
        let samples = 40_000
        for _ in 0..<samples {
            let p = anywhere(100_000), grid = 8.0
            let cell = floor(p / grid), f = p / grid - cell
            func corner(_ i: Double, _ j: Double) -> Double { terrain.height(x: (cell.x + i) * grid, z: (cell.y + j) * grid) }
            let mesh = f.x + f.y <= 1
                ? corner(0, 0) * (1 - f.x - f.y) + corner(1, 0) * f.x + corner(0, 1) * f.y
                : corner(1, 1) * (f.x + f.y - 1) + corner(0, 1) * (1 - f.x) + corner(1, 0) * (1 - f.y)
            let error = abs(mesh - terrain.height(x: p.x, z: p.y))
            gap = max(gap, error)
            total += error
        }
        check("terrain \(name): the drawn mesh follows the ground", gap < 3 && total / Double(samples) < 0.10,
              "mean \(String(format: "%.3f", total / Double(samples))) m, worst \(text(gap)) m")

        // Airfields.
        for side in Side.allCases {
            let count = terrain.airfields.filter { $0.side == side }.count
            check("terrain \(name): \(side.rawValue) has two to four airfields", (2...4).contains(count), "\(count)")
        }
        var level = true, dry = true, runway = true, gentle = 0.0, inside = true
        for field in terrain.airfields {
            let s = sin(field.heading), c = cos(field.heading)
            inside = inside && abs(field.center.x) < 100_000 && abs(field.center.z) < 100_000
            for u in stride(from: -1.0, through: 1, by: 0.02) {
                for v in stride(from: -1.0, through: 1, by: 0.1) {
                    let along = u * (field.length / 2 + 200), across = v * 400
                    let x = field.center.x + s * along + c * across, z = field.center.z - c * along + s * across
                    let ground = terrain.relief(x: x, z: z)
                    level = level && abs(ground.height - field.center.y) < 0.01
                    dry = dry && ground.depth < 0 && ground.height > 2
                    if abs(along) < field.length / 2 && abs(v) < 0.05 {
                        if case .runway = terrain.surface(x: x, z: z) {} else { runway = false }
                    }
                    // The run-out around it, three times as far.
                    let far = SIMD2(field.center.x + s * along * 2.2 + c * across * 4, field.center.z - c * along * 2.2 + s * across * 4)
                    gentle = max(gentle, abs(terrain.height(x: far.x + 10, z: far.y) - terrain.height(x: far.x, z: far.y)) / 10)
                }
            }
        }
        check("terrain \(name): airfields are level", level)
        check("terrain \(name): airfields are dry", dry)
        check("terrain \(name): airfields lie on the map and their runways are runways", runway && inside)
        print("      steepest ground within two runway lengths of an airfield: \(text(gentle))")

        // What the ground is made of, as a share of the map.
        var shares: [String: Int] = [:]
        for _ in 0..<20_000 {
            let p = anywhere(100_000)
            shares["\(terrain.surface(x: p.x, z: p.y))", default: 0] += 1
        }
        print("      " + shares.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value / 200)%" }.joined(separator: ", "))

        // Cost. Scattered points are the worst case; shells ask along lines.
        let calls = 400_000
        var points: [SIMD2<Double>] = []
        for _ in 0..<4_096 { points.append(anywhere(100_000)) }
        var sum = 0.0
        let clock = DispatchTime.now().uptimeNanoseconds
        for call in 0..<calls { sum += terrain.height(x: points[call & 4_095].x + Double(call), z: points[call & 4_095].y) }
        let cost = Double(DispatchTime.now().uptimeNanoseconds - clock) / Double(calls)
        check("terrain \(name): height() is fast", cost < 1_000 && sum.isFinite, "\(text(cost)) ns per call, set up in \(text(setup)) ms")
    }
}
