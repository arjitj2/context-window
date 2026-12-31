import AppKit
import ContextWindowCore
import ContextWindowGames

/// Draws and drives the current game. Games only advance while the panel is key (the user is playing).
/// Each game keeps its run while you're on another one: the run pauses, and the first Space back continues it.
final class GameView: NSView {
    /// Height reserved at the bottom of the panel for the queue strip.
    /// Game mode shows the game above the list; glance mode is the list alone (no game, no game keys).
    var mode: PanelMode = .game {
        didSet {
            if mode != .game {
                tabHold.cancel()
                gameList = nil
            }
            needsDisplay = true
        }
    }

    /// Height of the status list below the game area (it varies with the number of rows).
    var stripHeight: CGFloat = 61 { didSet { needsDisplay = true } }

    var hintText = "⌃⌥Space to play" { didSet { needsDisplay = true } }
    var onReturn: (() -> Void)?
    var onEscape: (() -> Void)?
    /// ↑/↓: move the status list selection (-1 up, +1 down).
    var onMoveSelection: ((Int) -> Void)?

    /// Called when the current game changes (the panel's height depends on it).
    var onGameChanged: (() -> Void)?
    /// A click on the board or a picker row: take the keyboard into the panel, as Space does.
    var onTakeFocus: (() -> Void)?

    /// Demo mode (`--demo`): the arcade game plays without the panel having the keyboard,
    /// and `autopilot` presses Space for it before each step.
    var forcePlaying = false
    var autopilot: ((inout any MiniGame) -> Void)?
    private var isPlaying: Bool { forcePlaying || window?.isKeyWindow == true }

    /// The arcade games, by category in the list of games; the board games come after them in the rotation.
    private static let quickGames: [any MiniGame] = [Runner(seed: 1), Stacker(), Cave(seed: 1), Orbit(seed: 1), Meter(seed: 1), Flip(seed: 1)]
    private static let pocketClassics: [any MiniGame] = [Flap(seed: 1), RailwayRunners(seed: 1), LittleFeathers(seed: 1), SpiralDrop(seed: 1),
                                                         ScribbleHop(seed: 1), JaywalkAvenue(seed: 1)]
    private var games: [any MiniGame] = quickGames + pocketClassics
    /// The list of games' columns: each category's name and how many games it has, in rotation order.
    private var categories: [(name: String, count: Int)] {
        [("Quick games", Self.quickGames.count), ("Pocket classics", Self.pocketClassics.count), ("Puzzles", boards.count)]
            .filter { $0.count > 0 }
    }
    /// The board games, in rotation order after the arcade games. They take the keyboard and mouse, have no run
    /// to pause (each keeps its board as you left it), and make the panel taller. Set by the app at init.
    private let boards: [PanelBoard]
    private var rotation: GameRotation
    private var current: Int { rotation.current }
    /// The board game that's up, if the current game is one.
    private var board: PanelBoard? { current >= games.count ? boards[current - games.count] : nil }
    /// Last game, best scores and run history (games.json). Set by the app; restores the last game played.
    var memory: GameMemory? {
        didSet {
            if let last = memory?.lastGame, let index = titles.firstIndex(of: last) {
                rotation = GameRotation(count: titles.count, current: index)
                onGameChanged?()
            }
            needsDisplay = true
        }
    }
    var titles: [String] { games.map { type(of: $0).title } + boards.map { type(of: $0.game).title } }
    /// Tells a tap of Tab (next game) from a hold (the list of games).
    private var tabHold = TabHold()
    /// The list of games, while it's open. The current game stands still under it.
    private var gameList: GameMenu?
    private var lastTimestamp: CFTimeInterval?
    private var link: CADisplayLink?
    private var keyObservers: [NSObjectProtocol] = []

    /// Header + game + the game's keys line, for the current game (the status list goes under it).
    var gameAreaHeight: CGFloat {
        board.map { Self.headerHeight + $0.areaHeight + Self.keysLineHeight } 
            ?? Self.headerHeight + type(of: games[current]).viewHeight * Self.arcadeScale + Self.keysLineHeight
    }

