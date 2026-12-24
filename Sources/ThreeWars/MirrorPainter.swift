import Foundation
import simd
import SkyCore

/// The rear-view mirrors of the simple cockpit, drawn on the glass where the pilot sees them.
struct MirrorPainter {
    private let faces: [Face]
    private let view: simd_float3x3     // from the axes of the aircraft to those of the pilot's head
    private let metal: SIMD3<Float>     // linear light

    /// Nil for an aircraft without mirrors.
    init?(_ spec: AircraftSpec, aircraft: Quat, view: Quat) {
        guard let faces = Self.faces[spec.id], !faces.isEmpty else { return nil }
        self.faces = faces
        let turn = simd_double3x3(view.inverse * aircraft)
        self.view = simd_float3x3(SIMD3(turn.columns.0), SIMD3(turn.columns.1), SIMD3(turn.columns.2))
        metal = Self.casing(spec.theater.era).metal
    }

    /// Where the mirrors hang in a picture.
    struct Hung {
        var places: [Area] = []         // the frames round them
        var shapes: [Outline] = []      // their casings
        var lowest: Float = 0           // lowest edge of those over the middle of the view, for what comes below them
        fileprivate var shifts: [SIMD2<Float>] = []
    }

    /// Where a place seen from the pilot's eye appears. Zooming in does not enlarge what hangs right in front of him.
    private func seen(_ place: SIMD3<Float>, in size: SIMD2<Float>) -> SIMD2<Float> {
        let way = view * place
        return size / 2 + SIMD2(way.x, -way.y) * (size.y / 2 / tan(Float.pi / 6)) / max(-way.z, 0.05)
    }

    /// Finds the places of the mirrors without painting them. `taken` are the places of other things, which push a
    /// mirror down; the map at the right edge of the picture pushes it in `beside` itself, if there is room.
    func hang(in size: SIMD2<Float>, clear taken: [Area], beside: Area? = nil) -> Hung {
        var taken = taken, hung = Hung()
        for face in faces {
            let edge = face.edge.map { seen($0, in: size) }
            let low = edge.reduce(edge[0], simd_min), high = edge.reduce(edge[0], simd_max)
            let shift = Self.shift(Area(low, high - low), edge: edge, into: size, clear: taken, beside: beside)
            taken.append(Area(low + shift, high - low))
            hung.places.append(Area(low + shift, high - low))
            hung.shapes.append(Outline(edge.map { $0 + shift }))
            hung.shifts.append(shift)
            if low.x + shift.x < size.x / 2, high.x + shift.x > size.x / 2 { hung.lowest = max(hung.lowest, high.y + shift.y) }
        }
        return hung
    }

    /// Paints the mirrors where `hang` puts them. `casing` and `glass` say how bright the two are, 0...1.
    @discardableResult
    func paint(clear taken: [Area], beside: Area? = nil, casing light: Float, glass: Float, on hud: inout HUDCanvas) -> Hung {
        let hung = hang(in: hud.size, clear: taken, beside: beside)
        for (index, face) in faces.enumerated() {
            let shift = hung.shifts[index], edge = hung.shapes[index].points, box = hung.places[index]
            // The bracket: up to the frame of the canopy, or down to the windscreen for a mirror on top of it.
            let foot = seen(face.foot, in: hud.size) + shift, away: Float = face.isOutside ? 12 : -12
            hud.fill([foot + SIMD2(-7, 0), foot + SIMD2(7, 0), foot + SIMD2(5, away), foot + SIMD2(-5, away)], color: SIMD4(metal * 0.7 * light, 1))
            hud.fill(edge, color: SIMD4(metal * light, 1))
            // Light from above on the upper edge.
            for (a, b) in zip(edge, edge.dropFirst()) where max(a.y, b.y) < box.origin.y + box.extent.y / 2 {
                hud.line(a, b, width: 1, color: SIMD4((metal + 0.10) * light, 1))
            }
            // Silver and glass keep some of the light.
            hud.fill(triangles: face.triangles, of: face.glass.map { seen($0, in: hud.size) + shift }, with: .rear, uv: face.spots,
                     tint: SIMD4(SIMD3(0.86, 0.90, 0.90) * glass, 1))
        }
        return hung
    }

