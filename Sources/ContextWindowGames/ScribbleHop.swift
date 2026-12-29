import Foundation

/// Bounce up a column of platforms: the player bounces by itself, ←/→ held steer it, and leaving one side brings it
/// in at the other. Space shoots straight up. Platforms are landed on only while falling. Plain ones bounce, moving ones slide sideways,
/// breaking ones crumble with no bounce, and a spring on top bounces much higher. The view follows the highest point
/// and never moves down; falling below it ends the run. The score is the height climbed.
///
/// What makes it hard is losing the safe spot: the view also creeps up by itself, some platforms last one bounce or
/// burn away, bugs patrol over others, and holes wait just past them. They come in stretches of one trick at a time,
/// with a few ordinary platforms between, then mixed.
///
/// The world is a column with height `y` growing up from the start; the view shows `viewHeight` of it from
/// `cameraY` up. Every bounceable (non-breaking) platform is made in a chain where each one can be reached from
/// the one before it, sideways included, wherever on it the player bounces and however fast it's going.
public struct ScribbleHop: MiniGame {
    public static let title = "Scribble Hop"
    public var keyHints: [KeyHint] { [KeyHint("←→", "steer"), KeyHint("space", "shoot")] }
    public var usesArrows: Bool { true }
    /// Taller than the other games, to see bugs a couple of seconds before getting up to them.
    public static let viewHeight = 220.0

    enum Kind: Equatable {
        case plain, moving, breaking
    }

    /// How long a platform lasts: for good, for one bounce, or until its fuse burns down.
    enum Wear: Equatable {
        case lasting, once, fuse
    }

    /// A run of platforms with one trick, or none.
    enum Stretch: Equatable {
        case calm, sliding, vanishing, bugs, fuses, holes, mixed
    }

    /// A bug going back and forth over a platform. Touching it ends the run, except from above: that squashes it and
    /// bounces the player. A shot squashes it too.
    struct Bug: Equatable {
        /// Where it goes, moving like a platform: `x` is its center, `y` its bottom.
        var path: Platform
        /// Seconds since it was squashed; nil while it's about.
        var squashed: Double?
        var x: Double { path.x }
        var y: Double { path.y }
    }

    /// A shot going straight up: its center sideways, and the height of its bottom.
    struct Shot: Equatable {
        var x, y: Double
    }

    /// A hole in the page, around this center. Falling in ends the run.
    struct Hole: Equatable {
        var x, y: Double
    }

    struct Platform: Equatable {
        var kind: Kind
        var wear = Wear.lasting
        /// Seconds a fuse has burned; nil before it's lit.
        var burned: Double?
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
        /// Seconds since it broke, was used up or burned away, while what's left of it shows. nil while whole.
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

