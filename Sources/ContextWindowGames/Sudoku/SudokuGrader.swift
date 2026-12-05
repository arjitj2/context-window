/// A human solving technique the grader can apply.
public enum SudokuTechnique: CaseIterable, Sendable {
    /// A cell with one candidate left takes it.
    case nakedSingle
    /// A digit with one possible cell in a row, column or box goes there.
    case hiddenSingle
    /// Pointing and claiming: a digit confined to one line within a box (or to
    /// one box within a line) is removed from the rest of that line (or box).
    case lockedCandidates
    /// Two cells of a unit with the same two candidates remove them from the rest of the unit.
    case nakedPair
    /// Two digits confined to the same two cells of a unit remove every other candidate there.
    case hiddenPair
    /// Three cells of a unit whose candidates together are three digits remove them from the rest of the unit.
    case nakedTriple
    /// Three digits confined to the same three cells of a unit remove every other candidate there.
    case hiddenTriple
    /// A digit confined to the same two columns in two rows (or the same two
    /// rows in two columns) is removed from the rest of those columns (or rows).
    case xWing
    /// A two-candidate cell XY sees an XZ cell and a YZ cell: whichever it
    /// takes, one of them is Z, so a cell seeing both can't be Z.
    case xyWing
    /// X-wing with three rows and three columns.
    case swordfish
}

/// One deduction: the technique, the digit it's about (singles, locked
/// candidates, X-wing, swordfish; Z for an XY-wing), the unit it works in
/// (0–8 rows, 9–17 columns, 18–26 boxes; the pivot's box for an XY-wing) and
/// the cells that make the pattern.
public struct SudokuStep: Equatable, Sendable {
    public let technique: SudokuTechnique
    public let digit: Int?
    public let unit: Int?
    public let cells: [Int]
}

/// Grades puzzles by the techniques a human needs: a candidate-elimination
/// solver that repeatedly applies only the allowed techniques until stuck.
///
/// The ladder: easy = `singles`; medium = `medium` (adds locked candidates and
/// naked/hidden pairs); hard = `hard` (adds naked/hidden triples, X-wing,
/// XY-wing and swordfish). Anything these can't finish is beyond hard.
public enum SudokuGrader {
    public static let singles: Set<SudokuTechnique> = [.nakedSingle, .hiddenSingle]
    public static let medium: Set<SudokuTechnique> = singles.union([.lockedCandidates, .nakedPair, .hiddenPair])
    public static let hard: Set<SudokuTechnique> = Set(SudokuTechnique.allCases)
    /// Every technique the grader knows (the same as `hard`).
    public static let all: Set<SudokuTechnique> = hard

    /// True when applying only `techniques` fills every cell.
    public static func isSolvable(_ grid: SudokuGrid, with techniques: Set<SudokuTechnique>) -> Bool {
        solve(grid, with: techniques) != nil
    }

    /// The grid filled by applying only `techniques`, or nil when they get stuck.
    public static func solve(_ grid: SudokuGrid, with techniques: Set<SudokuTechnique>) -> SudokuGrid? {
        guard var board = Board(grid) else { return nil }
        // Cheapest technique first; after any progress, start again from the cheapest.
        let order = SudokuTechnique.allCases.filter(techniques.contains)
        while !board.isSolved {
            var progressed = false
            for technique in order {
                switch board.apply(technique) {
                case .contradiction: return nil
                case .progress: progressed = true
                case .stuck: continue
                }
                break
            }
            if !progressed { return nil }
        }
        return SudokuGrid(cells: board.cells)
    }

    /// `.easy` if singles solve it, `.medium` if the medium techniques do,
    /// `.hard` if the hard ones do, and nil when it is beyond hard (it needs
    /// chains, or trial and error).
    public static func level(of grid: SudokuGrid) -> SudokuLevel? {
        if isSolvable(grid, with: singles) { return .easy }
        if isSolvable(grid, with: medium) { return .medium }
        if isSolvable(grid, with: hard) { return .hard }
        return nil
    }

    /// The first deduction `techniques` make on `grid` (with candidates worked
    /// out from its digits alone), trying them cheapest first. Nil when none
    /// applies, or the grid breaks a rule.
    public static func firstStep(_ grid: SudokuGrid, with techniques: Set<SudokuTechnique> = all) -> SudokuStep? {
        guard let board = Board(grid), !board.hasContradiction else { return nil }
        return board.firstStep(with: techniques)
    }

    enum Step { case progress, stuck, contradiction }

