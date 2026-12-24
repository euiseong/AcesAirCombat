import Foundation
import simd

/// A place that is easy to recognise from the air and has a name on the map.
public struct Landmark: Sendable {
    public enum Kind: Sendable { case town, peak, island, bay, river, riverMouth }

    public let kind: Kind
    public let name: String
    /// On the ground, or on the water.
    public let position: Vec3

    /// The most striking places of a theater, the most important of each kind first. Found once and then remembered.
    public static func all(in terrain: any TerrainSource) -> [Landmark] {
        guard terrain is TheaterTerrain else { return LandmarkSurvey(terrain).landmarks }
        return known.landmarks(of: terrain)
    }

    private static let known = Gazetteer()

    private final class Gazetteer: @unchecked Sendable {
        private let lock = NSLock()
        private var found: [Theater: [Landmark]] = [:]

        func landmarks(of terrain: any TerrainSource) -> [Landmark] {
            lock.lock()
            defer { lock.unlock() }
            if let known = found[terrain.theater] { return known }
            let landmarks = LandmarkSurvey(terrain).landmarks
            found[terrain.theater] = landmarks
            return landmarks
        }
    }
}

/// Looks the country over on a grid and picks out what stands out.
private struct LandmarkSurvey {
    private static let cells = 196
    private static let spacing = 1_000.0

    private let terrain: any TerrainSource
    private var ground: [Relief] = []
    private(set) var landmarks: [Landmark] = []

    init(_ terrain: any TerrainSource) {
        self.terrain = terrain
        let side = Self.cells
        ground.reserveCapacity(side * side)
        for cell in 0..<side * side {
            let place = Self.place(cell)
            ground.append(terrain.relief(x: place.x, z: place.y))
        }
        var names = LandmarkNames(theater: terrain.theater)
        func add(_ kind: Landmark.Kind, _ places: [SIMD2<Double>]) {
            for place in places {
                guard let name = names.next(kind, at: place) else { continue }
                landmarks.append(Landmark(kind: kind, name: name, position: Vec3(place.x, terrain.height(x: place.x, z: place.y), place.y)))
            }
        }
        add(.town, towns())
        add(.island, islands())
        add(.peak, peaks())
        for river in rivers() {
            guard let name = names.next(.river, at: river.mouth) else { continue }
            for (kind, place, suffix) in [(Landmark.Kind.riverMouth, river.mouth, " 하구"), (.river, river.middle, "")] {
                landmarks.append(Landmark(kind: kind, name: name + suffix, position: Vec3(place.x, terrain.height(x: place.x, z: place.y), place.y)))
            }
        }
        add(.bay, bays())
    }

    // MARK: The grid

    private static func place(_ cell: Int) -> SIMD2<Double> {
        let first = 0.5 - Double(cells) / 2
        let steps = SIMD2<Double>(Double(cell % cells), Double(cell / cells))
        return (steps + first) * spacing
    }

    /// The cell some steps east and south of another, or nil off the map.
    private func cell(_ cell: Int, _ east: Int, _ south: Int) -> Int? {
        let column = cell % Self.cells + east, row = cell / Self.cells + south
        return (0..<Self.cells).contains(column) && (0..<Self.cells).contains(row) ? row * Self.cells + column : nil
    }

    private func isSea(_ cell: Int) -> Bool { ground[cell].depth > 0 && ground[cell].fresh < 0.5 }

    /// The cells with the highest scores that lie at least `apart` metres from each other.
    private func best(_ count: Int, apart: Double, least: Double, _ score: (Int) -> Double) -> [Int] {
        let scores: [Double] = ground.indices.map(score)
        let ranked = ground.indices.filter { scores[$0] >= least }.sorted { (scores[$1], $0) < (scores[$0], $1) }
        var chosen: [Int] = []
        for cell in ranked where chosen.count < count {
            if chosen.allSatisfy({ simd_distance(Self.place($0), Self.place(cell)) >= apart }) { chosen.append(cell) }
        }
        return chosen
    }

    // MARK: What stands out

