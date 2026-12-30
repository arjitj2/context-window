import Testing
@testable import ContextWindowGames

/// A stand-in for a person at the keys. It sees the game as it was `reaction` seconds ago (less up to 60 ms, which
/// is added back as jitter on every key press), judges what's on screen only (where cars and logs are and which way
/// they're going, whether a warning light is on; never when the next train comes or what's past the next
/// `lookAhead` columns), sometimes takes a gap that's a little tight, and waits to see each hop land before the next.
struct JaywalkHumanPlayer {
    let reaction: Double
    let lookAhead: Int
    private var rng: SplitMix64
    private var seen: [JaywalkAvenue] = []
    private var pending: (key: ArrowKey, at: Double)?
    private var busyUntil = 0.0

    static let jitter = 0.06

    init(reaction: Double, lookAhead: Int, seed: UInt64) {
        self.reaction = reaction
        self.lookAhead = lookAhead
        rng = SplitMix64(seed: seed &* 7919 &+ 17)
    }

    static func novice(seed: UInt64) -> JaywalkHumanPlayer { JaywalkHumanPlayer(reaction: 0.3, lookAhead: 1, seed: seed) }
    static func decent(seed: UInt64) -> JaywalkHumanPlayer { JaywalkHumanPlayer(reaction: 0.2, lookAhead: 2, seed: seed) }

    /// Called before each 1/60 s step.
    mutating func act(_ game: inout JaywalkAvenue) {
        guard !game.isOver else { return }
        guard game.isStarted else { return game.press() }
        seen.append(game)
        if let p = pending, game.time >= p.at {
            game.arrow(p.key)
            pending = nil
            busyUntil = game.time + reaction + JaywalkAvenue.hopTime
        }
        guard pending == nil, game.time >= busyUntil else { return }
        let back = Int(((reaction - Self.jitter) * 60).rounded())
        guard seen.count > back else { return }
        let view = seen[seen.count - 1 - back]
        if seen.count > 120 { seen.removeFirst(seen.count - 120) }
        guard view.hop == nil else { return }
        let delay = Double.random(in: 0...(2 * Self.jitter), using: &rng)
        // How far behind the screen it is by the time the key lands.
        let lag = game.time - view.time + delay
        if let key = decide(view, lag: lag) { pending = (key, game.time + delay) }
    }

    // MARK: Judging the screen

    private var cell: Double { JaywalkAvenue.cell }

    /// Whether standing at (`c`, `y`) looks safe from `t0` to `t1` (times in the view's clock), allowing `margin` s.
    private func looksSafe(_ v: JaywalkAvenue, column c: Int, y: Double, from t0: Double, to t1: Double,
                           margin: Double) -> Bool {
        guard v.columns.indices.contains(c) else { return true }
        let col = v.columns[c]
        let pad = (cell - JaywalkAvenue.playerSize) / 2
        let me = GameShape(.player, x: Double(c) * cell + pad, y: y + pad, w: JaywalkAvenue.playerSize, h: JaywalkAvenue.playerSize)
        switch col.terrain {
        case .grass:
            return true
        case .rails:
            // It sees a warning light or a train; it can't know when the next one comes.
            return !col.isWarning(at: v.time) && col.trainY(at: v.time) == nil
        case .road:
            var t = t0 - margin
            while t <= t1 + margin {
                for m in col.movers {
                    let car = GameShape(.hazard, x: Double(c) * cell + JaywalkAvenue.inset, y: col.moverY(m, at: t),
                                        w: cell - 2 * JaywalkAvenue.inset, h: m.length)
                    if car.intersects(me) { return false }
                }
                t += 0.02
            }
            return true
        case .river:
            // A log under its middle when it lands, carrying it along that log for a while without reaching an end
            // or the edge of the game.
            let center = y + cell / 2
            guard let log = col.movers.first(where: { m in
                let bottom = col.moverY(m, at: t0)
                return center >= bottom + 3 && center <= bottom + m.length - 3
            }) else { return false }
            let ride = max(t1 - t0, 0.6)
            let drifted = center + col.speed * ride
            return drifted > 4 && drifted < GameWorld.height - 4 && log.length > 0
        }
    }

    /// Whether the cell ahead of row `r` in column `c` lets it on toward column `c + 2` (only with two columns of
    /// look-ahead: a novice just looks at the next column).
    private func leadsOn(_ v: JaywalkAvenue, column c: Int, row r: Int) -> Bool {
        guard !v.isBlocked(column: c, row: r) else { return false }
        guard lookAhead >= 2, v.terrain(c) == .grass else { return true }
        var lo = r, hi = r
        while lo > 0, !v.isBlocked(column: c, row: lo - 1) { lo -= 1 }
        while hi < JaywalkAvenue.rows - 1, !v.isBlocked(column: c, row: hi + 1) { hi += 1 }
        return (lo...hi).contains { !v.isBlocked(column: c + 1, row: $0) }
    }

