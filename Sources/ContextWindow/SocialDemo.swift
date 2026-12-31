import AppKit
import ContextWindowCore
import ContextWindowGames

/// `ContextWindow --demo --demo-social <file>`: the clip for social posts (`scripts/record-social-demo.sh`).
///
/// A made-up agent thread in a drawn window, with the real panel in its corner: the panel slides in, plays
/// Railway Runners, Tab goes to Little Feathers, a held Tab opens the list of games and lands on Jaywalk
/// Avenue, the thread finishes, and Enter leads back to it. A caption and the key being pressed are above it.
/// It shows no window and captures nothing: it steps on a fixed 60 fps clock and writes each frame to the
/// file (a pipe, usually) as raw 1080×1080 RGBA. The games start from their usual fixed seeds, run up to a good moment first,
/// so every run gives the same clip. It fails if a game ends while it's on screen.
final class SocialDemo {
    static let fps = 60.0
    static let side = 1080

    // MARK: Timeline (seconds)

    private static let slideIn = 1.5, play = 2.5, toFeathers = 7.1
    private static let tabDown = 11.2, listMoves = [12.2, 12.7, 13.2], tabUp = 13.8
    private static let done = 16.6, enter = 18.2, typing = 19.2, end = 22.8
    private static let listOpens = tabDown + TabHold.delay

    /// How far each game has run when the clip gets to it: the moments the site's clips start from.
    private static let runUps = [(RailwayRunners.title, 13.2), (LittleFeathers.title, 10.2), (JaywalkAvenue.title, 3.0)]

    private struct Caption { let from: Double, eyebrow: String, line: String }
    private lazy var captions = [
        Caption(from: 0, eyebrow: "CONTEXT WINDOW", line: "Your agent is working."),
        Caption(from: Self.slideIn, eyebrow: "CONTEXT WINDOW", line: "Play while you wait."),
        Caption(from: 3.6, eyebrow: "NEW GAME", line: RailwayRunners.title),
        Caption(from: Self.toFeathers, eyebrow: "NEW GAME", line: LittleFeathers.title),
        Caption(from: Self.tabDown, eyebrow: "HOLD TAB", line: "Pick from \(gameView.titles.count) games."),
        Caption(from: Self.tabUp, eyebrow: "NEW GAME", line: JaywalkAvenue.title),
        Caption(from: Self.done, eyebrow: "THREAD FINISHED", line: "Your agent is done."),
        Caption(from: Self.enter, eyebrow: "ONE KEY", line: "Back in your thread."),
        Caption(from: 20.7, eyebrow: "CONTEXT WINDOW WORKS WITH", line: "Claude, Codex, now Antigravity."),
    ]
    /// The keys shown pressed: the label, when it goes down and when it comes up.
    private static let keys: [(label: String, down: Double, up: Double)] = [
        ("space", play, play + 0.25), ("tab", toFeathers, toFeathers + 0.2), ("tab", tabDown, tabUp), ("↩", enter, enter + 0.3),
    ]

    // MARK: The panel

    private static let waitedOn = ConversationID(agent: .antigravity, id: "demo-dark-mode")
    private let start = Date()
    private var t = 0.0
    private var queue = ConversationQueue()
    private let gameView: GameView
    private let strip = QueueStripView(frame: .zero)
    private let panel = DemoPanelView(frame: .zero)
    private let close = CloseButton(frame: .zero)

    init(tempDir: URL) {
        let boards: [PanelBoard] = [
            SudokuPanelBoard(SudokuGame(store: SudokuStore(file: tempDir.appendingPathComponent("sudoku.json"))) { _ in }),
            MinesweeperPanelBoard(MinesweeperGame(store: MinesweeperStore(file: tempDir.appendingPathComponent("minesweeper.json"))) { _ in }),
            ChessPanelBoard(ChessGame(store: ChessStore(file: tempDir.appendingPathComponent("chess.json"))) { $0.first }),
            MergePanelBoard(MergeGame(store: MergeStore(file: tempDir.appendingPathComponent("merge.json")), seed: 1)),
        ]
        gameView = GameView(frame: .zero, boards: boards)
        gameView.hintText = "Space to play"
        let memory = tempDir.appendingPathComponent("games.json")
        let json = #"{"lastGame":"Railway Runners","best":{"Railway Runners":412,"Little Feathers":380,"Jaywalk Avenue":61},"recentRuns":[]}"#
        try? Data(json.utf8).write(to: memory)
        gameView.memory = GameMemory(file: memory)

        let threads: [(ConversationID, TimeInterval, String)] = [
            (Self.waitedOn, 3, "Dark mode for settings"),
            (ConversationID(agent: .claude, id: "demo-auth"), 131, "Refactor auth middleware"),
            (ConversationID(agent: .codex, id: "demo-invoices"), 344, "Write invoice migration"),
        ]
        for (id, ago, title) in threads {
            queue.apply(AgentEvent(conversation: id, signal: .working, at: start.addingTimeInterval(-ago)))
            queue.setInfo(ConversationInfo(title: title), for: id)
        }
        strip.queue = queue
        strip.pinned = Self.waitedOn
        strip.clock = { [weak self] in self.map { $0.start.addingTimeInterval($0.t) } ?? Date() }

        panel.appearance = NSAppearance(named: .darkAqua)
        panel.addSubview(gameView)
        gameView.addSubview(strip)
        panel.addSubview(close)
    }

