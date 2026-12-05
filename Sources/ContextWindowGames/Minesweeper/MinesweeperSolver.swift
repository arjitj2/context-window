/// Clears a board by logic alone, the way a careful player would, and refuses
/// to guess. It sees only what a player sees: which cells are open, the
/// numbers on them, its own flags, and the total mine count.
///
/// Each `nextStep()` tries the rules in order and returns every deduction the
/// first rule that finds any can make:
///
/// 1. **single:** a number whose flags already match it opens its other
///    neighbours; a number whose unknown neighbours must all be mines flags them.
/// 2. **pair:** two numbers sharing unknown cells. The mines the shared cells
///    can hold are bounded by both numbers, which can force the cells only one
///    of them touches to be all safe or all mines (this covers the subset rule).
/// 3. **global:** the mines left (total minus flags) against the unknown cells:
///    no mines left opens every unknown cell, as many mines as unknown cells
///    flags them, and numbers that don't share cells and between them need
///    every mine left clear all the other unknown cells.
public struct MinesweeperSolver: Sendable {
    public enum Rule: Equatable, Sendable {
        case single, pair, global
    }

    /// Cells to open and cells to flag, both sorted, and the rule that found them.
    public struct Step: Equatable, Sendable {
        public let rule: Rule
        public let open: [Int]
        public let flag: [Int]
    }

    public let field: MinesweeperField
    public private(set) var opened: [Bool]
    public private(set) var flagged: [Bool]
    public private(set) var openedCount = 0
    public private(set) var flagCount = 0
    /// Set when `open` was asked to open a mine (a guess gone wrong, never a deduction).
    public private(set) var hitMine = false
    private let neighbors: [[Int]]

    public init(field: MinesweeperField, opened: some Sequence<Int> = [], flagged: some Sequence<Int> = []) {
        self.field = field
        self.opened = Array(repeating: false, count: field.cellCount)
        self.flagged = Array(repeating: false, count: field.cellCount)
        neighbors = (0..<field.cellCount).map(field.neighbors(of:))
        for i in flagged where !self.flagged[i] {
            self.flagged[i] = true
            flagCount += 1
        }
        for i in opened where !self.opened[i] {
            self.opened[i] = true
            openedCount += 1
        }
    }

    public var isSolved: Bool { openedCount == field.safeCount }

    /// Opens `i` as a player would, opening the area around it when it's a zero.
    public mutating func open(_ i: Int) {
        guard !opened[i], !flagged[i] else { return }
        if field.isMine(i) {
            hitMine = true
            return
        }
        var stack = [i]
        opened[i] = true
        openedCount += 1
        while let c = stack.popLast() {
            guard field.number(at: c) == 0 else { continue }
            for n in neighbors[c] where !opened[n] && !flagged[n] {
                opened[n] = true
                openedCount += 1
                stack.append(n)
            }
        }
    }

    public mutating func flag(_ i: Int) {
        guard !opened[i], !flagged[i] else { return }
        flagged[i] = true
        flagCount += 1
    }

    public mutating func apply(_ step: Step) {
        for i in step.flag { flag(i) }
        for i in step.open { open(i) }
    }

    /// Opens `start`, then applies steps until the board is cleared (true) or
    /// no rule finds anything (false: the rest would need a guess).
    public mutating func solve(from start: Int) -> Bool {
        open(start)
        while !isSolved, !hitMine, let step = nextStep() { apply(step) }
        return isSolved && !hitMine
    }

    /// Whether `field` can be cleared by logic alone after opening `start`.
    public static func solves(_ field: MinesweeperField, from start: Int) -> Bool {
        guard (0..<field.cellCount).contains(start), !field.isMine(start) else { return false }
        var solver = MinesweeperSolver(field: field)
        return solver.solve(from: start)
    }

    // MARK: Deduction

    /// What an open number still says: `mines` of `cells` (its closed, unflagged neighbours) are mines.
    struct Constraint {
        let cells: Set<Int>
        let mines: Int
    }

    func constraints() -> [Constraint] {
        var result: [Constraint] = []
        for i in 0..<field.cellCount where opened[i] {
            let n = field.number(at: i)
            guard n > 0 else { continue }
            var unknown = Set<Int>(), flags = 0
            for c in neighbors[i] {
                if flagged[c] { flags += 1 } else if !opened[c] { unknown.insert(c) }
            }
            if !unknown.isEmpty { result.append(Constraint(cells: unknown, mines: n - flags)) }
        }
        return result
    }

    /// The deductions of the first rule that finds any, without applying them; nil if none does.
    public func nextStep() -> Step? {
        let all = constraints()
        if let step = singles(all) { return step }
        if let step = pairs(all) { return step }
        return global(all)
    }

    private func singles(_ all: [Constraint]) -> Step? {
        var open = Set<Int>(), flag = Set<Int>()
        for c in all {
            if c.mines == 0 { open.formUnion(c.cells) } else if c.mines == c.cells.count { flag.formUnion(c.cells) }
        }
        return Self.step(.single, open, flag)
    }

    private func pairs(_ all: [Constraint]) -> Step? {
        // Which constraints touch each cell, so only overlapping pairs are compared.
        var touching: [Int: [Int]] = [:]
        for (k, c) in all.enumerated() { for cell in c.cells { touching[cell, default: []].append(k) } }
        var open = Set<Int>(), flag = Set<Int>()
        for (ai, a) in all.enumerated() {
            var partners = Set<Int>()
            for cell in a.cells { for k in touching[cell] ?? [] where k != ai { partners.insert(k) } }
            for bi in partners {
                let b = all[bi]
                let shared = a.cells.intersection(b.cells).count
                let aOnly = a.cells.count - shared
                let bOnly = b.cells.subtracting(a.cells)
                guard !bOnly.isEmpty else { continue }
                // Mines in the shared cells: at least what `a` can't fit in its own cells,
                // at most what fits and what both numbers allow.
                let minShared = max(0, a.mines - aOnly)
                let maxShared = min(shared, a.mines, b.mines)
                if b.mines - maxShared == bOnly.count { flag.formUnion(bOnly) }
                if b.mines - minShared == 0 { open.formUnion(bOnly) }
            }
        }
        return Self.step(.pair, open, flag)
    }

    private func global(_ all: [Constraint]) -> Step? {
        let left = field.mines.count - flagCount
        let unknown = (0..<field.cellCount).filter { !opened[$0] && !flagged[$0] }
        guard !unknown.isEmpty else { return nil }
        if left == 0 { return Self.step(.global, Set(unknown), []) }
        if left == unknown.count { return Self.step(.global, [], Set(unknown)) }
        // Numbers that share no cells each hold exactly their count. If those counts
        // add up to every mine left, nothing outside them can be a mine.
        var covered = Set<Int>(), sum = 0
        for c in all.sorted(by: { $0.cells.count < $1.cells.count }) where c.cells.isDisjoint(with: covered) {
            covered.formUnion(c.cells)
            sum += c.mines
        }
        if sum == left {
            let outside = Set(unknown).subtracting(covered)
            if !outside.isEmpty { return Self.step(.global, outside, []) }
        }
        return nil
    }

    private static func step(_ rule: Rule, _ open: Set<Int>, _ flag: Set<Int>) -> Step? {
        open.isEmpty && flag.isEmpty ? nil : Step(rule: rule, open: open.sorted(), flag: flag.sorted())
    }
}
