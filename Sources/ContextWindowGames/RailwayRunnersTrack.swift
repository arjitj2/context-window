/// What comes down the track in Railway Runners: short set pieces, each built around the moves it asks for.
///
/// Lanes only mean something if you have to change them, so a piece knows which lanes the one before it left open
/// and closes those first. After a few warm-up rows the pieces are dealt from a shuffled bag, so every kind keeps
/// coming and none comes twice in a row, with a breather (just coins) after every three or four.
extension RailwayRunners {
    enum Piece: CaseIterable {
        /// One row of one to three obstacles, to warm up on.
        case row
        /// Walls of trains across two lanes; the open lane is a different one every time.
        case slalom
        /// Long trains on both sides of one lane, with hurdles and gates down it, sometimes switching lane halfway.
        case squeeze
        /// One or two trains, with a hurdle or a gate in every lane they leave open.
        case mixed
        /// Trains driving toward the player, each wave down the lanes the last one left open.
        case oncoming
        /// A ramp up onto a chain of roofs that zigzags across the lanes, and sometimes forks.
        case roofs
        /// Nothing in the way, just coins swinging from lane to lane.
        case breather
    }

    // All times are seconds of running at the speed the piece is met at.

    /// Seconds to reach the hardest, tightest pieces.
    static let rampTime = 25.0
    /// After that the pieces keep closing up, by up to this share, until this many seconds in.
    static let lateSqueeze = 0.12, lateTime = 60.0
    /// Set pieces (and with them gates and ramps) are met from this many seconds in, oncoming trains later.
    static let piecesTime = 8.0, oncomingTime = 20.0
    /// Between warm-up rows.
    static let rowGap = 1.35...1.65
    /// Every lane is clear of trains for at least this long between one wall of trains and the next, to change lanes in.
    static let clearTime = 0.42
    /// From the end of one piece to the start of the next, at first and at the hardest.
    static let restTime = (easy: 0.8, hard: 0.6)
    /// From one wall of a slalom, one row of a mixed piece and one wave of oncoming trains to the next.
    static let wallTime = (easy: 1.25, hard: 0.98), mixedTime = (easy: 1.5, hard: 1.2), waveTime = (easy: 1.2, hard: 0.95)
    /// How far behind the trains' fronts the hurdle or gate in an open lane stands: time to get into the lane first.
    static let entryTime = 0.3
    /// Between the hurdles and gates in a squeeze (a jump lasts 0.5 s, a roll 0.55 s).
    static let squeezeTime = (easy: 0.9, hard: 0.72)
    /// An oncoming train's own speed, as a share of the run's.
    static let oncomingShare = 0.35
    /// A roof run: its first train, the rest, the gap to a next train ahead or diagonally across (jump it), and how
    /// long a next train alongside overlaps the one underfoot (step across).
    static let firstRoof = 1.2...1.5, roofLength = 1.1...1.35, roofGap = 0.12...0.2, roofOverlap = 0.3...0.42
    /// A lane left behind on the roofs stays empty at least this long: too wide to jump, so the way on is across.
    static let roofBreak = 0.72
    /// The two sides of a fork.
    static let forkLength = 2.0...2.4
    /// How hard the run has to be (0...1) for forks, and for a hurdle or gate on any other roof.
    static let forkFrom = 0.5, roofObstacleFrom = 0.8
    static let forkChance = 0.45, straightChance = 0.25, diagonalChance = 0.4, roofObstacleChance = 0.3
    /// Coins on the ground are spread wider than on the roofs, and wider still on the plain side of a fork.
    static let groundCoinSpacing = 50.0, plainCoinSpacing = 90.0
    /// The chance a piece on the ground has a coin trail through it.
    static let trailChance = 0.65

    struct Track {
        /// Where the next piece starts, moving toward the player with the rest of the world.
        var nextZ = 300.0
        /// The pieces laid so far, newest last.
        private(set) var laid: [Piece] = []
        /// The lanes the player can be in at the end of the last piece.
        private(set) var open: Set<Int> = [0, 1, 2]
        private var bag: [Piece] = []
        private var untilBreather = 4
        private var roofRuns = 0
        private var rng: SplitMix64

        /// What the last piece put on the track, for the game to pick up.
        private(set) var obstacles: [Obstacle] = []
        private(set) var coins: [Coin] = []

