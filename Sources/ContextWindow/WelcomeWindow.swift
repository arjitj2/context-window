import AppKit
import ContextWindowCore

/// The first-launch window: what Context Window is, one row per part of the setup (Claude Code, Codex,
/// Antigravity where it's used, cloud threads) with its status and button, and Open at login. `Welcome` decides when it appears and what the rows say.
final class WelcomeWindow: NSWindowController, NSWindowDelegate {
    struct Actions {
        var facts: () -> SetupFacts
        /// Opens Connect for an agent as a sheet on the given window; calls back when it closes.
        var connect: (HookSetup, NSWindow, @escaping () -> Void) -> Void
        var turnOnCloud: () -> Void
        var openAtLoginIsOn: () -> Bool
        var setOpenAtLogin: () -> Void
        var finished: () -> Void
    }

    private let actions: Actions
    private let rowsStack = NSStackView()
    private let loginBox = NSButton(checkboxWithTitle: "Open Context Window at login", target: nil, action: nil)

    init(actions: Actions) {
        self.actions = actions
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 460),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Welcome to Context Window"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        build()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func build() {
        guard let content = window?.contentView else { return }

        let icon = NSImageView(image: NSApp.applicationIconImage ?? NSImage())
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 72).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 72).isActive = true

        let title = NSTextField(labelWithString: "Welcome to Context Window")
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        let subtitle = Self.wrapping("A small game in a corner of your screen while your agent works, and one key back to the conversation when it's done.",
                                     size: 13, color: .secondaryLabelColor, alignment: .center)

        rowsStack.orientation = .vertical
        rowsStack.alignment = .leading
        rowsStack.spacing = 0
        let rowsBox = NSBox()
        rowsBox.boxType = .custom
        rowsBox.cornerRadius = 10
        rowsBox.borderColor = .separatorColor
        rowsBox.borderWidth = 1
        rowsBox.fillColor = .quaternaryLabelColor.withAlphaComponent(0.05)
        rowsBox.contentViewMargins = .zero
        rowsBox.contentView = rowsStack

        loginBox.target = self
        loginBox.state = .on

        let note = Self.wrapping("You can change all of this later in the menu bar icon's Settings menu.", size: 11, color: .secondaryLabelColor)
        let done = NSButton(title: "Done", target: self, action: #selector(donePressed))
        done.keyEquivalent = "\r"
        done.controlSize = .large
        let footer = NSStackView(views: [note, NSView(), done])
        footer.alignment = .centerY

        let header = NSStackView(views: [icon, title, subtitle])
        header.orientation = .vertical
        header.alignment = .centerX
        header.spacing = 8
        header.setCustomSpacing(14, after: icon)

        let stack = NSStackView(views: [header, rowsBox, loginBox, footer])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.setCustomSpacing(14, after: rowsBox)
        stack.edgeInsets = NSEdgeInsets(top: 36, left: 28, bottom: 22, right: 28)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: 520),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            header.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -56),
            subtitle.widthAnchor.constraint(lessThanOrEqualToConstant: 400),
            rowsBox.widthAnchor.constraint(equalTo: header.widthAnchor),
            rowsStack.widthAnchor.constraint(equalTo: rowsBox.widthAnchor),
            footer.widthAnchor.constraint(equalTo: header.widthAnchor),
        ])
        refreshRows()
    }

    /// Rebuilds the rows from the current facts (after Connect, or when coming back from System Settings).
    func refreshRows() {
        rowsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let rows = Welcome.rows(actions.facts())
        for (index, row) in rows.enumerated() {
            let view = rowView(row)
            rowsStack.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
            if index < rows.count - 1 {
                let line = NSBox()
                line.boxType = .separator
                rowsStack.addArrangedSubview(line)
                line.widthAnchor.constraint(equalTo: rowsStack.widthAnchor, constant: -28).isActive = true
                line.leadingAnchor.constraint(equalTo: rowsStack.leadingAnchor, constant: 14).isActive = true
            }
        }
        if actions.openAtLoginIsOn() { loginBox.state = .on }
    }

    private func rowView(_ row: SetupRow) -> NSView {
        let symbol: (name: String, color: NSColor) = switch row.status {
        case .done: ("checkmark.circle.fill", .systemGreen)
        case .todo: ("circle", .secondaryLabelColor)
        case .optional: ("circle.dashed", .tertiaryLabelColor)
        }
        let mark = NSImageView(image: NSImage(systemSymbolName: symbol.name, accessibilityDescription: nil) ?? NSImage())
        mark.symbolConfiguration = .init(pointSize: 16, weight: .regular)
        mark.contentTintColor = symbol.color
        mark.setContentHuggingPriority(.required, for: .horizontal)

        let title = NSTextField(labelWithString: row.title)
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        let detail = Self.wrapping(row.detail, size: 12, color: .secondaryLabelColor)
        let text = NSStackView(views: [title, detail])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 3
        text.setContentHuggingPriority(.defaultLow, for: .horizontal)
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        var views: [NSView] = [mark, text]
        if let action = row.action {
            let button = NSButton(title: action, target: self, action: #selector(rowPressed(_:)))
            button.identifier = NSUserInterfaceItemIdentifier("\(row.kind)")
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            views.append(button)
        }
        let line = NSStackView(views: views)
        line.alignment = .top
        line.spacing = 12
        line.translatesAutoresizingMaskIntoConstraints = false
        // A plain container with explicit padding: a stack view's own edge insets get lost inside the rows stack.
        let container = NSView()
        container.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            line.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
            line.topAnchor.constraint(equalTo: container.topAnchor, constant: 13),
            line.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -13),
        ])
        return container
    }

    @objc private func rowPressed(_ sender: NSButton) {
        switch sender.identifier?.rawValue {
        case "\(SetupRow.Kind.claude)":
            guard let window else { return }
            actions.connect(.claudeCode, window) { [weak self] in self?.refreshRows() }
        case "\(SetupRow.Kind.antigravity)":
            guard let window else { return }
            actions.connect(.antigravity, window) { [weak self] in self?.refreshRows() }
        case "\(SetupRow.Kind.cloud)":
            actions.turnOnCloud()
            refreshRows()
        default: break
        }
    }

    @objc private func donePressed() {
        if loginBox.state == .on, !actions.openAtLoginIsOn() { actions.setOpenAtLogin() }
        close()
    }

    func present() {
        window?.center()
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) { refreshRows() }

    func windowWillClose(_ notification: Notification) { actions.finished() }

    private static func wrapping(_ text: String, size: CGFloat, color: NSColor, alignment: NSTextAlignment = .left) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = .systemFont(ofSize: size)
        field.textColor = color
        field.alignment = alignment
        field.isSelectable = false
        return field
    }
}
