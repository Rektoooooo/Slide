// Draws the background of the DMG's window for Scripts/release.sh, at 1x and 2x:
//   swift Scripts/dmg/background.swift <out-dir> <width> <height> <icon-size> <icon-y> <app-x> <link-x>
// Points run from the window's top-left, like Finder's icon positions, and the x/y values are the icon centres the
// release script gives Finder. Writes background.png and background@2x.png for `tiffutil -cathidpicheck`.
//
// Finder draws icon labels black in Light mode and white in Dark mode, so the band behind them is a flat mid-tone.
// The script measures it in the rendered pixels and fails if either colour drops below 4.5:1.
import AppKit
import UniformTypeIdentifiers

let args = CommandLine.arguments
let numbers = args.dropFirst(2).compactMap { Double($0) }.map { CGFloat($0) }
guard args.count == 8, numbers.count == 6 else {
    FileHandle.standardError.write("usage: background.swift <out-dir> <width> <height> <icon-size> <icon-y> <app-x> <link-x>\n".data(using: .utf8)!)
    exit(2)
}
let outDir = URL(fileURLWithPath: args[1], isDirectory: true)
let (width, height, iconSize, iconY, appX, linkX) = (numbers[0], numbers[1], numbers[2], numbers[3], numbers[4], numbers[5])

// Where Finder puts a label: one line of 12 pt text under the icon. On macOS 27 with 128 px icons its glyphs run from
// 78 to 89 pt below the icon's centre; this box adds a few points around them.
let labelTop = iconY + iconSize / 2 + 11
let labelBottom = labelTop + 17
let labelRects = [appX, linkX].map { CGRect(x: $0 - iconSize / 2, y: labelTop, width: iconSize, height: labelBottom - labelTop) }

// The glass shelf the icons stand on. Its colour has a relative luminance of about 0.18, where black and white text
// both get about 4.6:1.
let shelfColor = color(0x716ACB)
let shelf = CGRect(x: appX - iconSize * 0.92, y: iconY + iconSize * 0.27,
                   width: linkX - appX + iconSize * 1.84, height: labelBottom + 10 - (iconY + iconSize * 0.27))

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func white(_ alpha: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha) }

func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: locations)!
}

/// A soft drop shadow drawn only outside `path`, so translucent glass isn't darkened from below. Shadow offsets and
/// blur work in pixels, not points, hence `scale`.
func outerShadow(_ ctx: CGContext, _ path: CGPath, scale: CGFloat, drop: CGFloat, blur: CGFloat, alpha: CGFloat) {
    ctx.saveGState()
    ctx.addRect(CGRect(x: -100, y: -100, width: width + 200, height: height + 200))
    ctx.addPath(path)
    ctx.clip(using: .evenOdd)
    ctx.setShadow(offset: CGSize(width: 0, height: -drop * scale), blur: blur * scale, color: color(0x05031A, alpha))
    ctx.addPath(path)
    ctx.setFillColor(color(0x000000))
    ctx.fillPath()
    ctx.restoreGState()
}

/// The glass edge: a thin rim inside `path`, brightest along the top like light from above.
func rim(_ ctx: CGContext, _ path: CGPath, lineWidth: CGFloat, top: CGFloat, bottom: CGFloat) {
    let box = path.boundingBox
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.addPath(path)
    ctx.setLineWidth(lineWidth * 2)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(gradient([white(top), white(bottom * 0.6), white(bottom)], [0, 0.55, 1]),
                           start: CGPoint(x: 0, y: box.minY), end: CGPoint(x: 0, y: box.maxY), options: [])
    ctx.restoreGState()
}

