/// Run along the floor or the ceiling; Space flips gravity to dodge obstacles on either surface.
public struct Flip: MiniGame {
    public static let title = "Flip"
    public var keyHints: [KeyHint] { [KeyHint("space", "flip")] }

    struct Obstacle: Equatable {
        var x, w, h: Double
        var onCeiling: Bool
    }

    /// Floor and ceiling bands are `band` px thick; the player runs on top of one or under the other.
    static let band = 14.0, playerX = 40.0, playerW = 12.0, playerH = 14.0
    /// A flip crosses the screen in about 0.4 s.
    static let gravity = 1500.0
    static let startSpeed = 140.0, acceleration = 6.0, maxSpeed = 330.0
    /// Over `rampTime` s the run tightens: the time between obstacles shrinks from 0.6–1.2 s to
    /// 0.45–0.75 s, more of them switch surfaces (50 % to 75 %), and they get longer (up to 20 → 44 px).
    static let rampTime = 45.0
    static var floorY: Double { band }
    static var ceilingY: Double { GameWorld.height - band - playerH }

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public var score: Int { Int(distance / 10) }

    var y = floorY
    var vy = 0.0
    /// Gravity pulls toward the ceiling.
    var upsideDown = false
    var obstacles: [Obstacle] = []
    var speed = startSpeed
    private(set) var distance = 0.0
    private(set) var time = 0.0
    /// 0 at the start, 1 once the run has fully tightened.
    var ramp: Double { min(time / Self.rampTime, 1) }
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        obstacles = [nextObstacle(at: GameWorld.width + 40)]
    }

    var onSurface: Bool { upsideDown ? y >= Self.ceilingY : y <= Self.floorY }

    /// Flips only from a surface, so a flip can't be undone mid-air to hover.
    public mutating func press() {
        if isOver { self = Flip(seed: seed &+ 1) }
        isStarted = true
        if onSurface { upsideDown.toggle() }
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        time += dt
        vy += (upsideDown ? Self.gravity : -Self.gravity) * dt
        y += vy * dt
        if y <= Self.floorY {
            y = Self.floorY
            vy = 0
        } else if y >= Self.ceilingY {
            y = Self.ceilingY
            vy = 0
        }
        distance += speed * dt
        speed = min(speed + Self.acceleration * dt, Self.maxSpeed)
        for i in obstacles.indices { obstacles[i].x -= speed * dt }
        obstacles.removeAll { $0.x + $0.w < 0 }
        if let last = obstacles.last {
            // Spacing grows with speed, so there's always time to flip between obstacles on opposite sides.
            if last.x < GameWorld.width {
                let gap = Double.random(in: Self.lerp(0.6, 0.45, ramp)...Self.lerp(1.2, 0.75, ramp), using: &rng)
                obstacles.append(nextObstacle(at: last.x + last.w + speed * gap + 24, after: last))
            }
        } else {
            obstacles.append(nextObstacle(at: GameWorld.width + 40))
        }
        let player = playerShape
        if obstacles.contains(where: { player.intersects(shape(for: $0)) }) { isOver = true }
    }

    private var playerShape: GameShape {
        GameShape(.player, x: Self.playerX, y: y, w: Self.playerW, h: Self.playerH)
    }

    private func shape(for o: Obstacle) -> GameShape {
        GameShape(.hazard, x: o.x, y: o.onCeiling ? GameWorld.height - Self.band - o.h : Self.band, w: o.w, h: o.h)
    }

    private mutating func nextObstacle(at x: Double, after previous: Obstacle? = nil) -> Obstacle {
        let switches = Double.random(in: 0..<1, using: &rng) < Self.lerp(0.5, 0.75, ramp)
        let onCeiling = previous.map { switches ? !$0.onCeiling : $0.onCeiling } ?? Bool.random(using: &rng)
        return Obstacle(x: x, w: Double.random(in: 12...Self.lerp(20, 44, ramp), using: &rng), h: Double.random(in: 18...36, using: &rng),
                        onCeiling: onCeiling)
    }

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    public func shapes() -> [GameShape] {
        [GameShape(.ground, x: 0, y: 0, w: GameWorld.width, h: Self.band),
         GameShape(.ground, x: 0, y: GameWorld.height - Self.band, w: GameWorld.width, h: Self.band),
         playerShape] + obstacles.map(shape(for:))
    }
}
