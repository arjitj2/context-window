import Foundation

/// Hop across an endless street seen from above, one cell at a time: → or Space hops forward (to the right), ←
/// back, ↑/↓ a row up or down. The world is a run of columns, each a strip from the top of the game to the bottom:
/// grass with trees in the way, roads with cars driving up or down, rivers with floating logs to ride, and rails
/// where a train blasts through after a blinking warning. The view creeps right on its own, faster over time and
/// faster still when you're far ahead; falling behind its left edge ends the run. The score is the farthest column
/// reached.
///
/// Every column is passable: grass always leaves an open cell next to one you can reach in the column before it,
/// roads keep room between cars, and rivers always have logs coming.
public struct JaywalkAvenue: MiniGame {
    public static let title = "Jaywalk Avenue"
    public var keyHints: [KeyHint] { [KeyHint("→ space", "hop"), KeyHint("↑↓←", "move")] }
    public var usesArrows: Bool { true }

    enum Terrain: Equatable {
        case grass, road, river, rails
    }

    /// A car or a log: `length` long, at `offset` within its column's repeating pattern.
    struct Mover: Equatable {
        var offset: Double
        var length: Double
    }

    struct Column: Equatable {
        var terrain: Terrain
        /// Grass: the rows a tree stands in.
        var blocked: [Bool] = Array(repeating: false, count: JaywalkAvenue.rows)
        /// Roads and rivers: the movers' speed (px/s, up is positive) and the length of the pattern they repeat in,
        /// at least the game's height plus the longest mover, so each one leaves the game before it comes back.
        var speed = 0.0
        var period = 0.0
        var movers: [Mover] = []
        /// Rails: a train comes every `trainEvery` seconds, `trainPhase` into the cycle at the start of the run, up
        /// if `speed` is positive and down otherwise.
        var trainEvery = 0.0
        var trainPhase = 0.0

        /// Where each mover's bottom edge is at time `t` (it covers `y ..< y + length`).
        func moverY(_ m: Mover, at t: Double) -> Double {
            JaywalkAvenue.wrap(m.offset + speed * t, period) - (period - GameWorld.height)
        }

        /// How far into its cycle the rails are at time `t`: the warning blinks for the first `warning` seconds,
        /// then the train passes.
        func trainCycle(at t: Double) -> Double {
            JaywalkAvenue.wrap(t + trainPhase, trainEvery)
        }

        func isWarning(at t: Double) -> Bool {
            terrain == .rails && trainCycle(at: t) < JaywalkAvenue.warning
        }

        /// The train's bottom edge at time `t`, while it's passing (it covers `y ..< y + trainLength`).
        func trainY(at t: Double) -> Double? {
            guard terrain == .rails else { return nil }
            let u = trainCycle(at: t) - JaywalkAvenue.warning
            guard u >= 0, u < JaywalkAvenue.trainPass else { return nil }
            let travelled = u * JaywalkAvenue.trainSpeed
            return speed > 0 ? -JaywalkAvenue.trainLength + travelled : GameWorld.height - travelled
        }
    }

    /// A hop in progress, from one cell (or a spot on a log) to the next.
    struct Hop: Equatable {
        var fromX, fromY, toX, toY: Double
        var elapsed = 0.0
        var horizontal: Bool { fromX != toX }
        var progress: Double { min(elapsed / JaywalkAvenue.hopTime, 1) }
        var x: Double { fromX + (toX - fromX) * progress }
        var y: Double { fromY + (toY - fromY) * progress }
    }

    static let cell = 20.0, rows = 7
    /// The player's square, centered in its cell.
    static let playerSize = 14.0
    /// Seconds per hop.
    static let hopTime = 0.11
    static let startColumn = 3, startRow = 3
    /// Columns at the start with no trees and nothing moving.
    static let openingColumns = 6
    /// Cars and logs are drawn this much narrower than their column on each side, and this much shorter than
    /// their cells at each end.
    static let inset = 2.0
    /// The view moves right this fast (px/s), speeding up to `maxScroll` after about 65 s.
    static let startScroll = 6.0, scrollAcceleration = 0.12, maxScroll = 15.0
    /// Past this far from the left edge (px) the view catches up with the player, `catchUpRate` times the
    /// distance beyond it per second.
    static let catchUpAt = 150.0, catchUpRate = 3.0
    /// Columns to the hardest mix: more roads and rivers, faster cars, fewer and shorter logs, more trees.
    static let rampColumns = 120.0
    /// Rails: the warning light blinks for `warning` s, then a `trainLength` train passes at `trainSpeed`.
    static let warning = 1.0, trainSpeed = 600.0, trainLength = 200.0
    static let trainPass = (GameWorld.height + trainLength) / trainSpeed
    /// The warning light turns on and off this many times a second.
    static let blinkRate = 8.0

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public var score: Int { farthest - Self.startColumn }

