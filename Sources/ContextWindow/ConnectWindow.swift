import AppKit
import ContextWindowCore

/// Shows the exact settings.json change before writing it. Return = Connect, Esc = Not now.
final class ConnectWindow: NSWindowController {
    private let paths: Paths
    private let onFinish: (Bool) -> Void

    init(paths: Paths, onFinish: @escaping (Bool) -> Void) {
        self.paths = paths
        self.onFinish = onFinish
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 520),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Connect Context Window to Claude Code"
        window.isReleasedWhenClosed = false  // owned by this controller; AppKit must not release it on close
        super.init(window: window)
        build()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// The file as shown in the preview. Connect writes exactly the change computed from this.
    private var shown: Data?
    private var readError: Error?

    private func build() {
        guard let content = window?.contentView else { return }
        let intro = NSTextField(wrappingLabelWithString: """
        Context Window adds five Claude Code hooks to ~/.claude/settings.json so it knows when a Claude Desktop \
        conversation is working, needs you, or is done. Your current file is backed up first. Codex Desktop needs \
        no setup: Context Window reads its session logs.
        """)
        let proposed: String
        let canConnect: Bool
        do {
            shown = try SettingsFile.read(paths.claudeSettings)
            let data = try ClaudeHookInstaller.install(into: shown, hookBinary: paths.hookBinary)
            proposed = String(decoding: data, as: UTF8.self)
            canConnect = true
        } catch ClaudeHookInstaller.Failure.malformedSettings {
            proposed = "~/.claude/settings.json isn't valid JSON, so Context Window won't touch it.\nFix the file, then try Connect again."
            canConnect = false
        } catch {
            proposed = "~/.claude/settings.json exists but can't be read (\(error.localizedDescription)), so Context Window won't touch it."
            canConnect = false
        }
        let before = Self.textBox(shown.map { String(decoding: $0, as: UTF8.self) } ?? "(no settings.json yet)")
        let after = Self.textBox(proposed)
        let labels = NSStackView(views: [Self.label("Now"), Self.label("After Connect")])
        labels.distribution = .fillEqually
        let boxes = NSStackView(views: [before, after])
        boxes.distribution = .fillEqually

        let connect = NSButton(title: "Connect", target: self, action: #selector(connectPressed))
        connect.keyEquivalent = "\r"
        connect.isEnabled = canConnect
        let notNow = NSButton(title: "Not now", target: self, action: #selector(notNowPressed))
        notNow.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [NSView(), notNow, connect])

        let stack = NSStackView(views: [intro, labels, boxes, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            boxes.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32),
            labels.widthAnchor.constraint(equalTo: boxes.widthAnchor),
            buttons.widthAnchor.constraint(equalTo: boxes.widthAnchor),
            intro.widthAnchor.constraint(equalTo: boxes.widthAnchor),
        ])
    }

    func present() {
        window?.center()
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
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
            close()
            onFinish(true)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc private func notNowPressed() {
        close()
        onFinish(false)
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

    private static func textBox(_ text: String) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        view.string = text
        view.isEditable = false
        view.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        scroll.heightAnchor.constraint(equalToConstant: 340).isActive = true
        return scroll
    }

    private static func label(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.font = .boldSystemFont(ofSize: 12)
        return l
    }
}
