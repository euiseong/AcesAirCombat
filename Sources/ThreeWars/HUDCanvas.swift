import Foundation
import simd

/// Matches HUDVertex in HUDPass: 32 bytes.
struct HUDVertex {
    var position: SIMD2<Float>   // points
    var uv: SIMD2<Float>         // into the glyph atlas; negative means a solid shape
    var color: SIMD4<Float>
}

enum HUDAlignment { case left, center, right }

/// Pictures that shapes can be filled with.
enum HUDPicture {
    case map    // SceneFrame.map
}

struct HUDText {
    var string: String
    var position: SIMD2<Float>   // on the baseline
    var size: Float
    var color: SIMD4<Float>
    var alignment: HUDAlignment
    /// Drawn round the letters. The dark one keeps light text readable against cloud and snow.
    var rim = darkRim

    static let darkRim = SIMD4<Float>(0, 0, 0, 0.66)
}

/// A 2D drawing list in points, origin at the top left, y down.
/// Shapes are drawn in the order given, then all text on top.
struct HUDCanvas {
    var size = SIMD2<Float>(1280, 800)
    private(set) var shapes: [HUDVertex] = []
    private(set) var texts: [HUDText] = []
    /// Runs of `shapes` whose `uv` point into a picture instead of the glyph atlas.
    private(set) var pictures: [(picture: HUDPicture, vertices: Range<Int>)] = []

    var center: SIMD2<Float> { size / 2 }

    /// How far the dark round `rimmed` marks reaches; 0 while they themselves are drawn.
    private var rim: Float = 0

    /// Draws marks with a dark edge, so that they stand out against white cloud as well. For lines, arcs and `fill`.
    mutating func rimmed(_ draw: (inout HUDCanvas) -> Void) {
        rim = 1.3
        draw(&self)
        rim = 0
        draw(&self)
    }

    /// A point on a dial: `angle` in radians clockwise from 12 o'clock.
    static func onDial(_ center: SIMD2<Float>, radius: Float, angle: Float) -> SIMD2<Float> {
        center + radius * SIMD2(sin(angle), -cos(angle))
    }

    mutating func line(_ a: SIMD2<Float>, _ b: SIMD2<Float>, width: Float = 1.5, color: SIMD4<Float>) {
        let along = b - a
        let length = simd_length(along)
        guard length > 0 else { return }
        let side = SIMD2(-along.y, along.x) / length * (width / 2 + rim), end = along / length * rim
        add([a + side - end, b + side + end, b - side + end, a - side - end], color: color)
    }

    /// An arc between two dial angles.
    mutating func arc(
        _ center: SIMD2<Float>, radius: Float, from start: Float, to end: Float, width: Float = 1.5, color: SIMD4<Float>
    ) {
        let steps = max(6, Int(abs(end - start) * radius.squareRoot() * 2.2))
        let inner = radius - width / 2 - rim
        let outer = radius + width / 2 + rim
        for i in 0..<steps {
            let a = start + (end - start) * Float(i) / Float(steps)
            let b = start + (end - start) * Float(i + 1) / Float(steps)
            add([
                Self.onDial(center, radius: outer, angle: a), Self.onDial(center, radius: outer, angle: b),
                Self.onDial(center, radius: inner, angle: b), Self.onDial(center, radius: inner, angle: a),
            ], color: color)
        }
    }

    mutating func circle(_ center: SIMD2<Float>, radius: Float, width: Float = 1.5, color: SIMD4<Float>) {
        arc(center, radius: radius, from: 0, to: 2 * .pi, width: width, color: color)
    }

    mutating func disc(_ center: SIMD2<Float>, radius: Float, color: SIMD4<Float>) {
        let steps = max(10, Int(radius.squareRoot() * 10))
        fill((0..<steps).map { Self.onDial(center, radius: radius, angle: Float($0) / Float(steps) * 2 * .pi) }, color: color)
    }

    mutating func box(_ origin: SIMD2<Float>, _ extent: SIMD2<Float>, color: SIMD4<Float>) {
        fill([origin, origin + SIMD2(extent.x, 0), origin + extent, origin + SIMD2(0, extent.y)], color: color)
    }

    /// Any convex outline.
    mutating func fill(_ outline: [SIMD2<Float>], color: SIMD4<Float>) {
        guard rim > 0, !outline.isEmpty else { return add(outline, color: color) }
        let middle = outline.reduce(.zero, +) / Float(outline.count)
        add(outline.map { $0 + ($0 - middle) / max(simd_length($0 - middle), 0.01) * 1.6 * rim }, color: color)
    }

