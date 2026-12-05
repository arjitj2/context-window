import Testing
@testable import ContextWindowGames

// Each technique on a hand-built candidate board: one pattern, everything else
// open (all nine candidates). The test spells out every cell's candidates
// afterwards, so it catches wrong eliminations as well as missing ones.

private let full = Set(1...9)
private func at(_ r: Int, _ c: Int) -> Int { r * 9 + c }
private func open() -> [Set<Int>] { Array(repeating: full, count: 81) }

private func run(_ technique: SudokuTechnique, on cands: [Set<Int>]) -> (SudokuGrader.Step, [Set<Int>]) {
    var board = SudokuGrader.Board(candidates: cands)
    let step = board.apply(technique)
    return (step, (0..<81).map(board.candidates))
}

@Test func nakedTripleClearsItsDigitsFromTheRestOfTheUnit() {
    var c = open()
    c[at(0, 0)] = [1, 2]; c[at(0, 1)] = [2, 3]; c[at(0, 2)] = [1, 3]
    var want = c
    for col in 3..<9 { want[at(0, col)] = full.subtracting([1, 2, 3]) }
    let (step, got) = run(.nakedTriple, on: c)
    #expect(step == .progress)
    #expect(got == want)

    c[at(0, 2)] = [1, 4]   // four digits over three cells: no triple
    #expect(run(.nakedTriple, on: c).0 == .stuck)
}

@Test func hiddenTripleClearsOtherCandidatesFromItsCells() {
    var c = open()
    c[at(0, 0)] = [1, 2, 5, 6]; c[at(0, 1)] = [2, 3, 7]; c[at(0, 2)] = [1, 3, 8, 9]
    for col in 3..<9 { c[at(0, col)] = full.subtracting([1, 2, 3]) }
    var want = c
    want[at(0, 0)] = [1, 2]; want[at(0, 1)] = [2, 3]; want[at(0, 2)] = [1, 3]
    let (step, got) = run(.hiddenTriple, on: c)
    #expect(step == .progress)
    #expect(got == want)

    c[at(0, 5)].insert(3)   // 3 has a fourth spot: no triple
    #expect(run(.hiddenTriple, on: c).0 == .stuck)
}

@Test func xWingClearsItsDigitFromTheRestOfItsColumns() {
    var c = open()
    for r in [1, 4] { for col in 0..<9 where col != 2 && col != 6 { c[at(r, col)].remove(5) } }
    var want = c
    for r in 0..<9 where r != 1 && r != 4 { want[at(r, 2)].remove(5); want[at(r, 6)].remove(5) }
    let (step, got) = run(.xWing, on: c)
    #expect(step == .progress)
    #expect(got == want)

    c[at(4, 7)].insert(5)   // a third spot in one row: no X-wing
    #expect(run(.xWing, on: c).0 == .stuck)
}

@Test func swordfishClearsItsDigitFromTheRestOfItsColumns() {
    var c = open()
    let rows: [Int: Set<Int>] = [0: [1, 4], 3: [4, 8], 7: [1, 8]]
    for (r, cols) in rows { for col in 0..<9 where !cols.contains(col) { c[at(r, col)].remove(7) } }
    var want = c
    for r in 0..<9 where rows[r] == nil { for col in [1, 4, 8] { want[at(r, col)].remove(7) } }
    #expect(run(.xWing, on: c).0 == .stuck)   // no two of the rows share their columns
    let (step, got) = run(.swordfish, on: c)
    #expect(step == .progress)
    #expect(got == want)

    c[at(3, 6)].insert(7)   // a fourth column: no swordfish
    #expect(run(.swordfish, on: c).0 == .stuck)
}

@Test func xyWingClearsZFromCellsSeeingBothWings() {
    var c = open()
    c[at(4, 4)] = [1, 2]   // pivot XY
    c[at(4, 0)] = [1, 3]   // XZ, same row
    c[at(0, 4)] = [2, 3]   // YZ, same column
    var want = c
    want[at(0, 0)].remove(3)   // the only cell (besides the pivot) seeing both wings
    let (step, got) = run(.xyWing, on: c)
    #expect(step == .progress)
    #expect(got == want)

    c[at(0, 4)] = [2, 4]   // the wings don't share a digit: no XY-wing
    #expect(run(.xyWing, on: c).0 == .stuck)
}
