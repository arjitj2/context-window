/// Run down three train tracks, seen from behind: ←/→ change track, Space or ↑ jumps, ↓ rolls, and coins add to
/// the score. Trains fill a track and can't be jumped; hurdles can. Every row of obstacles leaves at least one track
/// without a train, and rows are always far enough apart to change tracks between them. Once the run is up to speed,
/// overhead gates come that you roll under, and roof runs: a ramp up onto a chain of trains you can stay on top of,
/// with coins along the roofs, while the ground under them gets busier.
///
/// The world is a flat track with depth `z` (0 at the player, growing away from them) drawn in perspective
/// toward a vanishing point near the top of the game area.
public struct RailwayRunners: MiniGame {
    public static let title = "Railway Runners"
    public var keyHints: [KeyHint] { [KeyHint("←→", "lane"), KeyHint("↑ space", "jump"), KeyHint("↓", "roll")] }
    public var usesArrows: Bool { true }

    enum Kind: Equatable {
        case hurdle, gate, train
    }

    struct Obstacle: Equatable {
        var lane: Int
        /// Depth of the obstacle's near end; it runs back to `z + depth`.
        var z: Double
        var depth: Double
        var kind: Kind
        /// A train only: a ramp runs up to its roof over the `rampLength` in front of it.
        var ramp = false
        /// A train in a roof run: the run's number (1, 2, …); 0 for everything else.
        var chain = 0

        var width: Double {
            switch kind {
            case .hurdle: RailwayRunners.hurdleW
            case .gate: RailwayRunners.gateW
            case .train: RailwayRunners.trainW
            }
        }

        /// The heights it blocks: a hurdle near the ground, a gate's sign overhead (roll under it), a train's
        /// whole side (anything lower than a step below its roof).
        var blocks: Range<Double> {
            switch kind {
            case .hurdle: 0..<RailwayRunners.hurdleH
            case .gate: RailwayRunners.gateBottom..<RailwayRunners.gateTop
            case .train: 0..<(RailwayRunners.trainH - RailwayRunners.step)
            }
        }
    }

    static let lanes = 3, laneWidth = 60.0
    static let playerW = 16.0, playerH = 20.0, playerDepth = 6.0
    /// Rolling, the player is low and wide.
    static let rollW = 18.0, rollH = 9.0, rollTime = 0.55
    static let hurdleW = 44.0, hurdleH = 10.0, hurdleDepth = 8.0
    /// A gate's sign blocks from 16 to 42 above the track: too low to stand under, too high to jump over
    /// (a jump peaks at 37.5), clear of a roll (9 tall) and of a train roof (44).
    static let gateW = 48.0, gateBottom = 16.0, gateTop = 42.0, gateDepth = 8.0
    static let trainW = 46.0, trainH = 44.0
    /// The lit edge along the top of a train's front, and the dark edge across the far end of its roof.
    static let frontLip = 3.0, roofEdge = 3.0
    /// A ramp rises from the track to a train's roof over this much depth.
    static let rampLength = 100.0
    /// The player walks up anything this much higher than their feet (a ramp, a roof met from a ramp);
    /// anything higher is a wall.
    static let step = 4.0
    /// A jump lasts 2 × 300 / 1200 = 0.5 s and peaks at 37.5: well over a hurdle, under a gate's sign and a train's roof.
    static let gravity = 1200.0, jumpVelocity = 300.0
    /// ↓ in the air drops the player at least this fast, into a roll on landing.
    static let slamVelocity = 700.0
    /// Changing one track takes 60 / 500 = 0.12 s.
    static let laneSpeed = 500.0
    /// Depth units per second; the cap is reached after 22.5 s.
    static let startSpeed = 190.0, acceleration = 8.0, maxSpeed = 370.0
    /// Seconds between rows of obstacles at the current speed: from 1.3–1.7 s at the start down to 0.85–1.1 s.
    static let startGap = 1.3...1.7, endGap = 0.85...1.1
    /// Every track is clear of trains for at least this long (s) before the next row, to change tracks in.
    static let clearTime = 0.42
    /// Seconds to reach the hardest mix of rows and the tightest gaps.
    static let rampTime = 25.0
    /// From this many seconds in, rows can have gates and roof runs come.
    static let extrasTime = 8.0
    static let gateChance = 0.4
    /// After a row (never after another roof run), the chance the next thing is a roof run.
    static let roofRunChance = 0.3
    /// A roof run, in seconds of running at the speed it's made at: the first train (the one with the ramp) is
    /// `firstRoof` long and the next two to four `roofLength`. Each one is either in the same lane after a gap you
    /// jump (`roofGap`; a jump lasts 0.5 s), or, from a side lane, in the middle one starting `roofOverlap` before
    /// the last one ends, so you step across while both are under you.
    static let firstRoof = 1.1...1.5, roofLength = 0.9...1.4, roofGap = 0.12...0.22, roofOverlap = 0.35...0.55
    /// Coins: a square `coinSize` wide, every `coinSpacing` in depth, floating `coinLift` above what's under them.
    static let coinSize = 7.0, coinSpacing = 26.0, coinLift = 6.0
    /// Points a coin adds to the score.
    static let coinValue = 5
    /// The chance a row has a short trail of coins on the track, in a lane it leaves free.
    static let groundCoinChance = 0.3

