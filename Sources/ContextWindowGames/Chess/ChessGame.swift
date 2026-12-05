import Foundation

/// Chess as the panel plays it: the session, its store and the puzzle set,
/// driven by keys, clicks and time. The app only draws it and forwards events;
/// every decision about what an event does lives here. Every change is saved
/// at once.
///
/// - Puzzles are drawn at random within the level, skipping ones already
///   played, until the level's pool runs out; then its played list starts over.
/// - The puzzle set loads off the main thread (`puzzlesLoaded(_:)`). A level
///   picked before it's loaded starts as soon as it is.
/// - The opponent's reply to a right move plays `replyDelay` seconds later, on
///   a tick, so the player sees their move land first. Acting on the board
///   sooner plays it at once. A reply still pending when chess is left or the
///   app quits is saved as pending and plays on the next tick.
public final class ChessGame {
    public static let replyDelay: TimeInterval = 0.3

    public let store: ChessStore
    public private(set) var puzzles: ChessPuzzleSet?
    public private(set) var session: ChessSession
    private let choose: ([ChessPuzzle]) -> ChessPuzzle?
    /// A level picked while the set was still loading.
    private var pending: ChessLevel?
    /// When the opponent's pending reply plays.
    private var replyDue: Date?

    /// `choose` picks from the unplayed puzzles of a level (random by default).
    public init(store: ChessStore, puzzles: ChessPuzzleSet? = nil,
                choose: @escaping ([ChessPuzzle]) -> ChessPuzzle? = { $0.randomElement() }) {
        self.store = store
        self.puzzles = puzzles
        self.choose = choose
        session = store.session
        if session.cancelAbandon() { store.session = session }   // a confirm is never restored
        if session.replyPending { replyDue = .distantPast }
    }

    /// Whether the set has loaded, so `level` can start.
    public func isReady(_ level: ChessLevel) -> Bool { puzzles != nil }

    /// The set finished loading. A level picked meanwhile starts now, if the picker is still up.
    public func puzzlesLoaded(_ set: ChessPuzzleSet) {
        puzzles = set
        guard let level = pending else { return }
        pending = nil
        if session.screen == .picker { handle(.needPuzzleLevel(level), now: Date()) }
    }

    // MARK: Input

    /// A key that isn't a panel key (the app checks those first). Returns true if chess used it.
    @discardableResult
    public func key(keyCode: UInt16, characters: String? = nil, command: Bool, shift: Bool, now: Date) -> Bool {
        guard let input = ChessKeys.input(keyCode: keyCode, characters: characters, command: command, shift: shift) else {
            return false
        }
        handle(input, now: now)
        return true
    }

    /// A panel key (Tab, [ ], ↩, Esc, Space) while chess is up: takes down the
    /// abandon confirmation; the panel then acts on the key as usual.
    public func panelKey(now: Date) {
        if session.cancelAbandon() { save(now: now) }
    }

    /// Chess stops being played: the panel lost the keyboard, or another game came up.
    public func leave(now: Date) { panelKey(now: now) }

    /// A click on a board square (0–63, a1 is 0; see `ChessBoard.square(row:col:flipped:)`).
    public func click(square: Int, now: Date) {
        handle(.click(square: square), now: now)
    }

    /// A click on a picker row: starts that level, like its number key.
    public func click(level: ChessLevel, now: Date) {
        handle(.digit(level.number), now: now)
    }

    @discardableResult
    public func handle(_ input: ChessInput, now: Date) -> ChessSession.Outcome {
        handle(.input(input), now: now)
    }

    private enum Event {
        case input(ChessInput)
        case needPuzzleLevel(ChessLevel)
    }

    @discardableResult
    private func handle(_ event: Event, now: Date) -> ChessSession.Outcome {
        let outcome: ChessSession.Outcome
        switch event {
        case .input(let input): outcome = session.handle(input)
        case .needPuzzleLevel(let level): outcome = .needPuzzle(level)
        }
        switch outcome {
        case .none:
            return outcome
        case .needPuzzle(let level):
            guard puzzles != nil else {
                pending = level
                return outcome
            }
            guard let puzzle = nextPuzzle(level) else { return .none }
            store.recordStart(puzzle)
            session.start(puzzle)
        case .switched(let gaveUp, let level):
            if let gaveUp { store.recordAbandon(gaveUp) }
            if puzzles == nil {
                pending = level
            } else if let puzzle = nextPuzzle(level) {
                store.recordStart(puzzle)
                session.start(puzzle)
            }
        case .solved(let summary):
            store.recordSolve(summary)
        case .abandoned(let level):
            store.recordAbandon(level)
        case .changed:
            break
        }
        if !session.replyPending {
            replyDue = nil
        } else if replyDue == nil {
            replyDue = now.addingTimeInterval(Self.replyDelay)
        }
        save(now: now)
        return outcome
    }

    // MARK: Time and saving

    /// No timer in chess; nothing to note.
    public func noteActivity(now: Date) {}

    /// One display tick: plays the opponent's reply once it's due.
    public func tick(_ seconds: TimeInterval, now: Date) {
        guard let due = replyDue, now >= due else { return }
        replyDue = nil
        if session.playReply() { save(now: now) }
    }

    public func save(now: Date) {
        store.session = session
    }

    /// A random unplayed puzzle at `level`; when none is left, the level's
    /// played list starts over. Nil until the set has loaded, or if the level has none.
    public func nextPuzzle(_ level: ChessLevel) -> ChessPuzzle? {
        guard let puzzles else { return nil }
        let pool = puzzles.puzzles(level)
        let played = store.playedIDs(level)
        var fresh = pool.filter { !played.contains($0.id) }
        if fresh.isEmpty {
            store.resetPlayed(level)
            fresh = pool
        }
        return choose(fresh)
    }
}
