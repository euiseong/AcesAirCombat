import Foundation
import simd

/// The big parts: walls, floor, coaming, windscreen, seat.
extension CockpitBuilder {
    /// One cut across the cockpit: how the right wall runs from the sill down to the floor. The left one mirrors it.
    typealias Rib = (z: Float, wall: [(x: Float, y: Float)])

    /// Both side walls through a row of ribs from front to back, all with the same number of points.
    /// - Parameters:
    ///   - frames: finish of the ribs themselves, which stand out from the skin; nil leaves the wall smooth
    ///   - stringers: which points of the ribs a lengthwise member runs along
    ///   - lowest: no rivets below this height, where nobody sees them
    ///   - ends: finish of the bulkheads at the first and the last rib
    mutating func walls(_ ribs: [Rib], _ finish: Finish, frames: Finish? = nil, stringers: [Int] = [], rivets: Bool = true, rivetedTo lowest: Float = -.infinity, ends: Finish? = nil) {
        for (rib, way) in [(ribs[0], Float(1)), (ribs[ribs.count - 1], -1)] {
            let top = (rib.wall.first?.y ?? 0) - 0.012     // under the rail
            let right = Self.smooth(rib.wall.map { Float2($0.x, $0.y) }).map { Float3($0.x, min($0.y, top), rib.z) }
            let outline = right + right.reversed().map { Float3(-$0.x, $0.y, $0.z) }
            solid.flat(way > 0 ? outline.reversed() : outline, normal: Float3(0, 0, way), ends ?? finish, part: part)
        }
        hull = ribs.map { rib in (rib.z, Self.smooth(rib.wall.map { Float2($0.x, $0.y) })) }
        for side: Float in [-1, 1] {
            let rows = hull.map { rib in rib.wall.map { Float3($0.x * side, $0.y, rib.z) } }
            skin(rows, finish, side: .pilot, crease: 50)
            guard let frames else { continue }
            for (rib, row) in zip(ribs, rows) {
                hat(row, width: 0.022, height: 0.013, frames, inward: -side)
                if rivets {
                    for (a, b) in zip(rib.wall, rib.wall.dropFirst()) where a.y > lowest {
                        let from = Float3(a.x * side, a.y, rib.z), to = Float3(b.x * side, b.y, rib.z)
                        let out = simd_normalize(Float3(-side * abs(a.y - b.y) - side * 1e-4, abs(a.x - b.x), 0))
                        for dz: Float in [-0.021, 0.021] { self.rivets(from + Float3(0, 0, dz), to + Float3(0, 0, dz), normal: out, every: 0.032, finish) }
                    }
                }
            }
            for index in stringers {
                hat(ribs.map { Float3($0.wall[index].x * side, $0.wall[index].y, $0.z) }, width: 0.018, height: 0.010, frames, inward: -side)
            }
        }
        // Outside: a skin that keeps the light out.
        let skin = ribs.map { rib -> [Float3] in
            let right = rib.wall.map { Float3($0.x + 0.03, $0.y, rib.z) }
            return right + right.reversed().map { Float3(-$0.x, $0.y - 0.02, $0.z) }
        }
        shade.skin(skin, finish, part: 0)
        for (row, z) in [(skin[0], ribs[0].z - 0.02), (skin[skin.count - 1], ribs[ribs.count - 1].z + 0.02)] {
            shade.flat(row.map { Float3($0.x, $0.y, z) }, normal: Float3(0, 0, 1), finish, part: 0)
        }
    }