func draw(_ ctx: CGContext, scale: CGFloat) {
    // Deep indigo after the app icon's #4D3FE1: lighter at the top left, darker towards the bottom right.
    ctx.drawLinearGradient(gradient([color(0x2B2398), color(0x18126E), color(0x0A0733)], [0, 0.55, 1]),
                           start: CGPoint(x: width * 0.15, y: 0), end: CGPoint(x: width * 0.45, y: height),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    // Soft glows.
    func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ hex: UInt32, _ alpha: CGFloat) {
        let centre = CGPoint(x: x, y: y)
        ctx.drawRadialGradient(gradient([color(hex, alpha), color(hex, alpha * 0.4), color(hex, 0)], [0, 0.45, 1]),
                               startCenter: centre, startRadius: 0, endCenter: centre, endRadius: radius, options: [])
    }
    glow(width * 0.9, -40, 300, 0x9D5CFF, 0.42)        // violet, top right
    glow(width * 0.06, height + 60, 280, 0x3B7BFF, 0.34) // blue, bottom left
    glow(appX, iconY - 8, 200, 0x6E5EFF, 0.50)          // behind Slide
    glow(linkX, iconY - 8, 170, 0x5A6BFF, 0.26)         // behind Applications

    // A gentle vignette.
    let middle = CGPoint(x: width / 2, y: height * 0.45)
    ctx.drawRadialGradient(gradient([color(0x000000, 0), color(0x000000, 0.32)], [0.45, 1]),
                           startCenter: middle, startRadius: 0, endCenter: middle, endRadius: hypot(width, height) * 0.62,
                           options: [.drawsAfterEndLocation])

    // The shelf: flat where the labels sit, with a sheen along its top and a glass rim.
    let shelfPath = CGPath(roundedRect: shelf, cornerWidth: 24, cornerHeight: 24, transform: nil)
    outerShadow(ctx, shelfPath, scale: scale, drop: 6, blur: 22, alpha: 0.55)
    ctx.addPath(shelfPath)
    ctx.setFillColor(shelfColor)
    ctx.fillPath()
    ctx.saveGState()
    ctx.addPath(shelfPath)
    ctx.clip()
    ctx.drawLinearGradient(gradient([white(0.20), white(0)], [0, 1]),
                           start: CGPoint(x: 0, y: shelf.minY), end: CGPoint(x: 0, y: labelTop - 6), options: [])
    ctx.restoreGState()
    rim(ctx, shelfPath, lineWidth: 1, top: 0.55, bottom: 0.10)

    // The frosted glass arrow between the two icons.
    let centreX = (appX + linkX) / 2, length: CGFloat = 96, head: CGFloat = 25, stroke: CGFloat = 14
    let tip = CGPoint(x: centreX + length / 2, y: iconY)
    let shaft = CGMutablePath()
    shaft.move(to: CGPoint(x: centreX - length / 2, y: iconY))
    shaft.addLine(to: tip)
    let barbs = CGMutablePath()
    barbs.move(to: CGPoint(x: tip.x - head, y: iconY - head))
    barbs.addLine(to: tip)
    barbs.addLine(to: CGPoint(x: tip.x - head, y: iconY + head))
    let arrow = shaft.copy(strokingWithWidth: stroke, lineCap: .round, lineJoin: .round, miterLimit: 10)
        .union(barbs.copy(strokingWithWidth: stroke, lineCap: .round, lineJoin: .round, miterLimit: 10))
    let arrowBox = arrow.boundingBox
    outerShadow(ctx, arrow, scale: scale, drop: 4, blur: 14, alpha: 0.45)
    ctx.saveGState()
    ctx.addPath(arrow)
    ctx.clip()
    ctx.drawLinearGradient(gradient([white(0.42), white(0.22), white(0.16)], [0, 0.5, 1]),
                           start: CGPoint(x: 0, y: arrowBox.minY), end: CGPoint(x: 0, y: arrowBox.maxY), options: [])
    ctx.restoreGState()
    rim(ctx, arrow, lineWidth: 1.2, top: 0.85, bottom: 0.25)

    // The caption.
    let base = NSFont.systemFont(ofSize: 21, weight: .semibold)
    let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 21) } ?? base
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let caption = NSAttributedString(string: "Drag Slide to Applications", attributes: [
        .font: font, .foregroundColor: NSColor(white: 1, alpha: 0.95), .paragraphStyle: paragraph, .kern: 0.3,
    ])
    let captionHeight = caption.size().height
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -1 * scale), blur: 8 * scale, color: color(0x05031A, 0.5))
    caption.draw(in: CGRect(x: 0, y: iconY - iconSize / 2 - 62 - captionHeight / 2, width: width, height: captionHeight))
    ctx.restoreGState()
}

/// Draws the art at `scale` into an sRGB bitmap with a top-left origin.
func render(scale: CGFloat) -> CGContext {
    let ctx = CGContext(data: nil, width: Int(width * scale), height: Int(height * scale), bitsPerComponent: 8,
                        bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: 0, y: height)
    ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    draw(ctx, scale: scale)
    NSGraphicsContext.current = nil
    return ctx
}

/// The darkest and lightest relative luminance (WCAG) over `rects`.
func luminanceRange(_ ctx: CGContext, scale: CGFloat, in rects: [CGRect]) -> (min: Double, max: Double) {
    let data = ctx.data!.assumingMemoryBound(to: UInt8.self)
    func linear(_ byte: UInt8) -> Double {
        let c = Double(byte) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    var range = (min: 1.0, max: 0.0)
    for rect in rects {
        for y in Int(rect.minY * scale)..<Int(rect.maxY * scale) {     // row 0 is the top, like the flipped space
            for x in Int(rect.minX * scale)..<Int(rect.maxX * scale) {
                let p = data + y * ctx.bytesPerRow + x * 4
                let l = 0.2126 * linear(p[0]) + 0.7152 * linear(p[1]) + 0.0722 * linear(p[2])
                range = (Swift.min(range.min, l), Swift.max(range.max, l))
            }
        }
    }
    return range
}

func writePNG(_ ctx: CGContext, scale: CGFloat, to url: URL) {
    let image = ctx.makeImage()!
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, [kCGImagePropertyDPIWidth: 72 * scale,
                                                    kCGImagePropertyDPIHeight: 72 * scale] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { fatalError("Couldn't write \(url.path)") }
}

var worst = (black: Double.infinity, white: Double.infinity)
var luminance = (min: 1.0, max: 0.0)
for (scale, name) in [(CGFloat(1), "background.png"), (CGFloat(2), "background@2x.png")] {
    let ctx = render(scale: scale)
    let range = luminanceRange(ctx, scale: scale, in: labelRects)
    luminance = (min(luminance.min, range.min), max(luminance.max, range.max))
    worst = (min(worst.black, (range.min + 0.05) / 0.05), min(worst.white, 1.05 / (range.max + 0.05)))
    writePNG(ctx, scale: scale, to: outDir.appendingPathComponent(name))
}
print(String(format: "Label band: luminance %.3f–%.3f, black labels %.2f:1, white labels %.2f:1",
             luminance.min, luminance.max, worst.black, worst.white))
if worst.black < 4.5 || worst.white < 4.5 {
    FileHandle.standardError.write("The label band is too light or too dark: both need 4.5:1.\n".data(using: .utf8)!)
    exit(1)
}