        // The piece being laid: where it starts, how fast the run is there, and how hard it is (0...1).
        private var start = 0.0, speed = 0.0, difficulty = 0.0, late = 0.0

        init(seed: UInt64) { rng = SplitMix64(seed: seed) }

        /// Lays the next piece, for a run that's `time` seconds in at `speed`.
        mutating func layNext(time: Double, speed now: Double) {
            let met = time + nextZ / now
            lay(met < piecesTime ? .row : pick(met), time: time, speed: now)
        }

        /// Lays `piece` at `nextZ`, and moves `nextZ` past it.
        mutating func lay(_ piece: Piece, time: Double, speed now: Double) {
            // The run is still speeding up at first: the piece is spaced for the speed it's met at.
            let met = time + nextZ / now
            start = nextZ
            speed = min(startSpeed + acceleration * (met + 1), maxSpeed)
            difficulty = min(met / rampTime, 1)
            late = min(max((met - rampTime) / (lateTime - rampTime), 0), 1)
            obstacles = []
            coins = []
            laid.append(piece)
            var end: Double
            switch piece {
            case .row: end = row()
            case .slalom: end = slalom()
            case .squeeze: end = squeeze()
            case .mixed: end = mixed()
            case .oncoming: end = oncoming()
            case .roofs: end = roofs()
            case .breather: end = breather()
            }
            if piece != .row, piece != .breather { end += eased(restTime) }
            nextZ = z(end)
        }

        /// The next piece from the bag, or a breather when one is due.
        private mutating func pick(_ met: Double) -> Piece {
            untilBreather -= 1
            if untilBreather < 0 {
                untilBreather = Int.random(in: 3...4, using: &rng)
                return .breather
            }
            let last = laid.last { $0 != .breather }
            if bag.allSatisfy({ $0 == last }) {
                var more: [Piece] = [.slalom, .squeeze, .mixed, .roofs, .roofs]
                if met >= oncomingTime { more.append(.oncoming) }
                bag += more.shuffled(using: &rng)
            }
            return bag.remove(at: bag.firstIndex { $0 != last } ?? 0)
        }

        // MARK: Helpers

        private func z(_ t: Double) -> Double { start + speed * t }

        private func eased(_ v: (easy: Double, hard: Double)) -> Double {
            (v.easy + (v.hard - v.easy) * difficulty) * (1 - lateSqueeze * late)
        }

        private mutating func random(_ range: ClosedRange<Double>) -> Double { Double.random(in: range, using: &rng) }

