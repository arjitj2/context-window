import Foundation

/// Bounce up a column of platforms: the player bounces by itself, ←/→ held steer it, and leaving one side brings it
/// in at the other. Platforms are landed on only while falling. Plain ones bounce, moving ones slide sideways,
/// breaking ones crumble with no bounce, and a spring on top bounces much higher. The view follows the highest point
/// and never moves down; falling below it ends the run. The score is the height climbed.
///
/// The world is a column with height `y` growing up from the start; the view shows `GameWorld.height` of it from
/// `cameraY` up. Every bounceable (non-breaking) platform is made in a chain where each one can be reached from
/// the one before it, sideways included, wherever on it the player bounces and however fast it's going.
public struct ScribbleHop: MiniGame {
    public static let title = "Scribble Hop"
    public var keyHints: [KeyHint] { [KeyHint("←→", "steer")] }
    public var usesArrows: Bool { true }

    enum Kind: Equatable {
        case plain, moving, breaking
    }

    struct Platform: Equatable {
        var kind: Kind
        /// Center sideways, and height of the top surface.
        var x: Double
        var y: Double
        var w: Double
        /// A moving platform slides back and forth between these centers at `speed`, now in `direction` (±1).
        var minX = 0.0, maxX = 0.0, speed = 0.0, direction = 1.0
        /// A spring's center sideways, from the platform's center; nil without one.
        var spring: Double?
        /// Seconds since the spring last threw the player up; nil if it hasn't.
        var sprung: Double?
        /// A breaking platform that was landed on: seconds since, while its pieces fall away. nil while whole.
        var broken: Double?

        /// Every center it can have.
        var span: ClosedRange<Double> { kind == .moving ? minX...maxX : x...x }

        /// Its center `t` seconds from now.
        func center(after t: Double) -> Double {
            guard kind == .moving, maxX > minX else { return x }
            var p = self
            p.slide(t)
            return p.x
        }

        mutating func slide(_ t: Double) {
            guard kind == .moving, maxX > minX else { return }
            let length = maxX - minX
            // Unfold the back-and-forth into a line of length 2 × `length`, move along it, fold it back.
            var along = direction > 0 ? x - minX : 2 * length - (x - minX)
            along = (along + speed * t).truncatingRemainder(dividingBy: 2 * length)
            if along <= length {
                x = minX + along
                direction = 1
            } else {
                x = minX + 2 * length - along
                direction = -1
            }
        }
    }

    /// A bounce rises 312² / (2 × 760) ≈ 64 in about 0.41 s; a spring's rises about 237.
    static let gravity = 760.0, bounceVelocity = 312.0, springVelocity = 600.0
    static var bounceHeight: Double { bounceVelocity * bounceVelocity / (2 * gravity) }
    /// Holding an arrow speeds up sideways to `topSpeed` (in about 0.14 s); letting go eases off to a stop.
    static let topSpeed = 220.0, steerAcceleration = 1600.0, easeOff = 900.0
    static let playerW = 12.0, playerH = 12.0
    /// Platforms are this thick, and narrow from `startWidth` to `endWidth` as the climb gets harder.
    static let thickness = 4.0, startWidth = 42.0, endWidth = 34.0
    static let springW = 8.0, springH = 5.0
    /// The view keeps the highest point the player has reached this far above its bottom: a bounce from a
    /// platform near the bottom peaks a little above the middle, and the next platform or two show above it.
    static let anchor = 78.0
    /// Height between one bounceable platform and the next: from 20–32 at the start to 34–52 at `rampHeight`.
    /// The most is well under a bounce, so there's time in the air to move sideways too.
    static let startGap = 20.0...32.0, endGap = 34.0...52.0
    static let rampHeight = 3000.0
    /// The top of the platform the player starts on.
    static let startTop = 14.0
    /// Moving platforms come from this height, springs from `springFrom`.
    static let movingFrom = 250.0, springFrom = 120.0, springChance = 0.07
    /// Reachability is checked with this much sideways distance to spare.
    static let reachMargin = 6.0
    /// Height per point of score.
    static let heightPerPoint = 5.0
    /// The faint ruled lines behind the platforms.
    static let lineSpacing = 28.0

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public var score: Int { Int((highest - Self.startTop) / Self.heightPerPoint) }