    /// A spot on the left (-1) or right (1) wall as built by `walls`, facing inward, for whatever hangs there. `off` moves
    /// it into the cockpit; frames stand out 13 mm.
    func wall(_ side: Float, _ y: Float, _ z: Float, off: Float = 0) -> Place {
        func surface(_ y: Float, _ z: Float) -> Float3 {
            let next = hull.dropLast().lastIndex { $0.z <= z } ?? 0, a = hull[next], b = hull[next + 1]
            func across(_ wall: [Float2]) -> Float {
                let i = wall.dropLast().lastIndex { $0.y >= y } ?? 0
                let t = (y - wall[i].y) / (wall[i + 1].y - wall[i].y)
                return wall[i].x + (wall[i + 1].x - wall[i].x) * t
            }
            let t = (z - a.z) / (b.z - a.z)
            return Float3(side * (across(a.wall) * (1 - t) + across(b.wall) * t), y, z)
        }
        let right = simd_normalize(surface(y, z + 0.02) - surface(y, z - 0.02)) * side
        let rise = surface(y + 0.02, z) - surface(y - 0.02, z)
        return Place(origin: surface(y, z), right: right, up: simd_normalize(rise - right * simd_dot(rise, right))).moved(0, 0, off)
    }

    /// Pipes and cables that run along a wall at the given heights, held by clamps.
    mutating func pipes(_ side: Float, _ heights: [Float], from front: Float, to back: Float, radius: Float = 0.005, clamps: Finish = .aluminium, _ finish: Finish) {
        for y in heights {
            let path = (0...8).map { wall(side, y, front + (back - front) * Float($0) / 8, off: 0.014 + radius).origin }
            tube(path, radius: radius, clamps: clamps, finish)
        }
    }

    /// A corrugated hose, as for oxygen, with a metal collar at each end. A short one needs fewer `rings`.
    mutating func hose(_ points: [Float3], radius: Float = 0.0135, rings count: Int = 200, _ finish: Finish = Finish(.rubber, 0x59604F, gloss: 0.18, wear: 0)) {
        let path = Self.rounded(points, steps: count / max(points.count - 1, 1))
        var ring = 0
        let rings = Self.rings(path) { _ in
            ring += 1
            let r = radius * (ring % 4 < 2 ? 1 : 0.90)
            return (0..<12).map { Float2(cos(2 * .pi * Float($0) / 12), sin(2 * .pi * Float($0) / 12)) * r }
        }
        skin(rings, finish, wraps: true, crease: 90)
        for end in [path.prefix(8), path.suffix(8)] { tube([end.first ?? .zero, end.last ?? .zero], radius: radius + 0.002, sides: 16, .gunMetal) }
    }

    /// A small black lamp on an arm, as shone ultraviolet or red light on panels. `foot` is where the arm is fixed.
    mutating func panelLamp(_ foot: Float3, toward: Float3, _ finish: Finish = Finish(.paint, 0x18181A, gloss: 0.35, wear: 0.4)) {
        let way = simd_normalize(toward), middle = foot + Float3(foot.x > 0 ? -0.022 : 0.022, 0.03, 0.02)
        tube([foot, middle], radius: 0.0045, .steel)
        let right = simd_normalize(simd_cross(Float3(0, 1, 0), way)), place = Place(origin: middle - way * 0.030, right: right, up: simd_cross(way, right))
        turned(place, [(0.0001, 0), (0.012, 0), (0.0145, 0.004), (0.0145, 0.052), (0.0125, 0.055), (0.011, 0.055), (0.011, 0.048), (0.0001, 0.048)], sides: 22, finish)
        turned(place.moved(0, 0, 0.030), [(0.0165, 0), (0.0165, 0.008)], sides: 22, .gunMetal)
    }

    /// A pocket of canvas for maps, open at the top.
    mutating func pocket(_ place: Place, _ width: Float, _ height: Float, _ finish: Finish = Finish(.cloth, 0x6E6A4E, gloss: 0.05, wear: 0)) {
        cushion(place, width, height, 0.030, finish)
        strap([place.point(-width / 2, height * 0.30, 0.012), place.point(-width * 0.3, height * 0.30, 0.033), place.point(width * 0.3, height * 0.30, 0.033), place.point(width / 2, height * 0.30, 0.012)],
              normal: place.out, width: 0.020, finish)
        box(place.moved(0, height * 0.30, 0.032), 0.016, 0.014, 0.004, .brass)
        for i in 0..<3 { box(place.moved(Float(i) * 0.004 - 0.006, height * 0.52, 0.006 + Float(i) * 0.005).turned(Float(i) * 2 - 1), width * 0.78, height * 0.22, 0.002, corner: 0.001, round: 0.0004, Finish(.paint, i == 1 ? 0xB9C3A4 : 0xD8D2BC, gloss: 0.1, wear: 0.01)) }
    }

