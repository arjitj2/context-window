import AppKit
import ContextWindowCore

/// `ContextWindow --demo --demo-window connect|connect-antigravity|welcome|welcome-codex|welcome-antigravity|welcome-done|shortcut|shortcut-recording --out <file.png> [--appearance light|dark]`: draws one of the
/// setup windows into a PNG at 2x, without showing it, so its layout can be checked. Its files (a made-up
/// `~/.claude/settings.json`) live in a temporary folder; nothing of the user's is read or written.
enum DemoWindows {
    static func render(arguments: [String: String], tempDir: URL) -> String? {
        guard let name = arguments["--demo-window"], let out = arguments["--out"] else { return nil }
        let paths = Paths(home: tempDir)
        try? FileManager.default.createDirectory(at: paths.claudeSettings.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("""
        {
          "model": "opus",
          "permissions": {
            "allow": ["Bash(swift test)", "Bash(git status)"]
          }
        }
        """.utf8).write(to: paths.claudeSettings)

        // A bare build has no app icon; use the logo from the repo when it's there.
        if let logo = NSImage(contentsOfFile: "Resources/brand/logo-512.png") { NSApp.applicationIconImage = logo }
        let window: NSWindow?
        switch name {
        case "connect": window = ConnectWindow(paths: paths, setup: .claudeCode) { _ in }.window
        case "connect-antigravity": window = ConnectWindow(paths: paths, setup: .antigravity) { _ in }.window
        case "welcome", "welcome-codex", "welcome-done", "welcome-antigravity":
            let facts = switch name {
            case "welcome-codex": SetupFacts(claudeFound: false, connected: false, codexFound: true, cloudOn: false)
            case "welcome-done": SetupFacts(claudeFound: true, connected: true, codexFound: true, cloudOn: true,
                                            antigravityFound: true, antigravityConnected: true)
            case "welcome-antigravity": SetupFacts(claudeFound: true, connected: false, codexFound: true, cloudOn: false,
                                                   antigravityFound: true)
            default: SetupFacts(claudeFound: true, connected: false, codexFound: true, cloudOn: false)
            }
            window = WelcomeWindow(actions: .init(facts: { facts }, connect: { _, _, _ in }, turnOnCloud: {},
                                                  openAtLoginIsOn: { false }, setOpenAtLogin: {}, finished: {})).window
        case "shortcut", "shortcut-recording":
            let controller = ShortcutWindow(actions: .init(current: { .standard }, save: { _ in true }, recording: { _ in }, finished: {}))
            if name == "shortcut-recording" { controller.startRecordingForDemo() }
            window = controller.window
        default: return "unknown window \(name)"
        }
        guard let window, let view = window.contentView else { return nil }
        let appearance = NSAppearance(named: arguments["--appearance"] == "dark" ? .darkAqua : .aqua)!
        window.appearance = appearance
        view.layoutSubtreeIfNeeded()
        let rect = view.bounds.integral
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(rect.width * 2), pixelsHigh: Int(rect.height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = rect.size
        appearance.performAsCurrentDrawingAppearance {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            NSColor.windowBackgroundColor.setFill()
            rect.fill()
            NSGraphicsContext.restoreGraphicsState()
            view.cacheDisplay(in: rect, to: rep)
        }
        guard let png = rep.representation(using: .png, properties: [:]) else { return nil }
        do { try png.write(to: URL(fileURLWithPath: out)) } catch { return "couldn't write \(out)" }
        return "wrote \(out)"
    }
}
