/// Run down three train tracks, seen from behind: ←/→ change track, Space jumps.
/// Trains fill a track and can't be jumped; hurdles can. Every row of obstacles leaves at least one track
/// without a train, and rows are always far enough apart to change tracks between them. Speed grows over time.
///
/// The world is a flat track with depth `z` (0 at the player, growing away from them) drawn in perspective
/// toward a vanishing point near the top of the game area.
public struct Rails: MiniGame {
    public static let title = "Rails"
    public var keyHints: [KeyHint] { [KeyHint("←→", "track"), KeyHint("space", "jump")] }
    public var steers: Bool { true }

    enum Kind: Equatable {
        case hurdle, train
    }

    struct Obstacle: Equatable {
        var lane: Int
        /// Depth of the obstacle's near end; it runs back to `z + depth`.
        var z: Double
        var depth: Double
        var kind: Kind

        var width: Double { kind == .train ? Rails.trainW : Rails.hurdleW }
        var height: Double { kind == .train ? Rails.trainH : Rails.hurdleH }
    }

    static let lanes = 3, laneWidth = 60.0
    static let playerW = 16.0, playerH = 20.0, playerDepth = 6.0
    static let hurdleW = 44.0, hurdleH = 10.0, hurdleDepth = 8.0
    static let trainW = 46.0, trainH = 40.0
    /// A jump lasts 2 × 300 / 1200 = 0.5 s and peaks at 37.5: well over a hurdle, well under a train.
    static let gravity = 1200.0, jumpVelocity = 300.0
    /// Changing one track takes 60 / 500 = 0.12 s.
    static let laneSpeed = 500.0
    /// Depth units per second; the cap is reached after 45 s.
    static let startSpeed = 150.0, acceleration = 4.0, maxSpeed = 330.0
    /// Seconds between rows of obstacles at the current speed: from 1.4–1.9 s at the start down to 0.9–1.2 s.
    static let startGap = 1.4...1.9, endGap = 0.9...1.2
    /// Every track is clear of trains for at least this long (s) before the next row, to change tracks in.
    static let clearTime = 0.42
    /// Seconds to reach the hardest mix of rows and the tightest gaps.
    static let rampTime = 45.0

    // Perspective: scale(z) = focal / (focal + z), toward a vanishing point at (vanishX, horizonY).
    static let focal = 200.0, farZ = 640.0, vanishX = GameWorld.width / 2, horizonY = 128.0, baseY = 10.0
    static let tieSpacing = 36.0

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public var score: Int { Int(distance / 10) }

    /// The track the player is on or moving to (0 left, 1 middle, 2 right).
    private(set) var lane = 1
    /// Sideways position, 0 at the middle track's center.
    private(set) var x = 0.0
    /// Height above the track.
    private(set) var y = 0.0
    var vy = 0.0
    var obstacles: [Obstacle] = []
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
        lastRowZ = 260
        nextGap = 0
        nextGap = pickGap()
        spawnRow(at: lastRowZ, gapAhead: nextGap)
        fill()
    }

    static func laneX(_ lane: Int) -> Double { Double(lane - 1) * laneWidth }

    var isOnGround: Bool { y <= 0 && vy <= 0 }

    /// How far into the ramp the run is, 0...1.
    var difficulty: Double { min(time / Self.rampTime, 1) }

    public mutating func press() {
        if isOver { self = Rails(seed: seed &+ 1) }
        guard isStarted else {
            isStarted = true
            return
        }
        if isOnGround { vy = Self.jumpVelocity }
    }

    /// ←/→ moves one track (-1 left, +1 right), also in mid-air or while still moving to another track.
    public mutating func steer(_ direction: Int) {
        guard isStarted, !isOver else { return }
        lane = min(max(lane + direction.signum(), 0), Self.lanes - 1)
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        time += dt
        speed = min(Self.startSpeed + Self.acceleration * time, Self.maxSpeed)

        if !isOnGround {
            vy -= Self.gravity * dt
            y += vy * dt
            if y <= 0 { y = 0; vy = 0 }
        }
        let target = Self.laneX(lane)
        let move = Self.laneSpeed * dt
        x = abs(target - x) <= move ? target : x + (target > x ? move : -move)

        let travel = speed * dt
        distance += travel
        lastRowZ -= travel
        for i in obstacles.indices { obstacles[i].z -= travel }
        obstacles.removeAll { $0.z + $0.depth < -60 }
        fill()

        if obstacles.contains(where: hits) { isOver = true }
    }

    /// Whether the player is touching `o` right now.
    func hits(_ o: Obstacle) -> Bool {
        o.z < Self.playerDepth && o.z + o.depth > 0
            && abs(x - Self.laneX(o.lane)) < (Self.playerW + o.width) / 2
            && y < o.height
    }

    // MARK: Rows

    /// Adds rows until they reach past the far end of the track.
    private mutating func fill() {
        while lastRowZ < Self.farZ + 120 {
            lastRowZ += nextGap
            nextGap = pickGap()
            spawnRow(at: lastRowZ, gapAhead: nextGap)
        }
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
        let roll = Double.random(in: 0..<1, using: &rng)
        let p1 = 0.6 - 0.35 * d, p3 = 0.05 + 0.25 * d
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
            } else {
                obstacles.append(Obstacle(lane: lane, z: z, depth: Self.hurdleDepth, kind: .hurdle))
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
        for o in obstacles where o.z < Self.farZ {
            standing += Self.pieces(of: o)
        }
        var player: [GameShape] = []
        if y > 0 { player.append(GameShape(.ground, x: Self.vanishX + x - 7, y: Self.baseY - 1, w: 14, h: 2)) }
        player.append(GameShape(.player, x: Self.vanishX + x - Self.playerW / 2, y: Self.baseY + y, w: Self.playerW, h: Self.playerH))
        standing.append((Self.playerDepth / 2, player))
        for item in standing.sorted(by: { $0.z > $1.z }) { out += item.shapes }
        return out
    }

    /// An obstacle as depth-sorted pieces: a hurdle is two posts and a bar; a train is its body, built from
    /// slices back to front so it reads as a box running into the distance, then its front with a windshield.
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
        case .train:
            var out: [(z: Double, shapes: [GameShape])] = []
            let near = max(o.z, -40)
            var z = min(o.z + o.depth, farZ)
            while z > near {
                out.append((z, [face(.block, x: cx, z: z, w: trainW, h: trainH)]))
                z -= 8
            }
            out.append((near, [
                face(.block, x: cx, z: near, w: trainW, h: trainH),
                face(.ground, x: cx, z: near, w: trainW - 12, h: 9, lift: trainH - 15),
                face(.accent, x: cx - trainW / 2 + 7, z: near, w: 5, h: 4, lift: 6),
                face(.accent, x: cx + trainW / 2 - 7, z: near, w: 5, h: 4, lift: 6),
            ]))
            return out
        }
    }
}
