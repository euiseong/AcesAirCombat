import AppKit
import CoreText

/// Measures and wraps text in the same font the glyph atlas draws.
enum Typesetter {
    static func font(size: Float) -> NSFont {
        .monospacedDigitSystemFont(ofSize: CGFloat(size), weight: .medium)
    }

    static func width(_ string: String, size: Float) -> Float {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font(size: size)]))
        return Float(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    /// Korean is broken between words, not inside them, as printed Korean is.
    static func wrap(_ text: String, size: Float, width limit: Float) -> [String] {
        var lines: [String] = []
        var line = ""
        for word in text.split(separator: " ") {
            let longer = line.isEmpty ? String(word) : line + " " + word
            if line.isEmpty || width(longer, size: size) <= limit {
                line = longer
            } else {
                lines.append(line)
                line = String(word)
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }
}

extension HUDCanvas {
    /// Draws wrapped text and returns the baseline for whatever follows it.
    @discardableResult
    mutating func paragraph(
        _ text: String, at origin: SIMD2<Float>, width: Float, size: Float, color: SIMD4<Float>, leading: Float = 1.55
    ) -> Float {
        var y = origin.y
        for line in Typesetter.wrap(text, size: size, width: width) {
            self.text(line, at: SIMD2(origin.x, y), size: size, color: color)
            y += size * leading
        }
        return y
    }
}
