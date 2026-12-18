/// Which way the tiles slide.
public enum MergeDirection: Sendable, CaseIterable {
    case left, right, up, down
}

/// Where one tile went in a slide. Cells are indices into `MergeBoard.cells`.
public struct MergeTileMove: Equatable, Sendable {
    public var from: Int
    public var to: Int
    /// The tile's value before the slide.
    public var value: Int
    /// Whether it merges with another tile into one of twice its value at `to`.
    public var merges: Bool

    public init(from: Int, to: Int, value: Int, merges: Bool) {
        self.from = from
        self.to = to
        self.value = value
        self.merges = merges
    }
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
        slide(direction)?.board
    }

    /// `slid`, together with where every tile of this board went: one move per tile, a tile that stays put
    /// included, the two tiles of a merge both ending on the cell of the tile they make.
    public func slide(_ direction: MergeDirection) -> (board: MergeBoard, moves: [MergeTileMove])? {
        var next = self
        var moves: [MergeTileMove] = []
        for line in Self.lines(direction) {
            let tiles = line.filter { cells[$0] != 0 }
            var merged: [Int] = []
            var i = 0
            while i < tiles.count {
                let value = cells[tiles[i]], to = line[merged.count]
                if i + 1 < tiles.count, cells[tiles[i + 1]] == value {
                    moves.append(MergeTileMove(from: tiles[i], to: to, value: value, merges: true))
                    moves.append(MergeTileMove(from: tiles[i + 1], to: to, value: value, merges: true))
                    merged.append(value * 2)
                    next.score += value * 2
                    i += 2
                } else {
                    moves.append(MergeTileMove(from: tiles[i], to: to, value: value, merges: false))
                    merged.append(value)
                    i += 1
                }
            }
            merged += Array(repeating: 0, count: Self.size - merged.count)
            for (cell, value) in zip(line, merged) { next.cells[cell] = value }
        }
        guard next.cells != cells else { return nil }
        next.moves += 1
        return (next, moves)
    }

    /// Puts a 2 (9 times in 10) or a 4 on a random empty cell, and returns that cell. Does nothing on a full board.
    @discardableResult
    public mutating func spawn<R: RandomNumberGenerator>(using rng: inout R) -> Int? {
        let empty = empties
        guard !empty.isEmpty else { return nil }
        let cell = empty[Int.random(in: 0..<empty.count, using: &rng)]
        cells[cell] = Int.random(in: 0..<10, using: &rng) == 0 ? 4 : 2
        return cell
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
