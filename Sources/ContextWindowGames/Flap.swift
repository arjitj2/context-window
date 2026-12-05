/// Tap to fly up through gaps in the pipes.
public struct Flap: MiniGame {
    public static let title = "Flap"
    public var keyHints: [KeyHint] { [KeyHint("space", "flap")] }

    struct Pipe: Equatable {
        var x: Double
        var gapY: Double  // center of the gap
        var passed: Bool
    }

    static let birdX = 60.0, birdSize = 12.0, gravity = 900.0, flapVelocity = 260.0
    /// Gap is ~1.9 flaps tall (tuned by feel between too tight and too easy).
    static let pipeWidth = 26.0, gap = 72.0, spacing = 120.0, pipeSpeed = 90.0
    /// Gaps keep two bird-heights of pipe above and below (room to fall and recover), and drift at most
    /// `maxDrift` from one pipe to the next so no climb or dive is impossible.
    static let gapMargin = 2 * birdSize, maxDrift = 20.0
    static var gapRange: ClosedRange<Double> { (gapMargin + gap / 2)...(GameWorld.height - gapMargin - gap / 2) }

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public private(set) var score = 0

    var y = 64.0
    var vy = 0.0
    var pipes: [Pipe] = []
    private var lastGapY: Double?
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        pipes = [nextPipe(at: GameWorld.width + 40, after: nil)]
    }

    public mutating func press() {
        if isOver { self = Flap(seed: seed &+ 1) }
        isStarted = true
        vy = Self.flapVelocity
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        vy -= Self.gravity * dt
        y += vy * dt
        // Like the classic: the top is a soft limit (bump and fall), only the ground ends the run.
        if y + Self.birdSize > GameWorld.height {
            y = GameWorld.height - Self.birdSize
            vy = min(vy, 0)
        }
        for i in pipes.indices {
            pipes[i].x -= Self.pipeSpeed * dt
            if !pipes[i].passed, pipes[i].x + Self.pipeWidth < Self.birdX {
                pipes[i].passed = true
                score += 1
            }
        }
        pipes.removeAll { $0.x + Self.pipeWidth < 0 }
        if let last = pipes.last {
            if last.x < GameWorld.width - Self.spacing { pipes.append(nextPipe(at: last.x + Self.spacing, after: last.gapY)) }
        } else {
            pipes.append(nextPipe(at: GameWorld.width + 40, after: lastGapY))
        }
        if y <= 0 {
            y = 0
            isOver = true
        } else if pipes.contains(where: hits) {
            isOver = true
        }
    }

    private func hits(_ pipe: Pipe) -> Bool {
        let overlapsX = Self.birdX < pipe.x + Self.pipeWidth && pipe.x < Self.birdX + Self.birdSize
        let insideGap = y >= pipe.gapY - Self.gap / 2 && y + Self.birdSize <= pipe.gapY + Self.gap / 2
        return overlapsX && !insideGap
    }

    public func shapes() -> [GameShape] {
        var out = [GameShape(.player, x: Self.birdX, y: y, w: Self.birdSize, h: Self.birdSize)]
        for p in pipes {
            let bottom = p.gapY - Self.gap / 2, top = p.gapY + Self.gap / 2
            out.append(GameShape(.hazard, x: p.x, y: 0, w: Self.pipeWidth, h: bottom))
            out.append(GameShape(.hazard, x: p.x, y: top, w: Self.pipeWidth, h: GameWorld.height - top))
        }
        return out
    }

    private mutating func nextPipe(at x: Double, after previous: Double?) -> Pipe {
        let range = Self.gapRange
        let gapY: Double
        if let previous {
            let drifted = previous + Double.random(in: -Self.maxDrift...Self.maxDrift, using: &rng)
            gapY = min(max(drifted, range.lowerBound), range.upperBound)
        } else {
            gapY = Double.random(in: range, using: &rng)
        }
        lastGapY = gapY
        return Pipe(x: x, gapY: gapY, passed: false)
    }
}
