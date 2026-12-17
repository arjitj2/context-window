import Foundation

/// Something the player did in Merge.
public enum MergeInput: Equatable, Sendable {
    case slide(MergeDirection)
    /// ⌘Z: back to the board before the last slide (one step).
    case undo
    /// ⌘N: a new game, after a confirming second ⌘N if the game in progress has had a slide.
    case newGame
    /// x, once no slide is left: a new game.
    case again
}

/// Maps keys to Merge inputs by key code. Space, Tab, `[`, `]`, ↩ and Esc are panel keys and never reach it.
public enum MergeKeys {
    public static func input(keyCode: UInt16, command: Bool, shift: Bool) -> MergeInput? {
        if command {
            guard !shift else { return nil }
            switch keyCode {
            case 6: return .undo        // ⌘Z
            case 45: return .newGame    // ⌘N
            default: return nil
            }
        }
        switch keyCode {
        case 123: return .slide(.left)
        case 124: return .slide(.right)
        case 125: return .slide(.down)
        case 126: return .slide(.up)
        case 7: return .again           // x
        default: return nil
        }
    }
}

/// Every string Merge shows.
public enum MergeText {
    public static let title = "Merge"
    public static let abandonPrompt = "Abandon this game? ⌘N again to confirm"
    public static let noMoves = "No moves left"

    /// `1,240 · best 5,312`.
    public static func headerRight(score: Int, best: Int) -> String {
        "\(grouped(score)) · best \(grouped(best))"
    }

    public static func keyHints(isOver: Bool) -> [KeyHint] {
        isOver ? [KeyHint("x", "new game"), KeyHint("⌘Z", "undo")]
               : [KeyHint("↑↓←→", "slide"), KeyHint("⌘Z", "undo"), KeyHint("⌘N", "new game")]
    }

    static func grouped(_ n: Int) -> String {
        let digits = String(n)
        var out = ""
        for (i, ch) in digits.enumerated() {
            if i > 0, (digits.count - i) % 3 == 0 { out += "," }
            out.append(ch)
        }
        return out
    }
}

/// Merge as the panel plays it: slide the tiles with the arrows; two equal tiles that meet merge into their
/// sum, and every slide adds a 2 or a 4. The game goes on until no slide moves anything. There's no timer;
/// every slide is saved at once, so the next wait opens on the same board.
public final class MergeGame {
    public let store: MergeStore
    public private(set) var board: MergeBoard
    /// The board before the last slide, for one step of undo.
    public private(set) var previous: MergeBoard?
    public private(set) var confirmingAbandon = false
    /// The last slide playing out on screen, until it's done. Presentation only: `board` is already the new board.
    public private(set) var animation: MergeAnimation?
    private var rng: SplitMix64

    public init(store: MergeStore, seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        self.store = store
        rng = SplitMix64(seed: seed)
        if let saved = store.board {
            board = saved
            previous = store.previous
        } else {
            board = .start(using: &rng)
            store.update(board: board, previous: nil)
        }
    }

    public var isOver: Bool { !board.canMove }

    /// The tiles to draw: the last slide mid-way, or the board standing still.
    public var tiles: [MergeTile] { animation?.tiles ?? MergeTile.tiles(of: board) }

    /// Moves the slide animation on. A finished animation goes away.
    public func advanceAnimation(by seconds: TimeInterval) {
        guard animation != nil else { return }
        animation?.advance(by: seconds)
        if animation?.isFinished == true { animation = nil }
    }
    public var best: Int { max(store.best, board.score) }

    /// A key that isn't a panel key. Returns true if Merge used it.
    @discardableResult
    public func key(keyCode: UInt16, command: Bool, shift: Bool) -> Bool {
        guard let input = MergeKeys.input(keyCode: keyCode, command: command, shift: shift) else { return false }
        handle(input)
        return true
    }

    /// A panel key, hiding the panel or switching games: takes down the abandon confirmation.
    public func cancelAbandon() {
        confirmingAbandon = false
    }

    /// The board stops being played: any slide still playing out snaps to its end.
    public func stopAnimation() {
        animation = nil
    }

    public func handle(_ input: MergeInput) {
        if confirmingAbandon {
            // Any key but a second ⌘N only takes the confirmation down.
            confirmingAbandon = false
            if input == .newGame { startOver() }
            return
        }
        switch input {
        case .slide(let direction):
            guard !isOver, let (slid, moves) = board.slide(direction) else { return }
            var next = slid
            let spawned = next.spawn(using: &rng).map { (cell: $0, value: next.cells[$0]) }
            previous = board
            board = next
            // A slide still playing out ends at once: this one starts from where that one ends.
            animation = MergeAnimation(moves: moves, spawned: spawned)
            store.update(board: board, previous: previous)
            if isOver { store.recordFinished() }
        case .undo:
            guard let previous else { return }
            board = previous
            self.previous = nil
            animation = nil
            store.update(board: board, previous: nil)
        case .newGame:
            if isOver || board.moves == 0 { startOver() } else { confirmingAbandon = true }
        case .again:
            if isOver { startOver() }
        }
    }

    private func startOver() {
        board = .start(using: &rng)
        previous = nil
        animation = nil
        store.update(board: board, previous: nil)
    }
}

extension MergeGame: BoardGame {
    public static var title: String { MergeText.title }

    @discardableResult
    public func key(keyCode: UInt16, characters: String?, command: Bool, shift: Bool, now: Date) -> Bool {
        key(keyCode: keyCode, command: command, shift: shift)
    }

    public func usesCommandKey(keyCode: UInt16, shift: Bool) -> Bool {
        MergeKeys.input(keyCode: keyCode, command: true, shift: shift) != nil
    }

    public func panelKey(now: Date) { cancelAbandon() }
    public func noteActivity(now: Date) {}
    public func tick(_ seconds: TimeInterval, now: Date) { advanceAnimation(by: seconds) }
    public func leave(now: Date) {
        cancelAbandon()
        stopAnimation()
    }
    public func save(now: Date) { store.save() }
    public var keyHints: [KeyHint] { MergeText.keyHints(isOver: isOver) }
    public var keyGap: Int { 3 }
}
