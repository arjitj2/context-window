import AppKit
import ContextWindowCore
import ContextWindowGames

/// `ContextWindow --demo`: the panel with made-up threads, playing Runner by itself, for recording the
/// demo GIF (`scripts/record-demo.sh`). It touches nothing of the user's: its files live in a temporary
/// folder, and it installs no hooks, reads no Claude or Codex logs or windows, registers no hotkey, shows
/// no menu bar item and never checks for updates. It prints the panel's window number to stdout once
/// the panel is up, so the recorder can capture just that window.
final class DemoAppDelegate: NSObject, NSApplicationDelegate {
    static var isRequested: Bool { CommandLine.arguments.contains("--demo") }

    /// Seconds from the panel appearing to the game starting, and to the waited-on thread finishing.
    private static let startAfter = 1.0
    private static let readyAfter = 7.0

    private var panel: GamePanel!
    private var gameView: GameView!
    private var strip: QueueStripView!
    private var queue = ConversationQueue()
    private var tempDir: URL!
    private var tickTimer: Timer?

    private static let waitedOn = ConversationID(agent: .claude, id: "demo-auth")

    func applicationDidFinishLaunching(_ notification: Notification) {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ContextWindowDemo-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        queue = Self.madeUpQueue(now: Date())
        buildPanel()
        panel.slideIn()
        print("window \(panel.windowNumber)")
        fflush(stdout)

        DispatchQueue.main.asyncAfter(deadline: .now() + Self.startAfter) { [weak self] in
            guard let self else { return }
            gameView.autopilot = { game in
                guard var runner = game as? Runner else { return }
                RunnerAutopilot.drive(&runner)
                game = runner
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.readyAfter) { [weak self] in
            guard let self else { return }
            queue.apply(AgentEvent(conversation: Self.waitedOn, signal: .done, at: Date()))
            strip.queue = queue
        }
        // Keeps the status list's clocks ticking.
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.strip.needsDisplay = true }
    }

    func applicationWillTerminate(_ notification: Notification) {
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func buildPanel() {
        panel = GamePanel(corner: .bottomRight)
        // A solid background: the usual see-through HUD material would blur whatever is behind the panel
        // on the recording Mac's screen into the capture.
        if let background = panel.contentView as? NSVisualEffectView {
            background.blendingMode = .withinWindow
            background.layer?.backgroundColor = NSColor(white: 0.14, alpha: 1).cgColor
        }
        gameView = GameView(frame: NSRect(origin: .zero, size: panel.frame.size), boards: [])
        gameView.autoresizingMask = [.width, .height]
        gameView.memory = Self.madeUpMemory(in: tempDir)
        gameView.forcePlaying = true
        strip = QueueStripView(frame: .zero)
        strip.autoresizingMask = [.width]
        strip.queue = queue
        strip.pinned = Self.waitedOn
        strip.isPlaying = true
        strip.frame = NSRect(x: 0, y: 0, width: GamePanel.width, height: strip.preferredHeight)
        gameView.stripHeight = strip.preferredHeight
        gameView.addSubview(strip)
        panel.contentView?.addSubview(gameView)
        let close = CloseButton(frame: NSRect(x: GamePanel.width - 36, y: panel.frame.height - 30, width: 22, height: 22))
        close.autoresizingMask = [.minXMargin, .minYMargin]
        panel.contentView?.addSubview(close)
        panel.setHeights(gameArea: gameView.gameAreaHeight, listHeight: strip.preferredHeight)
    }

    /// Three made-up threads: the one being waited on (working), one done, one that needs you.
    private static func madeUpQueue(now: Date) -> ConversationQueue {
        var queue = ConversationQueue()
        let threads: [(ConversationID, TimeInterval, String)] = [
            (waitedOn, 372, "Refactor auth middleware"),
            (ConversationID(agent: .codex, id: "demo-invoices"), 900, "Write migration for invoices"),
            (ConversationID(agent: .claude, id: "demo-checkout"), 600, "Fix flaky checkout test"),
        ]
        for (id, ago, title) in threads {
            queue.apply(AgentEvent(conversation: id, signal: .working, at: now.addingTimeInterval(-ago)))
            queue.setInfo(ConversationInfo(title: title), for: id)
        }
        queue.apply(AgentEvent(conversation: threads[1].0, signal: .done, at: now.addingTimeInterval(-200)))
        queue.apply(AgentEvent(conversation: threads[2].0, signal: .needsYou, at: now.addingTimeInterval(-45)))
        return queue
    }

    /// A games.json in the temporary folder with a made-up best, so the user's scores are neither read nor written.
    private static func madeUpMemory(in dir: URL) -> GameMemory {
        let file = dir.appendingPathComponent("games.json")
        let json = #"{"lastGame":"Runner","best":{"Runner":268},"recentRuns":[]}"#
        try? Data(json.utf8).write(to: file)
        return GameMemory(file: file)
    }
}
