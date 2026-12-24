import CoreGraphics
import CoreText
import Foundation
import simd

/// The lettering of a nation's instruments and placards.
enum Lettering {
    case american, german, japanese, russian

    fileprivate var font: (name: String, weight: CGFloat) {
        switch self {
        case .american: return ("HelveticaNeue-Medium", 0)
        case .german: return ("DINAlternate-Bold", 0)
        case .japanese: return ("HiraginoSans-W6", 0)
        case .russian: return ("PTSans-Bold", 0)
        }
    }
}

/// Colours printed on instruments, sRGB.
enum Ink {
    static let white: UInt32 = 0xECE9DF
    static let cream: UInt32 = 0xE4DCB8      // old luminous paint
    static let lume: UInt32 = 0xC9D39A       // greenish luminous paint
    static let dial: UInt32 = 0x0D0D0E
    static let red: UInt32 = 0xC8261A
    static let yellow: UInt32 = 0xDDB11E
    static let green: UInt32 = 0x2F9A48
    static let blue: UInt32 = 0x2C6FB8
    static let orange: UInt32 = 0xDD6A1C
}

/// Draws a dial face, a strip of figures or a placard into its patch of the atlas. The middle is the origin, x runs right
/// and y up. On a dial the glass has radius 1; elsewhere the unit is the metre. Angles are degrees clockwise from the top.
struct Painter {
    let context: CGContext
    let lettering: Lettering

    static func color(_ rgb: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }

    static func onDial(_ radius: Float, _ degrees: Float) -> Float2 {
        let a = degrees * .pi / 180
        return Float2(sin(a), cos(a)) * radius
    }

    func fill(_ ink: UInt32) {
        context.setFillColor(Self.color(ink))
        context.fill(CGRect(x: -100, y: -100, width: 200, height: 200))
    }

    func rect(_ x: Float, _ y: Float, _ width: Float, _ height: Float, _ ink: UInt32) {
        context.setFillColor(Self.color(ink))
        context.fill(CGRect(x: CGFloat(x - width / 2), y: CGFloat(y - height / 2), width: CGFloat(width), height: CGFloat(height)))
    }

    func disc(_ at: Float2, _ radius: Float, _ ink: UInt32) {
        context.setFillColor(Self.color(ink))
        context.fillEllipse(in: Self.box(at, radius))
    }

    func ring(_ at: Float2, _ radius: Float, width: Float, _ ink: UInt32) {
        context.setStrokeColor(Self.color(ink))
        context.setLineWidth(CGFloat(width))
        context.strokeEllipse(in: Self.box(at, radius))
    }

    func line(_ a: Float2, _ b: Float2, width: Float, _ ink: UInt32) {
        context.setStrokeColor(Self.color(ink))
        context.setLineWidth(CGFloat(width))
        context.strokeLineSegments(between: [CGPoint(a), CGPoint(b)])
    }

    func arc(_ at: Float2 = .zero, _ radius: Float, from: Float, to: Float, width: Float, _ ink: UInt32) {
        context.setStrokeColor(Self.color(ink))
        context.setLineWidth(CGFloat(width))
        func angle(_ degrees: Float) -> CGFloat { CGFloat((90 - degrees) * .pi / 180) }
        context.beginPath()
        context.addArc(center: CGPoint(at), radius: CGFloat(radius), startAngle: angle(from), endAngle: angle(to), clockwise: from < to)
        context.strokePath()
    }

    func shape(_ corners: [Float2], _ ink: UInt32) {
        context.setFillColor(Self.color(ink))
        context.beginPath()
        context.addLines(between: corners.map { CGPoint($0) })
        context.closePath()
        context.fillPath()
    }

    /// `size` is the height of a capital letter. The text is centred on `at` both ways.
    func text(_ string: String, _ at: Float2, size: Float, _ ink: UInt32, turned: Float = 0, narrow: Float = 1, lettering: Lettering? = nil) {
        let line = Self.line(string, lettering ?? self.lettering, Self.color(ink))
        let bounds = CTLineGetTypographicBounds(line.text, nil, nil, nil)
        let scale = CGFloat(size) / line.capHeight
        context.saveGState()
        context.translateBy(x: CGFloat(at.x), y: CGFloat(at.y))
        context.rotate(by: CGFloat(-turned * .pi / 180))
        context.scaleBy(x: scale * CGFloat(narrow), y: scale)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: -bounds / 2, y: -line.capHeight / 2)
        CTLineDraw(line.text, context)
        context.restoreGState()
    }

    /// Width of a line of text whose capitals are 1 high.
    static func width(_ string: String, _ lettering: Lettering) -> Float {
        let line = line(string, lettering, color(0))
        return Float(CTLineGetTypographicBounds(line.text, nil, nil, nil) / line.capHeight)
    }

    private static func line(_ string: String, _ lettering: Lettering, _ color: CGColor) -> (text: CTLine, capHeight: CGFloat) {
        let font = CTFontCreateWithName(lettering.font.name as CFString, 100, nil)
        let attributes = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color] as CFDictionary
        let text = CFAttributedStringCreate(nil, string as CFString, attributes)!
        return (CTLineCreateWithAttributedString(text), CTFontGetCapHeight(font))
    }

    private static func box(_ at: Float2, _ radius: Float) -> CGRect {
        CGRect(x: CGFloat(at.x - radius), y: CGFloat(at.y - radius), width: CGFloat(2 * radius), height: CGFloat(2 * radius))
    }
}