    /// What stands at the upper edge of the simple cockpit's picture: the compass, the radar scope and the goals.
    static func fixtures(in size: SIMD2<Float>, goals: Int) -> [Area] {
        [Area(size.x / 2 - 190, 0, 380, 80), Area(size.x - 176, 0, 176, 178), Area(0, 0, 400, 44 + 20 * Float(max(goals, 1)))]
    }

    /// How near the casing of a mirror that made way for the map may come to the middle of the gunsight, points: the
    /// longest marks of a sight end 60 from there.
    static let sightRoom: Float = 72

    /// The middle of the foot of a line FlightSession writes in the middle over the simple cockpit, `half` wide to each
    /// side and `size` high. Its foot belongs at `base`, but below the lines that stand above it: `over` is the foot of
    /// the lowest of those, one of `Over`, before a mirror in the middle pushes them all down by `drop`. Where a mirror
    /// hangs there, such as one that made way for the map, or one of `texts` stands there, the line goes above that, a
    /// little to the side of it, below it, or below the sight. `shapes` are the mirrors of a head that keeps still, so
    /// that the line does not hop while they shake. With no room at all the line stays where it belongs.
    static func middle(
        base: Float, half: Float, size: Float, over: Over, drop: Float, in canvas: SIMD2<Float>, clear shapes: [Outline], texts: [Area] = []
    ) -> SIMD2<Float> {
        let middle = canvas.x / 2, floor = drop + over.rawValue + 6 + size, home = SIMD2(middle, max(base, floor))
        // A little apart from the mirrors, which shake.
        func area(_ place: SIMD2<Float>, grown margin: Float = 0) -> Area {
            Area(place.x - half - margin, place.y - size - margin, 2 * (half + margin), size + 6 + 2 * margin)
        }
        let hit = shapes.filter { $0.meets(area(home, grown: 4)) }.map(\.box) + texts.filter(area(home).meets)
        guard let top = hit.map(\.origin.y).min(), let left = hit.map(\.origin.x).min(), let right = hit.map({ $0.origin.x + $0.extent.x }).max(),
              let bottom = hit.map({ $0.origin.y + $0.extent.y }).max() else { return home }
        let beside = [left - 10 - half, right + 10 + half].filter { abs($0 - middle) < 130 }.map { SIMD2($0, home.y) }
        // From the marks of the sight down to the dials.
        let below = stride(from: canvas.y / 2 + 62 + size, through: canvas.y - 2 * min(64, canvas.x / 20) - 28, by: 8).map { SIMD2(middle, $0) }
        let marks = Area(middle - 60, canvas.y / 2 - 60, 120, 120)
        return ([SIMD2(middle, top - 10)] + beside + [SIMD2(middle, bottom + 6 + size)] + below).first { place in
            place.y >= floor && !area(place).meets(marks) && !shapes.contains { $0.meets(area(place, grown: 4)) } && !texts.contains(where: area(place).meets)
        } ?? home
    }

    /// The middle of the foot of the line that ends the mission, `half` wide to each side. It keeps its height, below the
    /// others under the compass, and moves to the left of a mirror that made way for the map.
    static func verdict(at home: SIMD2<Float>, half: Float, clear shapes: [Outline]) -> SIMD2<Float> {
        let area = Area(home.x - half - 4, home.y - 20, 2 * half + 8, 26)
        let edge = shapes.filter { $0.box.origin.x > home.x && $0.meets(area) }.map(\.box.origin.x).min()
        return SIMD2(min(home.x, (edge ?? .infinity) - 10 - half), home.y)
    }

    /// Feet of the lines that can stand above those in the middle: none but the compass, the autopilot's, the mouse's
    /// and the one that ends the mission.
    enum Over: Float, CaseIterable {
        case compass = 70, autopilot = 92, mouse = 112, verdict = 138
    }

