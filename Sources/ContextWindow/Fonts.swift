import AppKit

/// Monospaced system fonts, created once. Building a fresh `monospacedSystemFont` on every draw call
/// eventually crashes CoreText ("attempt to insert nil object" inside TAttributes::ApplyFont).
enum Fonts {
    private static var cache: [String: NSFont] = [:]

    static func mono(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let key = "\(size)-\(weight.rawValue)"
        if let font = cache[key] { return font }
        let font = NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        cache[key] = font
        return font
    }
}