    private func towns() -> [SIMD2<Double>] {
        let houses = ground.indices.map { cell -> Double in
            guard ground[cell].depth < 0, let east = self.cell(cell, 1, 0), let south = self.cell(cell, 0, 1) else { return 0 }
            let slope = hypot(ground[east].height - ground[cell].height, ground[south].height - ground[cell].height) / Self.spacing
            let place = Self.place(cell)
            return terrain.cover(x: place.x, z: place.y, relief: ground[cell], slope: slope).town
        }
        func around(_ cell: Int, _ body: (Int, Double) -> Void) {
            guard houses[cell] > 0.5 else { return }
            for south in -2...2 { for east in -2...2 { if let other = self.cell(cell, east, south) { body(other, houses[other]) } } }
        }
        return best(9, apart: 24_000, least: 3) { cell in
            var sum = 0.0
            around(cell) { sum += $1 }
            return sum
        }.map { cell in
            var middle = SIMD2<Double>.zero, sum = 0.0
            around(cell) { middle += Self.place($0) * $1; sum += $1 }
            return middle / sum
        }
    }

    private func peaks() -> [SIMD2<Double>] {
        let highest = ground.map(\.height).max() ?? 0
        return best(7, apart: 30_000, least: max(0.4 * highest, 150)) { ground[$0].height }.map { cell in
            // On to the real top, which the grid has missed.
            var top = Self.place(cell), step = 400.0
            while step > 30 {
                let around = [top, top + SIMD2(step, 0), top - SIMD2(step, 0), top + SIMD2(0, step), top - SIMD2(0, step)]
                let next = around.max { terrain.height(x: $0.x, z: $0.y) < terrain.height(x: $1.x, z: $1.y) } ?? top
                if next == top { step /= 2 } else { top = next }
            }
            return top
        }
    }

    /// Land with water all round it, from a few kilometres across upward.
    private func islands() -> [SIMD2<Double>] {
        var seen = [Bool](repeating: false, count: ground.count)
        var found: [(size: Int, middle: SIMD2<Double>)] = []
        for start in ground.indices where !seen[start] && ground[start].depth < 0 {
            var queue = [start], middle = SIMD2<Double>.zero, next = 0
            seen[start] = true
            while next < queue.count {
                let here = queue[next]
                next += 1
                middle += Self.place(here)
                for (east, south) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    guard let other = cell(here, east, south), !seen[other], ground[other].depth < 0 else { continue }
                    seen[other] = true
                    queue.append(other)
                }
            }
            if (20...2_000).contains(queue.count) { found.append((queue.count, middle / Double(queue.count))) }
        }
        return found.sorted { $0.size != $1.size ? $0.size > $1.size : $0.middle.x < $1.middle.x }.prefix(9).map(\.middle)
    }

    /// Where a river meets the sea, and a place some way up it.
    private func rivers() -> [(mouth: SIMD2<Double>, middle: SIMD2<Double>)] {
        func reach(_ cell: Int, _ size: Int, _ body: (Int) -> Void) {
            for south in -size...size { for east in -size...size { if let other = self.cell(cell, east, south) { body(other) } } }
        }
        // Rivers are narrower than the grid, so look between its points and let the banks count as well.
        let quarter = 0.25 * Self.spacing
        let isRiver = ground.indices.map { cell -> Bool in
            guard ground[cell].fresh > 0.5, ground[cell].depth > -40 else { return false }
            let middle = Self.place(cell)
            return [SIMD2(-quarter, -quarter), SIMD2(quarter, -quarter), SIMD2(-quarter, quarter), SIMD2(quarter, quarter)].contains {
                terrain.relief(x: middle.x + $0.x, z: middle.y + $0.y).depth > -10
            }
        }
        var claimed = Set<Int>()
        var found: [(mouth: SIMD2<Double>, middle: SIMD2<Double>)] = []
        for start in ground.indices where isRiver[start] && !claimed.contains(start) {
            var opens = false
            reach(start, 3) { if isSea($0) { opens = true } }
            guard opens else { continue }
            var known: Set = [start], queue = [start], next = 0
            while next < queue.count {
                reach(queue[next], 3) { if isRiver[$0], known.insert($0).inserted { queue.append($0) } }
                next += 1
            }
            claimed.formUnion(known)
            // Anything shorter is a pond behind the beach.
            func distance(_ cell: Int) -> Double { simd_distance(Self.place(start), Self.place(cell)) }
            guard queue.contains(where: { distance($0) > 30_000 }), let middle = queue.first(where: { distance($0) > 22_000 }) else { continue }
            found.append((Self.place(start), Self.place(middle)))
        }
        return found
    }

    /// Open water with land on most sides.
    private func bays() -> [SIMD2<Double>] {
        let ways = (0..<16).map { step -> SIMD2<Double> in
            let angle = Double(step) * .pi / 8
            return SIMD2(sin(angle), -cos(angle))
        }
        return best(3, apart: 45_000, least: 10) { cell in
            guard isSea(cell) else { return 0 }
            var sheltered = 0.0, nearest = 20
            for way in ways {
                for distance in 1...16 {
                    guard let other = self.cell(cell, Int((way.x * Double(distance)).rounded()), Int((way.y * Double(distance)).rounded())) else { break }
                    if !isSea(other) {
                        sheltered += 1
                        nearest = min(nearest, distance)
                        break
                    }
                }
            }
            // The widest part of the water, not its last corner.
            return nearest >= 3 ? sheltered + 0.2 * Double(min(nearest, 6)) : 0
        }.map(Self.place)
    }
}

