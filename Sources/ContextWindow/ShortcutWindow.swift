import AppKit
import ContextWindowCore

/// Settings ▸ Keyboard shortcut…: a box that records a new global shortcut, and Reset to ⌃⌥Space.
/// `Shortcut` decides what's allowed; the app saves it and registers it.
final class ShortcutWindow: NSWindowController, NSWindowDelegate {
    struct Actions {
        var current: () -> Shortcut
        /// Saves and registers it; returns false when macOS wouldn't register it (another app has it).
        var save: (Shortcut) -> Bool
        /// While recording, the current shortcut is let go so pressing it again can be recorded.
        var recording: (Bool) -> Void
        var finished: () -> Void
    }

    private let actions: Actions
    private let recorder = ShortcutRecorder()
    private let message = NSTextField(labelWithString: "")
    private let stack = NSStackView()
    private let reset = NSButton(title: "Reset to \(Shortcut.standard.label)", target: nil, action: nil)

    init(actions: Actions) {
        self.actions = actions
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 200),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Keyboard Shortcut"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        build()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func build() {
        guard let content = window?.contentView else { return }
        let detail = NSTextField(wrappingLabelWithString: "Shows the game from any app, or focuses the glance list. Click the box and press a new shortcut.")
        detail.font = .systemFont(ofSize: 12)
        detail.textColor = .secondaryLabelColor

        recorder.shortcut = actions.current()
        recorder.onRecording = { [weak self] on in
            self?.actions.recording(on)
            if on { self?.show(nil) }
        }
        recorder.onPress = { [weak self] keyCode, modifiers in self?.pressed(keyCode: keyCode, modifiers: modifiers) }
        recorder.translatesAutoresizingMaskIntoConstraints = false

        message.font = .systemFont(ofSize: 11)
        message.textColor = .systemRed
        message.lineBreakMode = .byWordWrapping
        message.maximumNumberOfLines = 2

        reset.target = self
        reset.action = #selector(resetPressed)
        let done = NSButton(title: "Done", target: self, action: #selector(donePressed))
        let footer = NSStackView(views: [reset, NSView(), done])

        [detail, recorder, message, footer].forEach(stack.addArrangedSubview)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.setCustomSpacing(18, after: message)
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 22, bottom: 18, right: 22)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: 420),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            detail.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -44),
            message.widthAnchor.constraint(equalTo: detail.widthAnchor),
            footer.widthAnchor.constraint(equalTo: detail.widthAnchor),
            recorder.widthAnchor.constraint(equalToConstant: 220),
            recorder.heightAnchor.constraint(equalToConstant: 32),
        ])
        show(nil)
        updateReset()
        content.layoutSubtreeIfNeeded()
        window?.setContentSize(content.fittingSize)
    }

    private func pressed(keyCode: UInt32, modifiers: [String]) {
        if let problem = Shortcut.problem(keyCode: keyCode, modifiers: modifiers) {
            if problem == .escape {
                recorder.stopRecording()
                show(nil)
            } else {
                show(Shortcut.message(problem))
            }
            return
        }
        apply(Shortcut(keyCode: keyCode, modifiers: modifiers))
    }

    private func apply(_ shortcut: Shortcut) {
        recorder.stopRecording()
        if actions.save(shortcut) {
            show(nil)
        } else {
            show("\(shortcut.label) is taken by another app. Try another.")
        }
        recorder.shortcut = actions.current()
        updateReset()
    }

    private func show(_ text: String?) {
        message.stringValue = text ?? ""
        message.isHidden = text == nil
        // The message sits just under the box; without one, the buttons keep their distance.
        stack.setCustomSpacing(text == nil ? 18 : 6, after: recorder)
        guard let content = window?.contentView else { return }
        content.layoutSubtreeIfNeeded()
        window?.setContentSize(content.fittingSize)
    }

    private func updateReset() {
        reset.isEnabled = actions.current() != .standard
    }

    /// For `--demo-window shortcut-recording`: the box as it looks while recording.
    func startRecordingForDemo() {
        recorder.startRecording()
    }

    @objc private func resetPressed() { apply(.standard) }

    @objc private func donePressed() { close() }

    func present() {
        window?.center()
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        recorder.stopRecording()
        actions.finished()
    }
}

/// The box that shows the shortcut and, once clicked, records the next key press with its modifiers.
final class ShortcutRecorder: NSView {
    var shortcut = Shortcut.standard { didSet { needsDisplay = true } }
    var onPress: ((UInt32, [String]) -> Void)?
    var onRecording: ((Bool) -> Void)?
    private(set) var isRecording = false { didSet { needsDisplay = true } }
    /// Modifiers held so far while recording, shown as they're pressed.
    private var held: NSEvent.ModifierFlags = []

    override var acceptsFirstResponder: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 220, height: 32) }

    override func mouseDown(with event: NSEvent) {
        if isRecording { stopRecording() } else { startRecording() }
    }

    func startRecording() {
        window?.makeFirstResponder(self)
        held = []
        isRecording = true
        onRecording?(true)
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        held = []
        onRecording?(false)
    }

    override func resignFirstResponder() -> Bool {
        stopRecording()
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else { return super.keyDown(with: event) }
        onPress?(UInt32(event.keyCode), Self.names(event.modifierFlags))
    }

    /// ⌘ shortcuts arrive here before keyDown; while recording they're the new shortcut, not a menu command.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        onPress?(UInt32(event.keyCode), Self.names(event.modifierFlags))
        return true
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else { return super.flagsChanged(with: event) }
        held = event.modifierFlags.intersection([.control, .option, .shift, .command])
        needsDisplay = true
    }

    static func names(_ flags: NSEvent.ModifierFlags) -> [String] {
        var names: [String] = []
        if flags.contains(.control) { names.append("control") }
        if flags.contains(.option) { names.append("option") }
        if flags.contains(.shift) { names.append("shift") }
        if flags.contains(.command) { names.append("command") }
        return names
    }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 7, yRadius: 7)
        NSColor.controlBackgroundColor.setFill()
        box.fill()
        (isRecording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        box.lineWidth = isRecording ? 2 : 1
        box.stroke()

        let text: String
        let color: NSColor
        if isRecording {
            let modifiers = Shortcut(keyCode: 0, modifiers: Self.names(held)).modifierSymbols
            text = modifiers.isEmpty ? "Press a shortcut…" : modifiers
            color = .secondaryLabelColor
        } else {
            text = shortcut.label
            color = .labelColor
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: isRecording ? .regular : .medium),
            .foregroundColor: color,
        ]
        let size = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2), withAttributes: attributes)
    }
}
