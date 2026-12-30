import Foundation

/// One tile as the board draws it: where (in cells, so it can sit between two), how big, and its number.
public struct MergeTile: Equatable, Sendable {
    /// Row and column from the top-left; fractional while the tile slides.
    public var row: Double
    public var col: Double
    /// 1 at full size.
    public var scale: Double
    public var value: Int

    public init(row: Double, col: Double, scale: Double = 1, value: Int) {
        self.row = row
        self.col = col
        self.scale = scale
        self.value = value
    }

    /// Every tile of a board standing still.
    public static func tiles(of board: MergeBoard) -> [MergeTile] {
        board.cells.indices.compactMap { i in
            board.cells[i] == 0 ? nil : MergeTile(row: Double(i / MergeBoard.size), col: Double(i % MergeBoard.size),
                                                  value: board.cells[i])
        }
    }
}

/// How one slide plays out on screen. Presentation only: the board has already changed.
///
/// First every tile glides from its old cell to its new one (ease-out). Then each merged tile appears on its
/// cell with a pop (scaled up and back), and the new tile grows in from small, both at once.
public struct MergeAnimation: Equatable, Sendable {
    public static let slideDuration: TimeInterval = 0.1
    public static let popDuration: TimeInterval = 0.12
    public static let appearDuration: TimeInterval = 0.1
    /// How far a merged tile swells at the top of its pop.
    public static let popScale = 0.18
    /// The size a new tile starts at.
    public static let appearScale = 0.1
    public static var duration: TimeInterval { slideDuration + max(popDuration, appearDuration) }

    public var moves: [MergeTileMove]
    /// The new tile after the slide: its cell and value.
    public var spawned: (cell: Int, value: Int)?
    public var elapsed: TimeInterval = 0

    public init(moves: [MergeTileMove], spawned: (cell: Int, value: Int)?) {
        self.moves = moves
        self.spawned = spawned
    }

    public var isFinished: Bool { elapsed >= Self.duration }

    public mutating func advance(by seconds: TimeInterval) {
        elapsed = min(elapsed + max(seconds, 0), Self.duration)
    }

    /// The tiles to draw now, back to front.
    public var tiles: [MergeTile] { tiles(at: elapsed) }

    /// The tiles to draw `t` seconds in, back to front. From `duration` on, exactly the board after the slide.
    public func tiles(at t: TimeInterval) -> [MergeTile] {
        func row(_ cell: Int) -> Double { Double(cell / MergeBoard.size) }
        func col(_ cell: Int) -> Double { Double(cell % MergeBoard.size) }

        if t < Self.slideDuration {
            let p = Self.easeOut(max(t, 0) / Self.slideDuration)
            // Merging tiles on top, so the pair slides over whatever it passes.
            let ordered = moves.filter { !$0.merges } + moves.filter(\.merges)
            return ordered.map { m in
                MergeTile(row: row(m.from) + (row(m.to) - row(m.from)) * p,
                          col: col(m.from) + (col(m.to) - col(m.from)) * p, value: m.value)
            }
        }

        let after = t - Self.slideDuration
        var out = moves.filter { !$0.merges }.map { MergeTile(row: row($0.to), col: col($0.to), value: $0.value) }
        var mergedCells: [Int] = []
        for m in moves where m.merges && !mergedCells.contains(m.to) {
            mergedCells.append(m.to)
            out.append(MergeTile(row: row(m.to), col: col(m.to), scale: Self.pop(after), value: m.value * 2))
        }
        if let spawned {
            out.append(MergeTile(row: row(spawned.cell), col: col(spawned.cell), scale: Self.appear(after),
                                 value: spawned.value))
        }
        return out
    }

    /// 0 → 1, fast at first and settling in.
    static func easeOut(_ x: Double) -> Double {
        let x = min(max(x, 0), 1)
        return 1 - (1 - x) * (1 - x) * (1 - x)
    }

    /// A merged tile's size `t` seconds after the slide: up to 1 + `popScale` halfway, back to 1.
    static func pop(_ t: TimeInterval) -> Double {
        guard t > 0, t < popDuration else { return 1 }
        return 1 + popScale * sin(.pi * t / popDuration)
    }

    /// A new tile's size `t` seconds after the slide: from `appearScale` up to 1 (ease-out).
    static func appear(_ t: TimeInterval) -> Double {
        appearScale + (1 - appearScale) * easeOut(t / appearDuration)
    }

    public static func == (a: MergeAnimation, b: MergeAnimation) -> Bool {
        a.moves == b.moves && a.spawned?.cell == b.spawned?.cell && a.spawned?.value == b.spawned?.value
            && a.elapsed == b.elapsed
    }
}
