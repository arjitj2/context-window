/// Hold to rise, let go to sink, through a scrolling tunnel whose walls wind and slowly narrow.
public struct Cave: MiniGame {
    public static let title = "Cave"
    public var keyHints: [KeyHint] { [KeyHint("space", "hold to rise")] }

    /// One thin slice of tunnel: open from `center - gap / 2` to `center + gap / 2`, wall above and below.
    struct Column: Equatable {
        var x, center, gap: Double
    }

    static let playerX = 60.0, playerSize = 10.0
    /// Holding pushes up as hard as gravity pulls down, so rising and sinking feel the same.
    static let lift = 650.0, gravity = 650.0, maxVertical = 150.0
    static let columnWidth = 8.0
    static let startSpeed = 100.0, acceleration = 2.0, maxSpeed = 160.0
    /// The tunnel narrows by `narrowing` px of gap per px travelled, down to `minGap`.
    static let startGap = 96.0, minGap = 48.0, narrowing = 0.009
    /// Walls are always at least this thick, and the tunnel's center climbs or dives at most `maxSlope` px per px.
    static let wallMargin = 8.0, maxSlope = 0.5

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public var score: Int { Int(distance / 10) }

    var y = GameWorld.height / 2 - playerSize / 2
    var vy = 0.0
    var columns: [Column] = []
    var speed = startSpeed
    var holding = false
    private(set) var distance = 0.0
    private var target = GameWorld.height / 2
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        // A straight stretch to start with, so the first second is never a wall.
        var x = 0.0
        while x < GameWorld.width + Self.columnWidth {
            columns.append(Column(x: x, center: GameWorld.height / 2, gap: Self.startGap))
            x += Self.columnWidth
        }
    }

    var currentGap: Double { max(Self.minGap, Self.startGap - Self.narrowing * distance) }

    public mutating func press() {
        if isOver { self = Cave(seed: seed &+ 1) }
        isStarted = true
        holding = true
    }

    public mutating func release() {
        holding = false
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        vy += (holding ? Self.lift : -Self.gravity) * dt
        vy = min(max(vy, -Self.maxVertical), Self.maxVertical)
        y += vy * dt
        distance += speed * dt
        speed = min(speed + Self.acceleration * dt, Self.maxSpeed)
        for i in columns.indices { columns[i].x -= speed * dt }
        columns.removeAll { $0.x + Self.columnWidth < 0 }
        while let last = columns.last, last.x < GameWorld.width {
            columns.append(nextColumn(after: last))
        }
        if y < 0 || y + Self.playerSize > GameWorld.height || columns.contains(where: hits) { isOver = true }
    }

    private func hits(_ c: Column) -> Bool {
        let overlapsX = Self.playerX < c.x + Self.columnWidth && c.x < Self.playerX + Self.playerSize
        return overlapsX && (y < c.center - c.gap / 2 || y + Self.playerSize > c.center + c.gap / 2)
    }

    /// The center walks toward a random target at a bounded slope, then picks a new one: smooth, steerable bends.
    private mutating func nextColumn(after last: Column) -> Column {
        let gap = currentGap
        let lo = gap / 2 + Self.wallMargin, hi = GameWorld.height - gap / 2 - Self.wallMargin
        if abs(target - last.center) < 0.5 { target = Double.random(in: lo...hi, using: &rng) }
        let maxMove = Self.maxSlope * Self.columnWidth
        let moved = last.center + min(max(target - last.center, -maxMove), maxMove)
        return Column(x: last.x + Self.columnWidth, center: min(max(moved, lo), hi), gap: gap)
    }

    public func shapes() -> [GameShape] {
        var out: [GameShape] = []
        for c in columns {
            let bottom = c.center - c.gap / 2, top = c.center + c.gap / 2
            out.append(GameShape(.ground, x: c.x, y: 0, w: Self.columnWidth, h: bottom))
            out.append(GameShape(.ground, x: c.x, y: top, w: Self.columnWidth, h: GameWorld.height - top))
        }
        out.append(GameShape(.player, x: Self.playerX, y: y, w: Self.playerSize, h: Self.playerSize))
        return out
    }
}