    /// Foot of the upper one of the two strips over the simple cockpit, the keys to begin with and 36 points below them
    /// the advice for take-off and landing: under the compass, or below the sight where a mirror hangs there.
    static func strips(in canvas: SIMD2<Float>, drop: Float, clear shapes: [Outline]) -> (foot: Float, isLow: Bool) {
        let top = 176 + drop, low = canvas.y / 2 + 130
        func isFree(_ foot: Float) -> Bool { !shapes.contains { $0.meets(Area(canvas.x / 2 - 312, foot - 20, 624, 68)) } }
        if top < canvas.y / 2 - 116, isFree(top) { return (top, false) }
        // Long mirrors reach down there in some windows.
        return (stride(from: low, through: canvas.y - 2 * min(64, canvas.x / 20) - 78, by: 8).first(where: isFree) ?? low, true)
    }

    /// The move that brings a mirror into the picture and off what is there already. `edge` is its outline, `box` the
    /// frame round that.
    private static func shift(_ box: Area, edge: [SIMD2<Float>], into size: SIMD2<Float>, clear taken: [Area], beside: Area?) -> SIMD2<Float> {
        let margin: Float = 10
        let most = size - box.extent - SIMD2(margin, 200)
        var place = simd_clamp(box.origin, SIMD2(repeating: margin), simd_max(most, SIMD2(repeating: margin)))
        // A mirror the map would cover hangs next to it, on the side of the gunsight: wholly on the map's side of the
        // middle and off the sight. The lines above the sight make way for it. A narrow window has no such room, and
        // there the map covers the mirror.
        if let beside, Area(place, box.extent).meets(beside) {
            let inside = SIMD2(beside.origin.x - box.extent.x - margin, place.y), sight = size / 2
            if inside.x > sight.x, edge.allSatisfy({ simd_distance($0 + inside - box.origin, sight) > sightRoom }) { place = inside }
        }
        for other in taken {
            let near = other.origin - box.extent, far = other.origin + other.extent
            if all(place .> near), all(place .< far) { place.y = far.y }
        }
        return place - box.origin
    }

    // MARK: What stays the same in every picture

    /// A mirror cut into triangles, m from the pilot's eye.
    private struct Face {
        let edge: [SIMD3<Float>]            // of the casing
        let foot: SIMD3<Float>
        let isOutside: Bool
        let glass: [SIMD3<Float>]
        let spots: [SIMD2<Float>]           // in the picture behind
        let triangles: [Int]

        init(_ mirror: CockpitMirror, camera: RearCamera, rim: Float) {
            var casing = mirror
            casing.size += 2 * rim
            edge = casing.outline().map { casing.point($0) }
            foot = casing.point(SIMD2(0, mirror.isOutside ? -0.96 : 0.96))
            isOutside = mirror.isOutside
            // Bulging glass bends the picture, so it is laid on in rings.
            let rings = 4, corners = (0...rings).flatMap { mirror.outline(scale: Float($0) / Float(rings)) }, count = corners.count / (rings + 1)
            glass = corners.map { mirror.point($0) }
            spots = corners.map { camera.spot(mirror.way($0)) }
            triangles = (0..<rings).flatMap { ring in
                (0..<count).flatMap { i -> [Int] in
                    let a = ring * count + i, b = ring * count + (i + 1) % count
                    return [a, a + count, b + count, a, b + count, b]
                }
            }
        }
    }

    private static let faces: [String: [Face]] = Roster.all.map(\.spec).reduce(into: [:]) { faces, spec in
        guard let camera = RearCamera.fitted(to: spec.id) else { return }
        let rim = casing(spec.theater.era).rim
        faces[spec.id] = CockpitMirror.fitted(to: spec.id).map { Face($0, camera: camera, rim: $0.isPeriscope ? 0.01 : rim) }
    }

    /// Black casings in the war, bare metal rims on the first jets, slim black ones later. `rim` in m.
    private static func casing(_ era: Era) -> (rim: Float, metal: SIMD3<Float>) {
        switch era {
        case .ww2: (0.006, SIMD3(0.022, 0.023, 0.024))
        case .korea: (0.003, SIMD3(0.26, 0.27, 0.28))
        case .vietnam: (0.004, SIMD3(0.018, 0.019, 0.021))
        }
    }
}

extension Area {
    init(_ origin: SIMD2<Float>, _ extent: SIMD2<Float>) { self.init(origin.x, origin.y, extent.x, extent.y) }
}
