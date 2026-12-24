// Cuts a square picture into the rounded shape of a macOS icon.
//     swift scripts/make_icon.swift picture.png Resources/AppIcon.icns
import CoreGraphics
import Foundation
import ImageIO

let arguments = CommandLine.arguments
guard arguments.count == 3,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: arguments[1]) as CFURL, nil),
      let picture = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    print("usage: make_icon.swift picture.png icon.icns")
    exit(1)
}
let output = URL(fileURLWithPath: arguments[2])
guard let icns = CGImageDestinationCreateWithURL(output as CFURL, "com.apple.icns" as CFString, 5, nil) else { exit(1) }
for size in [16, 32, 128, 256, 512] {
    guard let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { exit(1) }
    let unit = Double(size) / 1024
    let tile = CGRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
    context.interpolationQuality = .high
    context.addPath(CGPath(roundedRect: tile, cornerWidth: 185 * unit, cornerHeight: 185 * unit, transform: nil))
    context.clip()
    context.draw(picture, in: tile)
    CGImageDestinationAddImage(icns, context.makeImage()!, nil)
}
exit(CGImageDestinationFinalize(icns) ? 0 : 1)
