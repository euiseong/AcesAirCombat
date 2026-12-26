import AppKit
import CoreText
import Metal

/// Draws each glyph once into a shared texture, on first use. Core Text does the
/// shaping, so Korean falls back to the system Korean font by itself.
final class GlyphAtlas {
    struct PlacedGlyph {
        var origin: SIMD2<Float>   // top left, points from the start of the baseline, y down
        var size: SIMD2<Float>
        var uvMin: SIMD2<Float>
        var uvMax: SIMD2<Float>
    }

    struct Layout {
        var glyphs: [PlacedGlyph] = []
        var width: Float = 0
    }

    private struct LayoutKey: Hashable { var string: String; var size: Float }
    private struct GlyphKey: Hashable { var font: String; var size: CGFloat; var glyph: CGGlyph }

    private(set) var texture: MTLTexture
    /// A glyph found no room. Start over before the next picture, or right away.
    private(set) var isFull = false
    private let device: MTLDevice
    private let side = 2048
    private let scale: CGFloat = 2   // pixels per point, for Retina displays
    private var layouts: [LayoutKey: Layout] = [:]
    private var glyphs: [GlyphKey: PlacedGlyph] = [:]
    /// Where a row starts. Round the edge of a letter the coordinates run a little beyond it, and below zero they mean
    /// a solid shape: a letter right at the edge of the sheet would get a bar at its side.
    private static let margin = 2
    private var penX = GlyphAtlas.margin
    private var penY = 0
    private var rowHeight = 0

    init(device: MTLDevice) throws {
        self.device = device
        texture = try Self.sheet(side, on: device)
    }

    /// Every size of the window brings its own sizes of text, so sooner or later the sheet is full.
    /// Pictures still being drawn keep the old one.
    func startOver() {
        guard let fresh = try? Self.sheet(side, on: device) else { return }
        texture = fresh
        layouts.removeAll()
        glyphs.removeAll()
        (penX, penY, rowHeight, isFull) = (Self.margin, 0, 0, false)
    }

    private static func sheet(_ side: Int, on device: MTLDevice) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: side, height: side, mipmapped: false)
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.resourceCreationFailed }
        texture.label = "Glyphs"
        return texture
    }

    func layout(_ string: String, size: Float) -> Layout {
        let key = LayoutKey(string: string, size: size)
        if let known = layouts[key] { return known }
        // Changing numbers would otherwise pile up forever.
        if layouts.count > 3_000 { layouts.removeAll() }

        let font = NSFont.monospacedDigitSystemFont(ofSize: CGFloat(size), weight: .medium)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font]))
        var result = Layout(width: Float(CTLineGetTypographicBounds(line, nil, nil, nil)))
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run)
            var ids = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &ids)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let runFont = attributes[kCTFontAttributeName as String] as! CTFont
            for (id, position) in zip(ids, positions) {
                guard var glyph = rasterized(id, font: runFont) else { continue }
                glyph.origin += SIMD2(Float(position.x), -Float(position.y))
                result.glyphs.append(glyph)
            }
        }
        if !isFull { layouts[key] = result }     // it may have gaps
        return result
    }

    private func rasterized(_ id: CGGlyph, font: CTFont) -> PlacedGlyph? {
        let key = GlyphKey(font: CTFontCopyPostScriptName(font) as String, size: CTFontGetSize(font), glyph: id)
        if let known = glyphs[key] { return known }

        var glyph = id
        let bounds = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1)
        guard bounds.width > 0, bounds.height > 0 else { return nil }   // a space
        let left = (bounds.minX * scale).rounded(.down) - 1
        let bottom = (bounds.minY * scale).rounded(.down) - 1
        let width = Int((bounds.maxX * scale).rounded(.up) + 1 - left)
        let height = Int((bounds.maxY * scale).rounded(.up) + 1 - bottom)

        if penX + width > side { penX = Self.margin; penY += rowHeight; rowHeight = 0 }
        guard penX + width <= side, penY + height <= side else {
            isFull = true
            return nil
        }

        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.setFillColor(gray: 1, alpha: 1)
            context.translateBy(x: -left, y: -bottom)
            context.scaleBy(x: scale, y: scale)
            var origin = CGPoint.zero
            CTFontDrawGlyphs(font, &glyph, &origin, 1, context)
            return true
        }
        guard drawn else { return nil }
        texture.replace(region: MTLRegionMake2D(penX, penY, width, height), mipmapLevel: 0, withBytes: pixels, bytesPerRow: width)

        let texel = 1 / Float(side)
        let placed = PlacedGlyph(
            origin: SIMD2(Float(left / scale), -Float((bottom + CGFloat(height)) / scale)),
            size: SIMD2(Float(width), Float(height)) / Float(scale),
            uvMin: SIMD2(Float(penX), Float(penY)) * texel,
            uvMax: SIMD2(Float(penX + width), Float(penY + height)) * texel
        )
        // A gap, so that smoothing never picks up the neighbouring glyph.
        penX += width + 2
        rowHeight = max(rowHeight, height + 2)
        glyphs[key] = placed
        return placed
    }
}
