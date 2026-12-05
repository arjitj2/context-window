import Foundation

/// A dot circles a ring; obstacles appear on it, and Space reverses the dot to dodge them.
/// Each obstacle flashes a warning before it turns deadly, then disappears; one that disappears without
/// catching the dot counts as dodged (the score).
public struct Orbit: MiniGame {
    public static let title = "Orbit"
    public var keyHints: [KeyHint] { [KeyHint("space", "reverse")] }

    struct Obstacle: Equatable {
        var angle: Double
        var age = 0.0
    }

    static let centerX = GameWorld.width / 2, centerY = GameWorld.height / 2, radius = 52.0
    static let dotSize = 10.0, obstacleSize = 12.0, warningSize = 8.0, ringDots = 48
    /// Angular speed in radians per second: a lap takes about 3 s at first, under 2 s at the cap.
    static let startSpeed = 2.0, speedGain = 0.03, maxSpeed = 3.3
    /// An obstacle warns for `warning` s, then is deadly until it disappears at `lifetime` s.
    static let warning = 0.6, lifetime = 3.2
    static let startInterval = 1.3, intervalGain = 0.02, minInterval = 0.55
    static let maxObstacles = 5
    /// About half the obstacles are aimed at the dot, landing within `aimArc` of it, so staying put
    /// (reversing over and over) isn't safe; the rest land anywhere on the ring.
    static let aimChance = 0.5, aimArc = 0.6
    /// Obstacles land at least this far apart, so between any two there's room to turn around in.
    static let minSpacing = 1.2
    /// The dot and a deadly obstacle touch when their centers are closer than this along the ring.
    static var hitArc: Double { (dotSize + obstacleSize) / 2 / radius }

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public private(set) var score = 0

    var angle = Double.pi / 2
    var direction = 1.0
    var obstacles: [Obstacle] = []
    private(set) var time = 0.0
    private var untilSpawn = 0.8
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
    }

    var speed: Double { min(Self.startSpeed + Self.speedGain * time, Self.maxSpeed) }
    var spawnInterval: Double { max(Self.startInterval - Self.intervalGain * time, Self.minInterval) }

    public mutating func press() {
        if isOver {
            self = Orbit(seed: seed &+ 1)
            isStarted = true
            return
        }
        guard isStarted else {
            isStarted = true
            return
        }
        direction = -direction
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        time += dt
        angle = Self.wrap(angle + direction * speed * dt)
        for i in obstacles.indices { obstacles[i].age += dt }
        let before = obstacles.count
        obstacles.removeAll { $0.age >= Self.lifetime }
        score += before - obstacles.count
        untilSpawn -= dt
        if untilSpawn <= 0 {
            untilSpawn = spawnInterval
            if obstacles.count < Self.maxObstacles { spawn() }
        }
        if obstacles.contains(where: { $0.age >= Self.warning && Self.distance($0.angle, angle) < Self.hitArc }) { isOver = true }
    }

    private mutating func spawn() {
        let aimed = Double.random(in: 0..<1, using: &rng) < Self.aimChance
        for _ in 0..<8 {
            let offset = aimed ? Double.random(in: -Self.aimArc...Self.aimArc, using: &rng) : Double.random(in: 0..<(2 * .pi), using: &rng)
            let candidate = Self.wrap(angle + offset)
            if obstacles.allSatisfy({ Self.distance($0.angle, candidate) >= Self.minSpacing }) {
                obstacles.append(Obstacle(angle: candidate))
                return
            }
        }
    }

    static func wrap(_ a: Double) -> Double {
        let r = a.truncatingRemainder(dividingBy: 2 * .pi)
        return r < 0 ? r + 2 * .pi : r
    }

    /// Shortest distance between two angles, 0...π.
    static func distance(_ a: Double, _ b: Double) -> Double {
        let d = wrap(a - b)
        return min(d, 2 * .pi - d)
    }

    private static func square(_ kind: GameShape.Kind, at a: Double, size: Double) -> GameShape {
        GameShape(kind, x: centerX + radius * cos(a) - size / 2, y: centerY + radius * sin(a) - size / 2, w: size, h: size)
    }

    public func shapes() -> [GameShape] {
        var out = (0..<Self.ringDots).map { Self.square(.ground, at: 2 * .pi * Double($0) / Double(Self.ringDots), size: 3) }
        for o in obstacles {
            out.append(o.age < Self.warning ? Self.square(.accent, at: o.angle, size: Self.warningSize)
                                            : Self.square(.hazard, at: o.angle, size: Self.obstacleSize))
        }
        out.append(Self.square(.player, at: angle, size: Self.dotSize))
        return out
    }
}