    /// The player's center sideways (0 ..< width) and the height of its feet.
    var x = GameWorld.width / 2
    var y = startTop
    var vx = 0.0
    var vy = 0.0
    /// The highest the player's feet have been, and the bottom of the view, which follows it.
    private(set) var highest = startTop
    var cameraY = 0.0
    var platforms: [Platform] = []
    private(set) var heldLeft = false, heldRight = false
    /// Which way the player faces: the way it last steered.
    private var facing = 1.0
    /// Seconds left of the squash drawn after a bounce.
    private var squash = 0.0
    /// The most recent bounceable platform made; the next one is made reachable from it.
    private var lastSolid: Platform
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        let start = Platform(kind: .plain, x: GameWorld.width / 2, y: Self.startTop, w: Self.startWidth)
        platforms = [start]
        lastSolid = start
        fill()
    }

    /// How far into the ramp a height is, 0...1.
    static func difficulty(at height: Double) -> Double { min(max(height - startTop, 0) / rampHeight, 1) }
    var difficulty: Double { Self.difficulty(at: highest) }

    public mutating func press() {
        if isOver {
            let (left, right) = (heldLeft, heldRight)
            self = ScribbleHop(seed: seed &+ 1)
            heldLeft = left
            heldRight = right
        }
        guard !isStarted else { return }
        isStarted = true
        vy = Self.bounceVelocity
    }

    /// ←/→ steer for as long as they're held (both at once cancel out). ↑/↓ do nothing.
    public mutating func arrow(_ key: ArrowKey) {
        switch key {
        case .left: heldLeft = true
        case .right: heldRight = true
        case .up, .down: break
        }
    }

    public mutating func arrowReleased(_ key: ArrowKey) {
        switch key {
        case .left: heldLeft = false
        case .right: heldRight = false
        case .up, .down: break
        }
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        squash = max(0, squash - dt)
        for i in platforms.indices {
            platforms[i].slide(dt)
            if let b = platforms[i].broken { platforms[i].broken = b + dt }
            if let s = platforms[i].sprung { platforms[i].sprung = s + dt }
        }

        let steer = (heldRight ? 1.0 : 0) - (heldLeft ? 1.0 : 0)
        if steer != 0 {
            vx = Self.approach(vx, steer * Self.topSpeed, by: Self.steerAcceleration * dt)
            facing = steer
        } else {
            vx = Self.approach(vx, 0, by: Self.easeOff * dt)
        }
        x = Self.wrap(x + vx * dt)

        let before = y
        y += vy * dt - Self.gravity * dt * dt / 2
        vy -= Self.gravity * dt
        if vy < 0 { land(from: before) }

        highest = max(highest, y)
        cameraY = max(cameraY, highest - Self.anchor)
        // Platforms leave once their top is below the view; a broken one's pieces once they've fallen away.
        platforms.removeAll { p in p.broken.map { $0 > 0.8 } ?? (p.y < cameraY) }
        fill()
        if y + Self.playerH < cameraY { isOver = true }
    }

    /// The player's feet came down from `before` to `y` this step: bounce off the highest surface crossed. A breaking
    /// platform crossed on the way crumbles and the fall goes on.
    private mutating func land(from before: Double) {
        var crossed: [(top: Double, index: Int, spring: Bool)] = []
        for (i, p) in platforms.enumerated() where p.broken == nil {
            if let s = p.spring, before >= p.y + Self.springH, y <= p.y + Self.springH,
               Self.distance(x, p.x + s) < (Self.springW + Self.playerW) / 2 {
                crossed.append((p.y + Self.springH, i, true))
            }
            if before >= p.y, y <= p.y, Self.distance(x, p.x) < (p.w + Self.playerW) / 2 {
                crossed.append((p.y, i, false))
            }
        }
        for c in crossed.sorted(by: { $0.top > $1.top }) {
            if platforms[c.index].kind == .breaking {
                platforms[c.index].broken = 0
                continue
            }
            y = c.top
            vy = c.spring ? Self.springVelocity : Self.bounceVelocity
            if c.spring { platforms[c.index].sprung = 0 }
            squash = 0.1
            return
        }
    }

    // MARK: Platforms

    /// Makes platforms until they reach well above the top of the view.
    mutating func fill() {
        while lastSolid.y < cameraY + GameWorld.height + 80 { addPlatform() }
    }

    /// The next bounceable platform, reachable from the last one, and sometimes a breaking one between them.
    private mutating func addPlatform() {
        let from = lastSolid
        let d = Self.difficulty(at: from.y)
        let gap = Double.random(in: Self.gapRange(difficulty: d), using: &rng)
        let w = Self.startWidth + (Self.endWidth - Self.startWidth) * d
        var p = Platform(kind: .plain, x: from.x, y: from.y + gap, w: w)
        let moving = p.y >= Self.movingFrom && Double.random(in: 0..<1, using: &rng) < 0.08 + 0.32 * d
        let amplitude = moving ? Double.random(in: 20...(36 + 20 * d), using: &rng) : 0
        // Wherever the player bounces on `from` it lands on the new one, from a platform end to the other's.
        let limit = Self.reach(rising: gap) - (from.w - w) / 2
        var placed = false
        for _ in 0..<40 {
            let c = Double.random(in: (w / 2 + amplitude)...(GameWorld.width - w / 2 - amplitude), using: &rng)
            if Self.farthest(from.span, (c - amplitude)...(c + amplitude)) <= limit {
                p.x = c
                if moving {
                    p.kind = .moving
                    p.minX = c - amplitude
                    p.maxX = c + amplitude
                    p.speed = 30 + 40 * d
                    p.x = Double.random(in: p.minX...p.maxX, using: &rng)
                    p.direction = Bool.random(using: &rng) ? 1 : -1
                }
                placed = true
                break
            }
        }
        // Rarely nothing fits: right above the middle of the last one's span.
        if !placed { p.x = (from.span.lowerBound + from.span.upperBound) / 2 }
        if p.kind == .plain, p.y >= Self.springFrom, from.spring == nil,
           Double.random(in: 0..<1, using: &rng) < Self.springChance {
            let room = w / 2 - Self.springW / 2 - 3
            p.spring = Double.random(in: -room...room, using: &rng)
        }
        // A breaking platform in between, anywhere sideways, more often the higher it gets.
        if gap >= 18, Double.random(in: 0..<1, using: &rng) < 0.12 + 0.38 * d {
            let by = from.y + gap * Double.random(in: 0.4...0.6, using: &rng)
            let bx = Double.random(in: (w / 2)...(GameWorld.width - w / 2), using: &rng)
            platforms.append(Platform(kind: .breaking, x: bx, y: by, w: w))
        }
        platforms.append(p)
        lastSolid = p
    }

    static func gapRange(difficulty d: Double) -> ClosedRange<Double> {
        let lo = startGap.lowerBound + (endGap.lowerBound - startGap.lowerBound) * d
        let hi = startGap.upperBound + (endGap.upperBound - startGap.upperBound) * d
        return lo...hi
    }

    /// Seconds from a bounce until the player's feet come back down to `height` above where it bounced.
    static func airTime(height: Double, velocity: Double = bounceVelocity) -> Double {
        (velocity + max(0, velocity * velocity - 2 * gravity * height).squareRoot()) / gravity
    }

    /// The least sideways distance the player covers in `t` seconds of holding an arrow: starting at full speed the
    /// other way, it takes 2 × topSpeed / steerAcceleration to come back to where it was going full speed.
    static func sideways(in t: Double) -> Double {
        topSpeed * max(0, t - 2 * topSpeed / steerAcceleration)
    }

    /// How far apart sideways (center to center) a platform `height` above the last one can be and still be reached.
    static func reach(rising height: Double) -> Double {
        sideways(in: airTime(height: height)) - reachMargin
    }

    /// The farthest apart, around the wrap, a center in `a` and a center in `b` can be.
    static func farthest(_ a: ClosedRange<Double>, _ b: ClosedRange<Double>) -> Double {
        let lo = b.lowerBound - a.upperBound, hi = b.upperBound - a.lowerBound
        let half = GameWorld.width / 2
        // Half the width apart is as far as it gets: is a difference of half (plus whole widths) in range?
        let k = ((lo - half) / GameWorld.width).rounded(.up)
        if half + k * GameWorld.width <= hi { return half }
        return max(wrappedDistance(lo), wrappedDistance(hi))
    }

    /// Distance sideways from `a` to `b` going the short way around.
    static func distance(_ a: Double, _ b: Double) -> Double { wrappedDistance(b - a) }

    static func wrappedDistance(_ d: Double) -> Double {
        let m = abs(d).truncatingRemainder(dividingBy: GameWorld.width)
        return min(m, GameWorld.width - m)
    }

    /// `d` wrapped into -width/2 ..< width/2: the short way from one center to another, with its direction.
    static func shortest(_ d: Double) -> Double {
        wrap(d + GameWorld.width / 2) - GameWorld.width / 2
    }

    static func wrap(_ v: Double) -> Double {
        v - (v / GameWorld.width).rounded(.down) * GameWorld.width
    }

    private static func approach(_ v: Double, _ target: Double, by step: Double) -> Double {
        abs(target - v) <= step ? target : v + (target > v ? step : -step)
    }

    // MARK: Drawing

    public func shapes() -> [GameShape] {
        var out: [GameShape] = []
        // Faint ruled lines, scrolling with the climb.
        var line = (cameraY / Self.lineSpacing).rounded(.up) * Self.lineSpacing
        while line < cameraY + GameWorld.height {
            out.append(GameShape(.ground, x: 0, y: line - cameraY, w: GameWorld.width, h: 0.5))
            line += Self.lineSpacing
        }

        for p in platforms {
            let left = p.x - p.w / 2, top = p.y - cameraY
            switch p.kind {
            case .plain, .moving:
                out.append(GameShape(p.kind == .plain ? .block : .accent, x: left, y: top - Self.thickness,
                                     w: p.w, h: Self.thickness))
            case .breaking:
                // Three pieces with cracks between, a little out of line; once landed on they drift apart and drop.
                let t = p.broken ?? 0
                let piece = (p.w - 4) / 3
                let drop = p.broken == nil ? 0 : Self.gravity * 0.5 * t * t
                for (i, nudge) in [0.6, -0.4, 0.3].enumerated() {
                    let spread = Double(i - 1) * 24 * t
                    out.append(GameShape(.ground, x: left + Double(i) * (piece + 2) + spread,
                                         y: top - Self.thickness + nudge - drop - Double(i % 2) * drop * 0.3,
                                         w: piece, h: Self.thickness))
                }
            }
            if let s = p.spring {
                let stretched = p.sprung.map { $0 < 0.25 } ?? false
                out.append(GameShape(.pickup, x: p.x + s - Self.springW / 2, y: top, w: Self.springW,
                                     h: stretched ? Self.springH + 4 : Self.springH))
            }
        }

        // The player, squashed for a moment after a bounce, with a nub on the side it faces. Near a side it shows
        // at both, as it wraps.
        let w = squash > 0 ? Self.playerW + 3 : Self.playerW, h = squash > 0 ? Self.playerH - 3 : Self.playerH
        let feet = y - cameraY
        var body = [GameShape(.player, x: x - w / 2, y: feet, w: w, h: h)]
        body.append(GameShape(.player, x: facing > 0 ? x + w / 2 - 1 : x - w / 2 - 3, y: feet + h - 6, w: 4, h: 3))
        for s in body {
            out.append(s)
            if s.x < 0 { out.append(GameShape(s.kind, x: s.x + GameWorld.width, y: s.y, w: s.w, h: s.h)) }
            if s.x + s.w > GameWorld.width { out.append(GameShape(s.kind, x: s.x - GameWorld.width, y: s.y, w: s.w, h: s.h)) }
        }
        return out.compactMap(Self.clipped)
    }

    /// `s` cut to the game area, or nil if none of it is inside.
    private static func clipped(_ s: GameShape) -> GameShape? {
        let x0 = max(0, s.x), x1 = min(GameWorld.width, s.x + s.w)
        let y0 = max(0, s.y), y1 = min(GameWorld.height, s.y + s.h)
        guard x1 > x0, y1 > y0 else { return nil }
        return GameShape(s.kind, x: x0, y: y0, w: x1 - x0, h: y1 - y0)
    }
}
