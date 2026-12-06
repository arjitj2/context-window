// Draws the DMG window's background: Resources/dmg/background.tiff (640x400 points, 1x and 2x).
// Run: swift scripts/render-dmg-background.swift   (see docs/releasing.md, "The DMG window")
import AppKit

let size = NSSize(width: 640, height: 400)
let paper = NSColor(srgbRed: 0xfb / 255, green: 0xf9 / 255, blue: 0xf4 / 255, alpha: 1)
let dot = NSColor(srgbRed: 0xd9 / 255, green: 0xd3 / 255, blue: 0xc5 / 255, alpha: 1)
let ink = NSColor(srgbRed: 0x2b / 255, green: 0x2a / 255, blue: 0x27 / 255, alpha: 1)
let ink3 = NSColor(srgbRed: 0x8a / 255, green: 0x85 / 255, blue: 0x7a / 255, alpha: 1)
let orange = NSColor(srgbRed: 0xe8 / 255, green: 0x74 / 255, blue: 0x3b / 255, alpha: 1)
let orangeDeep = NSColor(srgbRed: 0xc9 / 255, green: 0x5c / 255, blue: 0x27 / 255, alpha: 1)

func font(_ name: String, _ size: CGFloat, italic: Bool = false) -> NSFont {
    guard var f = NSFont(name: name, size: size) else { fatalError("missing font \(name)") }
    if italic { f = NSFontManager.shared.convert(f, toHaveTrait: .italicFontMask) }
    return f
}

/// Draws in a top-left coordinate space, the way Finder lays out icons.
func draw(scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    let base = NSGraphicsContext(bitmapImageRep: rep)!
    // A flipped context, so text draws upright in the top-left coordinate space set up below.
    let ctx = NSGraphicsContext(cgContext: base.cgContext, flipped: true)
    NSGraphicsContext.current = ctx
    let flip = NSAffineTransform()
    flip.translateX(by: 0, yBy: size.height)
    flip.scaleX(by: 1, yBy: -1)
    flip.concat()

    paper.setFill()
    NSRect(origin: .zero, size: size).fill()
    dot.setFill()
    for x in stride(from: 8.0, to: size.width, by: 16) {
        for y in stride(from: 8.0, to: size.height, by: 16) {
            NSBezierPath(ovalIn: NSRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8)).fill()
        }
    }

    // Title: "Drag it into Applications." with the last word in italic orange, like the site's headings.
    let title = NSMutableAttributedString(string: "Drag it into ", attributes: [.font: font("Iowan Old Style", 30), .foregroundColor: ink])
    title.append(NSAttributedString(string: "Applications.", attributes: [.font: font("Iowan Old Style", 30, italic: true), .foregroundColor: orangeDeep]))
    let tSize = title.size()
    title.draw(at: NSPoint(x: (size.width - tSize.width) / 2, y: 52))

    // Arrow between the icons (app centered at 170,210, Applications at 470,210).
    orange.setStroke()
    let arc = NSBezierPath()
    arc.lineWidth = 4
    arc.lineCapStyle = .round
    arc.lineJoinStyle = .round
    arc.move(to: NSPoint(x: 254, y: 212))
    arc.curve(to: NSPoint(x: 384, y: 210), controlPoint1: NSPoint(x: 294, y: 188), controlPoint2: NSPoint(x: 350, y: 188))
    arc.stroke()
    let head = NSBezierPath()
    head.lineWidth = 4
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.move(to: NSPoint(x: 369, y: 196))
    head.line(to: NSPoint(x: 387, y: 211))
    head.line(to: NSPoint(x: 366, y: 219))
    head.stroke()

    let footer = NSAttributedString(string: "contextwindow.arjit.me", attributes: [.font: font("Menlo", 11), .foregroundColor: ink3, .kern: 0.6])
    let fSize = footer.size()
    footer.draw(at: NSPoint(x: (size.width - fSize.width) / 2, y: 362))

    ctx.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let out = root.appendingPathComponent("Resources/dmg/background.tiff")
// One TIFF holding both resolutions; Finder picks the 2x image on Retina displays.
let data = NSBitmapImageRep.tiffRepresentationOfImageReps(in: [draw(scale: 1), draw(scale: 2)], using: .lzw, factor: 0)!
try! data.write(to: out)
print("wrote \(out.path)")
