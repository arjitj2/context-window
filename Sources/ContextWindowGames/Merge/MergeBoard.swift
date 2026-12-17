/// Which way the tiles slide.
public enum MergeDirection: Sendable, CaseIterable {
    case left, right, up, down
}

/// A 4×4 Merge board: numbered tiles that slide together, two equal tiles merging into one of their sum.
/// Cells are row-major from the top-left; 0 is empty.
public struct MergeBoard: Codable, Equatable, Sendable {
    public static let size = 4
    public static let cellCount = size * size

    public var cells: [Int]
    /// The sum of every tile made by a merge so far.
    public var score: Int
    /// Slides that moved something.
    public var moves: Int

    public init(cells: [Int] = Array(repeating: 0, count: cellCount), score: Int = 0, moves: Int = 0) {
        precondition(cells.count == Self.cellCount, "a Merge board has 16 cells")
        self.cells = cells
        self.score = score
        self.moves = moves
    }

    /// A new game: two tiles on an empty board.
    public static func start<R: RandomNumberGenerator>(using rng: inout R) -> MergeBoard {
        var board = MergeBoard()
        board.spawn(using: &rng)
        board.spawn(using: &rng)
        return board
    }

    public var highest: Int { cells.max() ?? 0 }
    public var empties: [Int] { cells.indices.filter { cells[$0] == 0 } }

    /// Whether any slide would move something.
    public var canMove: Bool {
        if cells.contains(0) { return true }
        for row in 0..<Self.size {
            for col in 0..<Self.size {
                let v = cells[row * Self.size + col]
                if col + 1 < Self.size, cells[row * Self.size + col + 1] == v { return true }
                if row + 1 < Self.size, cells[(row + 1) * Self.size + col] == v { return true }
            }
        }
        return false
    }

    /// The board after sliding every tile as far as it goes toward `direction`. Each pair of equal tiles that
    /// meet merges once (the pair nearest the wall first), adding the new tile to the score. Nil if nothing moves.
    /// No new tile is added: that's `spawn`.
    public func slid(_ direction: MergeDirection) -> MergeBoard? {
        var next = self
        for line in Self.lines(direction) {
            let values = line.map { cells[$0] }.filter { $0 != 0 }
            var merged: [Int] = []
            var i = 0
            while i < values.count {
                if i + 1 < values.count, values[i] == values[i + 1] {
                    merged.append(values[i] * 2)
                    next.score += values[i] * 2
                    i += 2
                } else {
                    merged.append(values[i])
                    i += 1
                }
            }
            merged += Array(repeating: 0, count: Self.size - merged.count)
            for (cell, value) in zip(line, merged) { next.cells[cell] = value }
        }
        guard next.cells != cells else { return nil }
        next.moves += 1
        return next
    }

    /// Puts a 2 (9 times in 10) or a 4 on a random empty cell. Does nothing on a full board.
    public mutating func spawn<R: RandomNumberGenerator>(using rng: inout R) {
        let empty = empties
        guard !empty.isEmpty else { return }
        let cell = empty[Int.random(in: 0..<empty.count, using: &rng)]
        cells[cell] = Int.random(in: 0..<10, using: &rng) == 0 ? 4 : 2
    }

    /// Each row or column as cell indices, starting at the wall the tiles slide toward.
    static func lines(_ direction: MergeDirection) -> [[Int]] {
        let n = size
        return (0..<n).map { k in
            switch direction {
            case .left: (0..<n).map { k * n + $0 }
            case .right: (0..<n).reversed().map { k * n + $0 }
            case .up: (0..<n).map { $0 * n + k }
            case .down: (0..<n).reversed().map { $0 * n + k }
            }
        }
    }
}
