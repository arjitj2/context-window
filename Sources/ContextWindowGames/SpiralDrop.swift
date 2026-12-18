import Foundation

/// A ball bounces down a tall tower of rings around a central column. Hold ←/→ to turn the tower: the ball stays
/// at the front, so turning sweeps each ring under it. It bounces by itself on plain parts of a ring, falls
/// through its gaps (a point per level), and the run ends when it lands on an orange part. Falling through three
/// levels in a row without bouncing charges the ball: the next level it lands on breaks, orange parts included.
/// Deeper levels have narrower gaps and more orange.
///
/// The tower is drawn from the side and a little above: a ring point at angle θ sits at
/// `x = centerX + ringRadius · sin(θ − rotation)`, raised by `tilt · (1 − cos(θ − rotation))`, its front half (cos > 0)
/// as solid pieces and its back half as a thin dim line behind the column, so turning visibly sweeps the pieces
/// across. The ball is always at θ = `rotation`. World heights are 0 at the first level, going down.
public struct SpiralDrop: MiniGame {
    public static let title = "Spiral Drop"
    public var keyHints: [KeyHint] { [KeyHint("←→", "turn")] }
    public var usesArrows: Bool { true }

    enum Cell: Equatable {
        case plain, hazard, gap
    }

    /// One ring: `slots` equal cells, cell 0 starting at angle 0.
    struct Level: Equatable {
        var cells: [Cell]
        /// Smashed by a charged ball: it's gone.
        var broken = false

        func cell(at angle: Double) -> Cell { cells[SpiralDrop.slot(at: angle)] }
    }

    /// Each ring is `slots` cells of 5°.
    static let slots = 72
    static let slotAngle = 2 * Double.pi / Double(slots)
    /// Height between levels, and how far the camera keeps the ball above the bottom of the game.
    static let spacing = 40.0, ballScreenY = 74.0
    static let centerX = GameWorld.width / 2
    static let ringRadius = 66.0, ringThickness = 5.0, columnWidth = 26.0
    /// The tower is seen from a little above: a ring's sides are `tilt` higher than its front, and its back (a thin
    /// line, behind the column) twice that. Rings are drawn in slices of at most `sliceAngle`.
    static let tilt = 7.0, backThickness = 2.0, sliceAngle = 6.0 * Double.pi / 180, sliceOverlap = 2.5
    static let ballSize = 9.0
    /// A bounce peaks 22 above the ring (well under the ring above) and lasts about 0.44 s.
    static let gravity = 900.0, bounceHeight = 22.0
    static let bounceVelocity = (2 * gravity * bounceHeight).squareRoot()
    static let maxFallSpeed = 380.0
    /// Radians per second while an arrow is held: 230°/s, reached over `turnRamp` s from `startTurnSpeed`, so a tap
    /// turns the tower only a little (an 80 ms tap, about 10°).
    static let turnSpeed = 230.0 * Double.pi / 180, startTurnSpeed = 100.0 * Double.pi / 180, turnRamp = 0.2
    /// Levels fallen through in a row (without a bounce) that charge the ball to smash the next one.
    static let smashStreak = 3
    /// How long a smashed level's pieces fly apart, and a landing's squash lasts (s).
    static let flashTime = 0.3, squashTime = 0.08
    /// Levels to reach the narrowest gaps and the most orange.
    static let rampLevels = 40.0
    /// Gap widths in cells, at the top and at full difficulty.
    static let startGap = 13...15, endGap = 6...8
    /// The first levels with no orange.
    static let safeLevels = 6
    /// Orange keeps this many cells (30°) clear of either side of a gap in the level above, so a ball dropping
    /// through lands clear of orange unless it keeps turning well past the gap.
    static let clearUnderGap = 6
    /// The chance a level's first orange piece is right beside a gap, at the top and at full difficulty.
    static let hugChance = 0.0...0.65

    public private(set) var isStarted = false
    public private(set) var isOver = false
    /// Levels passed: fallen through or smashed.
    public private(set) var score = 0