/// Invented names that sound like the region, handed out in a fixed order.
private struct LandmarkNames {
    private var lists: [String: [String]]
    private let isEurope: Bool

    init(theater: Theater) {
        isEurope = theater == .europe
        switch theater {
        case .europe:
            lists = [
                "town west": ["생바르몽", "오르빌레트", "몽트레네", "벨로리외", "케르방드", "루아젤리"],
                "town east": ["로텐발트", "그라우브뤼크", "린덴하겐", "아이헨펠데", "슈타인아우엔", "브루켄타인"],
                "peak west": ["그랑부아 언덕", "생클로드 언덕", "라모트 언덕"],
                "peak east": ["하르펠산", "볼프스코프산", "에버스산", "그라이펜산"],
                "river west": ["리에브강", "솔란강"], "river east": ["에를라우강", "모르네강"],
                "bay west": ["라크루아만", "벨메르만"], "bay east": ["그라우잔트만", "노르더만"],
            ]
        case .pacific:
            lists = [
                "island": ["타라쿠섬", "마누로아섬", "로바이섬", "세레니아섬", "비투카섬", "코라팡섬", "하우토섬", "모에라섬", "누에바섬"],
                "peak": ["우루마산", "카우루산", "파투산", "테레무산", "오하누산", "랑기산", "토바산"],
                "bay": ["고래환초", "난파선만"],
            ]
        case .korea:
            lists = [
                "town": ["한벌", "은여울", "솔재", "너른골", "참나루", "가마골", "달래읍", "새다리", "버들내"],
                "peak": ["흰매봉", "칼바위산", "큰북산", "구름재봉", "솔개봉", "범바위산", "해돋이산"],
                "river": ["미리내강", "새여울강"], "bay": ["두루미만", "솔섬만"],
            ]
        case .vietnam:
            lists = [
                "town": ["탄뚜옌", "득로이", "빈캉", "라이퐁", "호아쑤옌", "미덕안", "동캄", "반라오", "쯔엉바"],
                "peak": ["푸롱산", "푸싸이산", "누이깜산", "누이텐산", "푸반산", "남라오산", "푸케오산"],
                "river": ["송비엔강", "송레강"], "bay": ["빈란만", "바롱만"],
            ]
        }
    }

    /// Nil when the names have run out.
    mutating func next(_ kind: Landmark.Kind, at place: SIMD2<Double>) -> String? {
        let key = "\(kind)" + (isEurope ? place.x < -4_000 ? " west" : " east" : "")
        guard let names = lists[key], !names.isEmpty else { return nil }
        return lists[key]!.removeFirst()
    }
}
