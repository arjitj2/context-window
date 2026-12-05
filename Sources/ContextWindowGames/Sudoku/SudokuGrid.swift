/// A 9×9 Sudoku grid: 81 cells in row-major order, `0` for an empty cell.
public struct SudokuGrid: Codable, Equatable, Sendable {
    public var cells: [Int]

    public init(cells: [Int]) {
        precondition(cells.count == 81, "a Sudoku grid has 81 cells")
        self.cells = cells
    }

    /// Parses 81 characters: `1`–`9` for digits, `.` or `0` for empty.
    public init?(string: String) {
        var cells: [Int] = []
        cells.reserveCapacity(81)
        for ch in string {
            switch ch {
            case ".", "0": cells.append(0)
            case "1"..."9": cells.append(Int(String(ch))!)
            default: return nil
            }
        }
        guard cells.count == 81 else { return nil }
        self.cells = cells
    }

    /// 81 characters, `.` for empty cells.
    public var string: String {
        String(cells.map { $0 == 0 ? "." : Character(String($0)) })
    }

    public subscript(index: Int) -> Int {
        get { cells[index] }
        set { cells[index] = newValue }
    }

    /// The 20 other cells sharing a row, column or box with `index`.
    public static func peers(of index: Int) -> [Int] { peerTable[index] }

    public var isComplete: Bool { !cells.contains(0) }

    /// True when no digit repeats in any row, column or box among filled cells.
    public func isValid() -> Bool {
        for unit in Self.units {
            var seen = 0
            for i in unit where cells[i] != 0 {
                let bit = 1 << cells[i]
                if seen & bit != 0 { return false }
                seen |= bit
            }
        }
        return true
    }

    // MARK: Tables

    static func row(_ i: Int) -> Int { i / 9 }
    static func col(_ i: Int) -> Int { i % 9 }
    static func box(_ i: Int) -> Int { (i / 27) * 3 + (i % 9) / 3 }

    /// The 27 units: 9 rows, 9 columns, 9 boxes.
    static let units: [[Int]] = {
        let rows = (0..<9).map { r in (0..<9).map { r * 9 + $0 } }
        let cols = (0..<9).map { c in (0..<9).map { $0 * 9 + c } }
        let boxes = (0..<9).map { b in (0..<81).filter { box($0) == b } }
        return rows + cols + boxes
    }()

    static let peerTable: [[Int]] = (0..<81).map { i in
        (0..<81).filter { j in
            j != i && (row(j) == row(i) || col(j) == col(i) || box(j) == box(i))
        }
    }
}
