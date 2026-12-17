/// Which game is current, and which games' runs are paused because the user switched away from them.
/// Switching never throws a run away: the game left behind pauses, and the first Space after coming back
/// only unpauses it (`resume()` returns true and that press isn't passed to the game).
public struct GameRotation: Sendable {
    public let count: Int
    public private(set) var current: Int
    private var paused: Set<Int> = []

    public init(count: Int, current: Int = 0) {
        precondition(count > 0, "a rotation needs at least one game")
        self.count = count
        self.current = ((current % count) + count) % count
    }

    /// Moves to the next game (wrapping), pausing the one left.
    public mutating func next() { move(by: 1) }

    /// Moves to the previous game (wrapping), pausing the one left.
    public mutating func previous() { move(by: -1) }

    /// Moves straight to the game at `index` (from the list of games), pausing the one left. Staying on the
    /// same game changes nothing.
    public mutating func select(_ index: Int) {
        guard (0..<count).contains(index), index != current else { return }
        paused.insert(current)
        current = index
    }

    public func isPaused(_ index: Int) -> Bool { paused.contains(index) }

    public mutating func pause(_ index: Int) { paused.insert(index) }

    /// Unpauses the current game. Returns true if it was paused (the key that asked is used up).
    @discardableResult
    public mutating func resume() -> Bool { paused.remove(current) != nil }

    private mutating func move(by delta: Int) {
        paused.insert(current)
        current = ((current + delta) % count + count) % count
    }
}
