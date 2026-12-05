import Foundation

/// Minesweeper as the panel plays it: the session, its store and the
/// ready-made boards, driven by keys, clicks and time. The app only draws it
/// and forwards events.
///
/// - Saving: every move is saved at once; time alone at most every
///   `saveInterval` seconds while it runs, and on `leave(now:)` and `save(now:)`.
/// - Boards: one ready board per level is kept in the store. A missing one is
///   asked for through `requestBoard` (the app makes it off the main thread and
///   answers with `boardMade(_:for:now:)`), at most one request per level at a time.
public final class MinesweeperGame {
    public static let saveInterval: TimeInterval = 10
    /// The most one tick adds, so a gap between ticks (the panel was hidden) isn't counted.
    public static let maxTick: TimeInterval = 1

    public let store: MinesweeperStore
    public private(set) var session: MinesweeperSession
    private let requestBoard: (MinesweeperLevel) -> Void
    private var inFlight: Set<MinesweeperLevel> = []
    /// A level picked while its board was still being made; it starts when the board arrives.
    private var pending: MinesweeperLevel?
    private var lastSave = Date.distantPast
    private var unsavedTime = false

    public init(store: MinesweeperStore, requestBoard: @escaping (MinesweeperLevel) -> Void) {
        self.store = store
        self.requestBoard = requestBoard
        session = store.session
        if session.cancelAbandon() { store.session = session }   // a confirm is never restored
        fillReady()
    }

    public func isReady(_ level: MinesweeperLevel) -> Bool { store.ready(level) != nil }

    // MARK: Input

    /// A key that isn't a panel key. Returns true if Minesweeper used it.
    /// Any key counts as activity for the timer, used or not.
    @discardableResult
    public func key(keyCode: UInt16, characters: String? = nil, command: Bool, shift: Bool, now: Date) -> Bool {
        guard let input = MinesweeperKeys.input(keyCode: keyCode, command: command, shift: shift) else {
            session.noteActivity(now: now)
            return false
        }
        handle(input, now: now)
        return true
    }

    /// A panel key while Minesweeper is up: counts as activity and takes down the abandon confirmation.
    public func panelKey(now: Date) {
        session.noteActivity(now: now)
        if session.cancelAbandon() { save(now: now) }
    }

    /// A click on a board cell: opens it (or chords). `flag`: a right-click or ⌃-click, which toggles its flag.
    public func click(cell: Int, flag: Bool, now: Date) {
        handle(flag ? .flagCell(cell) : .click(cell: cell), now: now)
    }

    /// A click on a picker row: starts that level, like its number key.
    public func click(level: MinesweeperLevel, now: Date) {
        handle(.digit(level.number), now: now)
    }

    /// A click anywhere on the board after a mine: back to the picker, like any key.
    public func dismissLoss(now: Date) {
        guard session.screen == .lost else { return }
        handle(.abandon, now: now)
    }

    public func noteActivity(now: Date) {
        session.noteActivity(now: now)
    }

    @discardableResult
    public func handle(_ input: MinesweeperInput, now: Date) -> MinesweeperSession.Outcome {
        let outcome = session.handle(input, now: now)
        switch outcome {
        case .none:
            return outcome
        case .needBoard(let level):
            if let puzzle = store.takeReady(level) {
                pending = nil
                session.start(puzzle)
                fillReady()
            } else {
                pending = level
                fillReady()
                save(now: now)
                return outcome
            }
        case .won(let win):
            store.recordWin(win)
        case .lost(let level):
            store.recordLoss(level)
        case .changed, .abandoned:
            break
        }
        save(now: now)
        return outcome
    }

    // MARK: Time and saving

    public func tick(_ seconds: TimeInterval, now: Date) {
        let before = session.board?.elapsed
        session.tick(min(seconds, Self.maxTick), now: now)
        if session.board?.elapsed != before { unsavedTime = true }
        if unsavedTime, now.timeIntervalSince(lastSave) >= Self.saveInterval { save(now: now) }
    }

    /// Minesweeper stops being played: the panel lost the keyboard, or another game came up.
    public func leave(now: Date) {
        if session.cancelAbandon() || unsavedTime { save(now: now) }
    }

    public func save(now: Date) {
        store.session = session
        lastSave = now
        unsavedTime = false
    }

    // MARK: Boards

    /// The answer to `requestBoard`; nil if generation gave up (it's asked for again).
    /// A level picked while it was `making…` starts now, if the picker is still up.
    public func boardMade(_ puzzle: MinesweeperPuzzle?, for level: MinesweeperLevel, now: Date) {
        inFlight.remove(level)
        guard let puzzle else { return fillReady() }
        guard pending == level, session.board == nil else { return store.setReady(puzzle) }
        pending = nil
        session.start(puzzle)
        fillReady()
        save(now: now)
    }

    private func fillReady() {
        for level in MinesweeperLevel.allCases where store.ready(level) == nil && !inFlight.contains(level) {
            inFlight.insert(level)
            requestBoard(level)
        }
    }
}
