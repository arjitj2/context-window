import AppKit
import ContextWindowCore
import ContextWindowGames

/// `ContextWindow --demo`: the panel with made-up threads, playing Runner by itself, for the demo GIF and
/// video (`scripts/record-demo.sh`). It touches nothing of the user's: its files live in a temporary folder,
/// and it installs no hooks, reads no Claude or Codex logs or windows, registers no hotkey, shows no menu
/// bar item and never checks for updates.
///
/// With `--demo-frames <dir> [--fps 50] [--seconds 10]` it shows no window at all: it steps the demo on a
/// fixed clock (exactly 1/fps per frame), draws the panel into a 2x bitmap after each step, writes the
/// frames as numbered PNGs and quits. Without it, the panel appears in its corner and plays in real time.
final class DemoAppDelegate: NSObject, NSApplicationDelegate {
    static var isRequested: Bool { CommandLine.arguments.contains("--demo") }

    /// Seconds into the demo when the game starts, and when the waited-on thread finishes.
    private static let startAt = 0.0
    private static let readyAt = 7.0

    private var panel: GamePanel?
    private var content: DemoPanelView!
    private var gameView: GameView!
    private var strip: QueueStripView!
    private var queue = ConversationQueue()
    private var tempDir: URL!
    private var tickTimer: Timer?
    /// The demo's clock: `start` plus the time the demo has run (simulated when rendering frames).
    private let start = Date()
    private var elapsed = 0.0
    private var now: Date { start.addingTimeInterval(elapsed) }
    private var started = false
    private var ready = false

    private static let waitedOn = ConversationID(agent: .claude, id: "demo-auth")