    /// A pressed member standing on a surface, along a row of points.
    private mutating func hat(_ path: [Float3], width: Float, height: Float, _ finish: Finish, inward: Float) {
        let toward = Float3(inward, 0.15, 0), section = [Float2(-0.002, -width / 2), Float2(height * 0.85, -width * 0.36), Float2(height, -width * 0.26), Float2(height, 0), Float2(height, width * 0.26), Float2(height * 0.85, width * 0.36), Float2(-0.002, width / 2)]
        let rows = Self.rings(path, facing: toward) { _ in section }
        solid.skin(rows, finish, part: part, wraps: true, crease: 30, ridges: [2, 4])
    }

    /// Points in between, so that a curved wall looks curved.
    private static func smooth(_ points: [Float2]) -> [Float2] {
        rounded(points.map { Float3($0.x, $0.y, 0) }, steps: 4).map { Float2($0.x, $0.y) }
    }

    /// A flat floor, its half width given at places from front to back.
    mutating func floor(_ y: Float, _ edges: [(z: Float, half: Float)], _ finish: Finish) {
        let outline = edges.map { Float2($0.half, -$0.z) } + edges.reversed().map { Float2(-$0.half, -$0.z) }
        slab(Place(origin: Float3(0, y - 0.01, 0), right: Float3(1, 0, 0), up: Float3(0, 0, -1)), outline, height: 0.01, finish)
    }

    /// A box along the side of the cockpit. Returns its top, x to the right and y ahead from the middle.
    @discardableResult
    mutating func console(_ side: Float, inner: Float, outer: Float, top: Float, bottom: Float, from front: Float, to back: Float, slope: Float = 0, _ finish: Finish) -> Place {
        let middle = side * (inner + outer) / 2, length = back - front
        let base = Place.flat(middle, bottom, (front + back) / 2)
        slab(base, Self.rectangle(outer - inner, length, corner: 0.005), height: top - bottom - 0.004, round: 0.004, finish)
        let lid = Place.flat(middle, top - 0.004, (front + back) / 2, slope: slope)
        return slab(lid, Self.rectangle(outer - inner - 0.004, length - 0.004, corner: 0.004), height: 0.004, finish)
    }

    /// The shelf over the instrument panel. `edge` is the rim nearest the pilot, `front` where the shelf meets the
    /// windscreen; both run from the middle line to the right and are mirrored.
    /// - Parameters:
    ///   - roll: radius of the padding along the rim
    ///   - drop: how far the underside comes down to the panel, and how far ahead of the rim that is
    mutating func coaming(
        edge: [Float3], front: [Float3], roll: Float = 0.010, drop: (down: Float, ahead: Float) = (0.02, 0.05), crown: Float = 0.006, _ top: Finish, lip: Finish? = nil
    ) {
        func whole(_ half: [Float3]) -> [Float3] {
            Self.rounded(half.dropFirst(half[0].x == 0 ? 1 : 0).reversed().map { Float3(-$0.x, $0.y, $0.z) } + half, steps: 5)
        }
        let near = whole(edge), far = whole(front), steps = 8
        let rows = (0...steps).map { i -> [Float3] in
            let t = Float(i) / Float(steps)
            return zip(far, near).map { simd_mix($0, $1, Float3(repeating: t)) + Float3(0, crown * sin(.pi * t) - roll * 0.5 * t * t, 0) }
        }
        skin(rows, top, side: .pilot, crease: 60)
        let under = [near.map { $0 - Float3(0, roll * 0.6, 0) }, near.map { $0 - Float3(0, drop.down * 0.7, drop.ahead * 0.5) }, near.map { $0 - Float3(0, drop.down, drop.ahead) }]
        skin(under, top.dyed(0x101010), side: .outward, crease: 60)
        tube(near, radius: roll, sides: 12, lip ?? top)
    }

