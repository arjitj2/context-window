import Foundation
import Testing
@testable import ContextWindowGames

private let wiki = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"

@Test func sudokuCopy() {
    #expect(SudokuText.elapsed(761) == "12:41")
    #expect(SudokuText.elapsed(3725) == "1:02:05")
    #expect(SudokuText.elapsed(59.9) == "0:59")
    #expect(SudokuText.solvedLine(SolveSummary(level: .medium, time: 1395)) == "✓ Solved in 23:15 · medium")
    #expect(SudokuText.pickerRow(.easy, stats: SudokuStats(solved: 12, best: 402), ready: true) == "1  easy     12 solved · best  6:42")
    #expect(SudokuText.pickerRow(.hard, stats: SudokuStats(solved: 0, best: nil), ready: true) == "3  hard      0 solved")
    #expect(SudokuText.pickerRow(.medium, stats: SudokuStats(solved: 5, best: 1090), ready: false) == "2  medium    making…")
    #expect(SudokuText.headerRight(SudokuSession(), totalSolved: 17) == "17 solved")
    #expect(SudokuText.keyHints(SudokuSession()) == [KeyHint("1-3", "start a puzzle")])
    #expect(SudokuText.abandonPrompt == "Abandon this puzzle? ⌘N again to confirm")
}

@Test func sudokuCopyWhilePlaying() throws {
    let clues = try #require(SudokuGrid(string: wiki))
    var s = SudokuSession()
    s.start(SudokuPuzzle(clues: clues, solution: try #require(SudokuSolver.solve(clues)), level: .easy))
    _ = s.handle(.move(dRow: 0, dCol: 0), now: Date(timeIntervalSince1970: 0))
    s.tick(761, now: Date(timeIntervalSince1970: 0))
    #expect(SudokuText.headerRight(s, totalSolved: 3) == "12:41 · 51 left")
    #expect(SudokuText.keyHints(s) == [KeyHint("↑↓←→", "move"), KeyHint("1-9", "fill"), KeyHint("⇧1-9", "note"), KeyHint("⌘Z", "undo"), KeyHint("?", "hint")])
}
