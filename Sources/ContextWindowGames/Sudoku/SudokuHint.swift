/// A nudge toward the next logical step on a board: a short line for the keys
/// line, and the cells to light up when asked again.
///
/// The step comes from the grader, cheapest technique first, with candidates
/// worked out from the clues and the player's entries alone (never their
/// pencil marks). Rows, columns and boxes are numbered 1–9: rows top to
/// bottom, columns left to right, boxes left to right then top to bottom.
public struct SudokuHint: Equatable, Sendable {
    public let text: String
    /// Where to look: the cell for a single, the row, column or box for a
    /// locked candidate, pair or triple, the pattern's cells for X-wing,
    /// XY-wing and swordfish. Empty when there's nowhere to point.
    public let cells: Set<Int>

    public static let wrongEntry = SudokuHint(text: "One of your numbers is wrong", cells: [])
    public static let noStep = SudokuHint(text: "No simple step from here", cells: [])

    public init(text: String, cells: Set<Int>) {
        self.text = text
        self.cells = cells
    }

    /// The hint for `board`: "One of your numbers is wrong" (without saying
    /// which) if any entry differs from the solution, otherwise the simplest
    /// step the grader finds.
    public static func next(for board: SudokuBoard) -> SudokuHint {
        let solution = board.puzzle.solution
        if (0..<81).contains(where: { board.value(at: $0) != 0 && board.value(at: $0) != solution[$0] }) {
            return wrongEntry
        }
        let grid = SudokuGrid(cells: (0..<81).map(board.value(at:)))
        guard let step = SudokuGrader.firstStep(grid) else { return noStep }
        return SudokuHint(step)
    }

    /// The nudge for one grader step.
    public init(_ step: SudokuStep) {
        let unit = step.unit.map(Self.unitCells) ?? []
        switch step.technique {
        case .hiddenSingle:
            self.init(text: "Look for a \(step.digit ?? 0) in \(Self.name(step.unit))", cells: Set(step.cells))
        case .nakedSingle:
            self.init(text: "One cell in \(Self.name(step.unit)) has only one option", cells: Set(step.cells))
        case .lockedCandidates:
            self.init(text: "Look for locked \(step.digit ?? 0)s in \(Self.name(step.unit))", cells: unit)
        case .nakedPair:
            self.init(text: "Look for a pair in \(Self.name(step.unit))", cells: unit)
        case .hiddenPair:
            self.init(text: "Look for a hidden pair in \(Self.name(step.unit))", cells: unit)
        case .nakedTriple:
            self.init(text: "Look for a triple in \(Self.name(step.unit))", cells: unit)
        case .hiddenTriple:
            self.init(text: "Look for a hidden triple in \(Self.name(step.unit))", cells: unit)
        case .xWing:
            self.init(text: "Look for an X-wing on \(step.digit ?? 0)s", cells: Set(step.cells))
        case .swordfish:
            self.init(text: "Look for a swordfish on \(step.digit ?? 0)s", cells: Set(step.cells))
        case .xyWing:
            self.init(text: "Look for an XY-wing around \(Self.name(step.unit))", cells: Set(step.cells))
        }
    }

    /// "row 3", "column 7", "box 5" for unit 0–26.
    private static func name(_ unit: Int?) -> String {
        guard let unit else { return "the board" }
        switch unit {
        case 0..<9: return "row \(unit + 1)"
        case 9..<18: return "column \(unit - 8)"
        default: return "box \(unit - 17)"
        }
    }

    private static func unitCells(_ unit: Int) -> Set<Int> { Set(SudokuGrid.units[unit]) }
}
