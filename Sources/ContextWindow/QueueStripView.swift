import AppKit
import ContextWindowCore

/// The status list: a short stack of conversations, then key hints. Under the game in game mode; on its own
/// in glance mode, with a "Waiting on you for 3:20 · 2 ready" line on top.
///   ⏳ Onboarding flow                    working 6:10
/// ▸ ✓ Landing page copy                    done 3:20 ↩
///   ! Deploy check                    needs you 0:45
///   … +2 more
///   tab game   [ ] scroll   ↩ go   esc hide
/// The thread you're waiting on is pinned first; ▸ … ↩ marks the selected row. Text color carries the state.
/// Rows can be clicked.
final class QueueStripView: NSView {
    static let maxRows = StatusListLayout.maxRows
    static let rowHeight = CGFloat(StatusListLayout.rowHeight)

    var queue = ConversationQueue() { didSet { needsDisplay = true } }
    /// The thread the user was waiting on when the game came up.
    var pinned: ConversationID? { didSet { needsDisplay = true } }
    /// The keyboard is in the panel (playing the game, or focused on the glance list).
    var isPlaying = false { didSet { needsDisplay = true } }
    /// The selected row (where ↩ goes); nil means Enter's default.
    var selected: ConversationID? { didSet { needsDisplay = true } }
    var mode: PanelMode = .game { didSet { needsDisplay = true } }
    /// The global shortcut as the keys line shows it ("⌃⌥Space").
    var shortcutLabel = Shortcut.standard.label { didSet { needsDisplay = true } }
    var onClickRow: ((ConversationID) -> Void)?
    /// The time the rows' clocks count to (the demo's frames use a simulated one).
    var clock: () -> Date = { Date() }

    private static let amber = NSColor.systemYellow
    private var rowFrames: [(id: ConversationID, frame: NSRect)] = []

    private var target: Conversation? { selected.flatMap { queue.conversations[$0] } ?? queue.returnTarget(preferring: pinned) }

    private var visible: (rows: [Conversation], hidden: Int) {
        ListSelection.window(queue.stack(pinned: pinned, limit: .max).rows, selected: target?.id, limit: Self.maxRows)
    }

    private var showsWaitingLine: Bool { mode == .glance && queue.waitingSince != nil }

    /// The height this list needs right now (the panel resizes to it).
    var preferredHeight: CGFloat {
        let v = visible
        let lines = StatusListLayout.lines(rows: v.rows.count, hidden: v.hidden) + (showsWaitingLine ? 1 : 0)
        return CGFloat(StatusListLayout.height(lines: lines)) + (mode == .glance ? 6 : 0)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let hit = rowFrames.first(where: { $0.frame.contains(point) }) {
            onClickRow?(hit.id)
        } else {
            (window as? GamePanel)?.drag(with: event)   // empty space and the keys line move the panel
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let target = self.target
        let stack = visible
        let now = clock()
        var y = bounds.height - CGFloat(StatusListLayout.topInset) - (mode == .glance ? 6 : 0)
        rowFrames = []

        if showsWaitingLine, let since = queue.waitingSince {
            let ready = queue.conversations.values.filter { $0.state != .working }.count
            let line = NSMutableAttributedString(attributedString: text("Waiting on you for \(Self.elapsed(since: since, now: now))", .labelColor, bold: true))
            line.append(text(" · \(ready) ready", .secondaryLabelColor))
            line.draw(at: NSPoint(x: 14, y: y))
            y -= Self.rowHeight
        }
        if stack.rows.isEmpty {
            text("No agents running", .secondaryLabelColor).draw(at: NSPoint(x: 14, y: y))
        }
        for (n, c) in stack.rows.enumerated() {
            // In glance mode the list is the top of the panel: the first row leaves room for the × button.
            let rightInset: CGFloat = (n == 0 && !showsWaitingLine && mode == .glance) ? GameView.headerRightInset : 14
            drawRow(c, isTarget: c.id == target?.id, isPinned: c.id == pinned, y: y, now: now, rightInset: rightInset)
            rowFrames.append((c.id, NSRect(x: 0, y: y - 2, width: bounds.width, height: Self.rowHeight)))
            y -= Self.rowHeight
        }
        if stack.hidden > 0 {
            text("… +\(stack.hidden) more", .secondaryLabelColor).draw(at: NSPoint(x: 14, y: y))
        }
        hintLine(target).draw(at: NSPoint(x: 14, y: 6))
    }

    private func drawRow(_ c: Conversation, isTarget: Bool, isPinned: Bool, y: CGFloat, now: Date, rightInset: CGFloat) {
        let (symbol, color, state) = style(c, isPinned: isPinned, now: now)
        let right = NSMutableAttributedString(attributedString: text(state, color))
        right.append(text(isTarget ? "  ↩" : "   ", .labelColor, bold: true))
        let rightWidth = right.size().width
        right.draw(at: NSPoint(x: bounds.width - rightInset - rightWidth, y: y))

        if isTarget { text("▸", .labelColor, bold: true).draw(at: NSPoint(x: 4, y: y)) }
        let left = NSMutableAttributedString(attributedString: text(symbol + " ", color, bold: true))
        let room = bounds.width - 14 - rightInset - rightWidth - left.size().width - 10
        left.append(text(truncate(c.displayTitle, toWidth: room), .labelColor, bold: isPinned))
        left.draw(at: NSPoint(x: 14, y: y))
    }

    private func style(_ c: Conversation, isPinned: Bool, now: Date) -> (String, NSColor, String) {
        let elapsed = Self.elapsed(since: c.since, now: now)
        switch c.state {
        case .needsYou: return ("!", Self.amber, "needs you \(elapsed)")
        case .done: return ("✓", .systemGreen, "done \(elapsed)")
        case .working: return (isPinned ? "⏳" : "●", .secondaryLabelColor, "working \(elapsed)")
        }
    }

    private func hintLine(_ target: Conversation?) -> NSAttributedString {
        let line = NSMutableAttributedString()
        func add(_ key: String, _ words: String) {
            if line.length > 0 { line.append(text("   ", .secondaryLabelColor)) }
            line.append(text(key, .labelColor, bold: true))
            line.append(text(" " + words, .secondaryLabelColor))
        }
        switch (mode, isPlaying) {
        case (.glance, false):
            add(shortcutLabel, "focus")
            line.append(text(" · or click a row", .secondaryLabelColor))
        case (.glance, true):
            add("[ ]", "scroll")
            add("↩", "go")
            add("esc", "back")
        case (.game, false):
            add("space", "play/focus")
        case (.game, true):
            add("tab", "game")
            add("[ ]", "scroll")
            add("↩", "go")
            add("esc", "hide")
        }
        return line
    }

    static func elapsed(since: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(since)))
        return seconds < 3600 ? String(format: "%d:%02d", seconds / 60, seconds % 60)
                              : String(format: "%d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
    }

    private func text(_ s: String, _ color: NSColor, bold: Bool = false) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: Fonts.mono(11, bold ? .bold : .regular), .foregroundColor: color])
    }

    private func truncate(_ s: String, toWidth width: CGFloat) -> String {
        let attributes: [NSAttributedString.Key: Any] = [.font: Fonts.mono(11, .bold)]
        guard width > 20 else { return "…" }
        guard (s as NSString).size(withAttributes: attributes).width > width else { return s }
        var t = s
        while t.count > 2, ((t + "…") as NSString).size(withAttributes: attributes).width > width { t.removeLast() }
        return t + "…"
    }
}
