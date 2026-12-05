import Foundation

/// Sudoku as the panel plays it: the session, its store and the ready-made
/// puzzles, driven by keys, clicks and time. The app only draws it and forwards
/// events; every decision about what an event does lives here.
///
/// - Saving: every move is saved at once. Time alone is saved at most every
///   `saveInterval` seconds while it runs, and when Sudoku is left
///   (`leave(now:)`: the panel loses the keyboard or the game switches) or the
///   app quits (`save(now:)`).
/// - Puzzles: one ready puzzle per level is kept in the store. A missing one is
///   asked for through `requestPuzzle` (the app makes it off the main thread
///   and answers with `puzzleMade(_:for:)`), at most one request per level at a time.
public final class SudokuGame {
    public static let saveInterval: TimeInterval = 10

    public let store: SudokuStore
    public private(set) var session: SudokuSession
    private let requestPuzzle: (SudokuLevel) -> Void
    private var inFlight: Set<SudokuLevel> = []
    /// A level picked while its puzzle was still being made; it starts when the puzzle arrives.
    private var pending: SudokuLevel?
    private var lastSave = Date.distantPast
    private var unsavedTime = false

    public init(store: SudokuStore, requestPuzzle: @escaping (SudokuLevel) -> Void) {
        self.store = store
        self.requestPuzzle = requestPuzzle
        session = store.session
        if session.cancelAbandon() { store.session = session }   // a confirm is never restored
        fillReady()
    }

    public func isReady(_ level: SudokuLevel) -> Bool { store.ready(level) != nil }

    // MARK: Input

    /// A key that isn't a panel key (the app checks those first). Returns true if Sudoku used it.
    /// Any key counts as activity for the timer, used or not.
    @discardableResult
    public func key(keyCode: UInt16, characters: String? = nil, command: Bool, shift: Bool, now: Date) -> Bool {
        guard let input = SudokuKeys.input(keyCode: keyCode, characters: characters, command: command, shift: shift) else {
            session.noteActivity(now: now)
            return false
        }
        handle(input, now: now)
        return true
    }

    /// A panel key (Tab, [ ], ↩, Esc, Space) while Sudoku is up: counts as activity
    /// and takes down the abandon confirmation; the panel then acts on the key as usual.
    public func panelKey(now: Date) {
        session.noteActivity(now: now)
        if session.cancelAbandon() { save(now: now) }
    }

    /// A click on a board cell.
    public func click(cell: Int, now: Date) {
        handle(.click(cell: cell), now: now)
    }

    /// A click on a picker row: starts that level, like its number key.
    public func click(level: SudokuLevel, now: Date) {
        handle(.digit(level.number), now: now)
    }

    /// The panel took the keyboard with Sudoku up (or Sudoku came up while it had it).
    public func noteActivity(now: Date) {
        session.noteActivity(now: now)
    }

    @discardableResult
    public func handle(_ input: SudokuInput, now: Date) -> SudokuSession.Outcome {
        let outcome = session.handle(input, now: now)
        switch outcome {
        case .none:
            return outcome
        case .needPuzzle(let level):
            if let puzzle = store.takeReady(level) {
                pending = nil
                session.start(puzzle)
                fillReady()
            } else {
                pending = level
                fillReady()
                return outcome
            }
        case .solved(let summary):
            store.recordSolve(summary)
        case .changed, .abandoned:
            break
        }
        save(now: now)
        return outcome
    }

    // MARK: Time and saving

    /// The most one tick adds, so a gap between ticks (the panel was hidden) isn't counted.
    public static let maxTick: TimeInterval = 1

    /// One display tick while Sudoku is on screen and the panel has the keyboard.
    public func tick(_ seconds: TimeInterval, now: Date) {
        let before = session.board?.elapsed
        session.tick(min(seconds, Self.maxTick), now: now)
        if session.board?.elapsed != before { unsavedTime = true }
        if unsavedTime, now.timeIntervalSince(lastSave) >= Self.saveInterval { save(now: now) }
    }

    /// Sudoku stops being played: the panel lost the keyboard, or another game came up.
    public func leave(now: Date) {
        if session.cancelAbandon() || unsavedTime { save(now: now) }
    }

    /// Writes the session now (every move, and on quit).
    public func save(now: Date) {
        store.session = session
        lastSave = now
        unsavedTime = false
    }

    // MARK: Puzzles

    /// The answer to `requestPuzzle`; nil if generation gave up (it's asked for again).
    /// A level picked while it was `making…` starts now, if the picker is still up.
    public func puzzleMade(_ puzzle: SudokuPuzzle?, for level: SudokuLevel, now: Date) {
        inFlight.remove(level)
        guard let puzzle else { return fillReady() }
        guard pending == level, session.board == nil else { return store.setReady(puzzle) }
        pending = nil
        session.start(puzzle)
        fillReady()
        save(now: now)
    }

    /// Asks for every level that has no ready puzzle and none on the way.
    private func fillReady() {
        for level in SudokuLevel.allCases where store.ready(level) == nil && !inFlight.contains(level) {
            inFlight.insert(level)
            requestPuzzle(level)
        }
    }
}