    /// Placed digits plus a candidate bitmask per cell (bit d = digit d; 0 for filled cells).
    /// Each technique makes at most one deduction (one placement, or the
    /// eliminations of one pattern) per call.
    struct Board {
        var cells: [Int]
        var cands: [Int]
        /// Empty cells left.
        private(set) var open = 81
        /// Set once an empty cell has lost every candidate.
        private(set) var hasContradiction = false
        /// What the last technique that made progress found.
        private(set) var lastStep: SudokuStep?

        init?(_ grid: SudokuGrid) {
            cells = Array(repeating: 0, count: 81)
            cands = Array(repeating: 0b11_1111_1110, count: 81)
            for i in 0..<81 where grid[i] != 0 {
                guard cands[i] & (1 << grid[i]) != 0 else { return nil }
                place(i, grid[i])
            }
        }

        /// An all-empty board with the given candidates per cell (for tests).
        init(candidates: [Set<Int>]) {
            precondition(candidates.count == 81)
            cells = Array(repeating: 0, count: 81)
            cands = candidates.map { $0.reduce(0) { $0 | (1 << $1) } }
            hasContradiction = cands.contains(0)
        }

        func candidates(_ i: Int) -> Set<Int> { Set((1...9).filter { cands[i] & (1 << $0) != 0 }) }

        var isSolved: Bool { open == 0 }

        mutating func place(_ i: Int, _ d: Int) {
            cells[i] = d
            cands[i] = 0
            open -= 1
            for p in SudokuGrid.peers(of: i) where cands[p] & (1 << d) != 0 {
                cands[p] &= ~(1 << d)
                if cands[p] == 0 { hasContradiction = true }
            }
        }

        /// Removes `mask` from cell `i`; true if anything was removed.
        mutating func eliminate(_ mask: Int, from i: Int) -> Bool {
            guard cells[i] == 0, cands[i] & mask != 0 else { return false }
            cands[i] &= ~mask
            if cands[i] == 0 { hasContradiction = true }
            return true
        }

        /// The first deduction `techniques` make, cheapest first, without changing this board.
        func firstStep(with techniques: Set<SudokuTechnique> = SudokuGrader.all) -> SudokuStep? {
            for technique in SudokuTechnique.allCases where techniques.contains(technique) {
                var copy = self
                switch copy.apply(technique) {
                case .progress: return copy.lastStep
                case .contradiction: return nil
                case .stuck: continue
                }
            }
            return nil
        }

        private mutating func found(_ technique: SudokuTechnique, digit: Int? = nil, unit: Int? = nil, cells: [Int]) {
            lastStep = SudokuStep(technique: technique, digit: digit, unit: unit, cells: cells)
        }

        mutating func apply(_ technique: SudokuTechnique) -> Step {
            let changed: Bool
            switch technique {
            case .nakedSingle: changed = nakedSingle()
            case .hiddenSingle: changed = hiddenSingle()
            case .lockedCandidates: changed = lockedCandidates()
            case .nakedPair: changed = nakedPair()
            case .hiddenPair: changed = hiddenPair()
            case .nakedTriple: changed = nakedTriple()
            case .hiddenTriple: changed = hiddenTriple()
            case .xWing: changed = fish(size: 2)
            case .xyWing: changed = xyWing()
            case .swordfish: changed = fish(size: 3)
            }
            if hasContradiction { return .contradiction }
            return changed ? .progress : .stuck
        }

        mutating func nakedSingle() -> Bool {
            for i in 0..<81 where cells[i] == 0 && cands[i].nonzeroBitCount == 1 {
                found(.nakedSingle, digit: cands[i].trailingZeroBitCount, unit: 18 + SudokuGrid.box(i), cells: [i])
                place(i, cands[i].trailingZeroBitCount)
                return true
            }
            return false
        }

        mutating func hiddenSingle() -> Bool {
            for (u, unit) in SudokuGrid.units.enumerated() {
                // Digits with exactly one spot in the unit (placed digits have none).
                var once = 0, more = 0
                for i in unit {
                    more |= once & cands[i]
                    once = (once | cands[i]) & ~more
                }
                guard once != 0 else { continue }
                for i in unit where cands[i] & once != 0 {
                    found(.hiddenSingle, digit: (cands[i] & once).trailingZeroBitCount, unit: u, cells: [i])
                    place(i, (cands[i] & once).trailingZeroBitCount)
                    return true
                }
            }
            return false
        }

