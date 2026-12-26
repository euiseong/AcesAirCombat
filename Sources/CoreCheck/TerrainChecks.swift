import Dispatch
import Foundation
import simd
import SkyCore

/// Checks of the ground in every region.
func checkTerrain() {
    check("terrain: every region has its map", MapFolder.missing.isEmpty, MapFolder.missing.map(\.rawValue).joined(separator: ", "))
    guard MapFolder.missing.isEmpty else { return }
    checkPlaces()
    checkRivers()
    for region in Region.allCases {
        let name = region.rawValue
        let start = DispatchTime.now().uptimeNanoseconds
        let terrain = MappedTerrain(reading: region)
        let setup = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        let again = MappedTerrain(reading: region)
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

        // Airfields: one at least for everybody who flies here, and the real ones where they were.
        let plans = AirfieldPlan.plans(for: region)
        let flown = Set(Mission.all.filter { $0.region == region }.map(\.side)).union(Theater.allCases.contains { $0.home == region } ? Side.allCases : [])
        let homeless = flown.filter { side in !terrain.airfields.contains { $0.side == side } }
        check("terrain \(name): whoever flies here has an airfield", homeless.isEmpty && plans.count == terrain.airfields.count, "\(terrain.airfields.count) airfields")
        let strays = zip(plans, terrain.airfields).compactMap { plan, field -> String? in
            let away = simd_distance(region.place(latitude: plan.latitude, longitude: plan.longitude), SIMD2(field.center.x, field.center.z))
            return away > (plan.isInvented ? 14_000 : 3_100) ? "\(field.name) \(Int(away)) m" : nil
        }
        check("terrain \(name): airfields lie where they were", strays.isEmpty, strays.joined(separator: ", "))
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

/// Large rivers run from one place to the other without a gap. Bridges and weirs once cut them to pieces.
private func checkRivers() {
    typealias Point = (latitude: Double, longitude: Double)
    let rivers: [(region: Region, name: String, from: Point, to: Point)] = [
        (.ruhr, "Rhine", (50.82, 7.00), (51.827, 6.25)), (.ardennes, "Rhine", (50.579, 7.240), (50.941, 6.966)), (.normandy, "Seine", (49.525, 0.725), (49.43, 0.23)),
        (.harz, "Elbe", (52.13, 11.645), (52.54, 11.98)), (.yalu, "Yalu", (40.35, 124.735), (39.95, 124.30)), (.suwon, "Han River", (37.53, 127.26), (37.63, 126.70)),
        (.hanoi, "Red River", (21.296, 105.435), (20.639, 106.032)), (.thanhHoa, "Ma River", (19.840, 105.793), (19.79, 105.92)), (.kanto, "Tone", (35.88, 140.30), (35.75, 140.80)),
    ]
    var gaps: [String] = []
    for river in rivers {
        let terrain = MappedTerrain.of(river.region), step = 40.0
        let from = river.region.place(latitude: river.from.latitude, longitude: river.from.longitude)
        let to = river.region.place(latitude: river.to.latitude, longitude: river.to.longitude)
        func isWet(_ cell: SIMD2<Int32>) -> Bool { terrain.relief(x: Double(cell.x) * step, z: Double(cell.y) * step).depth > 0 }
        /// The water nearest to a place that is only roughly known.
        func water(near place: SIMD2<Double>) -> SIMD2<Int32>? {
            let middle = SIMD2<Int32>(Int32(place.x / step), Int32(place.y / step))
            for ring in Int32(0)...40 {
                for x in -ring...ring { for z in -ring...ring where max(abs(x), abs(z)) == ring && isWet(middle &+ SIMD2(x, z)) { return middle &+ SIMD2(x, z) } }
            }
            return nil
        }
        guard let start = water(near: from), let end = water(near: to) else { gaps.append("\(river.region): no \(river.name)"); continue }
        // Along the water, not further from the straight way than a bend of the river.
        let low = simd_min(from, to) - 15_000, high = simd_max(from, to) + 15_000
        var seen: Set<SIMD2<Int32>> = [start], open = [start], nearest = Double.infinity
        while let cell = open.popLast(), !seen.contains(end) {
            nearest = min(nearest, simd_distance(SIMD2(Double(cell.x), Double(cell.y)), SIMD2(Double(end.x), Double(end.y))) * step)
            for x in Int32(-1)...1 {
                for z in Int32(-1)...1 {
                    let next = cell &+ SIMD2(x, z), place = SIMD2(Double(next.x), Double(next.y)) * step
                    guard !seen.contains(next), all(place .> low), all(place .< high), isWet(next) else { continue }
                    seen.insert(next)
                    open.append(next)
                }
            }
        }
        if !seen.contains(end) { gaps.append("\(river.region): the \(river.name) stops \(Int(nearest / 1_000)) km short") }
    }
    check("terrain: large rivers have no gaps", gaps.isEmpty, gaps.joined(separator: ", "))
}

/// Summits as high as they are, towns on dry ground, bays and rivers wet: the maps show the right country the right way round.
private func checkPlaces() {
    // Metres above the sea, from general knowledge, not from the measurements the maps were made of.
    let summits: [(region: Region, name: String, height: Double)] = [
        (.harz, "Brocken", 1_141), (.kanto, "Mount Fuji", 3_776), (.kanto, "Mount Amagi", 1_406), (.suwon, "Mount Pukhan", 836),
        (.suwon, "Mount Kwanak", 632), (.suwon, "Mount Hwaak", 1_468), (.hanoi, "Ba Vi", 1_296), (.hanoi, "Tam Dao", 1_591), (.ardennes, "Signal de Botrange", 694),
        (.rabaul, "The Mother", 688), (.marianas, "Mount Tapochau", 474), (.ruhr, "Nordhelle", 663), (.normandy, "Mont Pinçon", 362), (.okinawa, "Mount Yonaha", 503),
    ]
    Language.current = .english
    defer { Language.current = .korean }
    var wrong: [String] = [], dry: [String] = [], wet: [String] = [], far: [String] = []
    for region in Region.allCases {
        let terrain = MappedTerrain.of(region), landmarks = Landmark.all(in: terrain)
        for summit in summits where summit.region == region {
            guard let found = landmarks.first(where: { $0.name == summit.name }) else { wrong.append("\(summit.name) is missing"); continue }
            // The measurements, 90 m apart, take the tip off a sharp one.
            if abs(found.position.y - summit.height) > 25 + 0.06 * summit.height { wrong.append("\(summit.name) \(Int(found.position.y)) m, not \(Int(summit.height))") }
        }
        for landmark in landmarks {
            let place = landmark.position, ground = terrain.relief(x: place.x, z: place.z)
            if max(abs(place.x), abs(place.z)) > 100_000 { far.append("\(region): \(landmark.name)") }
            switch landmark.kind {
            case .town, .peak, .island: if ground.depth > 0 { wet.append("\(region): \(landmark.name)") }
            case .bay, .riverMouth, .river: if ground.depth <= 0 { dry.append("\(region): \(landmark.name)") }
            }
        }
    }
    check("terrain: summits are as high as they are", wrong.isEmpty, wrong.joined(separator: ", "))
    check("terrain: towns, peaks and islands are dry", wet.isEmpty, wet.joined(separator: ", "))
    check("terrain: bays, rivers and their mouths are wet", dry.isEmpty, dry.joined(separator: ", "))
    check("terrain: every named place is on the map", far.isEmpty, far.joined(separator: ", "))
}