    // Perspective: scale(z) = focal / (focal + z), toward a vanishing point at (vanishX, horizonY).
    static let focal = 200.0, farZ = 640.0, vanishX = GameWorld.width / 2, horizonY = 128.0, baseY = 10.0
    static let tieSpacing = 36.0

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public var score: Int { Int(distance / 10) + coins * Self.coinValue }

    /// The track the player is on or moving to (0 left, 1 middle, 2 right).
    private(set) var lane = 1
    /// Sideways position, 0 at the middle track's center.
    private(set) var x = 0.0
    /// Height of the player's feet above the track.
    private(set) var y = 0.0
    var vy = 0.0
    /// Seconds of roll left; 0 when not rolling.
    private(set) var rolling = 0.0
    /// ↓ was pressed in the air: roll on landing.
    private var rollOnLanding = false
    var obstacles: [Obstacle] = []
    struct Coin: Equatable {
        var lane: Int
        var z: Double
        /// Height of the coin's bottom above the track.
        var y: Double
    }
    var coinsAhead: [Coin] = []
    /// Coins picked up this run.
    private(set) var coins = 0
    /// Roof runs made so far, to number the next one.
    private var roofRuns = 0
    private var lastWasRoofRun = false
    private(set) var speed = startSpeed
    private(set) var time = 0.0
    private var distance = 0.0
    /// Depth of the most recent row's near end, moving toward the player with the rest of the world.
    private var lastRowZ: Double
    /// Depth from the most recent row to the next one, picked before that row is made so its trains can end in time.
    private var nextGap: Double
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        lastRowZ = 300
        nextGap = 0
        nextGap = pickGap()
        spawnRow(at: lastRowZ, gapAhead: nextGap)
        fill()
    }

    static func laneX(_ lane: Int) -> Double { Double(lane - 1) * laneWidth }

    var isRolling: Bool { rolling > 0 }
    var height: Double { isRolling ? Self.rollH : Self.playerH }
    var width: Double { isRolling ? Self.rollW : Self.playerW }

    /// Standing on the track, a ramp or a roof (not rising or falling).
    var isOnSurface: Bool { y <= surface + 0.001 && vy <= 0 }

    /// How far into the ramp the run is, 0...1.
    var difficulty: Double { min(time / Self.rampTime, 1) }

    public mutating func press() {
        if isOver { self = RailwayRunners(seed: seed &+ 1) }
        guard isStarted else {
            isStarted = true
            return
        }
        jump()
    }

    /// ←/→ move one track (also in the air or on a roof), ↑ jumps, ↓ rolls (or, in the air, drops into a roll).
    public mutating func arrow(_ key: ArrowKey) {
        guard isStarted, !isOver else { return }
        switch key {
        case .left: lane = max(lane - 1, 0)
        case .right: lane = min(lane + 1, Self.lanes - 1)
        case .up: jump()
        case .down:
            if isOnSurface {
                rolling = Self.rollTime
            } else {
                vy = min(vy, -Self.slamVelocity)
                rollOnLanding = true
            }
        }
    }

    private mutating func jump() {
        guard isOnSurface else { return }
        vy = Self.jumpVelocity
        rolling = 0
        rollOnLanding = false
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        time += dt
        speed = min(Self.startSpeed + Self.acceleration * time, Self.maxSpeed)
        rolling = max(0, rolling - dt)

        let target = Self.laneX(lane)
        let move = Self.laneSpeed * dt
        x = abs(target - x) <= move ? target : x + (target > x ? move : -move)

        let travel = speed * dt
        distance += travel
        lastRowZ -= travel
        for i in obstacles.indices { obstacles[i].z -= travel }
        obstacles.removeAll { $0.z + $0.depth < -60 }
        for i in coinsAhead.indices { coinsAhead[i].z -= travel }
        coinsAhead.removeAll { $0.z < -20 }
        fill()

        // A ramp under the player lifts them (also stepping onto it from the side); a roof up to a step higher
        // than their feet is walked onto. Otherwise fall when the ground drops away, and land.
        let (floor, onRamp) = underfoot
        if y < floor, onRamp || floor - y <= Self.step + 0.001 {
            y = floor
            vy = max(vy, 0)
        }
        if y > floor || vy > 0 {
            vy -= Self.gravity * dt
            y += vy * dt
            if y <= floor {
                y = floor
                vy = 0
                if rollOnLanding {
                    rolling = Self.rollTime
                    rollOnLanding = false
                }
            }
        }

        let before = coinsAhead.count
        coinsAhead.removeAll(where: touches)
        coins += before - coinsAhead.count

        if obstacles.contains(where: hits) { isOver = true }
    }

    /// Whether the player is touching coin `c` (it's picked up).
    func touches(_ c: Coin) -> Bool {
        abs(c.z - Self.playerDepth / 2) < (Self.coinSize + Self.playerDepth) / 2
            && abs(x - Self.laneX(c.lane)) < (width + Self.coinSize) / 2
            && y < c.y + Self.coinSize && y + height > c.y
    }

    /// Height of what the player stands on: the track, a ramp or a train roof under the middle of their feet.
    var surface: Double { underfoot.height }

    /// The surface under the middle of the player's feet, and whether it's a ramp (which always lifts them).
    private var underfoot: (height: Double, onRamp: Bool) {
        let mid = Self.playerDepth / 2
        var top = 0.0, ramp = false
        for o in obstacles where o.kind == .train && abs(x - Self.laneX(o.lane)) < Self.trainW / 2 {
            if o.z <= mid, mid <= o.z + o.depth {
                if Self.trainH >= top { top = Self.trainH; ramp = false }
            } else if o.ramp, o.z - Self.rampLength <= mid, mid < o.z {
                let h = Self.trainH * (1 - (o.z - mid) / Self.rampLength)
                if h > top { top = h; ramp = true }
            }
        }
        return (top, ramp)
    }

    /// Whether the player is touching `o` right now.
    func hits(_ o: Obstacle) -> Bool {
        o.z < Self.playerDepth && o.z + o.depth > 0
            && abs(x - Self.laneX(o.lane)) < (width + o.width) / 2
            && y < o.blocks.upperBound && y + height > o.blocks.lowerBound
    }

    // MARK: Rows

    /// Adds rows (and, once the run is up to speed, roof runs) until they reach past the far end of the track.
    private mutating func fill() {
        while lastRowZ < Self.farZ + 120 {
            lastRowZ += nextGap
            let run = time >= Self.extrasTime && !lastWasRoofRun
                && Double.random(in: 0..<1, using: &rng) < Self.roofRunChance
            lastWasRoofRun = run
            // A roof run's ramp starts where the row would have; the next row comes a gap after its last train.
            if run { lastRowZ = spawnRoofRun(at: lastRowZ + Self.rampLength) }
            nextGap = pickGap()
            if !run { spawnRow(at: lastRowZ, gapAhead: nextGap) }
        }
    }

    /// A roof run whose first train starts at depth `z`, its ramp in front of it: that train and two to four more
    /// you can stay on top of (see `firstRoof`), with coins up the ramp and along every roof. The lanes beside the
    /// trains get hurdles and gates. Trains in a run only ever step across into the middle lane, so a lane without
    /// a train is always one lane change away on the ground. Returns the depth where the last train ends.
    @discardableResult
    mutating func spawnRoofRun(at z: Double) -> Double {
        let s = speed
        roofRuns += 1
        var lane = Int.random(in: 0..<Self.lanes, using: &rng)
        var chain = [Obstacle(lane: lane, z: z, depth: s * Double.random(in: Self.firstRoof, using: &rng),
                              kind: .train, ramp: true, chain: roofRuns)]
        for _ in 0..<Int.random(in: 2...4, using: &rng) {
            let last = chain[chain.count - 1]
            let end = last.z + last.depth
            let start: Double
            if lane != 1, Double.random(in: 0..<1, using: &rng) < 0.5 {
                lane = 1
                start = end - s * Double.random(in: Self.roofOverlap, using: &rng)
            } else {
                start = end + s * Double.random(in: Self.roofGap, using: &rng)
            }
            chain.append(Obstacle(lane: lane, z: start, depth: s * Double.random(in: Self.roofLength, using: &rng),
                                  kind: .train, chain: roofRuns))
        }
        obstacles += chain

        // Coins up the ramp, then along each roof.
        let first = chain[0]
        var c = first.z - Self.rampLength + 16
        while c < first.z {
            let h = Self.trainH * (1 - (first.z - c) / Self.rampLength)
            coinsAhead.append(Coin(lane: first.lane, z: c, y: h + Self.coinLift))
            c += Self.coinSpacing
        }
        for t in chain {
            var c = t.z + 12
            while c < t.z + t.depth - 10 {
                coinsAhead.append(Coin(lane: t.lane, z: c, y: Self.trainH + Self.coinLift))
                c += Self.coinSpacing
            }
        }

        // The ground beside the run: a hurdle or a gate every half second or so, in a lane no train is near.
        let end = chain.map { $0.z + $0.depth }.max() ?? z
        var g = z + s * 0.4
        while g < end - s * 0.2 {
            let free = (0..<Self.lanes).filter { lane in
                !chain.contains { t in
                    t.lane == lane && t.z - (t.ramp ? Self.rampLength : 0) - 30 < g + Self.gateDepth
                        && g < t.z + t.depth + 30
                }
            }
            if let lane = free.randomElement(using: &rng) {
                let gate = Double.random(in: 0..<1, using: &rng) < 0.5
                obstacles.append(Obstacle(lane: lane, z: g, depth: gate ? Self.gateDepth : Self.hurdleDepth,
                                          kind: gate ? .gate : .hurdle))
            }
            g += s * Double.random(in: 0.45...0.7, using: &rng)
        }
        return end
    }

    private mutating func pickGap() -> Double {
        speed * Double.random(in: Self.gapRange(difficulty: difficulty), using: &rng)
    }

    static func gapRange(difficulty d: Double) -> ClosedRange<Double> {
        let lo = startGap.lowerBound + (endGap.lowerBound - startGap.lowerBound) * d
        let hi = startGap.upperBound + (endGap.upperBound - startGap.upperBound) * d
        return lo...hi
    }

    /// One row at depth `z`: one to three obstacles on different tracks, never more than two trains. Trains
    /// end at least `clearTime` before the next row (`gapAhead` further on), so there's always time to change tracks.
    private mutating func spawnRow(at z: Double, gapAhead gap: Double) {
        let d = difficulty
        let extras = time >= Self.extrasTime
        let roll = Double.random(in: 0..<1, using: &rng)
        let p1 = 0.55 - 0.35 * d, p3 = 0.08 + 0.27 * d
        let count = roll < p1 ? 1 : roll < 1 - p3 ? 2 : 3
        var lanes = Array(0..<Self.lanes)
        lanes.shuffle(using: &rng)
        let longest = gap - speed * Self.clearTime
        var trains = 0
        for lane in lanes.prefix(count) {
            let wantsTrain = Double.random(in: 0..<1, using: &rng) < 0.55
            if wantsTrain, trains < 2, longest >= 40 {
                trains += 1
                let depth = Double.random(in: min(40, longest)...longest, using: &rng)
                obstacles.append(Obstacle(lane: lane, z: z, depth: depth, kind: .train))
            } else if extras, Double.random(in: 0..<1, using: &rng) < Self.gateChance {
                obstacles.append(Obstacle(lane: lane, z: z, depth: Self.gateDepth, kind: .gate))
            } else {
                obstacles.append(Obstacle(lane: lane, z: z, depth: Self.hurdleDepth, kind: .hurdle))
            }
        }
        // Sometimes a short trail of coins on the track in a lane the row leaves free, between it and the next.
        if count < Self.lanes, Double.random(in: 0..<1, using: &rng) < Self.groundCoinChance {
            var c = z + gap * 0.3
            while c < z + gap * 0.7 {
                coinsAhead.append(Coin(lane: lanes[count], z: c, y: Self.coinLift))
                c += Self.coinSpacing
            }
        }
    }

    // MARK: Drawing

    static func scale(_ z: Double) -> Double { focal / (focal + z) }
    static func groundY(_ z: Double) -> Double { horizonY - (horizonY - baseY) * scale(z) }

    /// A rect standing on the track at depth `z`, centered sideways on `x`, `w` wide and `h` tall, raised by `lift`.
    private static func face(_ kind: GameShape.Kind, x: Double, z: Double, w: Double, h: Double, lift: Double = 0) -> GameShape {
        let s = scale(z)
        return GameShape(kind, x: vanishX + (x - w / 2) * s, y: groundY(z) + lift * s, w: w * s, h: h * s)
    }

    public func shapes() -> [GameShape] {
        // Sleepers across each track, scrolling toward the player.
        var out: [GameShape] = []
        let offset = distance.truncatingRemainder(dividingBy: Self.tieSpacing)
        var z = Self.farZ - (Self.farZ + offset).truncatingRemainder(dividingBy: Self.tieSpacing)
        while z > -Self.tieSpacing {
            let s = Self.scale(z)
            for lane in 0..<Self.lanes {
                let w = Self.laneWidth * 0.78 * s
                out.append(GameShape(.ground, x: Self.vanishX + Self.laneX(lane) * s - w / 2, y: Self.groundY(z),
                                     w: w, h: max(1, 3 * s)))
            }
            z -= Self.tieSpacing
        }

        // Everything standing on the track, far to near, so nearer things cover farther ones.
        var standing: [(z: Double, shapes: [GameShape])] = []
        for o in obstacles where o.z - (o.ramp ? Self.rampLength : 0) < Self.farZ {
            standing += Self.pieces(of: o)
        }
        for c in coinsAhead where c.z < Self.farZ {
            standing.append((c.z, [Self.face(.pickup, x: Self.laneX(c.lane), z: c.z, w: Self.coinSize, h: Self.coinSize,
                                             lift: c.y)]))
        }
        var player: [GameShape] = []
        let floor = surface
        if y > floor + 1 { player.append(GameShape(.ground, x: Self.vanishX + x - 7, y: Self.baseY + floor - 1, w: 14, h: 2)) }
        player.append(GameShape(.player, x: Self.vanishX + x - width / 2, y: Self.baseY + y, w: width, h: height))
        standing.append((Self.playerDepth / 2, player))
        for item in standing.sorted(by: { $0.z > $1.z }) { out += item.shapes }
        return out
    }

    /// An obstacle as depth-sorted pieces. A hurdle is two posts and a low bar; a gate is two tall posts and a
    /// sign overhead; a train is its body, built from slices back to front so it reads as a box running into the
    /// distance, then its front with a windshield. A ramp is slices rising toward the train's roof.
    private static func pieces(of o: Obstacle) -> [(z: Double, shapes: [GameShape])] {
        let cx = laneX(o.lane)
        switch o.kind {
        case .hurdle:
            let z = o.z + o.depth / 2
            return [(z, [
                face(.hazard, x: cx - hurdleW / 2 + 2, z: z, w: 4, h: hurdleH),
                face(.hazard, x: cx + hurdleW / 2 - 2, z: z, w: 4, h: hurdleH),
                face(.hazard, x: cx, z: z, w: hurdleW, h: 4, lift: hurdleH - 4),
            ])]
        case .gate:
            let z = o.z + o.depth / 2
            return [(z, [
                face(.hazard, x: cx - gateW / 2 + 2, z: z, w: 4, h: gateTop),
                face(.hazard, x: cx + gateW / 2 - 2, z: z, w: 4, h: gateTop),
                face(.hazard, x: cx, z: z, w: gateW, h: gateTop - gateBottom, lift: gateBottom),
                face(.ground, x: cx, z: z, w: gateW - 10, h: 4, lift: (gateBottom + gateTop) / 2 - 2),
            ])]
        case .train:
            var out: [(z: Double, shapes: [GameShape])] = []
            let near = max(o.z, -40)
            var z = min(o.z + o.depth, farZ)
            while z > near {
                var slice = [face(.block, x: cx, z: z, w: trainW, h: trainH)]
                // The far end of the roof gets a dark edge, so you can see from on top where it stops.
                if z == o.z + o.depth { slice.append(face(.blockFace, x: cx, z: z, w: trainW, h: roofEdge, lift: trainH - roofEdge)) }
                out.append((z, slice))
                z -= 8
            }
            if o.z >= -40 {
                // The front is shaded darker than the body and roof, with a lit edge along its top, so from a roof
                // the next train's front stands out against the roof underfoot.
                out.append((near, [
                    face(.blockFace, x: cx, z: near, w: trainW, h: trainH),
                    face(.block, x: cx, z: near, w: trainW, h: frontLip, lift: trainH - frontLip),
                    face(.ground, x: cx, z: near, w: trainW - 12, h: 9, lift: trainH - 15),
                    face(.accent, x: cx - trainW / 2 + 7, z: near, w: 5, h: 4, lift: 6),
                    face(.accent, x: cx + trainW / 2 - 7, z: near, w: 5, h: 4, lift: 6),
                ]))
            }
            if o.ramp {
                // Back to front, so each lower slice covers the taller one behind it: a slope up to the roof.
                var rz = min(o.z - 0.01, farZ)
                let start = max(o.z - rampLength, -40)
                while rz > start {
                    let h = trainH * (1 - (o.z - rz) / rampLength)
                    out.append((rz, [face(.pathFace, x: cx, z: rz, w: trainW - 6, h: max(h, 1)),
                                     face(.path, x: cx, z: rz, w: trainW - 6, h: 1.5, lift: max(h - 1.5, 0))]))
                    rz -= 6
                }
            }
            return out
        }
    }
}