        mutating func lockedCandidates() -> Bool {
            for d in 1...9 {
                let bit = 1 << d
                // Pointing: within a box, the digit sits on one row or column.
                for b in 0..<9 {
                    var rows = 0, cols = 0
                    let spots = SudokuGrid.units[18 + b].filter { cands[$0] & bit != 0 }
                    for i in spots {
                        rows |= 1 << SudokuGrid.row(i)
                        cols |= 1 << SudokuGrid.col(i)
                    }
                    if rows.nonzeroBitCount == 1, cols.nonzeroBitCount >= 2,
                       clear(bit, from: SudokuGrid.units[rows.trailingZeroBitCount], outsideBox: b) {
                        found(.lockedCandidates, digit: d, unit: 18 + b, cells: spots)
                        return true
                    }
                    if cols.nonzeroBitCount == 1, rows.nonzeroBitCount >= 2,
                       clear(bit, from: SudokuGrid.units[9 + cols.trailingZeroBitCount], outsideBox: b) {
                        found(.lockedCandidates, digit: d, unit: 18 + b, cells: spots)
                        return true
                    }
                }
                // Claiming: within a row or column, the digit sits in one box.
                for line in 0..<18 {
                    var boxes = 0, count = 0
                    for i in SudokuGrid.units[line] where cands[i] & bit != 0 {
                        boxes |= 1 << SudokuGrid.box(i)
                        count += 1
                    }
                    guard count >= 2, boxes.nonzeroBitCount == 1 else { continue }
                    var changed = false
                    for i in SudokuGrid.units[18 + boxes.trailingZeroBitCount] {
                        let onLine = line < 9 ? SudokuGrid.row(i) == line : SudokuGrid.col(i) == line - 9
                        if !onLine, eliminate(bit, from: i) { changed = true }
                    }
                    if changed {
                        found(.lockedCandidates, digit: d, unit: line,
                              cells: SudokuGrid.units[line].filter { cands[$0] & bit != 0 })
                        return true
                    }
                }
            }
            return false
        }

        /// Removes `bit` from the cells of `line` outside box `b`; true if anything was removed.
        private mutating func clear(_ bit: Int, from line: [Int], outsideBox b: Int) -> Bool {
            var changed = false
            for i in line where SudokuGrid.box(i) != b {
                if eliminate(bit, from: i) { changed = true }
            }
            return changed
        }

        mutating func nakedPair() -> Bool {
            for (u, unit) in SudokuGrid.units.enumerated() {
                let pairs = unit.filter { cells[$0] == 0 && cands[$0].nonzeroBitCount == 2 }
                for (n, a) in pairs.enumerated() {
                    for b in pairs[(n + 1)...] where cands[a] == cands[b] {
                        let mask = cands[a]
                        var changed = false
                        for i in unit where i != a && i != b {
                            if eliminate(mask, from: i) { changed = true }
                        }
                        if changed {
                            found(.nakedPair, unit: u, cells: [a, b])
                            return true
                        }
                    }
                }
            }
            return false
        }

        mutating func hiddenPair() -> Bool {
            for (u, unit) in SudokuGrid.units.enumerated() {
                // Positions of each unplaced digit that has exactly two spots.
                var twoSpots: [(digit: Int, spots: [Int])] = []
                for d in 1...9 {
                    let spots = unit.filter { cands[$0] & (1 << d) != 0 }
                    if spots.count == 2 { twoSpots.append((d, spots)) }
                }
                for (n, x) in twoSpots.enumerated() {
                    for y in twoSpots[(n + 1)...] where x.spots == y.spots {
                        let keep = (1 << x.digit) | (1 << y.digit)
                        var changed = false
                        for i in x.spots {
                            if eliminate(~keep & 0b11_1111_1110, from: i) { changed = true }
                        }
                        if changed {
                            found(.hiddenPair, unit: u, cells: x.spots)
                            return true
                        }
                    }
                }
            }
            return false
        }

        mutating func nakedTriple() -> Bool {
            for (u, unit) in SudokuGrid.units.enumerated() {
                let open = unit.filter { cells[$0] == 0 && (2...3).contains(cands[$0].nonzeroBitCount) }
                for trio in Self.subsets[3][open.count] {
                    let mask = cands[open[trio[0]]] | cands[open[trio[1]]] | cands[open[trio[2]]]
                    guard mask.nonzeroBitCount == 3 else { continue }
                    var changed = false
                    for i in unit where i != open[trio[0]] && i != open[trio[1]] && i != open[trio[2]] {
                        if eliminate(mask, from: i) { changed = true }
                    }
                    if changed {
                        found(.nakedTriple, unit: u, cells: trio.map { open[$0] })
                        return true
                    }
                }
            }
            return false
        }

