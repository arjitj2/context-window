import AppKit

/// The panel's × button. Works on the first click without the panel taking the keyboard.
final class CloseButton: NSButton {
    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        bezelStyle = .regularSquare
        image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Hide")?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .medium))
        imagePosition = .imageOnly
        contentTintColor = .secondaryLabelColor
        toolTip = "Hide (Esc)"
        setAccessibilityLabel("Hide")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
}
