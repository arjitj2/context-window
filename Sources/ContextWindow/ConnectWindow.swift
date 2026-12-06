import AppKit
import ContextWindowCore

/// Shows the exact settings.json change before writing it. Return = Connect, Esc = Not now.
final class ConnectWindow: NSWindowController {
    private let paths: Paths
    private let onFinish: (Bool) -> Void

    init(paths: Paths, onFinish: @escaping (Bool) -> Void) {
        self.paths = paths
        self.onFinish = onFinish
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 520),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Connect to Claude Code"
        window.isReleasedWhenClosed = false  // owned by this controller; AppKit must not release it on close
        super.init(window: window)
        build()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// The file as shown in the preview. Connect writes exactly the change computed from this.
    private var shown: Data?
    /// The window this is a sheet on, if any.
    private weak var sheetParent: NSWindow?

    private func build() {
        guard let content = window?.contentView else { return }
        let title = NSTextField(labelWithString: "Connect to Claude Code")
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        let intro = Self.wrapping("""
        Context Window adds five hooks to Claude Code's settings so it sees when a Claude conversation is working, \
        needs you or is done. Here is exactly what changes. Your current file is backed up first, and your other \
        hooks and settings stay as they are.
        """, size: 12, color: .secondaryLabelColor)

        let diff: NSAttributedString
        var notes: [String] = []
        let canConnect: Bool
        do {
            shown = try SettingsFile.read(paths.claudeSettings)
            let after = String(decoding: try ClaudeHookInstaller.install(into: shown, hookBinary: paths.hookBinary), as: UTF8.self)
            let before = String(decoding: try ClaudeHookInstaller.normalized(shown), as: UTF8.self)
            diff = Self.render(LineDiff.lines(old: shown == nil ? "" : before, new: after, context: 2))
            if shown == nil {
                notes.append("There's no settings.json yet, so Context Window creates it.")
            } else if let shown, String(decoding: shown, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                        != before.trimmingCharacters(in: .whitespacesAndNewlines) {
                notes.append("The file is saved with its keys sorted and two-space indents; nothing else in it changes.")
            }
            canConnect = true
        } catch ClaudeHookInstaller.Failure.malformedSettings {
            diff = Self.plain("~/.claude/settings.json isn't valid JSON, so Context Window won't touch it.\nFix the file, then try Connect again.")
            canConnect = false
        } catch {
            diff = Self.plain("~/.claude/settings.json exists but can't be read (\(error.localizedDescription)), so Context Window won't touch it.")
            canConnect = false
        }

        let fileLabel = NSTextField(labelWithString: "~/.claude/settings.json")
        fileLabel.font = .monospacedSystemFont(ofSize: 11, weight: .semibold)
        fileLabel.textColor = .secondaryLabelColor
        let box = Self.diffBox(diff)
        let note = Self.wrapping(notes.joined(separator: " "), size: 11, color: .secondaryLabelColor)
        note.isHidden = notes.isEmpty

        let connect = NSButton(title: "Connect", target: self, action: #selector(connectPressed))
        connect.keyEquivalent = "\r"
        connect.isEnabled = canConnect
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(notNowPressed))
        cancel.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [NSView(), cancel, connect])

        let stack = NSStackView(views: [title, intro, fileLabel, box, note, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.setCustomSpacing(16, after: intro)
        stack.setCustomSpacing(6, after: fileLabel)
        stack.setCustomSpacing(16, after: note)
        stack.setCustomSpacing(16, after: box)
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 22, bottom: 20, right: 22)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            box.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -44),
            intro.widthAnchor.constraint(equalTo: box.widthAnchor),
            note.widthAnchor.constraint(equalTo: box.widthAnchor),
            buttons.widthAnchor.constraint(equalTo: box.widthAnchor),
        ])
    }

    /// Shows the window on its own, or as a sheet on `parent`.
    func present(over parent: NSWindow? = nil) {
        NSApp.activate()
        if let parent, let window {
            sheetParent = parent
            parent.beginSheet(window)
            return
        }
        window?.center()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    private func finish(_ connected: Bool) {
        if let parent = sheetParent, let window { parent.endSheet(window) } else { close() }
        onFinish(connected)
    }

    @objc private func connectPressed() {
        do {
            try Self.installHookBinary(to: paths.hookBinary)
            let settings = paths.claudeSettings
            guard try SettingsFile.read(settings) == shown else {
                NSAlert(error: NSError(domain: "ContextWindow", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "settings.json changed since this preview. Close and reopen Connect to see the new change.",
                ])).runModal()
                return
            }
            let data = try ClaudeHookInstaller.install(into: shown, hookBinary: paths.hookBinary)
            if shown != nil { try Self.backup(settings) }
            try SettingsFile.write(data, to: settings)
            finish(true)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc private func notNowPressed() {
        finish(false)
    }

    static func disconnect(paths: Paths) throws {
        guard let existing = try SettingsFile.read(paths.claudeSettings) else { return }
        let data = try ClaudeHookInstaller.uninstall(from: existing)
        try backup(paths.claudeSettings)
        try SettingsFile.write(data, to: paths.claudeSettings)
    }

    static func backup(_ settings: URL) throws {
        let stamp = Int(Date().timeIntervalSince1970)
        let backup = settings.deletingLastPathComponent().appendingPathComponent("settings.json.bak-\(stamp)")
        try? FileManager.default.removeItem(at: backup)
        try FileManager.default.copyItem(at: settings.resolvingSymlinksInPath(), to: backup)
    }

    /// Copies cw-hook from next to the app executable to a stable path the hooks can point at.
    static func installHookBinary(to destination: URL) throws {
        guard let source = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("cw-hook") else { return }
        try HookRefresh.install(from: source, to: destination)
    }

    /// The diff in a bordered, scrolling box: added lines green with "+", removed red with "-", unchanged
    /// lines grey, and folded runs as "⋯ n unchanged lines". Lines don't wrap; the box scrolls sideways.
    private static func diffBox(_ text: NSAttributedString) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        view.textStorage?.setAttributedString(text)
        view.isEditable = false
        view.drawsBackground = true
        view.backgroundColor = .textBackgroundColor
        view.textContainerInset = NSSize(width: 6, height: 8)
        view.isHorizontallyResizable = true
        view.textContainer?.widthTracksTextView = false
        view.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        scroll.hasHorizontalScroller = true
        scroll.borderType = .lineBorder
        scroll.heightAnchor.constraint(equalToConstant: 300).isActive = true
        return scroll
    }

    static func render(_ lines: [DiffLine]) -> NSAttributedString {
        let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        let out = NSMutableAttributedString()
        func add(_ text: String, color: NSColor) {
            out.append(NSAttributedString(string: text + "\n", attributes: [.font: font, .foregroundColor: color]))
        }
        for line in lines {
            switch line {
            case .same(let text): add("  " + text, color: .secondaryLabelColor)
            case .added(let text): add("+ " + text, color: .systemGreen)
            case .removed(let text): add("- " + text, color: .systemRed)
            case .skipped(let count): add("  ⋯ \(count) unchanged line\(count == 1 ? "" : "s")", color: .tertiaryLabelColor)
            }
        }
        return out
    }

    private static func plain(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor])
    }

    private static func wrapping(_ text: String, size: CGFloat, color: NSColor) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = .systemFont(ofSize: size)
        field.textColor = color
        field.isSelectable = false
        return field
    }
}