    // MARK: Glass

    /// A flat window, corners in order. `tint` is what is left of white light after passing.
    mutating func pane(_ corners: [Float3], tint: UInt32 = 0xF4F8F5) {
        guard corners.count > 2 else { return }
        var normal = simd_normalize(simd_cross(corners[1] - corners[0], corners[2] - corners[0]))
        if simd_dot(normal, corners[0]) > 0 { normal = -normal }
        glass.flat(corners, normal: normal, Finish(.paint, tint, gloss: 1, wear: 0), part: 0)
    }

    /// A blown canopy: rows of points from front to back, each from the left sill over the top to the right one.
    mutating func dome(_ rows: [[Float3]], tint: UInt32 = 0xF8FAF9) {
        glass.skin(rows, Finish(.paint, tint, gloss: 1, wear: 0), part: 0, side: .pilot, crease: 180)
    }

    /// One arch of a canopy at `z`, from the left sill to the right one. `square` 2 is an ellipse, more is boxier.
    static func arch(z: Float, half: Float, sill: Float, top: Float, square: Float = 2.2, lean: Float = 0, points: Int = 40) -> [Float3] {
        (0...points).map { i in
            let a = Float.pi * Float(i) / Float(points)
            let x = -cos(a), y = sin(a)
            let up = pow(max(y, 0), 2 / square)
            return Float3((x < 0 ? -1 : 1) * pow(abs(x), 2 / square) * half, sill + up * (top - sill), z + lean * up)
        }
    }

    // MARK: Seat

    /// A bucket seat. `y` and `z` give the corner where the pan meets the back; `lean` tips the back, degrees.
    mutating func seat(y: Float, z: Float, width: Float = 0.42, depth: Float = 0.40, back: Float = 0.62, lean: Float = 13, _ shell: Finish, cushion: Finish, belts: Finish = .webbing) {
        let half = width / 2
        let pan = Place.flat(0, y, z - depth / 2, slope: 5)
        box(pan.moved(0, 0, -0.02), width, depth, 0.02, corner: 0.03, round: 0.006, shell)
        self.cushion(pan, width - 0.04, depth - 0.03, 0.065, seams: 0, cushion)
        let rear = Place.behind(0, y, z, tilt: lean).moved(0, back / 2)
        box(rear.moved(0, 0, -0.012), width, back, 0.012, corner: 0.07, round: 0.004, shell)
        self.cushion(rear.moved(0, -0.02), width - 0.06, back - 0.10, 0.05, seams: 4, cushion)
        // The cheeks, which rise from the pan and run up into the back.
        for side: Float in [-1, 1] {
            let path = [Float3(side * half, y + 0.05, z - depth + 0.02), Float3(side * half, y + 0.12, z - depth * 0.6), Float3(side * (half + 0.005), y + 0.20, z - 0.10), Float3(side * half, y + 0.40, z + 0.02)]
            let foot = [Float3(side * half, y - 0.02, z - depth + 0.02), Float3(side * half, y - 0.02, z - depth * 0.6), Float3(side * half, y - 0.02, z - 0.04), Float3(side * half, y + 0.36, z + 0.09)]
            skin([Self.rounded(foot), Self.rounded(path)], shell, side: .pilot)
            tube(path, radius: 0.007, bends: true, shell)
        }
        // Shoulder straps over the back, lap belts across the pan.
        for side: Float in [-1, 1] {
            let top = rear.point(side * 0.085, back / 2 + 0.01, 0.01)
            strap([top + Float3(0, 0.0, 0.09), top + Float3(0, 0.012, 0.01), rear.point(side * 0.095, back / 2 - 0.12, 0.058), rear.point(side * 0.07, -back / 2 + 0.20, 0.066), pan.point(side * 0.06, depth / 2 - 0.22, 0.075)],
                  normal: Float3(0, 0.5, -0.8), width: 0.044, belts)
            strap([pan.point(side * (half + 0.01), -depth / 2 + 0.04, 0.02), pan.point(side * (half - 0.05), -depth / 2 + 0.09, 0.080), pan.point(side * 0.05, -depth / 2 + 0.17, 0.078)],
                  normal: Float3(0, 1, 0), width: 0.046, belts)
            box(Place(origin: pan.point(side * 0.10, -depth / 2 + 0.135, 0.081), right: pan.right, up: pan.up).turned(side * -32), 0.05, 0.058, 0.006, corner: 0.006, .steel)
        }
        box(pan.moved(0, -depth / 2 + 0.18, 0.08), 0.07, 0.055, 0.009, corner: 0.012, .steel)
    }