    /// Sizes the panel to the current game and the list, as the app does.
    private func layOutPanel() {
        let list = strip.preferredHeight
        let size = NSSize(width: GamePanel.width, height: gameView.gameAreaHeight + list)
        guard panel.frame.size != size else { return }
        panel.frame = NSRect(origin: .zero, size: size)
        gameView.stripHeight = list
        gameView.frame = panel.bounds
        strip.frame = NSRect(x: 0, y: 0, width: size.width, height: list)
        close.frame = NSRect(x: size.width - 36, y: size.height - 30, width: 22, height: 22)
    }

    // MARK: Running

    /// Writes every frame to `file` and returns how many, or nil if a game couldn't be shown or ended.
    func render(to file: FileHandle) -> Int? {
        let dt = 1 / Self.fps
        gameView.forcePlaying = true
        gameView.autopilot = Autopilot.drive
        for (title, seconds) in Self.runUps {
            guard gameView.show(title) else { return nil }
            for _ in 0..<Int((seconds * Self.fps).rounded()) { gameView.advance(by: dt) }
        }
        guard gameView.show(RailwayRunners.title) else { return nil }
        gameView.forcePlaying = false

        // What happens at each moment, in order.
        var events: [(Double, () -> Void)] = [
            (Self.play, { [self] in gameView.forcePlaying = true; strip.isPlaying = true }),
            (Self.toFeathers, { [self] in _ = gameView.show(LittleFeathers.title) }),
            (Self.listOpens, { [self] in gameView.showGameList() }),
            (Self.listMoves[0], { [self] in gameView.showGameList(highlighting: SpiralDrop.title) }),
            (Self.listMoves[1], { [self] in gameView.showGameList(highlighting: ScribbleHop.title) }),
            (Self.listMoves[2], { [self] in gameView.showGameList(highlighting: JaywalkAvenue.title) }),
            (Self.tabUp, { [self] in gameView.closeGameList(); _ = gameView.show(JaywalkAvenue.title) }),
            (Self.done, { [self] in
                queue.apply(AgentEvent(conversation: Self.waitedOn, signal: .done, at: start.addingTimeInterval(Self.done)))
                strip.queue = queue
            }),
        ]
        let count = Int((Self.end * Self.fps).rounded())
        for frame in 0..<count {
            t = Double(frame) * dt
            while let next = events.first, t >= next.0 - dt / 2 { next.1(); events.removeFirst() }
            if t < Self.enter {
                gameView.advance(by: dt)
                if gameView.currentIsOver { return nil }
            }
            layOutPanel()
            let written = autoreleasepool { () -> Bool in
                guard let data = drawFrame() else { return false }
                return (try? file.write(contentsOf: data)) != nil
            }
            guard written else { return nil }
        }
        return count
    }

    // MARK: Drawing

    private static let paper = NSColor(srgbRed: 0.957, green: 0.945, blue: 0.918, alpha: 1)
    private static let paperHigh = NSColor(srgbRed: 0.984, green: 0.976, blue: 0.957, alpha: 1)
    private static let paperLow = NSColor(srgbRed: 0.925, green: 0.906, blue: 0.863, alpha: 1)
    private static let ink = NSColor(srgbRed: 0.169, green: 0.165, blue: 0.153, alpha: 1)
    private static let ink2 = NSColor(srgbRed: 0.341, green: 0.329, blue: 0.302, alpha: 1)
    private static let rule = NSColor(srgbRed: 0.851, green: 0.827, blue: 0.773, alpha: 1)
    private static let orange = NSColor(srgbRed: 0.788, green: 0.361, blue: 0.153, alpha: 1)
    private static let green = NSColor(srgbRed: 0.310, green: 0.478, blue: 0.271, alpha: 1)

    /// Where the thread's window is on the frame, in pixels from the top left. The camera moves inside it.
    private static let window = NSRect(x: 40, y: 216, width: 1000, height: 824)
    /// Pixels per point with the whole window in view, and up close on the panel (its width fills the window).
    private static let wide = 1.8, near = 1000.0 / 384
    private static let panelMargin = 12.0

    private static func ease(_ x: Double) -> Double {
        let x = min(1, max(0, x))
        return x * x * (3 - 2 * x)
    }