    init(frame: NSRect, boards: [PanelBoard]) {
        self.boards = boards
        rotation = GameRotation(count: games.count + boards.count)
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        keyObservers.forEach(NotificationCenter.default.removeObserver)
        keyObservers = []
        guard let window else { return }
        let link = displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        // A board game's timer runs only while the panel has the keyboard: taking it counts as activity,
        // and losing it (hiding, handing back) saves the time and takes down an abandon confirm.
        keyObservers = [
            NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
                guard let self, self.mode == .game else { return }
                self.board?.game.noteActivity(now: Date())
            },
            NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                guard let self else { return }
                self.tabHold.cancel()
                self.gameList = nil
                for board in self.boards { board.game.leave(now: Date()) }
                self.releaseArrows()
                self.needsDisplay = true
            },
        ]
    }

    @objc private func tick(_ link: CADisplayLink) {
        defer { lastTimestamp = link.timestamp }
        guard let last = lastTimestamp else { return }
        advance(by: link.timestamp - last)
    }

    /// Moves the current game on by `dt` seconds (the display link calls this each frame; demo frames, on a fixed clock).
    func advance(by dt: Double) {
        if tabHold.shouldOpen(at: ProcessInfo.processInfo.systemUptime) { openMenu() }
        if gameList != nil {
            needsDisplay = true
            return
        }
        if let board {
            if window?.isKeyWindow == true, mode == .game { board.game.tick(dt, now: Date()) }
        } else if isPlaying, mode == .game, !rotation.isPaused(current) {
            let wasOver = games[current].isOver
            autopilot?(&games[current])
            games[current].step(dt: dt)
            if !wasOver, games[current].isOver {
                memory?.record(score: games[current].score, game: type(of: games[current]).title)
            }
        }
        needsDisplay = true
    }

    // MARK: Keys

    override func keyDown(with event: NSEvent) {
        if gameList != nil {
            menuKey(event)
            needsDisplay = true
            return
        }
        let action = PanelKeys.action(keyCode: event.keyCode, characters: event.characters,
                                      shift: event.modifierFlags.contains(.shift), mode: mode)
        if let game = board?.game, mode == .game {
            // Panel keys stay panel keys on a board game; everything else goes to the board.
            if action != nil {
                game.panelKey(now: Date())
            } else {
                let flags = event.modifierFlags
                if !game.key(keyCode: event.keyCode, characters: event.characters, command: flags.contains(.command),
                             shift: flags.contains(.shift), now: Date()) {
                    super.keyDown(with: event)
                }
                needsDisplay = true
                return
            }
        }
        switch action {
        case .play:                                          // key repeat ignored: hold = floatier jump, not auto-hops
            if !event.isARepeat { press() }
        case .nextGame, .previousGame:
            // A tap switches when Tab is let go; a hold opens the list of games (see keyUp and advance).
            if !event.isARepeat { tabHold.press(at: event.timestamp, backward: action == .previousGame) }
        case .pickUp: onMoveSelection?(-1)
        case .pickDown: onMoveSelection?(1)
        case .go: onReturn?()
        case .back: onEscape?()
        case nil:
            // The arrows in an arcade game that uses them (Railway Runners, Spiral Drop, Scribble Hop, Jaywalk Avenue). A paused run
            // waits for Space. Key repeats are ignored: a game that acts while an arrow is held hears when it's let go
            // (keyUp).
            if current < games.count, games[current].usesArrows, let arrow = MiniGameKeys.arrow(keyCode: event.keyCode) {
                if !event.isARepeat, !rotation.isPaused(current) { games[current].arrow(arrow) }
            } else {
                super.keyDown(with: event)
            }
        }
        needsDisplay = true
    }

    /// A board's ⌘ keys (Sudoku's ⌘Z, ⇧⌘Z, ⌘N; Minesweeper's ⌘N) can arrive here instead of keyDown
    /// in a non-activating panel: route them to the board too.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let shift = event.modifierFlags.contains(.shift)
        guard mode == .game, window?.isKeyWindow == true, let game = board?.game,
              event.modifierFlags.contains(.command), game.usesCommandKey(keyCode: event.keyCode, shift: shift)
        else { return super.performKeyEquivalent(with: event) }
        game.key(keyCode: event.keyCode, characters: nil, command: true, shift: shift, now: Date())
        needsDisplay = true
        return true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A board game: while the panel has the keyboard, a click on a cell or picker row does what the board
    /// says (Sudoku moves its cursor, Minesweeper opens or flags). Before that, a click on the board only takes
    /// the keyboard. Anywhere else, the mouse drags the panel.
    override func mouseDown(with event: NSEvent) {
        if let menu = gameList {
            // A click on a game plays it, one elsewhere on the card does nothing, and one outside it closes the list.
            let point = convert(event.locationInWindow, from: nil)
            let layout = menuLayout(menu)
            if let index = layout.cells.firstIndex(where: { $0.contains(point) }) {
                chooseFromMenu(index)
            } else if !layout.card.contains(point) {
                self.gameList = nil
            }
            needsDisplay = true
            return
        }
        let button: BoardClick = event.modifierFlags.contains(.control) ? .controlLeft : .left
        guard boardClick(event, button: button) else { return dragPanel(event) }
    }

    /// A right-click on a board game (Minesweeper flags with it).
    override func rightMouseDown(with event: NSEvent) {
        guard boardClick(event, button: .right) else { return super.rightMouseDown(with: event) }
    }

    /// Runs what a click does on the current board game; false if it isn't one or the click hits nothing.
    private func boardClick(_ event: NSEvent, button: BoardClick) -> Bool {
        guard mode == .game, let board else { return false }
        let point = convert(event.locationInWindow, from: nil)
        let action = board.clickAction(at: point, in: gameRect, button: button)
        // Whether the panel had the keyboard before this click: by now AppKit may have made it key for the click.
        let hadKeyboard = (window as? GamePanel)?.hadKeyboardAtMouseDown ?? (window?.isKeyWindow == true)
        switch BoardClickPolicy.outcome(panelHasKeyboard: hadKeyboard,
                                        inGameArea: gameRect.contains(point), hitsTarget: action != nil) {
        case .drag:
            return false
        case .takeKeyboard:
            onTakeFocus?()
        case .act:
            action?(Date())
        }
        needsDisplay = true
        return true
    }

    private func dragPanel(_ event: NSEvent) {
        (window as? GamePanel)?.drag(with: event)
    }

    /// Demo stills: brings up the game with this title (as Tab would), without touching the rest of the rotation.
    func show(_ title: String) -> Bool {
        guard let index = titles.firstIndex(of: title) else { return false }
        rotation = GameRotation(count: titles.count, current: index)
        onGameChanged?()
        needsDisplay = true
        return true
    }

    /// Demo stills: whether the current arcade game's run has ended.
    var currentIsOver: Bool { board == nil && games[current].isOver }

    /// Demo stills: where the current game is drawn. For an arcade game, its rounded box.
    var gameDrawingRect: NSRect {
        let area = gameRect
        guard board == nil else { return area }
        let height = type(of: games[current]).viewHeight
        let scale = min(area.width / GameWorld.width, area.height / height)
        return NSRect(x: area.midX - GameWorld.width * scale / 2, y: area.minY,
                      width: GameWorld.width * scale, height: height * scale)
    }

    /// Lets go of Space in the current arcade game, as keyUp does.
    func releaseCurrentGame() {
        if current < games.count, !rotation.isPaused(current) { games[current].release() }
    }

    /// Acts in the current game, as if Space were pressed inside the panel.
    func pressCurrentGame() {
        press()
        needsDisplay = true
    }

    /// Space: continues a paused run (and does nothing else), otherwise acts in the game.
    /// On a board game, Space only takes the keyboard (it does nothing on the board).
    private func press() {
        if let board {
            rotation.resume()
            board.game.panelKey(now: Date())
            return
        }
        if rotation.resume() { return }
        games[current].press()
    }

    override func keyUp(with event: NSEvent) {
        if event.keyCode == 48 {
            switch tabHold.release(at: event.timestamp) {
            case .switchGame(let delta): switchGame(by: delta)
            case .openMenu: openMenu()
            case .chooseFromMenu:
                // Like ⌘Tab: letting go plays the highlighted game. Esc while holding already closed the list.
                if let list = gameList { chooseFromMenu(list.highlighted) }
            case .none: break
            }
            needsDisplay = true
            return
        }
        if event.keyCode == 49, current < games.count, !rotation.isPaused(current) { games[current].release() }
        if current < games.count, games[current].usesArrows, let arrow = MiniGameKeys.arrow(keyCode: event.keyCode) {
            games[current].arrowReleased(arrow)
        }
    }

    /// Lets go of every arrow in the current arcade game, before leaving it, so nothing stays held.
    private func releaseArrows() {
        guard current < games.count, games[current].usesArrows else { return }
        for arrow in ArrowKey.allCases { games[current].arrowReleased(arrow) }
    }

    func switchGame(by delta: Int) {
        board?.game.leave(now: Date())
        releaseArrows()
        if delta >= 0 { rotation.next() } else { rotation.previous() }
        cameToGame()
    }

    /// Goes straight to the game at `index` in the rotation (from the list of games).
    func switchGame(to index: Int) {
        guard index != current else { return }
        board?.game.leave(now: Date())
        releaseArrows()
        rotation.select(index)
        cameToGame()
    }

    /// After switching: a board or a fresh or finished run is ready at once; a run in progress waits for Space.
    private func cameToGame() {
        if let board {
            // A board game has no run to pause: it's saved as it is, and is back the moment it's shown.
            rotation.resume()
            if window?.isKeyWindow == true { board.game.noteActivity(now: Date()) }
        } else if !games[current].isStarted || games[current].isOver {
            // Only a run in progress has anything to continue; a fresh or finished game takes Space as usual.
            rotation.resume()
        }
        memory?.lastGame = titles[current]
        onGameChanged?()
    }

    // MARK: The list of games

    /// Demo stills (`--game-list`): the list of games open over the current game.
    func showGameList(highlighting title: String? = nil) {
        var list = GameMenu(columns: categories.map(\.count), current: current)
        if let title, let index = titles.firstIndex(of: title) { list.highlight(index) }
        gameList = list
        needsDisplay = true
    }

    /// The social clip: closes the list of games, staying on the current game.
    func closeGameList() {
        gameList = nil
        needsDisplay = true
    }

    private func openMenu() {
        guard mode == .game else { return }
        gameList = GameMenu(columns: categories.map(\.count), current: current)
        needsDisplay = true
    }

    private func menuKey(_ event: NSEvent) {
        guard var menu = gameList else { return }
        switch GameMenu.action(keyCode: event.keyCode, shift: event.modifierFlags.contains(.shift), isRepeat: event.isARepeat) {
        case .move(let move):
            menu.move(move)
            self.gameList = menu
        case .choose:
            chooseFromMenu(menu.highlighted)
        case .close:
            self.gameList = nil
        case nil:
            break
        }
    }

    private func chooseFromMenu(_ index: Int) {
        gameList = nil
        switchGame(to: index)
    }

    /// How the list of games is set: name size, row height and the spacing around the dot and pill.
    struct MenuStyle {
        let fontSize: CGFloat, rowHeight: CGFloat, pad: CGFloat
        let dot: CGFloat, dotGap: CGFloat, pillPad: CGFloat, pillHeight: CGFloat
        /// Room between the pill and the column's edges.
        let sideGap: CGFloat
        /// The band across the top of the card with the categories' names.
        let headingHeight: CGFloat, headingSize: CGFloat
        /// Where a name starts in its cell: after the column's edge, the pill's padding, the dot and the gap after it.
        var textInset: CGFloat { sideGap + pillPad + dot + dotGap }
    }

    /// The list's looks, roomiest first; it uses the first one that fits the game area both ways.
    private static let menuStyles = [
        MenuStyle(fontSize: 12, rowHeight: 22, pad: 6, dot: 5, dotGap: 5, pillPad: 8, pillHeight: 19, sideGap: 5, headingHeight: 24, headingSize: 9.5),
        MenuStyle(fontSize: 11, rowHeight: 20, pad: 5, dot: 5, dotGap: 4, pillPad: 7, pillHeight: 17, sideGap: 3, headingHeight: 22, headingSize: 9),
        MenuStyle(fontSize: 11, rowHeight: 16, pad: 4, dot: 5, dotGap: 4, pillPad: 6, pillHeight: 15, sideGap: 4, headingHeight: 20, headingSize: 8.5),
        MenuStyle(fontSize: 10, rowHeight: 16, pad: 4, dot: 4, dotGap: 3, pillPad: 5, pillHeight: 15, sideGap: 4, headingHeight: 20, headingSize: 8.5),
    ]

    private func headingText(_ name: String, _ style: MenuStyle) -> NSAttributedString {
        var attributes = textAttributes(size: style.headingSize, weight: .semibold, color: .secondaryLabelColor)
        attributes[.kern] = 0.6
        return NSAttributedString(string: name.uppercased(), attributes: attributes)
    }

    /// Where the list of games is drawn: a card over the game area, a heading per category in a band across its
    /// top, and one rect per game, in rotation order.
    private func menuLayout(_ menu: GameMenu) -> (card: NSRect, headings: [NSRect], cells: [NSRect], style: MenuStyle) {
        let area = gameRect
        // Each column is as wide as its heading or its longest name in bold (the highlighted look), after the
        // dot's room.
        func columnWidths(_ style: MenuStyle) -> [CGFloat] {
            let bold = textAttributes(size: style.fontSize, weight: .bold, color: .labelColor)
            var widths = categories.map { ceil(headingText($0.name, style).size().width) }
            for i in 0..<menu.count where i < titles.count {
                let column = menu.position(of: i).column
                widths[column] = max(widths[column], ceil((titles[i] as NSString).size(withAttributes: bold).width))
            }
            return widths.map { style.textInset + $0 + style.pillPad + style.sideGap }
        }
        func size(_ style: MenuStyle, _ widths: [CGFloat]) -> NSSize {
            NSSize(width: widths.reduce(0, +),
                   height: style.headingHeight + CGFloat(menu.rows) * style.rowHeight + 2 * style.pad)
        }
        var style = Self.menuStyles[Self.menuStyles.count - 1]
        var widths = columnWidths(style)
        for candidate in Self.menuStyles {
            let w = columnWidths(candidate), s = size(candidate, w)
            if s.width <= area.width, s.height <= area.height { style = candidate; widths = w; break }
        }
        var lefts: [CGFloat] = [0]
        for w in widths.dropLast() { lefts.append(lefts[lefts.count - 1] + w) }
        let cardSize = size(style, widths)
        let card = NSRect(x: (area.midX - cardSize.width / 2).rounded(), y: (area.midY - cardSize.height / 2).rounded(),
                          width: cardSize.width, height: cardSize.height)
        let headings = widths.indices.map { column in
            NSRect(x: card.minX + lefts[column], y: card.maxY - style.headingHeight,
                   width: widths[column], height: style.headingHeight)
        }
        let cells = (0..<menu.count).map { i in
            let (column, row) = menu.position(of: i)
            return NSRect(x: headings[column].minX,
                          y: headings[column].minY - style.pad - CGFloat(row + 1) * style.rowHeight,
                          width: widths[column], height: style.rowHeight)
        }
        return (card, headings, cells, style)
    }

    private func drawMenu(_ menu: GameMenu) {
        let layout = menuLayout(menu)
        NSColor(white: 0.09, alpha: 1).setFill()
        let card = NSBezierPath(roundedRect: layout.card, xRadius: 8, yRadius: 8)
        card.fill()
        drawMenuHeadings(layout.headings, in: layout.card, clippedTo: card, style: layout.style)
        NSColor.white.withAlphaComponent(0.12).setStroke()
        card.lineWidth = 1
        card.stroke()
        for (i, cell) in layout.cells.enumerated() where i < titles.count {
            let selected = i == menu.highlighted
            let style = layout.style
            let attributes = textAttributes(size: style.fontSize, weight: selected ? .bold : .regular,
                                            color: selected ? .labelColor : .secondaryLabelColor)
            let title = titles[i] as NSString
            let size = title.size(withAttributes: attributes)
            let textX = cell.minX + style.textInset
            // Names line up in each column, leaving room before them for the dot of the game you're on.
            let dotX = textX - style.dotGap - style.dot
            if selected {
                // The pill hugs what's in it, the dot (on the game you're on) and the name, with the same
                // padding on both sides, centered on the row.
                let left = (i == menu.current ? dotX : textX) - style.pillPad
                let right = textX + ceil(size.width) + style.pillPad
                let pill = NSRect(x: left, y: cell.midY - style.pillHeight / 2, width: right - left,
                                  height: style.pillHeight)
                NSColor.white.withAlphaComponent(0.14).setFill()
                NSBezierPath(roundedRect: pill, xRadius: style.pillHeight / 2, yRadius: style.pillHeight / 2).fill()
            }
            if i == menu.current {
                NSColor.controlAccentColor.setFill()
                NSBezierPath(ovalIn: NSRect(x: dotX, y: cell.midY - style.dot / 2, width: style.dot,
                                            height: style.dot)).fill()
            }
            // Centered on the row by the letters' own height (cap height), not the font's line box.
            let font = attributes[.font] as? NSFont ?? .systemFont(ofSize: style.fontSize)
            let baseline = cell.midY - font.capHeight / 2
            title.draw(at: NSPoint(x: textX, y: baseline + font.descender), withAttributes: attributes)
        }
    }

    /// The categories' names, in a lighter band across the top of the card with a line under it, and a line
    /// between columns, so they read as headings and not as more games.
    private func drawMenuHeadings(_ headings: [NSRect], in card: NSRect, clippedTo path: NSBezierPath, style: MenuStyle) {
        guard let first = headings.first else { return }
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        NSColor.white.withAlphaComponent(0.09).setFill()
        NSRect(x: card.minX, y: first.minY, width: card.width, height: first.height).fill()
        NSColor.white.withAlphaComponent(0.12).setFill()
        NSRect(x: card.minX, y: first.minY, width: card.width, height: 1).fill()
        for heading in headings.dropFirst() {
            NSRect(x: heading.minX.rounded(), y: card.minY, width: 1, height: card.height).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        for (heading, category) in zip(headings, categories) {
            let text = headingText(category.name, style)
            let size = text.size()
            text.draw(at: NSPoint(x: heading.minX + style.textInset, y: heading.midY - size.height / 2))
        }
    }

    /// The keys line while the list of games is open.
    private static let menuKeyHints = [KeyHint("↑↓←→", "pick"), KeyHint("let go of tab", "play"), KeyHint("esc", "close")]

    // MARK: Drawing

    /// Where the header's right-hand status ends, leaving room for the × button in the corner.
    static let headerRightInset: CGFloat = 46

    /// Height of the header line above the game.
    static let headerHeight: CGFloat = 34
    /// Height of the game's keys line between the game and the status list.
    static let keysLineHeight: CGFloat = 22
    /// How big the arcade games are drawn: points per unit of `GameWorld`.
    static let arcadeScale: CGFloat = 0.9

    var gameRect: NSRect {
        NSRect(x: 12, y: stripHeight + Self.keysLineHeight, width: bounds.width - 24,
               height: bounds.height - stripHeight - Self.keysLineHeight - Self.headerHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard mode == .game else { return }
        if let board {
            drawBoard(board)
        } else {
            drawArcade()
        }
        if let menu = gameList { drawMenu(menu) }
    }

    private func drawArcade() {
        let game = games[current]
        let isKey = isPlaying
        let area = gameRect
        let height = type(of: game).viewHeight
        let scale = min(area.width / GameWorld.width, area.height / height)
        let origin = NSPoint(x: area.midX - GameWorld.width * scale / 2, y: area.minY)

        let box = NSBezierPath(roundedRect: NSRect(x: origin.x, y: origin.y, width: GameWorld.width * scale, height: height * scale),
                               xRadius: 6, yRadius: 6)
        NSColor.black.withAlphaComponent(0.12).setFill()
        box.fill()

        // Obstacles spawn off to the right of the play area; clip so they only appear once inside it.
        NSGraphicsContext.saveGraphicsState()
        box.addClip()
        for shape in game.shapes() {
            color(for: shape.kind).setFill()
            let r = NSRect(x: origin.x + shape.x * scale, y: origin.y + shape.y * scale, width: shape.w * scale, height: shape.h * scale)
            // Light is drawn in slices that touch: square, so they join up.
            let radius: CGFloat = shape.kind == .glow ? 0 : 2
            NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        let title = type(of: game).title
        let best = memory?.best(title) ?? 0
        text(title, at: NSPoint(x: 14, y: bounds.height - 24), size: 12, weight: .semibold)
        text("\(game.score)  ·  best \(max(best, game.score))", at: NSPoint(x: bounds.width - Self.headerRightInset, y: bounds.height - 24),
             size: 12, weight: .regular, alignRight: true)

        drawKeysLine(gameList == nil ? game.keyHints : Self.menuKeyHints, centeredAt: area.midX, y: stripHeight + 5)
        NSColor.separatorColor.setFill()
        NSRect(x: 14, y: stripHeight, width: bounds.width - 28, height: 1).fill()

        let center = NSPoint(x: area.midX, y: area.midY)
        if !isKey {
            text(hintText, at: center, size: 13, weight: .semibold, centered: true)
        } else if rotation.isPaused(current) {
            text("Paused · Space to continue", at: center, size: 13, weight: .semibold, centered: true)
        } else if game.isOver {
            text("Game over · Space to retry", at: center, size: 13, weight: .semibold, centered: true)
        } else if !game.isStarted {
            text("Space to start", at: center, size: 13, weight: .semibold, centered: true)
        }
    }

    private func drawBoard(_ board: PanelBoard) {
        let area = gameRect
        board.drawHeader(left: NSPoint(x: 14, y: bounds.height - 24), rightX: bounds.width - Self.headerRightInset)
        let isKey = isPlaying
        if isKey {
            board.draw(in: area, isKey: true)
        } else {
            // Before the panel has the keyboard: the board stays readable but dimmed, under the same
            // "Space to play" prompt the arcade games show, so it's clear keys won't reach it yet.
            let context = NSGraphicsContext.current?.cgContext
            context?.setAlpha(0.4)
            context?.beginTransparencyLayer(auxiliaryInfo: nil)
            board.draw(in: area, isKey: false)
            context?.endTransparencyLayer()
            context?.setAlpha(1)
            drawPrompt(hintText, centeredAt: NSPoint(x: area.midX, y: area.midY))
        }
        if gameList == nil {
            drawKeysLine(board.game.keyHints, gap: board.game.keyGap, centeredAt: area.midX, y: stripHeight + 5)
        } else {
            drawKeysLine(Self.menuKeyHints, centeredAt: area.midX, y: stripHeight + 5)
        }
        NSColor.separatorColor.setFill()
        NSRect(x: 14, y: stripHeight, width: bounds.width - 28, height: 1).fill()
    }

    /// A short line on a dark rounded backing, readable over a busy board.
    private func drawPrompt(_ string: String, centeredAt center: NSPoint) {
        let attributes = textAttributes(size: 13, weight: .semibold)
        let size = (string as NSString).size(withAttributes: attributes)
        let pill = NSRect(x: center.x - size.width / 2 - 14, y: center.y - size.height / 2 - 8,
                          width: size.width + 28, height: size.height + 16)
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: pill, xRadius: 8, yRadius: 8).fill()
        text(string, at: center, size: 13, weight: .semibold, centered: true)
    }

    /// The current game's keys, e.g. "space drop": key bright and bold, words dimmer (same style as the panel keys line).
    /// `gap` is the spaces between hints.
    private func drawKeysLine(_ hints: [KeyHint], gap: Int = 3, centeredAt x: CGFloat, y: CGFloat) {
        let line = NSMutableAttributedString()
        let spaces = String(repeating: " ", count: gap)
        for hint in hints {
            if line.length > 0 { line.append(NSAttributedString(string: spaces, attributes: textAttributes(size: 11, weight: .regular))) }
            line.append(NSAttributedString(string: hint.key, attributes: textAttributes(size: 11, weight: .bold)))
            line.append(NSAttributedString(string: " " + hint.words,
                                           attributes: textAttributes(size: 11, weight: .regular, color: .secondaryLabelColor)))
        }
        line.draw(at: NSPoint(x: x - line.size().width / 2, y: y))
    }

    private func color(for kind: GameShape.Kind) -> NSColor {
        switch kind {
        case .player: .labelColor
        case .hazard: .systemOrange
        case .ground: .tertiaryLabelColor
        case .block: .systemTeal
        case .accent: .controlAccentColor
        case .blockFace: NSColor.systemTeal.blended(withFraction: 0.5, of: .black) ?? .systemTeal
        case .path: .systemGreen
        case .pathFace: NSColor.systemGreen.blended(withFraction: 0.55, of: .black) ?? .systemGreen
        case .pickup: .systemYellow
        case .glow: NSColor.systemYellow.withAlphaComponent(0.13)
        case .wood: NSColor(srgbRed: 0.72, green: 0.50, blue: 0.32, alpha: 1)
        case .metal: NSColor(srgbRed: 0.80, green: 0.83, blue: 0.88, alpha: 1)
        case .water: NSColor(srgbRed: 0.16, green: 0.27, blue: 0.40, alpha: 1)
        case .night: NSColor(srgbRed: 0.17, green: 0.15, blue: 0.36, alpha: 1)
        case .nightHill: NSColor(srgbRed: 0.09, green: 0.08, blue: 0.20, alpha: 1)
        case .nightEdge: NSColor(srgbRed: 0.58, green: 0.52, blue: 0.96, alpha: 1)
        case .fire: NSColor(srgbRed: 0.98, green: 0.27, blue: 0.16, alpha: 1)
        }
    }

    private func textAttributes(size: CGFloat, weight: NSFont.Weight, color: NSColor = .labelColor) -> [NSAttributedString.Key: Any] {
        [.font: Fonts.mono(size, weight), .foregroundColor: color]
    }

    private func text(_ string: String, at point: NSPoint, size: CGFloat, weight: NSFont.Weight,
                      centered: Bool = false, alignRight: Bool = false) {
        let attributes = textAttributes(size: size, weight: weight)
        let measured = (string as NSString).size(withAttributes: attributes)
        var p = point
        if centered { p = NSPoint(x: point.x - measured.width / 2, y: point.y - measured.height / 2) }
        if alignRight { p.x -= measured.width }
        (string as NSString).draw(at: p, withAttributes: attributes)
    }
}