    /// A bounce rises 236² / (2 × 460) ≈ 60 in about 0.5 s; a spring's rises about 237.
    static let gravity = 460.0, bounceVelocity = 236.0, springVelocity = 467.0
    static var bounceHeight: Double { bounceVelocity * bounceVelocity / (2 * gravity) }
    static var springHeight: Double { springVelocity * springVelocity / (2 * gravity) }
    /// Holding an arrow speeds up sideways to `topSpeed` (in 0.09 s); letting go eases off to a stop (in 0.06 s).
    /// Slow enough that letting go a little late still lands on a narrow platform.
    static let topSpeed = 90.0, steerAcceleration = 1000.0, easeOff = 1400.0
    static let playerW = 14.0, playerH = 14.0
    /// Platforms are this thick, and narrow from `startWidth` to `endWidth` as the climb gets harder.
    static let thickness = 4.0, startWidth = 30.0, endWidth = 20.0
    /// The gap between a breaking platform's halves.
    static let crack = 2.5
    static let springW = 8.0, springH = 7.0
    /// A landing counts this far past a platform's end too, so a near miss by a hair still lands.
    static let landingSlack = 4.0
    /// The view keeps the highest point the player has reached this far above its bottom: the platform a bounce
    /// left from shows 40 up, with room below it (low down, for the one before, so a miss can still land), and all
    /// the rest of the view is for what's coming.
    static let anchor = 100.0
    /// Height between one platform of the chain and the next: from 24–32 at the start to 40–50 at `rampHeight`.
    /// The most is well under a bounce, so there's time in the air to move sideways too.
    static let startGap = 24.0...32.0, endGap = 40.0...50.0
    static let rampHeight = 3000.0
    /// The top of the platform the player starts on.
    static let startTop = 14.0
    /// The heights each kind of stretch comes from, in the order they're met.
    static let tricks: [(stretch: Stretch, from: Double)] = [(.sliding, 180), (.vanishing, 340), (.bugs, 600), (.fuses, 900),
                                                             (.holes, 1200), (.mixed, 1600)]
    /// Seconds a fuse burns, from when the player first gets as high as its platform: at the start and at the end
    /// of the ramp.
    static let startBurn = 1.9, endBurn = 1.35
    /// It flashes for this long before it's gone.
    static let lastFlash = 0.5
    static let bugW = 14.0, bugH = 9.0
    /// A bug's bottom is this far above its platform.
    static let bugLift = 9.0
    /// Over the platform before its own, a bug's center stops this far short of the middle.
    static let bugKeepsOff = 4.0
    static let holeRadius = 9.0
    /// Shots go up at `shotSpeed`, well over what a bounce leaves at, at most one every `shotEvery` s.
    static let shotSpeed = 460.0, shotEvery = 0.18, shotW = 3.0, shotH = 7.0
    /// Space does nothing for this long after a run ends, so shooting to the last doesn't skip the score.
    static let restartDelay = 0.5
    /// Hits on bugs and holes count this far inside the player's outline, so a graze is forgiven; a shot this far past a
    /// bug still hits it.
    static let graze = 2.0
    /// Past `creepFrom`, the view climbs by itself at `startCreep` px/s, up to `endCreep` at `rampHeight`.
    static let creepFrom = 250.0, startCreep = 4.0, endCreep = 14.0
    /// Moving platforms come from this height, springs from `springFrom`.
    static let movingFrom = 180.0, springFrom = 600.0, springChance = 0.13
    /// At the start the next platform is at most this share of the way sideways it could be, widening to all of
    /// it at `rampHeight`; and the chance of another plain platform in between, falling to none there (none at all:
    /// the view stays sparse, a few platforms to pick from).
    static let startSpread = 0.9, extraChance = 0.0
    /// The next platform is at least this many platform widths to one side, center to center, wherever that fits.
    static let sidestep = 1.0
    /// A platform in between keeps this far from the others, unless it's at least `vertical` above or below them.
    static let clearance = (vertical: 10.0, sideways: 8.0)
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
    var bugs: [Bug] = []
    var holes: [Hole] = []
    private(set) var shots: [Shot] = []
    /// Seconds until it can shoot again, and seconds since the run ended.
    private var reload = 0.0, overFor = 0.0
    /// The stretch being made, how many of its platforms are still to come, and how many tricks have been met.
    private var stretch = Stretch.calm, stretchLeft = 4, met = 0
    private(set) var heldLeft = false, heldRight = false
    /// Which way the player faces: the way it last steered.
    private var facing = 1.0
    /// Seconds left of the squash drawn after a bounce.
    private var squash = 0.0
    /// The most recent bounceable platform made; the next one is made reachable from it.
    private var lastSolid: Platform
    /// The most recent spring: where it is sideways, and the height its throw starts from.
    private var lastSpring: (x: Double, top: Double)?
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        // The run starts on a floor as wide as the game, to get the feel of steering on.
        let start = Platform(kind: .plain, x: GameWorld.width / 2, y: Self.startTop, w: GameWorld.width)
        platforms = [start]
        lastSolid = start
        fill()
    }

    /// How far into the ramp a height is, 0...1.
    static func difficulty(at height: Double) -> Double { min(max(height - startTop, 0) / rampHeight, 1) }
    var difficulty: Double { Self.difficulty(at: highest) }