    /// The column the player is in (or hopping into).
    private(set) var column = startColumn
    /// The player's bottom edge, on a row (`row * cell`) except while riding a log.
    var py = Double(startRow) * cell
    private(set) var hop: Hop?
    /// An arrow pressed mid-hop, taken as soon as the hop lands.
    private(set) var queued: ArrowKey?
    private(set) var farthest = startColumn
    /// Seconds since the last hop landed (0 while hopping).
    private(set) var standingFor = 0.0
    /// Seconds since the run started; everything that moves is a function of it.
    private(set) var time = 0.0
    /// World x of the view's left edge.
    private(set) var scroll = 0.0
    var columns: [Column] = []
    /// The rows a player can reach in the last column made, coming from the start.
    private var reachable = Array(repeating: true, count: rows)
    private var lastTerrain = Terrain.grass
    /// Roads and rivers alternate direction.
    private var nextUp = true
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        for i in 0..<Self.openingColumns {
            var c = Column(terrain: .grass)
            // A few trees behind the start, none ahead of it.
            if i < Self.startColumn {
                for r in 0..<Self.rows where r != Self.startRow {
                    c.blocked[r] = Double.random(in: 0..<1, using: &rng) < 0.3
                }
            }
            columns.append(c)
        }
        extend()
    }

    static func wrap(_ v: Double, _ p: Double) -> Double {
        let r = v.truncatingRemainder(dividingBy: p)
        return r < 0 ? r + p : r
    }

    /// The player's drawn position (bottom-left of their cell).
    var px: Double { hop?.x ?? Double(column) * Self.cell }
    var drawnY: Double { hop?.y ?? py }

    func terrain(_ c: Int) -> Terrain { columns.indices.contains(c) ? columns[c].terrain : .grass }

    func isBlocked(column c: Int, row r: Int) -> Bool {
        guard r >= 0, r < Self.rows else { return true }
        return columns.indices.contains(c) && columns[c].terrain == .grass && columns[c].blocked[r]
    }

    /// The log under a point in a river column, if any.
    func log(in c: Int, at y: Double) -> Mover? {
        guard columns.indices.contains(c), columns[c].terrain == .river else { return nil }
        let col = columns[c]
        return col.movers.first { m in
            let top = col.moverY(m, at: time)
            return y >= top && y <= top + m.length
        }
    }

    // MARK: Input

    public mutating func press() {
        if isOver { self = JaywalkAvenue(seed: seed &+ 1) }
        guard isStarted else {
            isStarted = true
            return
        }
        move(.right)
    }

    /// → hops forward, ← back, ↑/↓ a row. The first arrow only starts the run; after the run ends, Space restarts.
    public mutating func arrow(_ key: ArrowKey) {
        guard !isOver else { return }
        guard isStarted else {
            isStarted = true
            return
        }
        move(key)
    }

    private mutating func move(_ key: ArrowKey) {
        if hop != nil {
            if queued == nil { queued = key }
            return
        }
        startHop(key)
    }

    /// Starts a hop toward `key`, unless a tree or the top or bottom of the game is in the way.
    private mutating func startHop(_ key: ArrowKey) {
        let fromX = Double(column) * Self.cell
        var target = column, toY = py
        switch key {
        case .left: target -= 1
        case .right: target += 1
        case .up: toY += Self.cell
        case .down: toY -= Self.cell
        }
        let center = toY + Self.cell / 2
        guard center >= 0, center <= GameWorld.height else { return }
        // Off a river, the player lands on a row; on one, wherever the hop takes them.
        if terrain(target) != .river {
            toY = min(max((toY / Self.cell).rounded(), 0), Double(Self.rows - 1)) * Self.cell
            if isBlocked(column: target, row: Int(toY / Self.cell)) { return }
        }
        column = target
        farthest = max(farthest, column)
        standingFor = 0
        hop = Hop(fromX: fromX, fromY: py, toX: Double(target) * Self.cell, toY: toY)
        extend()
    }

    // MARK: Step

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        time += dt
        let speed = min(Self.startScroll + Self.scrollAcceleration * time, Self.maxScroll)
        let ahead = px + Self.cell / 2 - scroll - Self.catchUpAt
        scroll += speed * dt + max(ahead, 0) * Self.catchUpRate * dt

        if var h = hop {
            h.elapsed += dt
            if h.elapsed >= Self.hopTime {
                hop = nil
                py = h.toY
                if terrain(column) == .river, log(in: column, at: py + Self.cell / 2) == nil {
                    isOver = true
                    return
                }
                if let key = queued {
                    queued = nil
                    startHop(key)
                }
            } else {
                hop = h
            }
        } else {
            standingFor += dt
        }
        if hop == nil, terrain(column) == .river {
            py += columns[column].speed * dt
            if log(in: column, at: py + Self.cell / 2) == nil { isOver = true }
        }
        let center = py + Self.cell / 2
        if hop == nil, center < 0 || center > GameWorld.height { isOver = true }
        if isHit { isOver = true }
        if px + Self.cell / 2 < scroll { isOver = true }
        extend()
    }

    /// The player's square right now.
    var playerRect: GameShape {
        let pad = (Self.cell - Self.playerSize) / 2
        return GameShape(.player, x: px + pad, y: drawnY + pad, w: Self.playerSize, h: Self.playerSize)
    }

    /// Whether a car or a train touches the player now. Mid-hop only the column being hopped into counts: a hop
    /// that starts in time gets away from whatever is coming in the column it leaves.
    var isHit: Bool {
        let p = playerRect
        let first = Int((p.x / Self.cell).rounded(.down)), last = Int(((p.x + p.w) / Self.cell).rounded(.down))
        for c in first...last where columns.indices.contains(c) && (hop == nil || c == column) {
            let col = columns[c]
            let x = Double(c) * Self.cell
            switch col.terrain {
            case .road:
                for m in col.movers {
                    let car = GameShape(.hazard, x: x + Self.inset, y: col.moverY(m, at: time), w: Self.cell - 2 * Self.inset,
                                        h: m.length)
                    if car.intersects(p) { return true }
                }
            case .rails:
                if let y = col.trainY(at: time),
                   GameShape(.block, x: x + 1, y: y, w: Self.cell - 2, h: Self.trainLength).intersects(p) { return true }
            case .grass, .river:
                break
            }
        }
        return false
    }

    // MARK: Columns

    /// How far into the ramp the next column is, 0...1.
    private var difficulty: Double {
        min(max(Double(columns.count - Self.openingColumns), 0) / Self.rampColumns, 1)
    }

    /// Makes columns until they reach well past the right edge of the view.
    private mutating func extend() {
        while Double(columns.count) * Self.cell < scroll + GameWorld.width + 4 * Self.cell {
            appendRun()
        }
    }

    /// Makes columns until there are at least `count` (tests look far down the street).
    mutating func makeColumns(_ count: Int) {
        while columns.count < count { appendRun() }
    }

    /// A run of one to a few columns of one kind, never the same kind as the run before it. Rails are always
    /// followed by grass, so there's somewhere to step off the tracks.
    private mutating func appendRun() {
        let d = difficulty
        let weights: [(Terrain, Double)] = [(.grass, 0.45 - 0.15 * d), (.road, 0.35 + 0.05 * d),
                                            (.river, 0.11 + 0.1 * d), (.rails, 0.09 + 0.02 * d)]
        let choices = lastTerrain == .rails ? [(Terrain.grass, 1.0)] : weights.filter { $0.0 != lastTerrain }
        var pick = Double.random(in: 0..<choices.reduce(0) { $0 + $1.1 }, using: &rng)
        var terrain = choices[0].0
        for (t, w) in choices {
            if pick < w { terrain = t; break }
            pick -= w
        }
        let count: Int
        switch terrain {
        case .grass: count = Int.random(in: 1...2, using: &rng)
        case .road: count = Int.random(in: 1...(2 + Int((2 * d).rounded())), using: &rng)
        case .river: count = Int.random(in: 1...(1 + Int(d.rounded())), using: &rng)
        case .rails: count = 1
        }
        for _ in 0..<count { appendColumn(terrain) }
        lastTerrain = terrain
    }

    private mutating func appendColumn(_ terrain: Terrain) {
        let d = difficulty
        var c = Column(terrain: terrain)
        switch terrain {
        case .grass:
            // Trees anywhere, then make sure every stretch of rows you can reach in the column before has a way
            // on, so there are no dead ends.
            let density = 0.12 + 0.18 * d
            for r in 0..<Self.rows { c.blocked[r] = Double.random(in: 0..<1, using: &rng) < density }
            var start = 0
            while start < Self.rows {
                guard reachable[start] else { start += 1; continue }
                var end = start
                while end + 1 < Self.rows, reachable[end + 1] { end += 1 }
                if (start...end).allSatisfy({ c.blocked[$0] }) { c.blocked[Int.random(in: start...end, using: &rng)] = false }
                start = end + 1
            }
            // From each open row you came in on, up and down as far as the trees allow.
            let entries = (0..<Self.rows).filter { reachable[$0] }
            var next = Array(repeating: false, count: Self.rows)
            for r in entries where !c.blocked[r] {
                var a = r
                while a >= 0, !c.blocked[a] { next[a] = true; a -= 1 }
                a = r
                while a < Self.rows, !c.blocked[a] { next[a] = true; a += 1 }
            }
            reachable = next
        case .road:
            c.speed = direction() * Double.random(in: (24 + 36 * d)...(42 + 48 * d), using: &rng)
            (c.period, c.movers) = pattern(lengths: { rng in
                let roll = Double.random(in: 0..<1, using: &rng)
                return roll < 0.55 ? 1 : roll < 0.88 ? 2 : 3
            }, longest: 3, gaps: (65 - 15 * d)...(140 - 35 * d))
            reachable = Array(repeating: true, count: Self.rows)
        case .river:
            // The bank before a river has no trees, so you can walk along it to where the logs line up.
            if let last = columns.indices.last, columns[last].terrain == .grass {
                columns[last].blocked = Array(repeating: false, count: Self.rows)
            }
            c.speed = direction() * Double.random(in: (18 + 12 * d)...(32 + 18 * d), using: &rng)
            let longest = 4 - Int(d.rounded())
            (c.period, c.movers) = pattern(lengths: { rng in Int.random(in: 2...longest, using: &rng) },
                                           longest: 4, gaps: (15 + 15 * d)...(40 + 25 * d))
            reachable = Array(repeating: true, count: Self.rows)
        case .rails:
            c.speed = Bool.random(using: &rng) ? 1 : -1
            c.trainEvery = Double.random(in: (4.5 - 1.5 * d)...(7 - 2 * d), using: &rng)
            c.trainPhase = Double.random(in: 0..<c.trainEvery, using: &rng)
            reachable = Array(repeating: true, count: Self.rows)
        }
        columns.append(c)
    }

    /// The next road or river's direction (+1 up, -1 down), alternating.
    private mutating func direction() -> Double {
        defer { nextUp.toggle() }
        return nextUp ? 1 : -1
    }

    /// Movers `lengths` cells long with `gaps` px between them, repeating every `period` px: at least the game's
    /// height plus the `longest` mover, so each one is out of sight before it wraps around.
    private mutating func pattern(lengths: (inout SplitMix64) -> Int, longest: Int,
                                  gaps: ClosedRange<Double>) -> (Double, [Mover]) {
        let need = GameWorld.height + Double(longest) * Self.cell
        var movers: [Mover] = []
        var at = 0.0
        repeat {
            let length = Double(lengths(&rng)) * Self.cell - 2 * Self.inset
            movers.append(Mover(offset: at, length: length))
            at += length + Double.random(in: gaps, using: &rng)
        } while at < need
        let shift = Double.random(in: 0..<at, using: &rng)
        return (at, movers.map { Mover(offset: $0.offset + shift, length: $0.length) })
    }

    // MARK: Drawing

    public func shapes() -> [GameShape] {
        var out: [GameShape] = []
        let first = max(Int((scroll / Self.cell).rounded(.down)), 0)
        let last = min(Int(((scroll + GameWorld.width) / Self.cell).rounded(.down)), columns.count - 1)
        guard first <= last else { return [] }
        let x = { (c: Int) in Double(c) * Self.cell - scroll }

        // Grass and water as one strip per run of columns, so neighbors don't show seams.
        var c = first
        while c <= last {
            let t = columns[c].terrain
            var end = c
            while end + 1 <= last, columns[end + 1].terrain == t { end += 1 }
            let w = Double(end - c + 1) * Self.cell
            if t == .grass { out.append(GameShape(.ground, x: x(c), y: 0, w: w, h: GameWorld.height)) }
            if t == .river { out.append(GameShape(.accent, x: x(c), y: 0, w: w, h: GameWorld.height)) }
            c = end + 1
        }

        for c in first...last {
            let col = columns[c], left = x(c)
            switch col.terrain {
            case .grass:
                for r in 0..<Self.rows where col.blocked[r] {
                    let y = Double(r) * Self.cell
                    out.append(GameShape(.pathFace, x: left + 2, y: y + 1, w: 16, h: 16))
                    out.append(GameShape(.path, x: left + 4, y: y + 5, w: 12, h: 12))
                }
            case .road:
                // Dashes down the line between two lanes of road.
                if c + 1 < columns.count, columns[c + 1].terrain == .road {
                    var y = 4.0
                    while y < GameWorld.height {
                        out.append(GameShape(.ground, x: left + Self.cell - 1, y: y, w: 2, h: 8))
                        y += 18
                    }
                }
            case .rails:
                var y = 2.0
                while y < GameWorld.height {
                    out.append(GameShape(.ground, x: left + 2, y: y, w: Self.cell - 4, h: 2))
                    y += 8
                }
                out.append(GameShape(.ground, x: left + 5, y: 0, w: 2, h: GameWorld.height))
                out.append(GameShape(.ground, x: left + Self.cell - 7, y: 0, w: 2, h: GameWorld.height))
            case .river:
                for m in col.movers {
                    let y = col.moverY(m, at: time)
                    // A wake in the water behind it, so you can see which way it drifts.
                    let up = col.speed > 0
                    out.append(GameShape(.ground, x: left + 6, y: up ? y - 6 : y + m.length + 3, w: Self.cell - 12, h: 3))
                    out.append(GameShape(.ground, x: left + 8, y: up ? y - 12 : y + m.length + 9, w: Self.cell - 16, h: 3))
                    out.append(GameShape(.pathFace, x: left + Self.inset, y: y, w: Self.cell - 2 * Self.inset, h: m.length))
                    // Rings at the ends.
                    out.append(GameShape(.ground, x: left + 5, y: y + 2, w: Self.cell - 10, h: 3))
                    out.append(GameShape(.ground, x: left + 5, y: y + m.length - 5, w: Self.cell - 10, h: 3))
                }
            }
        }

        // Cars, with a windshield toward the way they're going.
        for c in first...last where columns[c].terrain == .road {
            let col = columns[c], left = x(c)
            for m in col.movers {
                let y = col.moverY(m, at: time)
                out.append(GameShape(.hazard, x: left + Self.inset, y: y, w: Self.cell - 2 * Self.inset, h: m.length))
                let glass = col.speed > 0 ? y + m.length - 8 : y + 4
                out.append(GameShape(.blockFace, x: left + 4, y: glass, w: Self.cell - 8, h: 4))
            }
        }

        out += playerShapes()

        // Trains over everything, and the warning lights at both ends of the rails.
        for c in first...last where columns[c].terrain == .rails {
            let col = columns[c], left = x(c)
            if let y = col.trainY(at: time) {
                out.append(GameShape(.block, x: left + 1, y: y, w: Self.cell - 2, h: Self.trainLength))
                var joint = 48.0
                while joint < Self.trainLength {
                    out.append(GameShape(.blockFace, x: left + 1, y: y + joint, w: Self.cell - 2, h: 3))
                    joint += 50
                }
            }
            let cycle = col.trainCycle(at: time)
            let lit = col.trainY(at: time) != nil
                || (cycle < Self.warning && Int(cycle * Self.blinkRate) % 2 == 0)
            // The lights at the ends are always there; lit, two more show along the tracks, in sight wherever
            // you're looking.
            for y in [1.0, GameWorld.height - 7] {
                out.append(GameShape(lit ? .pickup : .ground, x: left + 4, y: y, w: Self.cell - 8, h: 6))
            }
            if lit {
                for y in [44.0, 90] { out.append(GameShape(.pickup, x: left + 4, y: y, w: Self.cell - 8, h: 6)) }
            }
        }
        return out
    }

    /// The player, stretched along a hop at its middle.
    private func playerShapes() -> [GameShape] {
        var p = playerRect
        p.x -= scroll
        if let h = hop {
            let s = (h.progress * .pi).sinePositive * 3
            if h.horizontal {
                p.x -= s; p.w += 2 * s; p.y += s / 2; p.h -= s
            } else {
                p.y -= s; p.h += 2 * s; p.x += s / 2; p.w -= s
            }
        }
        return [p]
    }
}

private extension Double {
    var sinePositive: Double { max(0, sin(self)) }
}