    private mutating func add(_ outline: [SIMD2<Float>], color: SIMD4<Float>) {
        guard outline.count >= 3 else { return }
        let color = rim > 0 ? SIMD4(0, 0, 0, 0.5 * color.w) : color
        func vertex(_ p: SIMD2<Float>) -> HUDVertex { HUDVertex(position: p, uv: SIMD2(-1, -1), color: color) }
        for i in 1..<(outline.count - 1) {
            shapes.append(vertex(outline[0]))
            shapes.append(vertex(outline[i]))
            shapes.append(vertex(outline[i + 1]))
        }
    }

    /// Any convex outline cut out of a picture. `uv` gives the place in the picture for each corner, 0...1 from its top left.
    mutating func fill(_ outline: [SIMD2<Float>], with picture: HUDPicture, uv: [SIMD2<Float>], tint: SIMD4<Float> = SIMD4(1, 1, 1, 1)) {
        guard outline.count >= 3 else { return }
        fill(triangles: (1..<(outline.count - 1)).flatMap { [0, $0, $0 + 1] }, of: outline, with: picture, uv: uv, tint: tint)
    }

    /// The same for a net of triangles, three numbers of `corners` each. For a picture that has to bend.
    mutating func fill(triangles: [Int], of corners: [SIMD2<Float>], with picture: HUDPicture, uv: [SIMD2<Float>], tint: SIMD4<Float>) {
        guard uv.count == corners.count else { return }
        let first = shapes.count
        shapes.reserveCapacity(first + triangles.count)
        for i in triangles { shapes.append(HUDVertex(position: corners[i], uv: uv[i], color: tint)) }
        pictures.append((picture, first..<shapes.count))
    }

    /// A box with its own color at each corner, clockwise from the top left.
    mutating func quad(_ area: Area, colors: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)) {
        let far = area.origin + area.extent
        let corners = [
            HUDVertex(position: area.origin, uv: SIMD2(-1, -1), color: colors.0),
            HUDVertex(position: SIMD2(far.x, area.origin.y), uv: SIMD2(-1, -1), color: colors.1),
            HUDVertex(position: far, uv: SIMD2(-1, -1), color: colors.2),
            HUDVertex(position: SIMD2(area.origin.x, far.y), uv: SIMD2(-1, -1), color: colors.3),
        ]
        for i in [0, 1, 2, 0, 2, 3] { shapes.append(corners[i]) }
    }

    mutating func text(
        _ string: String, at position: SIMD2<Float>, size: Float = 14, color: SIMD4<Float>, align: HUDAlignment = .left,
        rim: SIMD4<Float> = HUDText.darkRim
    ) {
        texts.append(HUDText(string: string, position: position, size: size, color: color, alignment: align, rim: rim))
    }

    func hasText(in area: Area) -> Bool { texts.contains { Self.place(of: $0, in: area) != nil } }

    /// Takes out all text that reaches into an area. Text is drawn on top of all shapes, so whatever is to cover it has
    /// to remove it.
    mutating func removeTexts(in area: Area) {
        texts.removeAll { Self.place(of: $0, in: area) != nil }
    }

    /// Puts something dark behind the text in an area, apart from the first pieces, which make way for the others.
    mutating func backTexts(in area: Area, after count: Int) {
        let later = Array(texts.dropFirst(count))
        texts.removeLast(later.count)
        for place in later.compactMap({ Self.place(of: $0, in: area) }) {
            let origin = place.origin - SIMD2(7, 3), extent = place.extent + SIMD2(14, 7)
            removeTexts(in: Area(origin.x, origin.y, extent.x, extent.y))
            box(origin, extent, color: SIMD4(0.012, 0.014, 0.018, 0.82))
        }
        texts += later
    }

    /// The room a text takes, if any of it lies in the area.
    private static func place(of text: HUDText, in area: Area) -> Area? {
        let low = area.origin, high = area.origin + area.extent
        guard text.position.y > low.y, text.position.y - text.size < high.y else { return nil }
        let width = Typesetter.width(text.string, size: text.size)
        let left = text.position.x - (text.alignment == .left ? 0 : text.alignment == .center ? width / 2 : width)
        return left < high.x && left + width > low.x ? Area(left, text.position.y - text.size, width, text.size) : nil
    }
}