    public mutating func press() {
        if isOver {
            guard overFor >= Self.restartDelay else { return }
            let (left, right) = (heldLeft, heldRight)
            self = ScribbleHop(seed: seed &+ 1)
            heldLeft = left
            heldRight = right
        }
        guard !isStarted else {
            guard reload <= 0 else { return }
            shots.append(Shot(x: x, y: y + Self.playerH))
            reload = Self.shotEvery
            return
        }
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
        let dt = min(dt, maxStep)
        if isOver { overFor += dt }
        guard isStarted, !isOver else { return }
        reload -= dt
        squash = max(0, squash - dt)
        for i in bugs.indices {
            if let t = bugs[i].squashed { bugs[i].squashed = t + dt } else { bugs[i].path.slide(dt) }
        }
        moveShots(dt)
        for i in platforms.indices {
            platforms[i].slide(dt)
            if platforms[i].wear == .fuse, platforms[i].broken == nil {
                if let b = platforms[i].burned { platforms[i].burned = b + dt }
                else if highest >= platforms[i].y { platforms[i].burned = 0 }
                if (platforms[i].burned ?? 0) >= Self.burnTime(at: platforms[i].y) { platforms[i].broken = 0 }
            }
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
        if touchesHazard() {
            isOver = true
            return
        }

        highest = max(highest, y)
        if highest > Self.creepFrom { cameraY += Self.creep(difficulty: difficulty) * dt }
        cameraY = max(cameraY, highest - Self.anchor)
        bugs.removeAll { $0.y + Self.bugH < cameraY || ($0.squashed ?? 0) > 0.5 }
        holes.removeAll { $0.y + Self.holeRadius < cameraY }
        // Platforms leave once their top is below the view; a broken one's pieces once they've fallen away.
        platforms.removeAll { p in p.broken.map { $0 > 0.8 } ?? (p.y < cameraY) }
        fill()
        if y + Self.playerH < cameraY { isOver = true }
    }

    static func burnTime(at height: Double) -> Double { startBurn + (endBurn - startBurn) * difficulty(at: height) }
    static func creep(difficulty d: Double) -> Double { startCreep + (endCreep - startCreep) * d }

    /// Shots go through platforms and holes, up to the top of the view. One that meets a bug on its way squashes it.
    private mutating func moveShots(_ dt: Double) {
        shots = shots.compactMap { s in
            let rise = Self.shotSpeed * dt
            if let hit = bugs.indices.filter({ i in
                bugs[i].squashed == nil && Self.distance(s.x, bugs[i].x) < (Self.bugW + Self.shotW) / 2 + Self.graze
                    && s.y < bugs[i].y + Self.bugH && s.y + Self.shotH + rise > bugs[i].y
            }).min(by: { bugs[$0].y < bugs[$1].y }) {
                bugs[hit].squashed = 0
                return nil
            }
            return s.y + rise < cameraY + Self.viewHeight ? Shot(x: s.x, y: s.y + rise) : nil
        }
    }

    private func touchesHazard() -> Bool {
        bugs.contains { $0.squashed == nil && Self.touches(bugX: $0.x, bugY: $0.y, x: x, y: y) }
            || holes.contains { Self.touches(hole: $0, x: x, y: y) }
    }

    /// Whether a player at (`x`, `y`) touches a bug at (`bugX`, `bugY`) or falls into `hole`.
    static func touches(bugX: Double, bugY: Double, x: Double, y: Double) -> Bool {
        distance(x, bugX) < (bugW + playerW) / 2 - graze && y + graze < bugY + bugH && y + playerH - graze > bugY
    }

    static func touches(hole: Hole, x: Double, y: Double) -> Bool {
        let dx = distance(x, hole.x), dy = y + playerH / 2 - hole.y
        return (dx * dx + dy * dy).squareRoot() < holeRadius + playerW / 2 - 2 * graze
    }

    /// The player's feet came down from `before` to `y` this step: bounce off the highest surface crossed. A breaking
    /// platform crossed on the way crumbles and the fall goes on.
    private mutating func land(from before: Double) {
        // Coming down on a bug squashes it, also when it slides in underneath: feet above its middle are enough.
        for i in bugs.indices where bugs[i].squashed == nil {
            let top = bugs[i].y + Self.bugH
            if before >= bugs[i].y + Self.bugH / 2, y <= top, Self.distance(x, bugs[i].x) < (Self.bugW + Self.playerW) / 2 {
                bugs[i].squashed = 0
                y = max(y, top)
                vy = Self.bounceVelocity
                squash = 0.1
                return
            }
        }
        var crossed: [(top: Double, index: Int, spring: Bool)] = []
        for (i, p) in platforms.enumerated() where p.broken == nil {
            if let s = p.spring, before >= p.y + Self.springH, y <= p.y + Self.springH,
               Self.distance(x, p.x + s) < (Self.springW + Self.playerW) / 2 {
                crossed.append((p.y + Self.springH, i, true))
            }
            if before >= p.y, y <= p.y, Self.distance(x, p.x) < (p.w + Self.playerW) / 2 + Self.landingSlack {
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
            if platforms[c.index].wear == .once { platforms[c.index].broken = 0 }
            squash = 0.1
            return
        }
    }

    // MARK: Platforms

    /// Makes platforms until they reach well above the top of the view.
    mutating func fill() {
        while lastSolid.y < cameraY + Self.viewHeight + 80 { addPlatform() }
    }

    /// The next bounceable platform, reachable from the last one, and sometimes a breaking one between them.
    private mutating func addPlatform() {
        let from = lastSolid
        let d = Self.difficulty(at: from.y)
        let gap = Double.random(in: Self.gapRange(difficulty: d), using: &rng)
        let w = Self.startWidth + (Self.endWidth - Self.startWidth) * d
        var p = Platform(kind: .plain, x: from.x, y: from.y + gap, w: w)
        nextStretch(at: p.y, difficulty: d)
        func chance(_ c: Double) -> Bool { Double.random(in: 0..<1, using: &rng) < c }
        let moving = p.y >= Self.movingFrom && chance(stretch == .sliding ? 0.85 : stretch == .mixed ? 0.35 : 0.05 + 0.15 * d)
        switch stretch {
        case .vanishing: if chance(0.85) { p.wear = .once }
        case .fuses: if !moving, chance(0.85) { p.wear = .fuse }
        case .mixed: if chance(0.35) { p.wear = .once } else if !moving, chance(0.35) { p.wear = .fuse }
        case .calm, .sliding, .bugs, .holes: break
        }
        // A moving one slides at most as far as can be reached from it at the biggest gap, so that if nothing else
        // fits, right above the middle of its slide does.
        let amplitude = moving ? Double.random(in: 16...min(28 + 20 * d, Self.reach(rising: Self.endGap.upperBound) - 1),
                                               using: &rng) : 0
        // Wherever the player bounces on `from` it lands on the new one, from a platform end to the other's.
        // From the floor anything goes: the player can bounce on it for as long as it takes to get under the next one.
        // Low down, the next one is also closer sideways than it has to be.
        let limit = from.w >= GameWorld.width ? .infinity
            : Self.reach(rising: gap) * (Self.startSpread + (1 - Self.startSpread) * d) - (from.w - w) / 2
        // Up to a gap below the top of a spring's throw, it can also be reached coming down from the throw: at least
        // one of those is in what the view keeps after it, so there's a platform to come down on.
        func fromSpring(_ span: ClosedRange<Double>) -> Bool {
            guard let spring = lastSpring, p.y < spring.top + Self.springHeight - Self.endGap.upperBound else { return true }
            let t = Self.airTime(height: p.y - spring.top, velocity: Self.springVelocity)
            return Self.farthest(spring.x...spring.x, span) + (Self.springW + Self.playerW) / 2
                <= Self.sideways(in: t) - Self.reachMargin
        }
        var placed = false
        for attempt in 0..<60 {
            let c = Double.random(in: (w / 2 + amplitude)...(GameWorld.width - w / 2 - amplitude), using: &rng)
            // Off to one side if it can be, so the climb zigzags instead of going straight up.
            if attempt < 40, Self.distance(c, from.x) < Self.sidestep * w { continue }
            if crossesHole(from: from, to: c, amplitude: amplitude, y: p.y, w: w) { continue }
            if Self.farthest(from.span, (c - amplitude)...(c + amplitude)) <= limit, fromSpring((c - amplitude)...(c + amplitude)) {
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
        // Rarely nothing fits: right above the middle of the last one's span, or as near toward the spring from
        // there as it takes.
        if !placed {
            let middle = (from.span.lowerBound + from.span.upperBound) / 2
            p.x = middle
            if let spring = lastSpring {
                let toward = Self.shortest(spring.x - middle)
                for i in 0...10 {
                    let c = min(max(Self.wrap(middle + toward * Double(i) / 10), w / 2), GameWorld.width - w / 2)
                    if Self.farthest(from.span, c...c) <= Self.reach(rising: gap) - (from.w - w) / 2, fromSpring(c...c) {
                        p.x = c
                        break
                    }
                }
            }
        }
        // One throw at a time: no spring until past the top of the last one's, whose landing the platforms are made for.
        // Nor under a hole, or where a bug is about.
        if p.kind == .plain, p.wear == .lasting, p.y >= Self.springFrom, p.y > (lastSpring?.top ?? 0) + Self.springHeight,
           stretch != .bugs, holes.allSatisfy({ $0.y + Self.holeRadius < p.y }),
           Double.random(in: 0..<1, using: &rng) < Self.springChance {
            let room = w / 2 - Self.springW / 2 - 3
            p.spring = Double.random(in: -room...room, using: &rng)
            lastSpring = (p.x + p.spring!, p.y + Self.springH)
        }
        // Low down, often another plain one in between, somewhere else sideways, so a miss can still land: it too
        // is reachable from the last one, and the new one from it. Higher up, a breaking one in between instead,
        // anywhere sideways, more and more often.
        var extra = false
        if gap >= 22, Double.random(in: 0..<1, using: &rng) < Self.extraChance * (1 - d) {
            let ey = from.y + gap * Double.random(in: 0.4...0.6, using: &rng)
            for _ in 0..<20 {
                let ex = Double.random(in: (w / 2)...(GameWorld.width - w / 2), using: &rng)
                let fromLimit = from.w >= GameWorld.width ? .infinity
                    : Self.reach(rising: ey - from.y) - (from.w - w) / 2
                if Self.farthest(from.span, ex...ex) <= fromLimit,
                   Self.farthest(ex...ex, p.span) <= Self.reach(rising: p.y - ey), isClear(ex, ey, w, besides: p) {
                    platforms.append(Platform(kind: .plain, x: ex, y: ey, w: w))
                    extra = true
                    break
                }
            }
        }
        if !extra, gap >= 18, Double.random(in: 0..<1, using: &rng) < 0.12 + 0.38 * d {
            let by = from.y + gap * Double.random(in: 0.4...0.6, using: &rng)
            for _ in 0..<10 {
                let bx = Double.random(in: (w / 2)...(GameWorld.width - w / 2), using: &rng)
                if isClear(bx, by, w, besides: p),
                   holes.allSatisfy({ abs($0.y - by) > 14 || Self.distance($0.x, bx) > w / 2 + Self.holeRadius + 4 }) {
                    platforms.append(Platform(kind: .breaking, x: bx, y: by, w: w))
                    break
                }
            }
        }
        addHazard(over: p, from: from, difficulty: d)
        platforms.append(p)
        lastSolid = p
    }

    /// Counts a platform at `y` into its stretch, starting the next one when the last is done: a trick (one not met
    /// yet, as soon as it's high enough for it), then a few calm platforms, and so on.
    private mutating func nextStretch(at y: Double, difficulty d: Double) {
        if stretchLeft > 0 {
            stretchLeft -= 1
            return
        }
        if stretch != .calm {
            stretch = .calm
            stretchLeft = d < 0.5 ? 2 : 1
        } else if met < Self.tricks.count, y >= Self.tricks[met].from {
            stretch = Self.tricks[met].stretch
            met += 1
            stretchLeft = 4
        } else if met > 0 {
            // Mixed more and more often.
            let mixed = met == Self.tricks.count && Double.random(in: 0..<1, using: &rng) < 0.25 + 0.5 * d
            // Bugs and holes twice as often as the rest.
            let known = Self.tricks.prefix(min(met, Self.tricks.count - 1)).map(\.stretch)
            let pool = known + known.filter { $0 == .bugs || $0 == .holes }
            stretch = mixed ? .mixed : pool[Int.random(in: 0..<pool.count, using: &rng)]
            stretchLeft = Int.random(in: 3...(5 + Int(3 * d)), using: &rng)
        }
    }

    /// Sometimes a bug over `p`, or a hole just past it, in the stretches that have them. A bug goes back and forth
    /// between the platform before, `from`, and `p`; both last, so there's somewhere to shoot it from, or to wait for it
    /// to move off. A hole is on the far side of `p`, out of the way in.
    private mutating func addHazard(over p: Platform, from: Platform, difficulty d: Double) {
        let bug: Bool
        switch stretch {
        case .bugs: bug = true
        case .holes: bug = false
        case .mixed: bug = Bool.random(using: &rng)
        case .calm, .sliding, .vanishing, .fuses: return
        }
        guard Double.random(in: 0..<1, using: &rng) < (stretch == .mixed ? 0.65 : 0.9), p.kind == .plain, p.spring == nil,
              from.w < Double(GameWorld.width), p.y > (lastSpring?.top ?? 0) + Self.springHeight + Self.bounceHeight else { return }
        let across = Self.shortest(p.x - from.x), side = across >= 0 ? 1.0 : -1.0
        if bug {
            guard p.wear == .lasting, from.wear == .lasting, from.kind == .plain, abs(across) >= 24,
                  bugs.last.map({ p.y - $0.y > 70 }) ?? true else { return }
            // From over the near half of `from` to past `p`, as far as there's room for: across the way up, so it takes
            // a shot, or good timing. Bouncing on the other half of `from` is out of its way.
            let near = p.x - across + side * Self.bugKeepsOff
            guard let far = stride(from: Double.random(in: 14...34, using: &rng), through: 0, by: -4).lazy.map({ p.x + side * $0 })
                .first(where: { far in
                    let lo = min(near, far), hi = max(near, far)
                    return lo >= Self.bugW / 2 && hi <= GameWorld.width - Self.bugW / 2
                        && self.leavesRoomToBounce(lo...hi, halfWidth: Self.bugW / 2, bottom: p.y + Self.bugLift, besides: from)
                }) else { return }
            let lo = min(near, far), hi = max(near, far)
            var path = Platform(kind: .moving, x: Double.random(in: lo...hi, using: &rng), y: p.y + Self.bugLift, w: Self.bugW)
            path.minX = lo
            path.maxX = hi
            path.speed = 34 + 26 * d
            path.direction = Bool.random(using: &rng) ? 1 : -1
            bugs.append(Bug(path: path))
        } else {
            guard from.kind == .plain else { return }
            for _ in 0..<8 {
                let x = p.x + side * (p.w / 2 + Self.playerW / 2 + Self.holeRadius + Double.random(in: 6...18, using: &rng))
                let y = p.y + Double.random(in: 4...26, using: &rng)
                if x >= Self.holeRadius + 2, x <= GameWorld.width - Self.holeRadius - 2,
                   leavesRoomToBounce(x...x, halfWidth: Self.holeRadius, bottom: y - Self.holeRadius) {
                    holes.append(Hole(x: x, y: y))
                    return
                }
            }
        }
    }

    /// Whether the player can bounce in place on any platform made so far (not counting the one a hazard is put over, or
    /// `other`), wherever it slides, without touching a hazard over `span` whose bottom is at `bottom`.
    private func leavesRoomToBounce(_ span: ClosedRange<Double>, halfWidth: Double, bottom: Double,
                                    besides other: Platform? = nil) -> Bool {
        platforms.allSatisfy { q in
            guard q.kind != .breaking, q != other, q.y + Self.bounceHeight + Self.playerH > bottom else { return true }
            // The nearest the two get, around the wrap.
            let between = Self.shortest((span.lowerBound + span.upperBound) / 2 - (q.span.lowerBound + q.span.upperBound) / 2)
            let reach = (span.upperBound - span.lowerBound + q.span.upperBound - q.span.lowerBound) / 2
            return abs(between) - reach >= halfWidth + Self.playerW / 2
        }
    }

    /// Whether the way from `from` to a platform centered at `x` (sliding by `amplitude`) goes past a hole.
    private func crossesHole(from: Platform, to x: Double, amplitude: Double, y: Double, w: Double) -> Bool {
        let room = max(w, from.w) / 2 + Self.playerW / 2 + Self.holeRadius
        let toward = Self.shortest(x - from.x), slide = (from.maxX - from.minX) / 2
        return holes.contains { h in
            guard h.y + Self.holeRadius > from.y, h.y - Self.holeRadius < y + Self.bounceHeight + Self.playerH else { return false }
            let at = Self.shortest(h.x - from.x)
            return at > min(-slide, toward - amplitude) - room && at < max(slide, toward + amplitude) + room
        }
    }

    /// Whether a platform `w` wide at (`x`, `y`) keeps clear of the ones near that height (and of `other`, not made
    /// yet), wherever a moving one slides: none overlap or sit just above or below each other.
    private func isClear(_ x: Double, _ y: Double, _ w: Double, besides other: Platform) -> Bool {
        (platforms.suffix(8) + [other]).allSatisfy { o in
            abs(o.y - y) >= Self.clearance.vertical
                || Self.distance(x, min(max(x, o.span.lowerBound), o.span.upperBound)) >= (w + o.w) / 2 + Self.clearance.sideways
        }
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
        while line < cameraY + Self.viewHeight {
            out.append(GameShape(.ground, x: 0, y: line - cameraY, w: GameWorld.width, h: 0.5))
            line += Self.lineSpacing
        }

        for h in holes {
            // Round, from three crossed boxes: a violet rim and a dark middle.
            for (kind, r) in [(GameShape.Kind.nightEdge, Self.holeRadius), (.nightHill, Self.holeRadius - 2)] {
                for (w, t) in [(1.0, 0.5), (0.5, 1.0), (0.8, 0.8)] {
                    out.append(GameShape(kind, x: h.x - r * w, y: h.y - cameraY - r * t, w: 2 * r * w, h: 2 * r * t))
                }
            }
        }

        for p in platforms {
            let left = p.x - p.w / 2, top = p.y - cameraY
            switch p.kind {
            case .plain where p.wear != .lasting, .moving where p.wear != .lasting:
                out.append(contentsOf: Self.wornShapes(p, left: left, top: top))
            case .plain, .moving:
                out.append(GameShape(p.kind == .plain ? .block : .path, x: left, y: top - Self.thickness,
                                     w: p.w, h: Self.thickness))
            case .breaking:
                // Two halves with a crack between, a little out of line; once landed on they drift apart and drop.
                let t = p.broken ?? 0
                let piece = (p.w - Self.crack) / 2
                let drop = p.broken == nil ? 0 : Self.gravity * 0.5 * t * t
                for (i, nudge) in [0.5, -0.5].enumerated() {
                    let spread = (Double(i) * 2 - 1) * 16 * t
                    out.append(GameShape(.wood, x: left + Double(i) * (piece + Self.crack) + spread,
                                         y: top - Self.thickness + nudge - drop - Double(i) * drop * 0.3,
                                         w: piece, h: Self.thickness))
                }
            }
            if let s = p.spring {
                let stretched = p.sprung.map { $0 < 0.25 } ?? false
                // A coil: narrow turns with gaps between, a plate on top. It's twice as tall just after a throw.
                let h = stretched ? Self.springH * 2 : Self.springH, turn = (h - 2) / 3
                for i in 0..<3 {
                    out.append(GameShape(.metal, x: p.x + s - Self.springW / 2 + (i % 2 == 0 ? 0.5 : 1.5), y: top + Double(i) * turn,
                                         w: Self.springW - 2, h: 1.2))
                }
                out.append(GameShape(.metal, x: p.x + s - Self.springW / 2, y: top + h - 2, w: Self.springW, h: 2))
            }
        }

        for b in bugs { out.append(contentsOf: Self.bugShapes(b, bottom: b.y - cameraY)) }

        for s in shots { out.append(GameShape(.player, x: s.x - Self.shotW / 2, y: s.y - cameraY, w: Self.shotW, h: Self.shotH)) }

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

    /// A platform good for one bounce: solid white, shrinking to nothing once it's used. One with a fuse: gold, and on
    /// fire once lit. Flames eat in from both ends and grow, what's left of the gold shrinks to the middle, sparks fly
    /// up, and it flashes just before it's gone, in a burst.
    private static func wornShapes(_ p: Platform, left: Double, top: Double) -> [GameShape] {
        if p.wear == .once {
            let w = p.w * (1 - (p.broken ?? 0) / 0.15)
            return w > 0 ? [GameShape(.player, x: p.x - w / 2, y: top - thickness, w: w, h: thickness)] : []
        }
        if let t = p.broken {
            guard t < 0.3 else { return [] }
            return (0..<6).map { i in
                let side = Double(i) - 2.5, up = (i % 2 == 0 ? 70 : 40) * t - 200 * t * t
                return GameShape(i % 2 == 0 ? .fire : .hazard, x: p.x - 1.5 + side * (4 + 25 * t), y: top - thickness + up, w: 3, h: 3)
            }
        }
        guard let burned = p.burned else { return [GameShape(.pickup, x: left, y: top - thickness, w: p.w, h: thickness)] }
        let total = burnTime(at: p.y), share = min(burned / total, 1)
        let flash = total - burned < lastFlash && Int(burned * 16) % 2 == 0
        var out = [GameShape(flash ? .player : .fire, x: left, y: top - thickness, w: p.w, h: thickness)]
        let gold = p.w * (1 - share)
        if !flash, gold > 1 { out.append(GameShape(.pickup, x: p.x - gold / 2, y: top - thickness, w: gold, h: thickness)) }
        // Flames along the top, flickering, tallest where it has burned longest: at the ends, then all along.
        let flames = Int(p.w / 4), each = p.w / Double(flames)
        for i in 0..<flames {
            let at = (Double(i) + 0.5) * each, inward = abs(at - p.w / 2) / (p.w / 2)
            let heat = min(max(share * 1.5 - (1 - inward) * 0.6, 0) + 0.15, 1)
            let flicker = 0.7 + 0.3 * sin(burned * 26 + Double(i) * 2.4)
            let h = 2 + 9 * heat * flicker
            out.append(GameShape(.fire, x: left + at - each / 2, y: top - 1, w: each, h: h))
            if h > 5 { out.append(GameShape(.hazard, x: left + at - each / 4, y: top - 1, w: each / 2, h: h * 0.55)) }
        }
        for i in 0..<3 {
            let t = (burned * 1.8 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let across = p.w * (0.2 + 0.3 * Double(i)) + 2 * sin(burned * 9 + Double(i))
            out.append(GameShape(.hazard, x: left + across, y: top + 5 + 14 * t, w: 1.5, h: 1.5))
        }
        return out
    }

    /// An orange bug with two dark eyes on the side it's going, and legs; squashed, it's flat and drops.
    private static func bugShapes(_ b: Bug, bottom: Double) -> [GameShape] {
        let left = b.x - bugW / 2
        if let t = b.squashed { return [GameShape(.hazard, x: left - 2, y: bottom - 200 * t * t, w: bugW + 4, h: 3)] }
        var out = [GameShape(.hazard, x: left, y: bottom + 2, w: bugW, h: bugH - 2)]
        for i in 0..<3 { out.append(GameShape(.hazard, x: left + 1.5 + Double(i) * 4.5, y: bottom, w: 2, h: 3)) }
        for i in 0..<2 {
            out.append(GameShape(.nightHill, x: b.x + b.path.direction * 3 - 3.5 + Double(i) * 4.5, y: bottom + 5, w: 2.5, h: 2.5))
        }
        return out
    }

    /// `s` cut to the game area, or nil if none of it is inside.
    private static func clipped(_ s: GameShape) -> GameShape? {
        let x0 = max(0, s.x), x1 = min(GameWorld.width, s.x + s.w)
        let y0 = max(0, s.y), y1 = min(Self.viewHeight, s.y + s.h)
        guard x1 > x0, y1 > y0 else { return nil }
        return GameShape(s.kind, x: x0, y: y0, w: x1 - x0, h: y1 - y0)
    }
}