private extension CGPoint {
    init(_ p: Float2) { self.init(x: CGFloat(p.x), y: CGFloat(p.y)) }
}

/// Everything printed in one cockpit, side by side in one picture.
struct CockpitAtlas {
    /// Fine enough for a dial 0.7 m away on a 2560-pixel screen with the view zoomed in.
    static let pixelsPerMetre: Float = 6_000
    static let width = 4_096
    private static let gutter = 8

    struct Patch {
        var origin: SIMD2<Int> = .zero   // pixels, top left
        var size: SIMD2<Int>             // pixels, without the gutter
        var pixelsPerUnit: Float

        /// Middle of the patch in the atlas, and how far one unit reaches, as shares of the whole picture.
        func frame(_ height: Int) -> (center: Float2, unit: Float2) {
            let whole = Float2(Float(CockpitAtlas.width), Float(height))
            let middle = Float2(Float(origin.x) + Float(size.x) / 2, Float(origin.y) + Float(size.y) / 2)
            return (middle / whole, Float2(pixelsPerUnit, -pixelsPerUnit) / whole)
        }
    }

    private(set) var patches: [Patch] = []
    private var jobs: [(paint: (Painter) -> Void, lettering: Lettering)] = []
    private var known: [String: Int] = [:]
    private(set) var height = 16

    /// Reserves room for a picture. `size` is in units, of which `metresPerUnit` tells the length.
    /// Pictures with the same `key` are painted once.
    mutating func add(
        size: Float2, metresPerUnit: Float, detail: Float = 1, lettering: Lettering, key: String? = nil, paint: @escaping (Painter) -> Void
    ) -> Int {
        if let key, let id = known[key] { return id }
        let scale = metresPerUnit * Self.pixelsPerMetre * detail
        let pixels = SIMD2(max(Int((size.x * scale).rounded(.up)), 4), max(Int((size.y * scale).rounded(.up)), 4))
        patches.append(Patch(size: pixels, pixelsPerUnit: scale))
        jobs.append((paint, lettering))
        if let key { known[key] = patches.count - 1 }
        return patches.count - 1
    }

    /// Finds a place for every picture: tall ones first, in rows.
    mutating func arrange() {
        var pen = SIMD2(0, 0), row = 0
        for id in patches.indices.sorted(by: { patches[$0].size.y > patches[$1].size.y }) {
            let size = patches[id].size &+ 2 * Self.gutter
            precondition(size.x <= Self.width, "a picture wider than the atlas")
            if pen.x + size.x > Self.width { pen = SIMD2(0, pen.y + row); row = 0 }
            patches[id].origin = pen &+ Self.gutter
            pen.x += size.x
            row = max(row, size.y)
        }
        height = max((pen.y + row + 255) / 256 * 256, 256)
    }

    /// Paints everything into `pixels`, four bytes each, `width * height` of them.
    func paint(into pixels: UnsafeMutableRawPointer) {
        let row = Self.width * 4
        nonisolated(unsafe) let pixels = pixels
        let atlas = self
        DispatchQueue.concurrentPerform(iterations: patches.count) { id in
            let patch = atlas.patches[id]
            let corner = patch.origin &- Self.gutter, size = patch.size &+ 2 * Self.gutter
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
                data: pixels + corner.y * row + corner.x * 4, width: size.x, height: size.y, bitsPerComponent: 8, bytesPerRow: row,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            context.translateBy(x: CGFloat(size.x) / 2, y: CGFloat(size.y) / 2)
            context.scaleBy(x: CGFloat(patch.pixelsPerUnit), y: CGFloat(patch.pixelsPerUnit))
            context.setAllowsFontSmoothing(false)
            let job = atlas.jobs[id]
            job.paint(Painter(context: context, lettering: job.lettering))
        }
    }
}
