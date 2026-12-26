import Foundation
import simd
import SkyCore

/// Woods, houses and fields, from the picture of 2021, with the towns cut back to the size they had.
struct Cover {
    var wood: Grid<Float>
    var built: Grid<Float>
    var farm: Grid<Float>

    /// What is there today.
    static func shares(_ survey: Survey, _ changes: Changes) -> Cover {
        let region = survey.region, theater = region.theater
        let mines = changes.mines.map { (region.place(latitude: $0.latitude, longitude: $0.longitude), $0.kilometres * 1_000) }
        // Five by five points in each cell.
        let shares = Grid<SIMD4<Float>>(side: GroundMap.heightSide, spacing: GroundMap.heightSpacing) { x, z in
            if mines.contains(where: { simd_distance($0.0, SIMD2(x, z)) < $0.1 }) { return SIMD4(0, 0, 1, 0) }
            var sum = SIMD4<Float>.zero
            for row in -2...2 {
                for column in -2...2 {
                    switch survey.cover(x + Double(column) * 20, z + Double(row) * 20) {
                    case Class.trees, Class.mangroves: sum.x += 1
                    case Class.built: sum.y += 1
                    case Class.crops: sum.z += 1
                    // Meadows belong to the farms where it rains all year. Elsewhere grass is mostly rough hillside.
                    case Class.grass: sum.z += theater == .europe ? 1 : theater == .korea ? 0.35 : 0.3
                    default: break
                    }
                }
            }
            return sum / 25
        }
        return Cover(wood: shares.map { _, share in share.x }, built: shares.map { _, share in share.y }, farm: shares.map { _, share in share.z })
    }

    private init(wood: Grid<Float>, built: Grid<Float>, farm: Grid<Float>) {
        self.wood = wood
        self.built = built
        self.farm = farm
    }

    init(_ today: Cover, of region: Region) {
        self = today
        cutBack(region)
    }

    /// Thousands of people to a square kilometre of houses, in the old towns.
    private static func crowding(_ region: Region) -> Double {
        switch region.theater {
        case .europe: return 7
        case .pacific: return region == .kanto ? 14 : 9
        case .korea: return 17
        case .vietnam: return 18
        }
    }

    /// Share that is left of the places the gazetteer does not name.
    private static func village(_ region: Region) -> Double {
        switch region.theater {
        case .europe: return 0.5
        case .pacific: return region == .kanto ? 0.22 : 0.4
        case .korea: return 0.25
        case .vietnam: return 0.45
        }
    }

    /// Towns grew outward, so the oldest part is taken to be the most closely built part around the middle.
    private mutating func cutBack(_ region: Region) {
        let side = built.side, old = built
        let isBuilt = built.map { _, share in share > 0.3 }
        let dense = built.blurred(8), near = built.blurred(2)
        var isKept = [Bool](repeating: false, count: side * side)
        let cell = GroundMap.heightSpacing * GroundMap.heightSpacing / 1e6

        // The named towns first, by how many people they had.
        var isNamed = Grid<Bool>(side: side, spacing: built.spacing, false)
        for town in region.places where town.kind == .town {
            let place = region.place(latitude: town.latitude, longitude: town.longitude)
            guard let middle = built.index(place) else { continue }
            let cells = Int(town.people / Self.crowding(region) / cell), radius = (Double(cells) * cell / .pi).squareRoot() * 1_000
            let reach = Int(min(3.2 * radius + 800, 26_000) / built.spacing)
            var found: [(Float, Int)] = []
            for z in -reach...reach {
                for x in -reach...reach where x * x + z * z <= reach * reach {
                    let column = middle % side + x, row = middle / side + z
                    guard (0..<side).contains(column), (0..<side).contains(row) else { continue }
                    let index = row * side + column
                    isNamed.cells[index] = true
                    if isBuilt.cells[index] {
                        let away = Float(Double(x * x + z * z).squareRoot() * built.spacing / (radius + 300))
                        found.append((dense.cells[index] + 0.3 * near.cells[index] - 0.45 * away, index))
                    }
                }
            }
            // The suburbs of a town are villages: a quarter of the houses there stay as well.
            found.sort { $0.0 > $1.0 }
            for (_, index) in found.prefix(cells) { isKept[index] = true }
        }

        let groups = groups(of: isBuilt)
        var members = [[Int32]](repeating: [], count: groups.sizes.count)
        for (index, group) in groups.number.enumerated() where group > 0 && !isKept[index] { members[Int(group)].append(Int32(index)) }
        for group in members where !group.isEmpty {
            // Of a large place the core stays, of a small one nearly everything.
            let share = max(Self.village(region) * pow(Double(max(group.count, 12)) / 60, -0.22), 0.06)
            let count = Int((Double(group.count) * min(share, 1)).rounded(.up))
            for index in group.sorted(by: { near.cells[Int($0)] > near.cells[Int($1)] }).prefix(count) { isKept[Int(index)] = true }
        }
        let kept = isKept
        built = old.map { index, share in kept[index] ? min(share * 1.5, 1) : 0 }
        // Where a suburb stands today there were fields.
        farm = farm.map { index, share in kept[index] ? share : min(share + old.cells[index], 1) }
    }
}
