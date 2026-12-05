/// A board's size and where its mines are. Cells are numbered row by row from
/// the top-left: cell `i` is at row `i / cols`, column `i % cols`.
public struct MinesweeperField: Codable, Equatable, Sendable {
    public let cols: Int
    public let rows: Int
    /// Mine cells, sorted.
    public let mines: [Int]
    private let mineMask: [Bool]
    /// How many mines touch each cell (its number when opened).
    private let counts: [Int]

    private enum CodingKeys: String, CodingKey { case cols, rows, mines }

    public init(cols: Int, rows: Int, mines: some Sequence<Int>) {
        self.cols = cols
        self.rows = rows
        self.mines = Array(Set(mines)).sorted()
        var mask = Array(repeating: false, count: cols * rows)
        for m in self.mines { mask[m] = true }
        mineMask = mask
        var counts = Array(repeating: 0, count: cols * rows)
        for i in 0..<(cols * rows) {
            counts[i] = Self.neighbors(of: i, cols: cols, rows: rows).reduce(0) { $0 + (mask[$1] ? 1 : 0) }
        }
        self.counts = counts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let cols = try c.decode(Int.self, forKey: .cols), rows = try c.decode(Int.self, forKey: .rows)
        let mines = try c.decode([Int].self, forKey: .mines)
        guard cols > 0, rows > 0, mines.allSatisfy({ (0..<(cols * rows)).contains($0) }) else {
            throw DecodingError.dataCorruptedError(forKey: .mines, in: c, debugDescription: "mine outside the board")
        }
        self.init(cols: cols, rows: rows, mines: mines)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(cols, forKey: .cols)
        try c.encode(rows, forKey: .rows)
        try c.encode(mines, forKey: .mines)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.cols == rhs.cols && lhs.rows == rhs.rows && lhs.mines == rhs.mines
    }

    public var cellCount: Int { cols * rows }
    public var safeCount: Int { cellCount - mines.count }

    public func isMine(_ i: Int) -> Bool { mineMask[i] }

    /// The number shown when cell `i` is opened: how many of its neighbours are mines.
    public func number(at i: Int) -> Int { counts[i] }

    public func neighbors(of i: Int) -> [Int] { Self.neighbors(of: i, cols: cols, rows: rows) }

    public func index(row: Int, col: Int) -> Int { row * cols + col }

    /// The up-to-eight cells touching `i`.
    public static func neighbors(of i: Int, cols: Int, rows: Int) -> [Int] {
        let r = i / cols, c = i % cols
        var result: [Int] = []
        result.reserveCapacity(8)
        for dr in -1...1 {
            for dc in -1...1 where dr != 0 || dc != 0 {
                let nr = r + dr, nc = c + dc
                if nr >= 0, nr < rows, nc >= 0, nc < cols { result.append(nr * cols + nc) }
            }
        }
        return result
    }
}

/// How big a board is and how many mines it has. Ordered easy < medium < hard.
public enum MinesweeperLevel: String, Codable, CaseIterable, Comparable, Sendable {
    case easy, medium, hard

    public var cols: Int {
        switch self {
        case .easy: 9
        case .medium: 12
        case .hard: 16
        }
    }

    public var rows: Int {
        switch self {
        case .easy: 9
        case .medium, .hard: 12
        }
    }

    public var mineCount: Int {
        switch self {
        case .easy: 10
        case .medium: 22
        case .hard: 36
        }
    }

    /// The key that starts this level on the picker (1, 2, 3).
    public var number: Int {
        switch self {
        case .easy: 1
        case .medium: 2
        case .hard: 3
        }
    }

    public init?(number: Int) {
        guard let level = Self.allCases.first(where: { $0.number == number }) else { return nil }
        self = level
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.number < rhs.number }
}

/// A generated board: its level, its mines, and the cell to open first, which is
/// always a zero and from which the whole board can be cleared by logic alone.
public struct MinesweeperPuzzle: Codable, Equatable, Sendable {
    public let level: MinesweeperLevel
    public let field: MinesweeperField
    public let start: Int

    public init(level: MinesweeperLevel, field: MinesweeperField, start: Int) {
        self.level = level
        self.field = field
        self.start = start
    }

    /// The board matches its level's size and mine count, its start is a safe zero,
    /// and the solver clears it from there.
    public var isValid: Bool {
        field.cols == level.cols && field.rows == level.rows && field.mines.count == level.mineCount
            && (0..<field.cellCount).contains(start) && !field.isMine(start) && field.number(at: start) == 0
            && MinesweeperSolver.solves(field, from: start)
    }
}