        private mutating func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &rng) < p }

        private mutating func train(_ lane: Int, _ from: Double, _ to: Double) {
            obstacles.append(Obstacle(lane: lane, z: z(from), depth: speed * (to - from), kind: .train))
        }

        private mutating func put(_ kind: Kind, _ lane: Int, _ t: Double, base: Double = 0) {
            let depth = kind == .gate ? gateDepth : hurdleDepth
            obstacles.append(Obstacle(lane: lane, z: z(t) - depth / 2, depth: depth, kind: kind, base: base))
        }

        /// The one lane to leave open next: not one the player can already be in, if there's a choice.
        private mutating func nextOpen() -> Int {
            let others = (0..<lanes).filter { !open.contains($0) }
            return others.randomElement(using: &rng) ?? Int.random(in: 0..<lanes, using: &rng)
        }

        /// A coin trail through `path` (times and lanes, in order), straight from each point to the next. It arcs over
        /// the hurdles and dips under the gates at `obstacles` that stand on it.
        private mutating func trail(_ path: [(t: Double, lane: Int)], spacing: Double = groundCoinSpacing) {
            guard let first = path.first, let last = path.last else { return }
            var c = z(first.t)
            while c <= z(last.t) {
                let t = (c - start) / speed
                let next = path.firstIndex { $0.t >= t } ?? path.count - 1
                let a = path[max(next - 1, 0)], b = path[next]
                let along = b.t > a.t ? min(max((t - a.t) / (b.t - a.t), 0), 1) : 0
                let x = laneX(a.lane) + (laneX(b.lane) - laneX(a.lane)) * along
                var y = coinLift
                for o in obstacles where o.kind != .train && abs(laneX(o.lane) - x) < laneWidth / 2 {
                    let off = (c - o.z - o.depth / 2) / speed
                    if o.kind == .hurdle, abs(off) < jumpVelocity / gravity {
                        // The path of a jump that's highest over the hurdle.
                        y += jumpVelocity * jumpVelocity / (2 * gravity) - gravity * off * off / 2
                    } else if o.kind == .gate, abs(off) < rollTime / 2 {
                        y = 1
                    }
                }
                coins.append(Coin(x: x, z: c, y: y))
                c += spacing
            }
        }

        // MARK: On the ground
        //
        // Each returns when it ends: the last train is behind the player, or the last hurdle or gate is.

        private mutating func row() -> Double {
            let gap = random(rowGap)
            let count = chance(0.5) ? 1 : 2
            let blocked = (0..<lanes).shuffled(using: &rng).prefix(count)
            for lane in blocked {
                if chance(0.6) { train(lane, 0, random(0.2...(gap - clearTime))) } else { put(.hurdle, lane, 0) }
            }
            open = Set(0..<lanes).subtracting(blocked)
            if chance(0.5), let lane = open.randomElement(using: &rng) { trail([(gap * 0.3, lane), (gap * 0.75, lane)]) }
            return gap
        }

        private mutating func slalom() -> Double {
            var t = 0.0, path: [(t: Double, lane: Int)] = []
            for _ in 0..<Int.random(in: 3...5, using: &rng) {
                let way = nextOpen()
                let full = eased(wallTime) * random(0.95...1.1) - clearTime
                // One train fills the wall's whole length; the other may be shorter.
                let lengths = [full, full * random(0.45...1)].shuffled(using: &rng)
                for (lane, length) in zip((0..<lanes).filter { $0 != way }, lengths) { train(lane, t, t + length) }
                path += [(t - 0.08, way), (t + full, way)]
                open = [way]
                t += full + clearTime
            }
            if chance(trailChance) { trail(path) }
            return t - clearTime
        }

        private mutating func mixed() -> Double {
            var t = 0.0, path: [(t: Double, lane: Int)] = []
            for _ in 0..<Int.random(in: 2...3, using: &rng) {
                let full = eased(mixedTime) - clearTime
                var ways: Set<Int>
                if chance(0.5) {
                    ways = [nextOpen()]
                } else {
                    // One train, down a lane the player can be in.
                    ways = Set(0..<lanes)
                    if let lane = open.sorted().randomElement(using: &rng) { ways.remove(lane) }
                }
                for lane in 0..<lanes where !ways.contains(lane) { train(lane, t, t + full * random(0.8...1)) }
                var kinds: [Kind] = [.hurdle, .gate].shuffled(using: &rng)
                for lane in ways.sorted() { put(kinds.removeFirst(), lane, t + entryTime) }
                if let lane = ways.sorted().randomElement(using: &rng) { path += [(t - 0.05, lane), (t + full, lane)] }
                open = ways
                t += full + clearTime
            }
            if chance(trailChance) { trail(path) }
            return t - clearTime
        }

        private mutating func squeeze() -> Double {
            let way = nextOpen()
            let apart = eased(squeezeTime)
            var kind: Kind = chance(0.5) ? .hurdle : .gate
            var t = entryTime + 0.2, path: [(t: Double, lane: Int)] = [(0, way)]
            func other(_ k: Kind) -> Kind { k == .hurdle ? .gate : .hurdle }
            if chance(0.5) {
                // Down one lane: a jump and a roll by turns.
                let count = Int.random(in: 2...3, using: &rng)
                for i in 0..<count {
                    if i > 0 { t += apart }
                    put(kind, way, t)
                    kind = other(kind)
                }
                let end = t + 0.35
                for lane in 0..<lanes where lane != way { train(lane, 0, end) }
                path.append((end, way))
                open = [way]
                if chance(trailChance) { trail(path) }
                return end
            }
            // Halfway, the open lane closes and the one beside it opens; the third lane is closed all along.
            let then = way == 1 ? (chance(0.5) ? 0 : 2) : 1
            put(kind, way, t)
            let opens = t + 0.35, closes = opens + 0.5
            t = closes + entryTime
            put(other(kind), then, t)
            let end = t + 0.35
            train(then, 0, opens)
            train(way, closes, end)
            train(3 - way - then, 0, end)
            path += [(opens + 0.1, way), (closes - 0.15, then), (end, then)]
            open = [then]
            if chance(trailChance) { trail(path) }
            return end
        }

        private mutating func oncoming() -> Double {
            let approach = speed * oncomingShare
            var t = 0.0, end = 0.0, path: [(t: Double, lane: Int)] = []
            for _ in 0..<Int.random(in: 3...5, using: &rng) {
                // Down every lane the player can be in, and sometimes one more.
                var closed = open.count == lanes ? [Int.random(in: 0..<lanes, using: &rng)] : open
                if closed.count == 1, chance(0.3 + 0.3 * difficulty),
                   let more = (0..<lanes).filter({ !closed.contains($0) }).randomElement(using: &rng) { closed.insert(more) }
                // The player meets it at `t`: it starts that much farther back, and passes sooner than a parked one.
                let from = z(t) * (speed + approach) / speed
                for lane in closed.sorted() {
                    let depth = speed * random(0.45...0.65)
                    obstacles.append(Obstacle(lane: lane, z: from, depth: depth, kind: .train, approach: approach))
                    // It drives over everything between where it starts and where it's met, so all of that stays clear.
                    end = max(end, (from + depth - start) / speed)
                }
                open = Set(0..<lanes).subtracting(closed)
                if let lane = open.sorted().randomElement(using: &rng) { path += [(t, lane), (t + 0.45, lane)] }
                t += eased(waveTime) * random(0.95...1.1)
            }
            // Coins to follow while the last trains go by.
            if let last = path.last { trail([(last.t, last.lane), (end, last.lane)]) }
            return end - 0.3
        }

        private mutating func breather() -> Double {
            var lane = open.sorted().randomElement(using: &rng) ?? 1, t = 0.25
            var path: [(t: Double, lane: Int)] = [(t, lane)]
            for _ in 0..<Int.random(in: 2...3, using: &rng) {
                t += 0.35
                path.append((t, lane))
                lane = lane == 1 ? (chance(0.5) ? 0 : 2) : 1
                t += 0.2
                path.append((t, lane))
            }
            path.append((t + 0.35, lane))
            trail(path)
            open = [0, 1, 2]
            return t + 0.6
        }

        // MARK: Roofs

        /// A ramp up onto a chain of trains. Most hops go across to the next lane: a step while both trains are
        /// alongside, or a jump to one that starts just past the end. The lane left behind stays empty too long to
        /// jump, so straight on isn't a way out. A fork puts a train on both sides: one with a few coins, one with
        /// more of them and something to jump or roll under. On the ground there's always a way on, too: a train that
        /// would shut the player in has a ramp of its own.
        private mutating func roofs() -> Double {
            struct Roof { var lane: Int, from: Double, to: Double, spacing = coinSpacing, forked = false }
            roofRuns += 1
            let foot = rampLength / speed
            var lane = Int.random(in: 0..<lanes, using: &rng)
            var chain = [Roof(lane: lane, from: foot, to: foot + random(firstRoof))]
            var cameFrom: Int?, straights = 0, forks = 0
            func lastEnd(_ lane: Int) -> Double { chain.last { $0.lane == lane }?.to ?? -.infinity }

            for hop in 0..<Int.random(in: 3...4, using: &rng) {
                let here = chain.count - 1
                if lane == 1, forks == 0, difficulty >= forkFrom, chance(forkChance) {
                    forks += 1
                    let overlap = random(roofOverlap)
                    chain[here].to = max(chain[here].to, max(lastEnd(0), lastEnd(2)) + roofBreak + overlap)
                    let from = chain[here].to - overlap, to = from + random(forkLength)
                    let rich = chance(0.5) ? 0 : 2
                    chain.append(Roof(lane: 2 - rich, from: from, to: to, spacing: plainCoinSpacing, forked: true))
                    chain.append(Roof(lane: rich, from: from, to: to, forked: true))
                    var kinds: [Kind] = [.hurdle, .gate].shuffled(using: &rng)
                    put(kinds.removeFirst(), rich, from + 0.75, base: trainH)
                    if to - from > 2.2 { put(kinds.removeFirst(), rich, from + 1.5, base: trainH) }
                    let back = to - random(roofOverlap)
                    chain.append(Roof(lane: 1, from: back, to: back + random(roofLength)))
                    cameFrom = nil
                    continue
                }
                if hop > 0, straights == 0, chance(straightChance) {
                    straights += 1
                    let from = chain[here].to + random(roofGap)
                    chain.append(Roof(lane: lane, from: from, to: from + random(roofLength)))
                    continue
                }
                let next = lane == 1 ? (cameFrom.map { 2 - $0 } ?? (chance(0.5) ? 0 : 2)) : 1
                let shift = chance(diagonalChance * difficulty) ? random(roofGap) : -random(roofOverlap)
                chain[here].to = max(chain[here].to, lastEnd(next) + roofBreak - shift)
                let from = chain[here].to + shift
                chain.append(Roof(lane: next, from: from, to: from + random(roofLength)))
                cameFrom = lane
                lane = next
            }

            for (i, roof) in chain.enumerated() {
                func covered(_ lane: Int, _ from: Double, _ to: Double) -> Bool {
                    chain.contains { $0.lane == lane && $0.from < to && from < $0.to }
                }
                // Shut in on the ground: a train on every side just before this one's front.
                let shutIn = [roof.lane - 1, roof.lane + 1].filter { (0..<lanes).contains($0) }
                    .allSatisfy { covered($0, roof.from - clearTime, roof.from) }
                let room = !covered(roof.lane, roof.from - foot - 0.3, roof.from - 0.001)
                obstacles.append(Obstacle(lane: roof.lane, z: z(roof.from), depth: speed * (roof.to - roof.from), kind: .train,
                                          ramp: i == 0 || (shutIn && room), chain: roofRuns))
                // Something in the middle of a roof, once in a while, clear of the hops on and off it.
                if i > 0, !roof.forked, difficulty >= roofObstacleFrom, roof.to - roof.from > 1.2, chance(roofObstacleChance) {
                    put(chance(0.5) ? .hurdle : .gate, roof.lane, (roof.from + roof.to) / 2, base: trainH)
                }
            }

            // Coins up the first ramp, then along each roof until the next one starts.
            var c = z(0) + 16
            while c < z(foot) {
                coins.append(Coin(lane: chain[0].lane, z: c, y: trainH * (c - z(0)) / rampLength + coinLift))
                c += coinSpacing
            }
            for roof in chain {
                let until = min(roof.to, chain.filter { $0.from > roof.from }.map(\.from).min() ?? roof.to)
                let end = roof.forked ? roof.to - roofOverlap.lowerBound : until
                roofTrail(roof.lane, from: z(roof.from) + 14, to: z(end) - 8, spacing: roof.spacing)
            }

            // The ground beside the run: a hurdle or a gate every so often, in a lane no train is near.
            let end = chain.map(\.to).max() ?? 0
            var t = foot + 0.4
            while t < end - 0.2 {
                let free = (0..<lanes).filter { lane in
                    !obstacles.contains {
                        $0.kind == .train && $0.lane == lane && $0.z - ($0.ramp ? rampLength : 0) - 40 < z(t)
                            && z(t) < $0.z + $0.depth + 40
                    }
                }
                if let lane = free.randomElement(using: &rng) { put(chance(0.5) ? .gate : .hurdle, lane, t) }
                t += random(0.55...0.8)
            }
            open = [0, 1, 2]
            return end + 0.25   // and down to the track again
        }

        /// Coins along a roof, arcing over its hurdles and dipping under its gates.
        private mutating func roofTrail(_ lane: Int, from: Double, to: Double, spacing: Double) {
            var c = from
            while c < to {
                var y = coinLift
                for o in obstacles where o.base > 0 && o.lane == lane {
                    let off = (c - o.z - o.depth / 2) / speed
                    if o.kind == .hurdle, abs(off) < jumpVelocity / gravity {
                        y += jumpVelocity * jumpVelocity / (2 * gravity) - gravity * off * off / 2
                    } else if o.kind == .gate, abs(off) < rollTime / 2 {
                        y = 1
                    }
                }
                coins.append(Coin(lane: lane, z: c, y: trainH + y))
                c += spacing
            }
        }
    }

    /// Lays pieces until they reach past the far end of the track.
    mutating func fill() {
        while track.nextZ < Self.farZ + 120 { lay() }
    }

    /// Lays one piece (`piece`, or whichever is next) on the track.
    mutating func lay(_ piece: Piece? = nil) {
        if let piece { track.lay(piece, time: time, speed: speed) } else { track.layNext(time: time, speed: speed) }
        obstacles += track.obstacles
        coinsAhead += track.coins
    }
}
