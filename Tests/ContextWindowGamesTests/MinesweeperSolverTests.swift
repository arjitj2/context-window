import Testing
@testable import ContextWindowGames

// MARK: Single-cell rules

@Test func aNumberWhoseUnknownsMustAllBeMinesFlagsThem() {
    // [0 0 1 *]: opening the left end spreads to the 1, whose only unknown neighbour is the mine.
    let field = MinesweeperField(cols: 4, rows: 1, mines: [3])
    var s = MinesweeperSolver(field: field)
    s.open(0)
    #expect(s.opened == [true, true, true, false])
    #expect(s.nextStep() == .init(rule: .single, open: [], flag: [3]))
}

@Test func aNumberWhoseFlagsMatchOpensTheRest() {
    // [* 1 ?] with the mine flagged: the 1 is satisfied, so its other neighbour is safe.
    let field = MinesweeperField(cols: 3, rows: 1, mines: [0])
    let s = MinesweeperSolver(field: field, opened: [1], flagged: [0])
    #expect(s.nextStep() == .init(rule: .single, open: [2], flag: []))
}

// MARK: Pair rules

@Test func aSubsetLeavesTheOtherCellsSafe() {
    // Row 0 closed, row 1: 1 1 ?. The left 1 sees {0,1}, the middle 1 sees {0,1,2,5}:
    // the one mine is in {0,1}, so 2 and 5 are safe. No single number decides anything.
    let field = MinesweeperField(cols: 3, rows: 2, mines: [0])
    let s = MinesweeperSolver(field: field, opened: [3, 4])
    #expect(field.number(at: 3) == 1 && field.number(at: 4) == 1)
    #expect(s.nextStep() == .init(rule: .pair, open: [2, 5], flag: []))
}

@Test func aOneTwoPatternFlagsTheOuterCells() {
    // Row 0 closed (* ? *), row 1: 1 2 1. The 2's third cell must hold its second mine.
    let field = MinesweeperField(cols: 3, rows: 2, mines: [0, 2])
    let s = MinesweeperSolver(field: field, opened: [3, 4, 5])
    #expect((3...5).map(field.number(at:)) == [1, 2, 1])
    #expect(s.nextStep() == .init(rule: .pair, open: [], flag: [0, 2]))
}

// MARK: Global count

@Test func noMinesLeftOpensEveryUnknownCell() {
    // [1 * ? ? ?] with the mine flagged: nothing touches 2-4, but every mine is accounted for.
    let field = MinesweeperField(cols: 5, rows: 1, mines: [1])
    let s = MinesweeperSolver(field: field, opened: [0], flagged: [1])
    #expect(s.nextStep() == .init(rule: .global, open: [2, 3, 4], flag: []))
}

@Test func asManyMinesAsUnknownCellsFlagsThemAll() {
    // [* 2 * ? ?] with the first two mines flagged: the 2 is satisfied and touches neither
    // closed cell, but two mines are left for two cells.
    let field = MinesweeperField(cols: 5, rows: 1, mines: [0, 2, 3, 4])
    let s = MinesweeperSolver(field: field, opened: [1], flagged: [0, 2])
    #expect(s.nextStep() == .init(rule: .global, open: [], flag: [3, 4]))
}

@Test func numbersThatHoldEveryMineLeftClearTheRest() {
    // [? 1 ? ? ?] with one mine: the 1 is a 50/50 on {0,2}, but it holds the only mine, so 3 and 4 are safe.
    let field = MinesweeperField(cols: 5, rows: 1, mines: [0])
    var s = MinesweeperSolver(field: field, opened: [1])
    #expect(s.nextStep() == .init(rule: .global, open: [3, 4], flag: []))
    let solved = s.solve(from: 1)                                 // and then the rest follows
    #expect(solved)
}

// MARK: Refusing to guess

@Test func aTrueFiftyFiftyIsRefused() {
    // 5×2 with a mine in the top-left: cells 0 and 5 touch exactly the same numbers,
    // so nothing tells them apart. The start (3) is a zero that opens everything else.
    let field = MinesweeperField(cols: 5, rows: 2, mines: [0])
    #expect(field.number(at: 3) == 0)
    var s = MinesweeperSolver(field: field)
    let solved = s.solve(from: 3)
    #expect(!solved)
    #expect(!s.isSolved && !s.hitMine)
    #expect(s.nextStep() == nil)
    #expect(!s.opened[0] && !s.opened[5])
    #expect(!MinesweeperSolver.solves(field, from: 3))
}

@Test func solvesRefusesAMineAsTheStart() {
    let field = MinesweeperField(cols: 3, rows: 1, mines: [0])
    #expect(!MinesweeperSolver.solves(field, from: 0))
    #expect(MinesweeperSolver.solves(field, from: 2))
}

// MARK: Soundness

@Test func everyDeductionOnRandomBoardsIsRight() {
    var rng = SplitMix64(seed: 42)
    for level in MinesweeperLevel.allCases {
        for _ in 0..<150 {
            let p = MinesweeperGenerator.layout(level, using: &rng)
            var s = MinesweeperSolver(field: p.field)
            s.open(p.start)
            while !s.isSolved, let step = s.nextStep() {
                #expect(!step.open.contains(where: p.field.isMine))
                #expect(step.flag.allSatisfy(p.field.isMine))
                s.apply(step)
            }
            #expect(!s.hitMine)
        }
    }
}
