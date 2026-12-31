/// Run down three train tracks, seen from behind: ←/→ change track, Space or ↑ jumps, ↓ rolls, and coins add to
/// the score. Trains fill a track and can't be jumped; hurdles can; gates you roll under. A ramp leads up onto a
/// train's roof, and roofs can be run along and hopped between. Oncoming trains drive toward the player.
///
/// What's on the track comes in short set pieces, each built around the moves it asks for: see
/// `RailwayRunnersTrack.swift`.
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
        /// A train that drives toward the player: how fast (depth per second), on top of the run's own speed.
        var approach = 0.0
        /// It stands still until it's this close. An oncoming train sets off out of sight; one that pulls out stands
        /// there flashing its lights first.
        var startsAt = Double.infinity

        var isMoving: Bool { approach > 0 && z <= startsAt }

        /// Where it will be `ahead` seconds from now, for a run at `speed`.
        func z(ahead: Double, speed: Double) -> Double {
            guard approach > 0 else { return z - speed * ahead }
            let still = max(0, (z - startsAt) / speed)
            return z - speed * ahead - approach * max(0, ahead - still)
        }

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
    /// An oncoming train's lamps, and the light they throw on the track: how far ahead, and how wide where it ends.
    /// It fades out in this many layers, each reaching farther than the one over it.
    static let lampSize = 10.0, beamLength = 190.0, beamWidth = 64.0, beamLayers = 5
    /// How often the lamps of a train about to pull out go on (times a second).
    static let flashRate = 4.0
    /// The longest step it moves in one go: at top speed a longer one could pass right through a hurdle.
    static let longestStep = 1.0 / 60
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
    /// Depth units per second: up to `fullSpeed` after 22.5 s, then creeping on to `topSpeed` between two times (s).
    static let startSpeed = 190.0, acceleration = 8.0, fullSpeed = 370.0, topSpeed = 444.0
    static let creepTime = 60.0...150.0
    /// Coins: a square `coinSize` wide, every `coinSpacing` in depth, floating `coinLift` above what's under them.
    static let coinSize = 7.0, coinSpacing = 26.0, coinLift = 6.0
    /// Points a coin adds to the score.
    static let coinValue = 5

    // Perspective: scale(z) = focal / (focal + z), toward a vanishing point at (vanishX, horizonY).
    static let focal = 200.0, farZ = 640.0, vanishX = GameWorld.width / 2, horizonY = 128.0, baseY = 10.0
    static let tieSpacing = 36.0

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public var score: Int { Int(distance / 10) + coins * Self.coinValue }

    private(set) var body = Body()
    var lane: Int { body.lane }
    var x: Double { body.x }
    var y: Double { body.y }
    var vy: Double { body.vy }
    var isRolling: Bool { body.isRolling }
    var height: Double { body.height }
    var width: Double { body.width }

    var obstacles: [Obstacle] = []
    struct Coin: Equatable {
        /// Sideways position of its middle: on a track, or between two where a trail crosses over.
        var x: Double
        var z: Double
        /// Height of the coin's bottom above the track.
        var y: Double

        init(x: Double, z: Double, y: Double) {
            self.x = x
            self.z = z
            self.y = y
        }

        init(lane: Int, z: Double, y: Double) {
            self.init(x: RailwayRunners.laneX(lane), z: z, y: y)
        }
    }
    var coinsAhead: [Coin] = []
    /// Coins picked up this run.
    private(set) var coins = 0
    var time = 0.0
    var speed: Double { Self.speed(at: time) }
    private(set) var distance = 0.0
    var track: Track
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        track = Track(seed: seed)
        fill()
    }

    static func speed(at time: Double) -> Double {
        let creep = (time - creepTime.lowerBound) / (creepTime.upperBound - creepTime.lowerBound)
        return min(startSpeed + acceleration * time, fullSpeed) + (topSpeed - fullSpeed) * min(max(creep, 0), 1)
    }

    static func laneX(_ lane: Int) -> Double { Double(lane - 1) * laneWidth }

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
        body.act(key, among: obstacles)
    }

    private mutating func jump() { body.act(.up, among: obstacles) }

    public mutating func step(dt: Double) {
        let dt = min(dt, maxStep), parts = (dt / Self.longestStep - 0.001).rounded(.up)
        for _ in 0..<Int(max(parts, 1)) { move(dt: dt / max(parts, 1)) }
    }

    private mutating func move(dt: Double) {
        guard isStarted, !isOver else { return }
        time += dt

        let travel = speed * dt
        distance += travel
        track.nextZ -= travel
        for i in obstacles.indices { obstacles[i].z -= travel + (obstacles[i].isMoving ? obstacles[i].approach * dt : 0) }
        obstacles.removeAll { $0.z + $0.depth < -60 }
        for i in coinsAhead.indices { coinsAhead[i].z -= travel }
        coinsAhead.removeAll { $0.z < -20 }
        fill()

        body.move(dt: dt, among: obstacles)

        let before = coinsAhead.count
        coinsAhead.removeAll { body.touches($0) }
        coins += before - coinsAhead.count

        if body.hitsAny(of: obstacles) { isOver = true }
    }

    /// Height of what the player stands on: the track, a ramp or a train roof under the middle of their feet.
    var surface: Double { body.underfoot(among: obstacles).height }
    var isOnSurface: Bool { body.isOnSurface(among: obstacles) }

    // MARK: The player

    /// The player's own movement. The autopilot moves copies of it along the same track to see what a plan leads to:
    /// `ahead` seconds from now, at `speed`, with `obstacles` as they are now.
    struct Body: Equatable {
        /// The track the player is on or moving to (0 left, 1 middle, 2 right).
        var lane = 1
        /// Sideways position, 0 at the middle track's center.
        var x = 0.0
        /// Height of the player's feet above the track.
        var y = 0.0
        var vy = 0.0
        /// Seconds of roll left; 0 when not rolling.
        var rolling = 0.0
        /// ↓ was pressed in the air: roll on landing.
        var rollOnLanding = false

        var isRolling: Bool { rolling > 0 }
        var height: Double { isRolling ? rollH : playerH }
        var width: Double { isRolling ? rollW : playerW }

        mutating func act(_ key: ArrowKey, among obstacles: [Obstacle], ahead: Double = 0, speed: Double = 0) {
            switch key {
            case .left: lane = max(lane - 1, 0)
            case .right: lane = min(lane + 1, lanes - 1)
            case .up:
                guard isOnSurface(among: obstacles, ahead: ahead, speed: speed) else { return }
                vy = jumpVelocity
                rolling = 0
                rollOnLanding = false
            case .down:
                if isOnSurface(among: obstacles, ahead: ahead, speed: speed) {
                    rolling = rollTime
                } else {
                    vy = min(vy, -slamVelocity)
                    rollOnLanding = true
                }
            }
        }

        mutating func move(dt: Double, among obstacles: [Obstacle], ahead: Double = 0, speed: Double = 0) {
            rolling = max(0, rolling - dt)
            let target = laneX(lane)
            let move = laneSpeed * dt
            x = abs(target - x) <= move ? target : x + (target > x ? move : -move)

            // A ramp under the player lifts them (also stepping onto it from the side); a roof up to a step higher
            // than their feet is walked onto. Otherwise fall when the ground drops away, and land, but only on what was
            // under them: jumping at a train doesn't put them on its roof.
            let (floor, onRamp) = underfoot(among: obstacles, ahead: ahead, speed: speed)
            if y < floor, onRamp || floor - y <= step + 0.001 {
                y = floor
                vy = max(vy, 0)
            }
            if y > floor || vy > 0 {
                let wasAbove = y >= floor
                vy -= gravity * dt
                y += vy * dt
                if wasAbove, y <= floor {
                    y = floor
                    vy = 0
                    if rollOnLanding {
                        rolling = rollTime
                        rollOnLanding = false
                    }
                }
            }
        }

        /// Standing on the track, a ramp or a roof (not rising or falling).
        func isOnSurface(among obstacles: [Obstacle], ahead: Double = 0, speed: Double = 0) -> Bool {
            vy <= 0 && y <= underfoot(among: obstacles, ahead: ahead, speed: speed).height + 0.001
        }

        /// The surface under the middle of the player's feet, and whether it's a ramp (which always lifts them).
        func underfoot(among obstacles: [Obstacle], ahead: Double = 0, speed: Double = 0) -> (height: Double, onRamp: Bool) {
            let mid = playerDepth / 2
            var top = 0.0, ramp = false
            for o in obstacles where o.kind == .train && abs(x - laneX(o.lane)) < trainW / 2 {
                let z = o.z(ahead: ahead, speed: speed)
                if z <= mid, mid <= z + o.depth {
                    if trainH >= top { top = trainH; ramp = false }
                } else if o.ramp, z - rampLength <= mid, mid < z {
                    let h = trainH * (1 - (z - mid) / rampLength)
                    if h > top { top = h; ramp = true }
                }
            }
            return (top, ramp)
        }

        /// Whether the player is touching any of `obstacles`, or is within `margin` (depth) of it.
        func hitsAny(of obstacles: [Obstacle], ahead: Double = 0, speed: Double = 0, margin: Double = 0) -> Bool {
            obstacles.contains { o in
                let z = o.z(ahead: ahead, speed: speed)
                return z < playerDepth + margin && z + o.depth > -margin
                    && abs(x - laneX(o.lane)) < (width + o.width) / 2
                    && y < o.blocks.upperBound && y + height > o.blocks.lowerBound
            }
        }

        /// Whether the player is touching coin `c` (it's picked up).
        func touches(_ c: Coin, ahead: Double = 0, speed: Double = 0) -> Bool {
            abs(c.z - speed * ahead - playerDepth / 2) < (coinSize + playerDepth) / 2
                && abs(x - c.x) < (width + coinSize) / 2
                && y < c.y + coinSize && y + height > c.y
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
            standing += Self.pieces(of: o, flash: (time * Self.flashRate).truncatingRemainder(dividingBy: 1) < 0.5)
        }
        for c in coinsAhead where c.z < Self.farZ {
            standing.append((c.z, [Self.face(.pickup, x: c.x, z: c.z, w: Self.coinSize, h: Self.coinSize,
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
    private static func pieces(of o: Obstacle, flash: Bool) -> [(z: Double, shapes: [GameShape])] {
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
                if o.isMoving || (o.approach > 0 && flash) { out += headlights(of: o) }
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

    /// A moving train's lights: two big lamps, and a glow on the track ahead of it that spreads and fades with
    /// distance. One that's about to pull out only flashes its lamps.
    private static func headlights(of o: Obstacle) -> [(z: Double, shapes: [GameShape])] {
        let cx = laneX(o.lane)
        var out = [(z: o.z - 0.01, shapes: [-1.0, 1].map {
            face(.pickup, x: cx + $0 * (trainW / 2 - 10), z: o.z, w: lampSize, h: lampSize, lift: 5)
        })]
        guard o.isMoving else { return out }
        // Slices that touch, so it's one patch of light rather than stripes across the track.
        let slice = 6.0
        for i in 0..<Int(beamLength / slice) {
            let far = o.z - Double(i) * slice, near = max(far - slice, -20)
            guard near < far else { break }
            let reach = Double(i) * slice / beamLength, s = scale(near)
            let w = (trainW - 8 + (beamWidth - trainW + 8) * reach) * s
            let light = GameShape(.glow, x: vanishX + cx * s - w / 2, y: groundY(near), w: w, h: groundY(far) - groundY(near))
            out.append((near, Array(repeating: light, count: beamLayers - Int(reach * Double(beamLayers)))))
        }
        return out
    }
}
