import Foundation

/// Tells a tap of Tab (switch to the next game) from a hold (the list of games), the way ⌘Tab works:
/// holding Tab opens the list, the arrows move in it while Tab stays down, and letting go of Tab plays the
/// highlighted game. Times are seconds on any one clock (the app uses system uptime, as `NSEvent.timestamp` does).
public struct TabHold: Sendable {
    /// How long Tab has to stay down before the list opens.
    public static let delay: TimeInterval = 0.35

    public enum Release: Equatable, Sendable {
        /// A tap: switch by this much (+1 next, -1 previous).
        case switchGame(Int)
        /// Held long enough, but the list wasn't opened yet: open it now (it stays open).
        case openMenu
        /// Let go while the hold had the list open: play the highlighted game (if the list is still open).
        case chooseFromMenu
        /// Nothing to do: Tab wasn't down.
        case none
    }

    private enum State: Sendable {
        case idle
        case pressed(at: TimeInterval, backward: Bool)
        /// The hold opened the list and Tab is still down.
        case holdingList
    }

    private var state = State.idle

    public init() {}

    public var isDown: Bool {
        if case .idle = state { return false }
        return true
    }

    /// Tab went down (⇧Tab: `backward`). A second press while it's down (key repeat) changes nothing.
    public mutating func press(at time: TimeInterval, backward: Bool) {
        guard case .idle = state else { return }
        state = .pressed(at: time, backward: backward)
    }

    /// True once, the first time it's asked after Tab has been down for `delay`: open the list now.
    public mutating func shouldOpen(at time: TimeInterval) -> Bool {
        guard case .pressed(let at, _) = state, time - at >= Self.delay else { return false }
        state = .holdingList
        return true
    }

    public mutating func release(at time: TimeInterval) -> Release {
        defer { state = .idle }
        switch state {
        case .idle: return .none
        case .holdingList: return .chooseFromMenu
        case .pressed(let at, let backward):
            return time - at >= Self.delay ? .openMenu : .switchGame(backward ? -1 : 1)
        }
    }

    /// The panel lost the keyboard or left game mode: forget the press.
    public mutating func cancel() {
        state = .idle
    }
}

/// What a key does while the list of games is open.
public enum GameMenuAction: Equatable, Sendable {
    case move(GameMenu.Move)
    /// ↩ or Space: play the highlighted game.
    case choose
    /// Esc: close the list and stay on the current game.
    case close
}

/// The list of games that a held Tab opens: every game in rotation order, in a grid of `columns` columns, read
/// row by row. One is highlighted; it starts on the current game.
public struct GameMenu: Equatable, Sendable {
    public static let columns = 3

    public enum Move: Equatable, Sendable {
        case left, right, up, down, next, previous
    }

    public let count: Int
    public let current: Int
    public private(set) var highlighted: Int

    public init(count: Int, current: Int) {
        precondition(count > 0, "a menu needs at least one game")
        self.count = count
        self.current = current
        highlighted = current
    }

    public var rows: Int { (count + Self.columns - 1) / Self.columns }

    /// ←/→ and Tab/⇧Tab go to the previous / next game in order, wrapping around the whole list.
    /// ↑/↓ go up / down a row in the same column, wrapping to the other end of that column.
    public mutating func move(_ move: Move) {
        let c = Self.columns
        switch move {
        case .right, .next:
            highlighted = (highlighted + 1) % count
        case .left, .previous:
            highlighted = (highlighted - 1 + count) % count
        case .down:
            highlighted = highlighted + c < count ? highlighted + c : highlighted % c
        case .up:
            if highlighted - c >= 0 {
                highlighted -= c
            } else {
                // The last game in this column.
                let column = highlighted % c
                highlighted = column + ((count - 1 - column) / c) * c
            }
        }
    }

    /// Clicking a game highlights it.
    public mutating func highlight(_ index: Int) {
        guard (0..<count).contains(index) else { return }
        highlighted = index
    }

    /// The menu's key map. Every other key does nothing while it's open. A repeat of Tab (it's still held
    /// down from opening the list) does nothing either: holding Tab only opens the list, and the arrows move in it.
    public static func action(keyCode: UInt16, shift: Bool, isRepeat: Bool = false) -> GameMenuAction? {
        if keyCode == 48, isRepeat { return nil }
        return switch keyCode {
        case 123: .move(.left)
        case 124: .move(.right)
        case 125: .move(.down)
        case 126: .move(.up)
        case 48: .move(shift ? .previous : .next)   // Tab, ⇧Tab
        case 36, 76, 49: .choose                     // Return, keypad Enter, Space
        case 53: .close                              // Esc
        default: nil
        }
    }
}