    private static func serif(_ size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: .medium)
        return base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }

    private func drawFrame() -> Data? {
        let side = Self.side
        guard let cg = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Top-left origin, as the layout below is written.
        cg.translateBy(x: 0, y: CGFloat(side))
        cg.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        defer { NSGraphicsContext.restoreGraphicsState() }

        Self.paper.setFill()
        NSRect(x: 0, y: 0, width: side, height: side).fill()
        drawCaption()
        drawKey(cg)

        let shape = NSBezierPath(roundedRect: Self.window, xRadius: 30, yRadius: 30)
        cg.saveGState()
        shape.addClip()
        Self.paperHigh.setFill()
        Self.window.fill()
        let zoom = Self.ease((t - Self.play) / 0.9) - Self.ease((t - Self.done) / 0.8)
        let scale = Self.wide * pow(Self.near / Self.wide, zoom)
        // The camera keeps the window's bottom right corner, where the panel is, in place.
        cg.translateBy(x: Self.window.maxX, y: Self.window.maxY)
        cg.scaleBy(x: scale, y: scale)
        drawThread()
        drawPanel(cg, scale: scale)
        cg.restoreGState()
        Self.ink.setStroke()
        shape.lineWidth = 7
        shape.stroke()

        return cg.data.map { Data(bytes: $0, count: side * side * 4) }
    }

    private func drawCaption() {
        for (n, caption) in captions.enumerated() {
            let until = n + 1 < captions.count ? captions[n + 1].from : .infinity
            guard t >= caption.from, t < until else { continue }
            let alpha = n == 0 ? 1 : Self.ease((t - caption.from) / 0.18)
            text(caption.eyebrow, x: 46, y: 46, font: Fonts.mono(23, .semibold), Self.orange.withAlphaComponent(alpha), kern: 2.5)
            text(caption.line, x: 43, y: 82 + 10 * (1 - alpha), font: Self.serif(66), Self.ink.withAlphaComponent(alpha))
        }
    }

    /// The key being pressed, at the top right: it appears just before, sinks while it's down and fades after.
    private func drawKey(_ cg: CGContext) {
        for key in Self.keys {
            let alpha = min(Self.ease((t - key.down + 0.45) / 0.2), 1 - Self.ease((t - key.up - 0.35) / 0.25))
            guard alpha > 0 else { continue }
            let font = key.label == "↩" ? NSFont.systemFont(ofSize: 58, weight: .semibold) : Fonts.mono(34, .semibold)
            let width = (key.label as NSString).size(withAttributes: [.font: font]).width
            let down = t >= key.down && t < key.up
            let cap = NSRect(x: 1036 - max(132, width + 60), y: 66 + (down ? 10 : 0), width: max(132, width + 60), height: 96)
            let base = NSRect(x: cap.minX, y: 78, width: cap.width, height: 96)
            // One layer, so the key fades as a whole.
            cg.saveGState()
            cg.setAlpha(alpha)
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
            Self.ink.setFill()
            NSBezierPath(roundedRect: base, xRadius: 20, yRadius: 20).fill()
            (down ? Self.orange : Self.paperHigh).setFill()
            let top = NSBezierPath(roundedRect: cap, xRadius: 20, yRadius: 20)
            top.fill()
            Self.ink.setStroke()
            top.lineWidth = 5
            top.stroke()
            let height = (key.label as NSString).size(withAttributes: [.font: font]).height
            text(key.label, x: cap.midX - width / 2, y: cap.midY - height / 2, font: font,
                 down ? .white : Self.ink)
            cg.endTransparencyLayer()
            cg.restoreGState()
        }
    }

    /// The made-up thread, in points, with the origin at the window's bottom right corner.
    private func drawThread() {
        let w = Self.window.width / Self.wide, h = Self.window.height / Self.wide
        let left = -w, top = -h
        let body = NSFont.systemFont(ofSize: 15), small = Fonts.mono(12, .regular)

        Self.paperLow.setFill()
        NSRect(x: left, y: top, width: w, height: 36).fill()
        Self.rule.setFill()
        NSRect(x: left, y: top + 36, width: w, height: 1).fill()
        text("Dark mode for settings", x: left + 24, y: top + 9, font: .systemFont(ofSize: 14, weight: .semibold), Self.ink)
        text("Antigravity", x: -24, y: top + 11, font: small, Self.ink2, alignRight: true)

        let prompt = "Add a dark mode switch to settings"
        let promptWidth = (prompt as NSString).size(withAttributes: [.font: body]).width
        Self.paperLow.setFill()
        NSBezierPath(roundedRect: NSRect(x: -24 - promptWidth - 28, y: top + 50, width: promptWidth + 28, height: 34), xRadius: 12, yRadius: 12).fill()
        text(prompt, x: -24 - promptWidth - 14, y: top + 58, font: body, Self.ink)

        if t < Self.done {
            // What the agent is doing, one line after another; the last one's dot pulses.
            let steps = [(-1.0, "Reading", "Read", "SettingsView.swift"), (0.7, "Editing", "Edited", "Theme.swift"), (5.0, "Running", "Ran", "tests")].filter { t >= $0.0 }
            for (n, step) in steps.enumerated() {
                let running = n == steps.count - 1
                let pulse = running ? 0.45 + 0.55 * (0.5 + 0.5 * cos(t * 5)) : 1
                let y = top + 98 + Double(n) * 24
                text(running ? "●" : "✓", x: left + 24, y: y, font: Fonts.mono(13, .bold),
                     (running ? Self.orange : Self.green).withAlphaComponent(pulse))
                text((running ? step.1 : step.2) + " " + step.3 + (running ? "…" : ""), x: left + 44, y: y, font: Fonts.mono(13, .regular), Self.ink2)
            }
        } else {
            let alpha = Self.ease((t - Self.done) / 0.25)
            text("✓", x: left + 24, y: top + 98, font: Fonts.mono(15, .bold), Self.green.withAlphaComponent(alpha))
            text("Dark mode is in.", x: left + 44, y: top + 97, font: .systemFont(ofSize: 15, weight: .semibold), Self.ink.withAlphaComponent(alpha))
            text("Settings has a Light, Dark and System switch,", x: left + 44, y: top + 120, font: body, Self.ink.withAlphaComponent(alpha))
            text("and all 48 tests pass.", x: left + 44, y: top + 141, font: body, Self.ink.withAlphaComponent(alpha))
        }

        // The message box: it has the keyboard until the game takes it, and again after Enter.
        let focused = t < Self.play || t >= Self.enter
        let box = NSRect(x: left + 20, y: -66, width: w - 40, height: 46)
        let outline = NSBezierPath(roundedRect: box, xRadius: 13, yRadius: 13)
        NSColor.white.setFill()
        outline.fill()
        (focused ? Self.orange : Self.rule).setStroke()
        outline.lineWidth = focused ? 2 : 1
        outline.stroke()
        let reply = "Perfect. Now do the onboarding screens"
        let typed = t < Self.typing ? "" : String(reply.prefix(Int((t - Self.typing) * 24)))
        if typed.isEmpty { text("Reply…", x: box.minX + 16, y: box.minY + 14, font: body, Self.ink2.withAlphaComponent(0.6)) }
        text(typed, x: box.minX + 16, y: box.minY + 14, font: body, Self.ink)
        let isTyping = !typed.isEmpty && typed.count < reply.count
        if focused, isTyping || t.truncatingRemainder(dividingBy: 1) < 0.55 {
            let x = box.minX + 16 + (typed as NSString).size(withAttributes: [.font: body]).width
            Self.orange.setFill()
            NSRect(x: x, y: box.minY + 13, width: 2, height: 20).fill()
        }
    }

    /// The real panel, drawn at the camera's scale so its text stays sharp.
    private func drawPanel(_ cg: CGContext, scale: Double) {
        let inside = min((t - Self.slideIn) / 0.3, 1), out = max(0, (t - Self.enter - 0.1) / 0.22)
        guard inside > 0, out < 1 else { return }
        let away = pow(1 - inside, 3) + out * out          // eases in as it arrives, and out as it leaves
        let size = panel.frame.size
        let frame = NSRect(x: -size.width - Self.panelMargin + away * (GamePanel.width + 32), y: -size.height - Self.panelMargin,
                           width: size.width, height: size.height)
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: -6 * scale), blur: 22 * scale, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        NSColor(white: 0.14, alpha: 1).setFill()
        NSBezierPath(roundedRect: frame.insetBy(dx: 1, dy: 1), xRadius: 14, yRadius: 14).fill()
        cg.restoreGState()

        let wide = Int((size.width * scale).rounded()), high = Int((size.height * scale).rounded())
        guard let rep = DemoPanelView.bitmap(of: panel, rect: panel.bounds, pixelsWide: wide, pixelsHigh: high), let image = rep.cgImage else { return }
        cg.saveGState()
        cg.interpolationQuality = .high
        cg.translateBy(x: frame.minX, y: frame.maxY)
        cg.scaleBy(x: 1, y: -1)
        cg.draw(image, in: CGRect(origin: .zero, size: size))
        cg.restoreGState()
    }

    private func text(_ string: String, x: Double, y: Double, font: NSFont, _ color: NSColor, kern: Double = 0, alignRight: Bool = false) {
        let line = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .kern: kern])
        line.draw(at: NSPoint(x: alignRight ? x - line.size().width : x, y: y))
    }
}