    func applicationDidFinishLaunching(_ notification: Notification) {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ContextWindowDemo-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        if CommandLine.arguments.contains("--demo-still") {
            let arguments = Dictionary(zip(CommandLine.arguments, CommandLine.arguments.dropFirst()), uniquingKeysWith: { first, _ in first })
            print(GameStills.render(arguments: arguments, tempDir: tempDir) ?? "couldn't render the still")
            fflush(stdout)
            NSApp.terminate(nil)
            return
        }
        if CommandLine.arguments.contains("--demo-window") {
            let arguments = Dictionary(zip(CommandLine.arguments, CommandLine.arguments.dropFirst()), uniquingKeysWith: { first, _ in first })
            print(DemoWindows.render(arguments: arguments, tempDir: tempDir) ?? "couldn't render the window")
            fflush(stdout)
            NSApp.terminate(nil)
            return
        }
        if let path = Self.argument("--demo-social") {
            let count = FileHandle(forWritingAtPath: path).flatMap { SocialDemo(tempDir: tempDir).render(to: $0) }
            print(count.map { "frames \($0)" } ?? "couldn't render the clip")
            fflush(stdout)
            NSApp.terminate(nil)
            return
        }
        queue = Self.madeUpQueue(now: start)
        buildContent()
        if let dir = Self.argument("--demo-frames") {
            let fps = Self.argument("--fps").flatMap(Double.init) ?? 50
            let seconds = Self.argument("--seconds").flatMap(Double.init) ?? 10
            let count = renderFrames(to: URL(fileURLWithPath: dir), fps: fps, seconds: seconds)
            print("frames \(count)")
            fflush(stdout)
            NSApp.terminate(nil)
        } else {
            showLive()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        try? FileManager.default.removeItem(at: tempDir)
    }

    private static func argument(_ name: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    // MARK: Timeline

    /// Starts the autopilot and finishes the waited-on thread when their time comes.
    private func runTimeline() {
        if !started, elapsed >= Self.startAt {
            started = true
            gameView.autopilot = { game in
                guard var runner = game as? Runner else { return }
                RunnerAutopilot.drive(&runner)
                game = runner
            }
        }
        if !ready, elapsed >= Self.readyAt {
            ready = true
            queue.apply(AgentEvent(conversation: Self.waitedOn, signal: .done, at: now))
            strip.queue = queue
        }
    }

    // MARK: Frames

    /// Steps the demo `1 / fps` at a time and writes each frame as `00000.png`, `00001.png`, … in `dir`.
    private func renderFrames(to dir: URL, fps: Double, seconds: Double) -> Int {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let count = Int((seconds * fps).rounded())
        let dt = 1 / fps
        for frame in 0..<count {
            elapsed = Double(frame) * dt
            runTimeline()
            if frame > 0 { gameView.advance(by: dt) }
            guard let png = renderPNG() else { return frame }
            try? png.write(to: dir.appendingPathComponent(String(format: "%05d.png", frame)))
        }
        return count
    }

    /// The panel drawn at 2x into a PNG, with transparent corners outside its rounded shape.
    private func renderPNG() -> Data? { DemoPanelView.png(of: content, rect: content.bounds) }

    // MARK: Live

    private func showLive() {
        let panel = GamePanel(corner: .bottomRight)
        self.panel = panel
        content.frame = NSRect(origin: .zero, size: panel.frame.size)
        content.autoresizingMask = [.width, .height]
        if CommandLine.arguments.contains("--glass") {
            // `--glass` keeps the panel's real see-through background, to check how it reads over other windows.
            content.drawsBackground = false
            panel.contentView?.addSubview(content)
        } else {
            // The demo's own solid background replaces the see-through HUD material, which would blur
            // whatever is behind the panel into a screen recording.
            panel.contentView = content
        }
        panel.setHeights(gameArea: gameView.gameAreaHeight, listHeight: strip.preferredHeight)
        panel.slideIn()
        // The game steps on the display link (GameView); this runs the timeline and the list's clocks.
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            elapsed = Date().timeIntervalSince(start)
            runTimeline()
            strip.needsDisplay = true
        }
    }

    // MARK: Building

    private func buildContent() {
        gameView = GameView(frame: .zero, boards: [])
        gameView.memory = Self.madeUpMemory(in: tempDir)
        gameView.forcePlaying = true
        strip = QueueStripView(frame: .zero)
        strip.queue = queue
        strip.pinned = Self.waitedOn
        strip.isPlaying = true
        strip.clock = { [weak self] in self?.now ?? Date() }
        let listHeight = strip.preferredHeight
        let size = NSSize(width: GamePanel.width, height: gameView.gameAreaHeight + listHeight)
        content = DemoPanelView(frame: NSRect(origin: .zero, size: size))
        content.appearance = NSAppearance(named: .darkAqua)
        gameView.frame = content.bounds
        gameView.autoresizingMask = [.width, .height]
        gameView.stripHeight = listHeight
        strip.frame = NSRect(x: 0, y: 0, width: size.width, height: listHeight)
        strip.autoresizingMask = [.width]
        gameView.addSubview(strip)
        content.addSubview(gameView)
        let close = CloseButton(frame: NSRect(x: size.width - 36, y: size.height - 30, width: 22, height: 22))
        close.autoresizingMask = [.minXMargin, .minYMargin]
        content.addSubview(close)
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

/// The demo panel's background: the HUD's dark rounded shape, solid, drawn by the view itself so it also
/// shows up when the panel is rendered into a bitmap.
final class DemoPanelView: NSView {
    var drawsBackground = true

    override func draw(_ dirtyRect: NSRect) {
        guard drawsBackground else { return }
        NSColor(white: 0.14, alpha: 1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14).fill()
    }

    /// `rect` of `view` drawn at 2x into a PNG, in the panel's dark appearance.
    static func png(of view: NSView, rect: NSRect) -> Data? {
        let rect = rect.integral
        return bitmap(of: view, rect: rect, pixelsWide: Int(rect.width * 2), pixelsHigh: Int(rect.height * 2))?
            .representation(using: .png, properties: [:])
    }

    /// `rect` of `view` drawn into a bitmap of that many pixels, in the panel's dark appearance.
    static func bitmap(of view: NSView, rect: NSRect, pixelsWide: Int, pixelsHigh: Int) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixelsWide, pixelsHigh: pixelsHigh,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = rect.size
        NSAppearance(named: .darkAqua)!.performAsCurrentDrawingAppearance {
            view.cacheDisplay(in: rect, to: rep)
        }
        return rep
    }
}