    private func target(_ v: JaywalkAvenue, _ key: ArrowKey) -> (column: Int, y: Double)? {
        var c = v.column, y = v.py
        switch key {
        case .left: c -= 1
        case .right: c += 1
        case .up: y += cell
        case .down: y -= cell
        }
        guard y + cell / 2 >= 0, y + cell / 2 <= GameWorld.height else { return nil }
        if v.terrain(c) != .river {
            y = min(max((y / cell).rounded(), 0), Double(JaywalkAvenue.rows - 1)) * cell
            if v.isBlocked(column: c, row: Int(y / cell)) { return nil }
        }
        return (c, y)
    }

    private mutating func decide(_ v: JaywalkAvenue, lag: Double) -> ArrowKey? {
        let behind = v.px + cell / 2 - v.scroll
        // Pushed by the edge, it takes tighter gaps; otherwise it leaves a little room, and now and then misjudges.
        var margin = Double.random(in: -0.03...0.1, using: &rng)
        if behind < 40 { margin -= 0.05 }
        let land = v.time + lag + JaywalkAvenue.hopTime
        let settle = land + reaction + 0.1

        func safe(_ key: ArrowKey) -> Bool {
            guard let t = target(v, key) else { return false }
            return looksSafe(v, column: t.column, y: t.y, from: v.time + lag, to: settle, margin: margin)
                && (v.terrain(t.column) != .river || looksSafe(v, column: t.column, y: t.y, from: land, to: settle, margin: 0))
        }
        let here = looksSafe(v, column: v.column, y: v.py, from: v.time, to: settle, margin: 0.02)
        let row = Int((v.py / cell).rounded())

        if safe(.right), v.terrain(v.column + 1) == .river || leadsOn(v, column: v.column + 1, row: row) || !here {
            return .right
        }
        if !here {
            for key in [ArrowKey.up, .down, .left] where safe(key) { return key }
            return nil
        }
        // Trees ahead: head up or down the column toward a way on.
        if v.terrain(v.column + 1) == .grass || v.terrain(v.column) == .grass,
           v.terrain(v.column) != .river, !leadsOn(v, column: v.column + 1, row: row) {
            for d in 1..<JaywalkAvenue.rows {
                for r in [row - d, row + d] where r >= 0 && r < JaywalkAvenue.rows {
                    let path = stride(from: row, through: r, by: r > row ? 1 : -1)
                    if path.contains(where: { v.isBlocked(column: v.column, row: $0) }) { continue }
                    if leadsOn(v, column: v.column + 1, row: r) {
                        let key: ArrowKey = r > row ? .up : .down
                        return safe(key) ? key : nil
                    }
                }
            }
        }
        // Waiting by a river at the end its logs drift toward: move toward the middle first.
        if v.terrain(v.column + 1) == .river, v.terrain(v.column) != .river {
            let down = v.columns[v.column + 1].speed < 0
            if down ? row <= 1 : row >= JaywalkAvenue.rows - 2 {
                let key: ArrowKey = down ? .up : .down
                return safe(key) ? key : nil
            }
        }
        // On a log heading for the edge with no way forward: step back or along.
        if v.terrain(v.column) == .river {
            let center = v.py + cell / 2 + v.columns[v.column].speed * 0.8
            if center < 10 || center > GameWorld.height - 10 {
                for key in [ArrowKey.left, .up, .down] where safe(key) { return key }
            }
        }
        return nil
    }
}

struct JaywalkHumanRun {
    var score: Int
    var seconds: Double
}

func playAsHuman(_ player: JaywalkHumanPlayer, seed: UInt64, limit: Double = 120) -> JaywalkHumanRun {
    var player = player
    var game = JaywalkAvenue(seed: seed)
    let dt = 1.0 / 60
    for _ in 0..<Int(limit / dt) {
        player.act(&game)
        game.step(dt: dt)
        if game.isOver { break }
    }
    return JaywalkHumanRun(score: game.score, seconds: game.time)
}

/// A novice's first runs get a fair way down the street (a few dozen columns), but not endlessly far, and are
/// rarely over in the first 8 s.
@Test func jaywalkAvenueANoviceGetsAFairWay() {
    let runs = (1...30 as ClosedRange<UInt64>).map { playAsHuman(.novice(seed: $0), seed: $0) }
    let scores = runs.map(\.score).sorted()
    #expect((20...65).contains(scores[scores.count / 2]))
    #expect(scores[scores.count / 10] >= 8)
    #expect(runs.filter { $0.seconds < 8 }.count <= 3)
}

/// A decent player usually gets twice as far.
@Test func jaywalkAvenueADecentPlayerGetsFurther() {
    let runs = (1...30 as ClosedRange<UInt64>).map { playAsHuman(.decent(seed: $0), seed: $0) }
    let scores = runs.map(\.score).sorted()
    #expect(scores[scores.count / 2] >= 70)
}