    enum EjectionHandle { case faceCurtain, knees, arms }

    /// An ejection seat: pan and back like `seat`, between two rails, with a box for the head on top. `y` and `z` give the
    /// corner where the pan meets the back.
    mutating func ejectionSeat(
        y: Float, z: Float, width: Float = 0.40, back: Float = 0.62, lean: Float = 17, head: Float2 = Float2(0.30, 0.22), _ shell: Finish, cushion: Finish, headrest pad: Finish,
        handles: [EjectionHandle], belts: Finish = .webbing
    ) {
        seat(y: y, z: z, width: width, back: back, lean: lean, shell, cushion: cushion, belts: belts)
        let rear = Place.behind(0, y, z, tilt: lean)
        let box = self.box(rear.moved(0, back + head.y / 2 - 0.01, -0.11), head.x, head.y, 0.10, corner: 0.03, round: 0.012, shell)
        self.cushion(box, head.x - 0.03, head.y - 0.04, 0.045, pad)
        for side: Float in [-1, 1] {
            bar([rear.point(side * (head.x / 2 + 0.03), -0.05, -0.09), rear.point(side * (head.x / 2 + 0.03), back + head.y + 0.03, -0.09)], width: 0.035, depth: 0.05, .aluminium)
            // The sides of the pan, which carry the arms.
            slab(Place(origin: Float3(side * (width / 2 + 0.012), y + 0.10, z - 0.20), right: Float3(0, 0, -side), up: Float3(0, 1, 0)),
                 Self.softened([Float2(-0.22, -0.14), Float2(0.22, -0.14), Float2(0.22, -0.04), Float2(-0.18 * side - 0.02, 0.10), Float2(-0.22, 0.10)], radius: 0.03), height: 0.012, shell)
        }
        for handle in handles {
            switch handle {
            case .faceCurtain:
                for side: Float in [-1, 1] {
                    let x = side * head.x * 0.24, top = box.moved(x, head.y / 2 - 0.004, -0.03)
                    tube([top.point(-0.034, 0, 0), top.point(-0.030, 0.030, 0.022), top.point(0.030, 0.030, 0.022), top.point(0.034, 0, 0)], radius: 0.009, bends: true, .yellow)
                }
            case .knees:
                let front = Float3(0, y + 0.06, z - 0.40)
                tube([front + Float3(-0.040, -0.05, 0), front + Float3(-0.042, 0.02, -0.004), front + Float3(-0.022, 0.050, -0.006), front + Float3(0.022, 0.050, -0.006), front + Float3(0.042, 0.02, -0.004), front + Float3(0.040, -0.05, 0)],
                     radius: 0.009, bends: true, .red)
            case .arms:
                for side: Float in [-1, 1] {
                    let at = Float3(side * (width / 2 + 0.022), y + 0.20, z - 0.36)
                    tube([at + Float3(0, 0, 0.10), at, at + Float3(0, -0.045, -0.012)], radius: 0.011, bends: true, .red)
                }
            }
        }
    }

    /// A padded rest for the head on a plate behind it.
    mutating func headrest(_ place: Place, _ width: Float, _ height: Float, plate: Finish, pad: Finish) {
        box(place.moved(0, 0, -0.02), width * 1.12, height * 1.12, 0.02, corner: 0.03, round: 0.004, plate)
        cushion(place, width, height, 0.055, seams: 1, pad)
    }
}
