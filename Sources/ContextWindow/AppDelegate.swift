import AppKit
import ContextWindowCore
import ContextWindowGames
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let paths = Paths.live
    private lazy var config = Config.load(from: paths.configFile)
    private var panel: GamePanel!
    private var gameView: GameView!
    private var sudoku: SudokuGame?
    private var minesweeper: MinesweeperGame?
    private var merge: MergeGame?
    private var chess: ChessGame?
    private var strip: QueueStripView!
    private var hotKey: HotKey?
    /// Bare Space, registered only while SpaceArming says so (game showing, user not typing).
    /// Pressing it grabs the game and plays.
    private var armedKeys: [HotKey] = []
    private var statusMenu: StatusMenu!
    private let updater = Updater()
    private var connectWindow: ConnectWindow?
    private var shortcutWindow: ShortcutWindow?
    private var welcomeWindow: WelcomeWindow?
    private let focus = FocusHandoff()
    private var monitor: AgentMonitor!
    private var claudeUI: AccessibilityTreeReader? { monitor?.claudeUI }
    private var probes: [Agent: AXProbe] = [:]
    private lazy var policy = PopupPolicy(popupDelay: config.popupDelaySeconds)
    /// Pause from the menu bar menu; kept across launches, so a pause until tomorrow outlasts a restart.
    private var pause = Pause(storedValue: UserDefaults.standard.object(forKey: AppDelegate.pauseKey) as? Double) {
        didSet { UserDefaults.standard.set(pause.storedValue, forKey: Self.pauseKey) }
    }
    private var paused: Bool { pause.isActive(at: Date()) }
    private var tickTimer: Timer?
    private var spaceTimer: Timer?
    private var shownAt = Date.distantPast
    private var typingClock = TypingClock()
    private var panelReason: PanelReason?
    private var spaceHeldForDraft = false
    private var draftCheckedAt: Date?
    private var lastDraft = false
    private var lastHoldSummary = ""
    /// The busy thread the user was last on: pinned first in the list, and Enter's pick once it's done.
    private var waitingOn: ConversationID?
    private var selection = ListSelection()
    private var glance = GlancePolicy()
    private var displayedMode: PanelMode = .game

    private static let connectDismissedKey = "connectPromptDismissed"
    private static let cloudPromptShownKey = "cloudPromptShown"
    private static let welcomeShownKey = "welcomeShown"
    private static let pauseKey = "pausedUntil"

    func applicationDidFinishLaunching(_ notification: Notification) {
        DebugLog.start()
        buildPanel()
        monitor = AgentMonitor(paths: paths)
        monitor.onChange = { [weak self] in self?.refresh() }
        monitor.start()

        statusMenu = StatusMenu(actions: .init(
            pause: { [weak self] length in self?.startPause(length) },
            resume: { [weak self] in self?.endPause("resumed") },
            showGame: { [weak self] in self?.showAndFocus() },
            reason: { [weak self] in self?.panelReason?.text },
            corner: { [weak self] in self?.config.corner ?? .bottomRight },
            setCorner: { [weak self] corner in self?.setCorner(corner) },
            glance: { [weak self] in self?.config.glance ?? .always },
            setGlance: { [weak self] setting in self?.setGlance(setting) },
            shortcutLabel: { [weak self] in self.map { Shortcut(config: $0.config).label } ?? Shortcut.standard.label },
            editShortcut: { [weak self] in self?.showShortcut() },
            openAtLogin: { Self.openAtLoginState },
            toggleOpenAtLogin: { Self.toggleOpenAtLogin() },
            isConnected: { [weak self] setup in self?.isConnected(setup) ?? false },
            connect: { [weak self] setup in self?.showConnect(setup) },
            disconnect: { [weak self] setup in self?.disconnect(setup) },
            cloudEnabled: { [weak self] in self?.claudeUI?.isTrusted ?? false },
            enableCloud: { [weak self] in self?.enableCloud() },
            editConfig: { [weak self] in self?.editConfig() },
            showDebugLog: { [weak self] in self?.showDebugLog() },
            reportProblem: { [weak self] in self?.reportProblem() },
            starOnGitHub: { NSWorkspace.shared.open(ProjectLinks.repository) },
            canCheckForUpdates: { [weak self] in self?.updater.canCheckForUpdates ?? false },
            checkForUpdates: { [weak self] in self?.updater.checkForUpdates() },
            automaticallyChecksForUpdates: { [weak self] in self?.updater.automaticallyChecksForUpdates ?? false },
            toggleAutomaticUpdateChecks: { [weak self] in
                guard let self else { return }
                updater.automaticallyChecksForUpdates.toggle()
            },
            probeClaude: { [weak self] in self?.probe(.claude) },
            probeCodex: { [weak self] in self?.probe(.codex) }
        ))
        refreshHookBinary()
        registerHotKey()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        // Space arming is re-checked often so a keystroke disarms it before a following space can be eaten.
        spaceTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in self?.updateSpaceKey() }
        refresh()

        let defaults = UserDefaults.standard
        if Welcome.shouldShow(welcomeShown: defaults.bool(forKey: Self.welcomeShownKey),
                              connectDeclined: defaults.bool(forKey: Self.connectDismissedKey), connected: isConnected(.claudeCode)) {
            showWelcome()
        } else if !(claudeUI?.isTrusted ?? true), !UserDefaults.standard.bool(forKey: Self.cloudPromptShownKey) {
            UserDefaults.standard.set(true, forKey: Self.cloudPromptShownKey)
            enableCloud()
        }
    }

    // MARK: Panel

    private func buildPanel() {
        panel = GamePanel(corner: config.corner)
        // Board games in rotation order, after the arcade games. Each makes its boards off the main thread.
        let sudoku = SudokuGame(store: SudokuStore(file: paths.sudokuFile)) { [weak self] level in self?.makePuzzle(level) }
        let minesweeper = MinesweeperGame(store: MinesweeperStore(file: paths.minesweeperFile)) { [weak self] level in
            self?.makeMinefield(level)
        }
        let chess = ChessGame(store: ChessStore(file: paths.chessFile))
        let merge = MergeGame(store: MergeStore(file: paths.mergeFile))
        self.sudoku = sudoku
        self.merge = merge
        self.minesweeper = minesweeper
        self.chess = chess
        loadChessPuzzles()
        gameView = GameView(frame: NSRect(origin: .zero, size: panel.frame.size),
                            boards: [SudokuPanelBoard(sudoku), MinesweeperPanelBoard(minesweeper), ChessPanelBoard(chess),
                                     MergePanelBoard(merge)])
        gameView.autoresizingMask = [.width, .height]
        // The panel may already be key here (AppKit makes it key for the click that asked), so take focus anyway:
        // that records the app to hand back to and makes the game view first responder.
        gameView.onTakeFocus = { [weak self] in
            guard let self else { return }
            self.focus.takeFocus(panel: self.panel, responder: self.gameView)
        }
        gameView.memory = GameMemory(file: paths.gamesFile)
        gameView.onReturn = { [weak self] in self?.returnPressed() }
        gameView.onEscape = { [weak self] in self?.dismiss() }
        gameView.onMoveSelection = { [weak self] delta in self?.moveSelection(delta) }
        strip = QueueStripView(frame: NSRect(x: 0, y: 0, width: GamePanel.width, height: gameView.stripHeight))
        strip.autoresizingMask = [.width]
        strip.onClickRow = { [weak self] id in
            guard let self, let conversation = self.monitor.queue.conversations[id] else { return }
            self.open(conversation)
        }
        gameView.addSubview(strip)
        panel.contentView?.addSubview(gameView)
        // × in the top-right corner: hides the panel like Esc, without needing the keyboard
        // (before you've pressed Space, Esc goes to the app behind and can stop its agent).
        let close = CloseButton(frame: NSRect(x: GamePanel.width - 36, y: panel.frame.height - 30, width: 22, height: 22))
        close.autoresizingMask = [.minXMargin, .minYMargin]
        close.target = self
        close.action = #selector(closeClicked)
        panel.contentView?.addSubview(close)
        // Only now: restoring the last game (memory, above) mustn't size a panel whose list doesn't exist yet.
        gameView.onGameChanged = { [weak self] in self?.fitListHeight() }
        fitListHeight()
    }

    /// Makes a Sudoku puzzle off the main thread (medium takes a second or two) and hands it back on main.
    private func makePuzzle(_ level: SudokuLevel) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let puzzle = SudokuGenerator.make(level: level, seed: UInt64.random(in: 0...UInt64.max))
            DispatchQueue.main.async {
                guard let self else { return }
                self.sudoku?.puzzleMade(puzzle, for: level, now: Date())
                self.gameView.needsDisplay = true
                DebugLog.write(puzzle == nil ? "sudoku: no \(level.rawValue) puzzle this time, retrying" : "sudoku: \(level.rawValue) puzzle ready")
            }
        }
    }

    /// Makes a no-guess Minesweeper board off the main thread and hands it back on main.
    private func makeMinefield(_ level: MinesweeperLevel) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let board = MinesweeperGenerator.make(level: level, seed: UInt64.random(in: 0...UInt64.max))
            DispatchQueue.main.async {
                guard let self else { return }
                self.minesweeper?.boardMade(board, for: level, now: Date())
                self.gameView.needsDisplay = true
                DebugLog.write(board == nil ? "minesweeper: no \(level.rawValue) board this time, retrying" : "minesweeper: \(level.rawValue) board ready")
            }
        }
    }

    /// Reads the chess puzzles shipped in the app's Resources off the main thread and hands them to
    /// the game on main. Until then the chess picker reads "loading…".
    private func loadChessPuzzles() {
        guard let url = Bundle.main.url(forResource: "chess-puzzles", withExtension: "txt") else {
            DebugLog.write("chess: no chess-puzzles.txt in the app's Resources")
            return
        }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let start = Date()
            let set = try? ChessPuzzleSet(contentsOf: url)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            DispatchQueue.main.async {
                guard let self, let set else {
                    DebugLog.write("chess: couldn't read chess-puzzles.txt")
                    return
                }
                self.chess?.puzzlesLoaded(set)
                self.gameView.needsDisplay = true
                DebugLog.write("chess: \(set.puzzles.count) puzzles loaded in \(ms) ms")
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        sudoku?.save(now: Date())
        minesweeper?.save(now: Date())
        chess?.save(now: Date())
        merge?.save(now: Date())
    }

    private func startPause(_ length: Pause.Length) {
        pause = .starting(length, at: Date())
        DebugLog.write("paused (\(length))")
        refresh()
    }

    private func endPause(_ why: String) {
        pause.resume()
        DebugLog.write("pause over (\(why))")
        refresh()
    }

    private func tick() {
        if pause.hasEnded(at: Date()) { endPause("time's up") }
        let queue = monitor.queue
        let reported = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let frontmost = FrontApp.resolve(reported: reported, own: Bundle.main.bundleIdentifier, topWindowOwner: Self.topWindowOwner)
        // Game inside the agent apps; glance (the list alone) everywhere else. While the keyboard is in the
        // panel the agent app stays frontmost (the panel never activates), so playing keeps game mode.
        let mode = PanelMode.for(frontmostBundleID: frontmost)
        setMode(mode, frontmost: frontmost, reported: reported)
        fitListHeight()
        let hidden = !panel.isVisible
        let needsClaudeFocus = queue.conversations.keys.contains { $0.agent == .claude }
        let claudeFocus = needsClaudeFocus ? monitor.focusedClaudeSession() : nil
        let codexFocus = monitor.focusedCodexThread
        let antigravityFocus = frontmost == DeepLinker.bundleID(for: .antigravity) ? monitor.focusedAntigravity() : nil

        // Switched to another thread in the agent's app: they're working, get out of the way.
        if mode == .game, !hidden, !focus.isPlaying,
           StayCheck.switchedAway(in: queue, frontmostBundleID: frontmost, focusedClaudeSession: claudeFocus,
                                  focusedCodexThread: codexFocus, focusedAntigravity: antigravityFocus) {
            policy.hide()
            panel.slideOut()
            DebugLog.write("hidden: switched to another thread [front=\(frontmost ?? "?") claude=\(claudeFocus ?? "-") codex=\(codexFocus?.prefix(30) ?? "-") antigravity=\(antigravityFocus?.prefix(36) ?? "-")]")
            return
        }

        // Ready conversations the user is already reading in Claude Desktop, Codex or Antigravity leave the queue.
        for id in StayCheck.seen(in: queue, frontmostBundleID: frontmost, focusedClaudeSession: claudeFocus,
                                 focusedCodexThread: codexFocus, focusedAntigravity: antigravityFocus, panelVisible: !hidden) {
            monitor.markOpened(id)
        }

        // The game is offered only on the busy thread itself.
        let onThread: (ConversationID) -> Bool = { id in
            StayCheck.isStaying(id, frontmostBundleID: frontmost, focusedClaudeSession: claudeFocus, focusedCodexThread: codexFocus,
                                focusedAntigravity: antigravityFocus)
        }
        if let here = monitor.queue.conversations.values.first(where: { $0.state == .working && onThread($0.id) }) {
            if waitingOn != here.id {
                waitingOn = here.id
                strip.pinned = here.id
            }
        } else if let pinned = waitingOn, monitor.queue.conversations[pinned] == nil {
            waitingOn = nil
            strip.pinned = nil
        }
        let idle = secondsSinceTyping()
        let gameVisible = policy.update(now: Date(), queue: monitor.queue, isPlaying: focus.isPlaying, paused: paused,
                                        secondsSinceLastKey: idle, eligible: onThread, onThread: onThread)
        let glanceVisible = glance.update(now: Date(), queue: monitor.queue, inAgentApp: mode == .game, app: frontmost,
                                          secondsSinceLastKey: paused ? 0 : idle, setting: config.glance)
        let visible = mode == .game ? gameVisible : glanceVisible
        panelReason = reason(mode: mode, visible: visible, idle: idle, onThread: onThread)
        if hidden, mode == .game { logHoldReasons(frontmost: frontmost, claudeFocus: claudeFocus, staying: onThread, idle: idle) }
        if visible, hidden {
            fitListHeight()
            panel.slideIn()
            shownAt = Date()
            DebugLog.write(mode == .game ? "shown" : "shown (glance)")
        }
        if !visible, !hidden {
            selection.reset()
            strip.selected = nil
            if focus.isPlaying { focus.giveBack() }
            panel.slideOut()
            DebugLog.write(mode == .game ? "hidden (nothing working, linger over)" : "hidden (glance)")
        }
        if strip.isPlaying != focus.isPlaying { strip.isPlaying = focus.isPlaying }
        if panel.isVisible { strip.needsDisplay = true }  // keeps the timers ticking
    }

    /// The menu's "why" line. A thread you're not on counts only as "elsewhere", whatever else holds it.
    private func reason(mode: PanelMode, visible: Bool, idle: TimeInterval, onThread: (ConversationID) -> Bool) -> PanelReason? {
        guard !paused else { return nil }  // the menu says "Paused" already
        let queue = monitor.queue
        switch mode {
        case .game:
            let now = Date()
            let holds = queue.conversations.values.filter { $0.state == .working }.map { c -> HoldReason? in
                onThread(c.id) ? policy.holdReason(for: c, now: now, paused: false, staying: true, secondsSinceLastKey: idle)
                               : .onOtherThread
            }
            return .game(visible: visible, playing: focus.isPlaying, holds: holds)
        case .glance:
            return .glance(visible: visible, setting: config.glance, dismissed: glance.isDismissed,
                           hasThreads: !queue.conversations.isEmpty,
                           hasReady: queue.conversations.values.contains { $0.state != .working },
                           typing: idle < PopupPolicy.typingIdle)
        }
    }

    /// Switches the panel between the game (inside the agent apps) and the glance list (elsewhere).
    private func setMode(_ mode: PanelMode, frontmost: String?, reported: String?) {
        guard displayedMode != mode else { return }
        displayedMode = mode
        gameView.mode = mode
        strip.mode = mode
        let stoodIn = frontmost == reported ? "" : " (macOS reported \(reported ?? "nothing"))"
        DebugLog.write("mode: \(mode) [front=\(frontmost ?? "?")\(stoodIn)]")
    }

    /// The bundle id of the app owning the topmost ordinary on-screen window, not counting Context Window.
    /// Reads only window owners, layers and sizes, which need no Screen Recording permission.
    private static func topWindowOwner() -> String? {
        let own = ProcessInfo.processInfo.processIdentifier
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for window in windows {
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                  let pid = window[kCGWindowOwnerPID as String] as? pid_t, pid != own,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
                  (bounds["Width"] ?? 0) >= 100, (bounds["Height"] ?? 0) >= 100 else { continue }
            return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        }
        return nil
    }

    /// One line whenever the set of "why it's not showing" reasons changes.
    private func logHoldReasons(frontmost: String?, claudeFocus: String?, staying: (ConversationID) -> Bool, idle: TimeInterval) {
        let now = Date()
        let parts = monitor.queue.conversations.values.filter { $0.state == .working }.sorted { $0.since < $1.since }.map { c -> String in
            let reason = policy.holdReason(for: c, now: now, paused: paused, staying: staying(c.id), secondsSinceLastKey: idle)?.rawValue ?? "ready"
            return "\(c.id.agent.rawValue):\(c.displayTitle.prefix(24)) \(reason)"
        }
        let summary = parts.isEmpty ? "" : parts.joined(separator: " | ") + "  [front=\(frontmost ?? "?") focused=\(claudeFocus ?? "-")]"
        guard summary != lastHoldSummary else { return }
        lastHoldSummary = summary
        if !summary.isEmpty { DebugLog.write("hidden: " + summary) }
    }

    /// Sizes the status list (and the panel) to its rows, so a short list leaves no empty space.
    private func fitListHeight() {
        let height = strip.preferredHeight
        if height != gameView.stripHeight {
            gameView.stripHeight = height
            strip.frame = NSRect(x: 0, y: 0, width: GamePanel.width, height: height)
        }
        panel.setHeights(gameArea: displayedMode == .game ? gameView.gameAreaHeight : 0, listHeight: height)
    }

    /// Seconds since you last typed. A key pressed with ⌘ or ⌃ held (a screenshot, copy and paste) is a
    /// shortcut, not typing.
    private func secondsSinceTyping() -> TimeInterval {
        let raw = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        let flags = CGEventSource.flagsState(.combinedSessionState)
        return typingClock.sample(now: Date(), secondsSinceLastKey: raw,
                                  shortcutHeld: flags.contains(.maskCommand) || flags.contains(.maskControl))
    }

    private func updateSpaceKey() {
        let idle = secondsSinceTyping()
        // Typing while the game is up: get out of the way until the keyboard has been quiet a while.
        if panel.isVisible, SpaceArming.typedWhileShown(secondsSinceLastKey: idle, secondsSinceShown: Date().timeIntervalSince(shownAt),
                                                        playing: focus.isPlaying) {
            if displayedMode == .game {
                // Typing in the thread isn't "not now": hide, and come back after 4 s of quiet if it's still busy.
                DebugLog.write("hidden: typing in the agent app")
                policy.hide()
            } else {
                // The same as the game: away while you type, back after 4 s of quiet.
                DebugLog.write("glance hidden: typing in another app")
                glance.hideWhileTyping()
            }
            panel.slideOut()
        }
        // Bare Space only in game mode: in other apps Space scrolls the page.
        let sinceShown = Date().timeIntervalSince(shownAt)
        var arm = displayedMode == .game && SpaceArming.shouldArm(enabled: config.spaceToPlay, panelVisible: panel.isVisible, playing: focus.isPlaying,
                                                                  secondsSinceLastKey: idle, secondsSinceShown: sinceShown)
        // A half-written message means you paused mid-sentence: the next Space is yours, not the game's.
        let draft = arm && composingDraft()
        if draft { arm = false }
        if draft != spaceHeldForDraft {
            spaceHeldForDraft = draft
            if draft { DebugLog.write("space: held, the message box has a draft") }
        }
        if arm, armedKeys.isEmpty {
            DebugLog.write(String(format: "space: armed (idle %.1fs, shown %.1fs)", idle, sinceShown))
            armedKeys = [
                HotKey(keyCode: 49, modifiers: []) { [weak self] in self?.grabGame { $0.pressCurrentGame() } },   // Space: play
            ]
        } else if !arm, !armedKeys.isEmpty {
            armedKeys = []
        }
    }

    /// Whether the frontmost agent app's focused text box has words in it. Read at most every 0.25 s, and only
    /// while Space would otherwise arm. Unreadable (no permission, no focused box) counts as no draft.
    private func composingDraft() -> Bool {
        if let checked = draftCheckedAt, Date().timeIntervalSince(checked) < 0.25 { return lastDraft }
        draftCheckedAt = Date()
        lastDraft = false
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return false }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let element = focused as! AXUIElement
        var role: CFTypeRef?
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value)
        lastDraft = SpaceArming.isDraft(role: role as? String, value: value as? String)
        return lastDraft
    }

    /// A bare armed key was pressed: take the keyboard into the game and do that key's action.
    private func grabGame(_ action: (GameView) -> Void) {
        // Give the keys back right away (deferred: don't free a HotKey inside its own Carbon callback).
        DispatchQueue.main.async { [weak self] in self?.armedKeys = [] }
        DebugLog.write("space: took the keyboard into the game")
        focus.takeFocus(panel: panel, responder: gameView)
        action(gameView)
    }

    /// Enter always means "back to the agent": the next ready conversation, else the one still working.
    private func returnPressed() {
        guard let chosen = selection.selected(in: monitor.queue, pinned: waitingOn),
              let target = monitor.queue.conversations[chosen] else { return dismiss() }
        selection.reset()
        strip.selected = nil
        open(target)
    }

    private func refresh() {
        let queue = monitor.queue
        strip.queue = queue
        fitListHeight()
        statusMenu.update(queue: queue, pause: pause)
    }

    // MARK: Keys

    private func moveSelection(_ delta: Int) {
        selection.move(by: delta, in: monitor.queue, pinned: waitingOn)
        strip.selected = selection.selected(in: monitor.queue, pinned: waitingOn)
    }

    private func hotKeyPressed() {
        if displayedMode == .glance {
            // ⌃⌥Space in another app: focus the list ([ ] pick, ↩ go), or hand the keyboard back.
            if focus.isPlaying {
                focus.giveBack()
            } else {
                glance.showNow()
                fitListHeight()
                if !panel.isVisible { shownAt = Date() }
                panel.slideIn()
                focus.takeFocus(panel: panel, responder: gameView)
            }
            return
        }
        if focus.isPlaying {
            dismiss()
        } else {
            showAndFocus()
        }
    }

    private func showAndFocus() {
        if !policy.isVisible { policy.showManually(now: Date()) }
        if !panel.isVisible { shownAt = Date() }
        panel.slideIn()
        focus.takeFocus(panel: panel, responder: gameView)
    }

    @objc private func closeClicked() { dismiss() }

    /// Esc, the × button, Enter with nothing ready, or typing elsewhere: hand the keyboard back and hide the game for
    /// the turns running now. It returns on the next prompt, or any time with the hotkey.
    private func dismiss() {
        selection.reset()
        strip.selected = nil
        if focus.isPlaying { focus.giveBack() }
        if displayedMode == .glance {
            glance.dismiss(queue: monitor.queue)  // until something new is ready
        } else {
            policy.dismiss(queue: monitor.queue)
        }
        panel.slideOut()
    }

    private func open(_ conversation: Conversation) {
        let opened = DeepLinker.url(for: conversation.id).map { NSWorkspace.shared.open($0) } ?? false
        if !opened, !monitor.pressSidebarRow(for: conversation.id),
           let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: DeepLinker.bundleID(for: conversation.id.agent)) {
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        }
        if conversation.state != .working { monitor.markOpened(conversation.id) }
        policy.dismiss(queue: monitor.queue)  // you're going to work in that conversation
        panel.slideOut()
    }

    // MARK: Connect & config

    private func isConnected(_ setup: HookSetup) -> Bool {
        setup.isConnected(paths: paths)
    }

    private func showConnect(_ setup: HookSetup, over parent: NSWindow? = nil, then: (() -> Void)? = nil) {
        let window = ConnectWindow(paths: paths, setup: setup) { [weak self] connected in
            if !connected, setup == .claudeCode { UserDefaults.standard.set(true, forKey: Self.connectDismissedKey) }
            DebugLog.write("connect \(setup.rawValue): \(connected ? "connected" : "cancelled")")
            self?.connectWindow = nil
            self?.refresh()
            then?()
        }
        connectWindow = window
        window.present(over: parent)
    }

    /// The first-launch Welcome window. Shown once; it also stands in for the one-time cloud threads prompt.
    private func showWelcome() {
        UserDefaults.standard.set(true, forKey: Self.welcomeShownKey)
        UserDefaults.standard.set(true, forKey: Self.cloudPromptShownKey)
        let window = WelcomeWindow(actions: .init(
            facts: { [weak self] in self?.setupFacts ?? SetupFacts(claudeFound: false, connected: false, codexFound: false, cloudOn: false) },
            connect: { [weak self] setup, parent, done in self?.showConnect(setup, over: parent, then: done) },
            turnOnCloud: { [weak self] in self?.enableCloud() },
            openAtLoginIsOn: { SMAppService.mainApp.status == .enabled },
            setOpenAtLogin: { Self.toggleOpenAtLogin() },
            finished: { [weak self] in self?.welcomeWindow = nil }
        ))
        welcomeWindow = window
        window.present()
        DebugLog.write("welcome: shown")
    }

    private var setupFacts: SetupFacts {
        let files = FileManager.default
        return SetupFacts(
            claudeFound: files.fileExists(atPath: paths.claudeDir.path) || files.fileExists(atPath: paths.claudeAppSupport.path),
            connected: isConnected(.claudeCode),
            codexFound: files.fileExists(atPath: paths.codexDir.path),
            cloudOn: claudeUI?.isTrusted ?? false,
            antigravityFound: files.fileExists(atPath: paths.antigravityDir.path),
            antigravityConnected: isConnected(.antigravity))
    }

    private func disconnect(_ setup: HookSetup) {
        do {
            try ConnectWindow.disconnect(setup, paths: paths)
        } catch {
            NSAlert(error: error).runModal()
        }
        refresh()
    }

    /// The cw-hook that ships inside this app, next to its executable.
    private var bundledHookBinary: URL? {
        Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("cw-hook")
    }

    /// An update replaces the app but not the hook copied to Application Support: re-copy it when it differs.
    private func refreshHookBinary() {
        guard let bundled = bundledHookBinary else { return }
        do {
            let connected = HookSetup.allCases.contains { isConnected($0) }
            if try HookRefresh.refreshIfStale(connected: connected, bundled: bundled, installed: paths.hookBinary) {
                DebugLog.write("hook: refreshed bin/cw-hook from the app")
            }
        } catch {
            DebugLog.write("hook: couldn't refresh bin/cw-hook: \(error.localizedDescription)")
        }
    }

    private static var openAtLoginState: NSControl.StateValue {
        switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .mixed
        default: .off
        }
    }

    /// Registers or unregisters the login item. When macOS wants approval first, opens Login Items.
    private static func toggleOpenAtLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
            DebugLog.write("settings: open at login [\(service.status.rawValue)]")
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }

    /// Writes `corner` to config.json (keeping its other keys) and uses it the next time the panel appears.
    // MARK: Shortcut

    /// (Re)registers the global shortcut from the config and updates the hints that name it.
    @discardableResult
    private func registerHotKey() -> Bool {
        hotKey = nil  // let the old key go before taking the new one
        let shortcut = Shortcut(config: config)
        hotKey = HotKey(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers) { [weak self] in self?.hotKeyPressed() }
        gameView.hintText = config.spaceToPlay ? "Space to play" : shortcut.label + " to play"
        strip.shortcutLabel = shortcut.label
        if hotKey?.isRegistered != true { DebugLog.write("shortcut \(shortcut.label) not registered") }
        return hotKey?.isRegistered == true
    }

    private func showShortcut() {
        if shortcutWindow == nil {
            shortcutWindow = ShortcutWindow(actions: .init(
                current: { [weak self] in self.map { Shortcut(config: $0.config) } ?? .standard },
                save: { [weak self] shortcut in self?.setShortcut(shortcut) ?? false },
                recording: { [weak self] on in
                    guard let self else { return }
                    if on { hotKey = nil } else if hotKey == nil { registerHotKey() }
                },
                finished: { [weak self] in self?.shortcutWindow = nil }
            ))
        }
        shortcutWindow?.present()
    }

    /// Registers the new shortcut and saves it; if macOS refuses it, the old one stays.
    private func setShortcut(_ shortcut: Shortcut) -> Bool {
        let old = Shortcut(config: config)
        config.hotKeyCode = shortcut.keyCode
        config.hotKeyModifiers = shortcut.modifiers
        guard registerHotKey() else {
            config.hotKeyCode = old.keyCode
            config.hotKeyModifiers = old.modifiers
            registerHotKey()
            return false
        }
        do {
            var data = try Config.setting(.hotKeyCode, to: shortcut.keyCode, in: try? Data(contentsOf: paths.configFile))
            data = try Config.setting(.hotKeyModifiers, to: shortcut.modifiers, in: data)
            try FileManager.default.createDirectory(at: paths.supportDir, withIntermediateDirectories: true)
            try data.write(to: paths.configFile, options: .atomic)
            DebugLog.write("settings: shortcut \(shortcut.label)")
        } catch {
            NSAlert(error: error).runModal()
        }
        return true
    }

    private func setGlance(_ setting: GlanceSetting) {
        do {
            let data = try Config.setting(.glance, to: setting.rawValue, in: try? Data(contentsOf: paths.configFile))
            try FileManager.default.createDirectory(at: paths.supportDir, withIntermediateDirectories: true)
            try data.write(to: paths.configFile, options: .atomic)
            config.glance = setting
            DebugLog.write("settings: glance \(setting.rawValue)")
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func setCorner(_ corner: Corner) {
        do {
            let data = try Config.setting(.corner, to: corner.rawValue, in: try? Data(contentsOf: paths.configFile))
            try FileManager.default.createDirectory(at: paths.supportDir, withIntermediateDirectories: true)
            try data.write(to: paths.configFile, options: .atomic)
            config.corner = corner
            panel.corner = corner
            DebugLog.write("settings: corner \(corner.rawValue)")
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func showDebugLog() {
        if FileManager.default.fileExists(atPath: paths.debugLog.path) {
            NSWorkspace.shared.activateFileViewerSelecting([paths.debugLog])
        } else {
            NSWorkspace.shared.open(paths.supportDir)
        }
    }

    /// Opens a prefilled GitHub issue with the app and macOS versions. Nothing from the Mac is attached.
    private func reportProblem() {
        let info = Bundle.main.infoDictionary
        let os = ProcessInfo.processInfo.operatingSystemVersion
        NSWorkspace.shared.open(ProblemReport.url(
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "dev",
            build: info?["CFBundleVersion"] as? String ?? "?",
            macOS: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"))
    }

    /// Cloud threads run their hooks on Anthropic's servers, so Context Window reads Claude's sidebar instead.
    private func enableCloud() {
        let alert = NSAlert()
        alert.messageText = "Turn on cloud threads"
        alert.informativeText = "Claude cloud threads and Codex cloud tasks run on remote servers, so they leave no hooks or logs on your Mac. "
            + "To see when they're working, need you, or are done, Context Window reads the Claude and Codex sidebars through macOS Accessibility. "
            + "It only reads; it clicks a thread only when you press ↩ to go back to it.\n\n"
            + "Continue, then switch on Context Window in System Settings → Privacy & Security → Accessibility."
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Not now")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            claudeUI?.requestPermission()
            DebugLog.write("cloud: asked for Accessibility")
        }
    }

    private func probe(_ agent: Agent) {
        let probe = probes[agent] ?? AXProbe(agent: agent) { [weak self] in
            agent == .claude ? self?.monitor.focusedClaudeSession() : nil
        }
        probes[agent] = probe
        let message = probe.start()
        let alert = NSAlert()
        alert.messageText = agent == .claude ? "Probe Claude" : "Probe Codex"
        alert.informativeText = message
        NSApp.activate()
        alert.runModal()
    }

    private func editConfig() {
        let url = paths.configFile
        if !FileManager.default.fileExists(atPath: url.path) {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? encoder.encode(Config()).write(to: url)
        }
        NSWorkspace.shared.open(url)
    }

}
