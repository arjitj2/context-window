/// Jump over hazards. Speed grows over time.
public struct Runner: MiniGame {
    public static let title = "Runner"
    public var keyHints: [KeyHint] { [KeyHint("space", "jump · hold to float")] }

    struct Hazard: Equatable {
        var x, w, h: Double
    }

    static let groundY = 20.0, playerX = 30.0, playerW = 14.0, playerH = 16.0
    static let gravity = 1100.0, jumpVelocity = 330.0
    static let startSpeed = 140.0, acceleration = 6.0
    /// Holding the key makes the jump hang at the top and fall slowly: same height, longer distance.
    static let holdGravityFactor = 0.3, maxHold = 0.35

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public var score: Int { Int(distance / 10) }

    var y = groundY
    var vy = 0.0
    var hazards: [Hazard] = []
    private var holding = false
    private var heldFor = 0.0
    private var distance = 0.0
    private(set) var speed = startSpeed
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        hazards = [nextHazard(at: GameWorld.width + 40)]
    }

    public mutating func press() {
        if isOver { self = Runner(seed: seed &+ 1) }
        isStarted = true
        if y <= Self.groundY {
            vy = Self.jumpVelocity
            holding = true
            heldFor = 0
        }
    }

    public mutating func release() {
        holding = false
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        let floating = holding && vy <= 0 && heldFor < Self.maxHold && y > Self.groundY
        if floating { heldFor += dt }
        vy -= Self.gravity * (floating ? Self.holdGravityFactor : 1) * dt
        y += vy * dt
        if y <= Self.groundY {
            y = Self.groundY
            vy = 0
            holding = false
        }
        distance += speed * dt
        speed += Self.acceleration * dt
        for i in hazards.indices { hazards[i].x -= speed * dt }
        hazards.removeAll { $0.x + $0.w < 0 }
        if let last = hazards.last, last.x < GameWorld.width {
            hazards.append(nextHazard(at: last.x + Double.random(in: 120...220, using: &rng)))
        } else if hazards.isEmpty {
            hazards.append(nextHazard(at: GameWorld.width + 40))
        }
        let player = playerShape
        if hazards.contains(where: { player.intersects(shape(for: $0)) }) { isOver = true }
    }

    public func shapes() -> [GameShape] {
        [GameShape(.ground, x: 0, y: 0, w: GameWorld.width, h: Self.groundY), playerShape] + hazards.map(shape(for:))
    }

    private var playerShape: GameShape {
        GameShape(.player, x: Self.playerX, y: y, w: Self.playerW, h: Self.playerH)
    }

    private func shape(for h: Hazard) -> GameShape {
        GameShape(.hazard, x: h.x, y: Self.groundY, w: h.w, h: h.h)
    }

    private mutating func nextHazard(at x: Double) -> Hazard {
        Hazard(x: x, w: Double.random(in: 10...16, using: &rng), h: Double.random(in: 14...28, using: &rng))
    }
}