        mutating func hiddenTriple() -> Bool {
            for (u, unit) in SudokuGrid.units.enumerated() {
                // Unplaced digits with two or three spots, as a bitmask of unit positions.
                var spots: [(digit: Int, where: Int)] = []
                for d in 1...9 {
                    var at = 0
                    for (k, i) in unit.enumerated() where cands[i] & (1 << d) != 0 { at |= 1 << k }
                    if (2...3).contains(at.nonzeroBitCount) { spots.append((d, at)) }
                }
                for trio in Self.subsets[3][spots.count] {
                    let at = spots[trio[0]].where | spots[trio[1]].where | spots[trio[2]].where
                    guard at.nonzeroBitCount == 3 else { continue }
                    let keep = (1 << spots[trio[0]].digit) | (1 << spots[trio[1]].digit) | (1 << spots[trio[2]].digit)
                    var changed = false
                    for (k, i) in unit.enumerated() where at & (1 << k) != 0 {
                        if eliminate(~keep & 0b11_1111_1110, from: i) { changed = true }
                    }
                    if changed {
                        found(.hiddenTriple, unit: u, cells: unit.indices.filter { at & (1 << $0) != 0 }.map { unit[$0] })
                        return true
                    }
                }
            }
            return false
        }

        /// X-wing (`size` 2) and swordfish (`size` 3): `size` rows whose spots
        /// for a digit all fall in the same `size` columns remove it from the
        /// rest of those columns; then the same with rows and columns swapped.
        mutating func fish(size: Int) -> Bool {
            let rows = Array(SudokuGrid.units[0..<9]), cols = Array(SudokuGrid.units[9..<18])
            for d in 1...9 {
                let bit = 1 << d
                for (base, cover) in [(rows, cols), (cols, rows)] {
                    // For each base line, the cover lines holding the digit, as a bitmask.
                    var lines: [(line: Int, covers: Int)] = []
                    for (n, line) in base.enumerated() {
                        var covers = 0
                        for (k, i) in line.enumerated() where cands[i] & bit != 0 { covers |= 1 << k }
                        if (2...size).contains(covers.nonzeroBitCount) { lines.append((n, covers)) }
                    }
                    for set in Self.subsets[size][lines.count] {
                        var covers = 0, baseLines = 0
                        for n in set {
                            covers |= lines[n].covers
                            baseLines |= 1 << lines[n].line
                        }
                        guard covers.nonzeroBitCount == size else { continue }
                        var changed = false
                        for k in 0..<9 where covers & (1 << k) != 0 {
                            for (n, i) in cover[k].enumerated() where baseLines & (1 << n) == 0 {
                                if eliminate(bit, from: i) { changed = true }
                            }
                        }
                        if changed {
                            // The pattern: the digit's spots in the base lines.
                            let corners = set.flatMap { base[lines[$0].line] }.filter { cands[$0] & bit != 0 }
                            found(size == 2 ? .xWing : .swordfish, digit: d, cells: corners.sorted())
                            return true
                        }
                    }
                }
            }
            return false
        }

        mutating func xyWing() -> Bool {
            let pairs = (0..<81).filter { cells[$0] == 0 && cands[$0].nonzeroBitCount == 2 }
            for pivot in pairs {
                let pivotPeers = Set(SudokuGrid.peers(of: pivot))
                let wings = pairs.filter { pivotPeers.contains($0) && (cands[$0] & cands[pivot]).nonzeroBitCount == 1 }
                for (n, a) in wings.enumerated() {
                    for b in wings[(n + 1)...] {
                        // a = XZ and b = YZ: they share Z and none of the pivot's X/Y together.
                        let z = cands[a] & cands[b] & ~cands[pivot]
                        guard z.nonzeroBitCount == 1, (cands[a] | cands[b]) & cands[pivot] == cands[pivot] else { continue }
                        let bPeers = Set(SudokuGrid.peers(of: b))
                        var changed = false
                        for i in SudokuGrid.peers(of: a) where i != b && i != pivot && bPeers.contains(i) {
                            if eliminate(z, from: i) { changed = true }
                        }
                        if changed {
                            found(.xyWing, digit: z.trailingZeroBitCount, unit: 18 + SudokuGrid.box(pivot), cells: [pivot, a, b])
                            return true
                        }
                    }
                }
            }
            return false
        }

        /// `subsets[k][n]`: every `k`-element subset of `0..<n` (k ≤ 3, n ≤ 9), in order.
        static let subsets: [[[[Int]]]] = (0...3).map { k in (0...9).map { n in combinations(Array(0..<n), k) } }

        /// Every `k`-element subset of `items`, in order.
        static func combinations(_ items: [Int], _ k: Int) -> [[Int]] {
            guard k > 0 else { return [[]] }
            guard items.count >= k else { return [] }
            var out: [[Int]] = []
            for (n, first) in items.enumerated() {
                for rest in combinations(Array(items[(n + 1)...]), k - 1) { out.append([first] + rest) }
            }
            return out
        }
    }
}
