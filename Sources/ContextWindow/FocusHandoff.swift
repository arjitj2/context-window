import AppKit

/// Moves keyboard focus into the panel without activating Context Window, and hands it back.
final class FocusHandoff {
    private var previousApp: NSRunningApplication?
    private weak var panel: NSPanel?

    var isPlaying: Bool { panel?.isKeyWindow == true }

    func takeFocus(panel: NSPanel, responder: NSResponder) {
        self.panel = panel
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previousApp = front }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(responder)
    }

    func giveBack() {
        guard let panel else { return }
        if let app = previousApp, !app.isTerminated { app.activate() }
        // If activation didn't take the keyboard (no previous app, or macOS declined), drop key status by
        // re-showing the panel without making it key. Never call resignKey() directly.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak panel] in
            guard let panel, panel.isKeyWindow else { return }
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
    }
}