    /// How far the tower is turned (radians, 0..<2π): the ring angle under the ball.
    var rotation = 0.0
    /// Height of the ball's bottom.
    var y = 0.0
    var vy = 0.0
    /// The level the ball meets next on its way down.
    private(set) var next = 0
    /// Levels fallen through since the last bounce.
    var streak = 0
    private(set) var leftHeld = false, rightHeld = false
    /// How long the tower has been turning the current way (s).
    private(set) var turnTime = 0.0
    /// Every level made so far, by number (0 at the top).
    var levels: [Level] = []
    /// World height at the bottom of the game; it only moves down, following the ball.
    private(set) var camera = -ballScreenY
    /// The level last smashed, and how long its pieces have left to fly.
    private var flashLevel = -1, flashLeft = 0.0
    private var squash = 0.0
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        makeLevels(through: 5)
    }

    static func levelY(_ level: Int) -> Double { -Double(level) * spacing }

    /// How far (radians) the tower turns in `time` seconds of holding an arrow from still.
    static func turnDistance(in time: Double) -> Double {
        let ramp = min(time, turnRamp)
        return startTurnSpeed * ramp + (turnSpeed - startTurnSpeed) * ramp * ramp / (2 * turnRamp)
            + turnSpeed * max(time - turnRamp, 0)
    }

    /// How fast the tower turns `held` seconds into turning one way.
    static func turnSpeed(after held: Double) -> Double {
        startTurnSpeed + (turnSpeed - startTurnSpeed) * min(held / turnRamp, 1)
    }

    /// The ball is charged: the next level it lands on breaks.
    var isCharged: Bool { streak >= Self.smashStreak }

    /// The turning direction while arrows are held: +1 sweeps the front of the tower right, -1 left.
    var turning: Int { (rightHeld ? 1 : 0) - (leftHeld ? 1 : 0) }

    public mutating func press() {
        if isOver {
            let (left, right) = (leftHeld, rightHeld)
            self = SpiralDrop(seed: seed &+ 1)
            (leftHeld, rightHeld) = (left, right)
        }
        guard !isStarted else { return }
        isStarted = true
        vy = Self.bounceVelocity
    }

    /// ← or → held turns the tower until let go; ↑/↓ do nothing.
    public mutating func arrow(_ key: ArrowKey) {
        turnTime = 0
        switch key {
        case .left: leftHeld = true
        case .right: rightHeld = true
        case .up, .down: break
        }
    }

    public mutating func arrowReleased(_ key: ArrowKey) {
        turnTime = 0
        switch key {
        case .left: leftHeld = false
        case .right: rightHeld = false
        case .up, .down: break
        }
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        flashLeft = max(0, flashLeft - dt)
        squash = max(0, squash - dt)
        // → sweeps the front right: the ring angle under the ball goes down.
        if turning == 0 {
            turnTime = 0
        } else {
            let speed = Self.turnSpeed(after: turnTime), after = Self.turnSpeed(after: turnTime + dt)
            rotation = Self.wrap(rotation - Double(turning) * (speed + after) / 2 * dt)
            turnTime += dt
        }

        vy = max(vy - Self.gravity * dt, -Self.maxFallSpeed)
        y += vy * dt
        while vy < 0, y <= Self.levelY(next) {
            let surface = Self.levelY(next)
            let cell = levels[next].cell(at: rotation)
            if cell == .gap {
                score += 1
                streak += 1
                next += 1
                makeLevels(through: next + 5)
            } else if isCharged {
                levels[next].broken = true
                (flashLevel, flashLeft) = (next, Self.flashTime)
                score += 1
                streak = 0
                y = surface
                vy = Self.bounceVelocity
                next += 1
                makeLevels(through: next + 5)
            } else if cell == .hazard {
                y = surface
                vy = 0
                isOver = true
            } else {
                y = surface
                vy = Self.bounceVelocity
                streak = 0
                squash = Self.squashTime
            }
        }
        camera = min(camera, y - Self.ballScreenY)
    }

    // MARK: Levels

    private mutating func makeLevels(through last: Int) {
        while levels.count <= last { levels.append(makeLevel(levels.count)) }
    }

    /// Level `i`: one gap (sometimes two near the top), then orange pieces from level `safeLevels` on. Orange never
    /// sits right under a gap of the level above, so dropping straight through always lands safely.
    private mutating func makeLevel(_ i: Int) -> Level {
        var cells = Array(repeating: Cell.plain, count: Self.slots)
        let d = min(Double(i) / Self.rampLevels, 1)
        func lerp(_ a: Int, _ b: Int) -> Int { Int((Double(a) + Double(b - a) * d).rounded()) }

        if i == 0 {
            // A wide gap a little way round from the ball, so the first fall is a short turn away.
            let width = Self.startGap.upperBound
            let start = Int.random(in: 12...(Self.slots - 12 - width), using: &rng)
            for s in start..<(start + width) { cells[s] = .gap }
            return Level(cells: cells)
        }

        let gaps = Double.random(in: 0..<1, using: &rng) < 0.45 * (1 - d) ? 2 : 1
        let widths = lerp(Self.startGap.lowerBound, Self.endGap.lowerBound)...lerp(Self.startGap.upperBound, Self.endGap.upperBound)
        for n in 0..<gaps {
            let width = Int.random(in: widths, using: &rng)
            for _ in 0..<30 {
                let start = Int.random(in: 0..<Self.slots, using: &rng)
                // A second gap keeps clear of the first, so they don't merge into one.
                let around = (start - 3)..<(start + width + 3)
                if n > 0, around.contains(where: { cells[Self.index($0)] == .gap }) { continue }
                for s in start..<(start + width) { cells[Self.index(s)] = .gap }
                break
            }
        }

        guard i >= Self.safeLevels else { return Level(cells: cells) }
        let above = levels[i - 1].cells
        let count = Int.random(in: lerp(1, 2)...lerp(1, 3), using: &rng)
        // Some orange hugs a gap's edge, so turning past the gap is risky.
        let gapEdges = (0..<Self.slots).filter { cells[$0] == .gap && cells[Self.index($0 + 1)] != .gap }
        for n in 0..<count {
            let width = Int.random(in: 4...lerp(6, 10), using: &rng)
            let hug = n == 0 && Double.random(in: 0..<1, using: &rng) < Self.hugChance.lowerBound
                + (Self.hugChance.upperBound - Self.hugChance.lowerBound) * d
            for attempt in 0..<30 {
                let start: Int
                if hug, attempt < 10, let edge = gapEdges.randomElement(using: &rng) {
                    // Just after a gap's end, or ending just before its start.
                    let before = (0..<Self.slots).first { cells[Self.index(edge - $0)] != .gap }.map { edge - $0 } ?? edge
                    start = Bool.random(using: &rng) ? edge + 1 : before - width + 1
                } else {
                    start = Int.random(in: 0..<Self.slots, using: &rng)
                }
                let span = start..<(start + width)
                let fits = span.allSatisfy { cells[Self.index($0)] == .plain }
                    && ((start - Self.clearUnderGap)..<(start + width + Self.clearUnderGap)).allSatisfy { above[Self.index($0)] != .gap }
                if fits {
                    for s in span { cells[Self.index(s)] = .hazard }
                    break
                }
            }
        }
        return Level(cells: cells)
    }

    static func index(_ slot: Int) -> Int { ((slot % slots) + slots) % slots }

    static func slot(at angle: Double) -> Int { min(Int(wrap(angle) / slotAngle), slots - 1) }

    /// The middle of cell `slot`.
    static func angle(ofSlot slot: Int) -> Double { (Double(index(slot)) + 0.5) * slotAngle }

    static func wrap(_ angle: Double) -> Double {
        let a = angle.truncatingRemainder(dividingBy: 2 * .pi)
        return a < 0 ? a + 2 * .pi : a
    }

    /// `angle` as the shortest turn, in -π..<π.
    static func signed(_ angle: Double) -> Double {
        let a = wrap(angle)
        return a >= .pi ? a - 2 * .pi : a
    }

    // MARK: Drawing

    /// Runs of equal cells around a ring, as (first cell, cell count, kind), merged across cell 0.
    static func runs(_ cells: [Cell]) -> [(start: Int, count: Int, cell: Cell)] {
        var out: [(start: Int, count: Int, cell: Cell)] = []
        for (s, cell) in cells.enumerated() {
            if let last = out.last, last.cell == cell {
                out[out.count - 1].count += 1
            } else {
                out.append((s, 1, cell))
            }
        }
        if out.count > 1, let first = out.first, let last = out.last, first.cell == last.cell {
            out[out.count - 1].count += first.count
            out.removeFirst()
        }
        return out
    }

    /// A ring arc from `from` to `to` (angles relative to the front, `to` > `from`) on one side of the tower (the
    /// front half, cos > 0, or the back half), as slices no wider than `sliceAngle`: each slice's x span and how far
    /// above the ring's front its top edge is. Seen from a little above, a ring is an ellipse: its sides rise by
    /// `tilt` and its back by twice that. Empty if the arc misses that side.
    static func slices(from: Double, to: Double, front: Bool, radius: Double) -> [(x0: Double, x1: Double, lift: Double)] {
        // Relative angles run from -π up to 3π here; within each window sin is monotonic, so a slice's ends give its span.
        let windows: [ClosedRange<Double>] = front
            ? [(-Double.pi / 2)...(Double.pi / 2), (3 * Double.pi / 2)...(5 * Double.pi / 2)]
            : [(-Double.pi)...(-Double.pi / 2), (Double.pi / 2)...(3 * Double.pi / 2), (5 * Double.pi / 2)...(3 * Double.pi)]
        var out: [(x0: Double, x1: Double, lift: Double)] = []
        for w in windows {
            let lo = max(from, w.lowerBound), hi = min(to, w.upperBound)
            guard hi > lo else { continue }
            let n = Int(((hi - lo) / sliceAngle).rounded(.up))
            for k in 0..<n {
                let a = lo + (hi - lo) * Double(k) / Double(n), b = lo + (hi - lo) * Double(k + 1) / Double(n)
                // Slices overlap where they join (not at the arc's ends), so their rounded corners don't show.
                // The back is a translucent grey, where overlaps would show darker: its slices only meet.
                let overlap = front ? sliceOverlap : 0
                let ea = a > from ? overlap : 0, eb = b < to ? overlap : 0
                var xa = centerX + radius * sin(a), xb = centerX + radius * sin(b)
                if xa < xb { xa -= ea; xb += eb } else { xa += ea; xb -= eb }
                out.append((min(xa, xb), max(xa, xb), tilt * (1 - cos((a + b) / 2))))
            }
        }
        return out
    }

    /// A rect cut to the game's height; nil if nothing is left.
    private static func clipped(_ kind: GameShape.Kind, x: Double, y: Double, w: Double, h: Double) -> GameShape? {
        let y0 = max(y, 0), y1 = min(y + h, GameWorld.height)
        guard y1 - y0 > 0.2, w > 0.3 else { return nil }
        return GameShape(kind, x: x, y: y0, w: w, h: y1 - y0)
    }

    public func shapes() -> [GameShape] {
        var back: [GameShape] = [], front: [GameShape] = []
        let top = max(0, Int(((-camera - GameWorld.height - 2 * Self.tilt) / Self.spacing).rounded(.up)))
        let bottom = min(levels.count - 1, Int(((Self.ringThickness - camera) / Self.spacing).rounded(.down)))
        if top <= bottom {
            for i in top...bottom {
                let level = levels[i]
                let screenY = Self.levelY(i) - camera
                if level.broken {
                    guard i == flashLevel, flashLeft > 0 else { continue }
                    // The smashed level's pieces fly outward and fall away.
                    let p = 1 - flashLeft / Self.flashTime
                    for run in Self.runs(level.cells) where run.cell != .gap {
                        let from = Self.signed(Self.angle(ofSlot: run.start) - Self.slotAngle / 2 - rotation)
                        let to = from + Double(run.count) * Self.slotAngle
                        for s in Self.slices(from: from, to: to, front: true, radius: Self.ringRadius * (1 + 0.5 * p)) {
                            let shrink = (s.x1 - s.x0) * 0.4 * p
                            if let shape = Self.clipped(.pickup, x: s.x0 + shrink, y: screenY + s.lift - Self.ringThickness - 12 * p,
                                                        w: s.x1 - s.x0 - 2 * shrink, h: Self.ringThickness * (1 - 0.6 * p)) {
                                front.append(shape)
                            }
                        }
                    }
                    continue
                }
                for run in Self.runs(level.cells) where run.cell != .gap {
                    let from = Self.signed(Self.angle(ofSlot: run.start) - Self.slotAngle / 2 - rotation)
                    let to = from + Double(run.count) * Self.slotAngle
                    for s in Self.slices(from: from, to: to, front: true, radius: Self.ringRadius) {
                        if let shape = Self.clipped(run.cell == .hazard ? .hazard : .block, x: s.x0, y: screenY + s.lift - Self.ringThickness,
                                                    w: s.x1 - s.x0, h: Self.ringThickness) {
                            front.append(shape)
                        }
                    }
                    for s in Self.slices(from: from, to: to, front: false, radius: Self.ringRadius) {
                        if let shape = Self.clipped(.ground, x: s.x0, y: screenY + s.lift - Self.backThickness, w: s.x1 - s.x0,
                                                    h: Self.backThickness) {
                            back.append(shape)
                        }
                    }
                }
            }
        }

        var out = back
        out.append(GameShape(.blockFace, x: Self.centerX - Self.columnWidth / 2, y: 0, w: Self.columnWidth, h: GameWorld.height))
        out += front

        // The ball, squashed for a moment as it lands, with a short trail while it's charged.
        let w = squash > 0 ? Self.ballSize + 2 : Self.ballSize, h = squash > 0 ? Self.ballSize - 2 : Self.ballSize
        let by = y - camera
        if isCharged {
            out.append(GameShape(.pickup, x: Self.centerX - 1.5, y: by + Self.ballSize + 9, w: 3, h: 3))
            out.append(GameShape(.pickup, x: Self.centerX - 2.5, y: by + Self.ballSize + 3, w: 5, h: 4))
        }
        out.append(GameShape(.player, x: Self.centerX - w / 2, y: by, w: w, h: h))
        return out
    }
}
