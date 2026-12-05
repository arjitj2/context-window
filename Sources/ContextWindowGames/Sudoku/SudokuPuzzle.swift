/// How hard a puzzle is, by the human techniques it needs (see `SudokuGrader`).
/// Ordered easy < medium < hard.
public enum SudokuLevel: String, Codable, CaseIterable, Comparable, Sendable {
    case easy, medium, hard

    private var rank: Int {
        switch self {
        case .easy: 0
        case .medium: 1
        case .hard: 2
        }
    }

    public static func < (lhs: SudokuLevel, rhs: SudokuLevel) -> Bool { lhs.rank < rhs.rank }
}

/// A generated puzzle: its clues, its unique solution and its graded level.
public struct SudokuPuzzle: Codable, Equatable, Sendable {
    public let clues: SudokuGrid
    public let solution: SudokuGrid
    public let level: SudokuLevel

    public init(clues: SudokuGrid, solution: SudokuGrid, level: SudokuLevel) {
        self.clues = clues
        self.solution = solution
        self.level = level
    }
}
