import Foundation

/// Bounce up a column of platforms: the player bounces by itself, ←/→ held steer it, and leaving one side brings it
/// in at the other. Space shoots straight up. Platforms are landed on only while falling. Plain ones bounce, moving ones slide sideways,
/// breaking ones crumble with no bounce, and a spring on top bounces much higher. The view follows the highest point
/// and never moves down; falling below it ends the run. The score is the height climbed.
///
/// What makes it hard is losing the safe spot: the view also creeps up by itself, some platforms last one bounce or
/// burn away, bugs patrol over others, and holes wait just past them.
///
/// Most of the way up is forked: two paths, each with one trick or none (or, higher up, a mix), side by side for a few
/// platforms, then back together. A hole may sit between them.
///
/// The world is a column with height `y` growing up from the start; the view shows `viewHeight` of it from
/// `cameraY` up. Every bounceable (non-breaking) platform is made as the next one on a path, where each one can be
/// reached from the one before it, sideways included, wherever on it the player bounces and however fast it's going.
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

    /// One hop of a path up: a platform and the next one on it, as they were made.
    struct Hop: Equatable {
        var from, to: Platform
    }

    /// Where a path up has got to: its last platform, what's coming on it and how many platforms more, and the springs
    /// whose throws its next platforms are made to catch (where each is sideways, and the height its throw starts from).
    private struct Path {
        var last: Platform
        var stretch = Stretch.calm
        var left = 4
        var springs: [(x: Double, top: Double)] = []
        /// Which side of the fork it sets off to (±1), until it has.
        var side: Double?
        /// Whether a spring is to end it: the reward for the harder path.
        var prize = false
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
    static let movingFrom = 180.0, springFrom = 600.0, springChance = 0.03
    /// At the start the next platform is at most this share of the way sideways it could be, widening to all of
    /// it at `rampHeight`.
    static let startSpread = 0.8
    /// The chance that the way up forks where a stretch ends, and how many platforms each path has before they head
    /// back together. Side by side, their platforms are `lanes` apart, center to center: far enough to be a choice,
    /// with room for a hole between.
    static let forkChance = 0.9, forkLength = 4...7, lanes = 76.0...150.0
    /// Where the way up may fork, sideways: with room on both sides.
    static let forkRoom = 70.0...(GameWorld.width - 70)
    /// The chance that the harder path ends in a spring.
    static let prizeChance = 0.4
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
    /// The paths being made: one, or two where the way up forks. And how many tricks have been met.
    private var paths: [Path]
    private var met = 0
    /// Whether this fork has its hole in the middle yet.
    private var forkHasHole = false
    /// The hops of every path, down to the bottom of the view.
    private(set) var hops: [Hop] = []
    private(set) var heldLeft = false, heldRight = false
    /// Which way the player faces: the way it last steered.
    private var facing = 1.0
    /// Seconds left of the squash drawn after a bounce.
    private var squash = 0.0
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        // The run starts on a floor as wide as the game, to get the feel of steering on.
        let start = Platform(kind: .plain, x: GameWorld.width / 2, y: Self.startTop, w: GameWorld.width)
        platforms = [start]
        paths = [Path(last: start)]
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
        hops.removeAll { $0.to.y < cameraY }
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

    /// Makes platforms until every path reaches well above the top of the view.
    mutating func fill() {
        while paths.map(\.last.y).min()! < cameraY + Self.viewHeight + 80 { grow() }
    }

    private mutating func chance(_ c: Double) -> Bool { Double.random(in: 0..<1, using: &rng) < c }

    /// The next platform: on the only path, or on the lower of two, until they can join again.
    private mutating func grow() {
        guard paths.count == 2 else {
            if paths[0].left <= 0 { nextStretch() }
            return addPlatform(to: paths.count == 2 && paths[1].last.y < paths[0].last.y ? 1 : 0)
        }
        if paths.allSatisfy({ $0.left <= 0 }), join() { return }
        addPlatform(to: paths[1].last.y < paths[0].last.y ? 1 : 0)
        addHoleBetween()
    }

    /// The next bounceable platform of a path, reachable from its last one, and sometimes a breaking one between them.
    /// With no place for it clear of the other path, it's tried again (`retry`) at another height.
    private mutating func addPlatform(to index: Int, retry: Int = 0) {
        let path = paths[index], other = paths.count == 2 ? paths[1 - index] : nil
        let from = path.last, stretch = path.stretch
        let d = Self.difficulty(at: from.y)
        // The first on each side of a fork is a smaller hop up, which leaves the time to get well off to that side.
        let gaps = Self.gapRange(difficulty: d)
        let gap = Double.random(in: gaps.lowerBound...(path.side == nil ? gaps.upperBound : gaps.lowerBound + 4), using: &rng)
        let w = Self.startWidth + (Self.endWidth - Self.startWidth) * d
        var p = Platform(kind: .plain, x: from.x, y: from.y + gap, w: w)
        let prize = path.prize && path.left <= 1 && canThrow(from: p.y)
        // The first on each side of a fork stays put, so both ways show plainly.
        let moving = !prize && path.side == nil && retry < 3 && p.y >= Self.movingFrom
            && chance(stretch == .sliding ? 0.85 : stretch == .mixed ? 0.35 : 0.05 + 0.15 * d)
        if !prize {
            switch stretch {
            case .vanishing: if chance(0.85) { p.wear = .once }
            case .fuses: if !moving, chance(0.85) { p.wear = .fuse }
            case .mixed: if chance(0.35) { p.wear = .once } else if !moving, chance(0.35) { p.wear = .fuse }
            case .calm, .sliding, .bugs, .holes: break
            }
        }
        // A moving one slides at most as far as can be reached from it at the biggest gap, so that if nothing else
        // fits, right above the middle of its slide does. Beside another path, not so far.
        let most = min(other == nil ? 28 + 20 * d : 18, Self.reach(rising: Self.endGap.upperBound) - 1)
        let amplitude = moving ? Double.random(in: 14...most, using: &rng) : 0
        // Wherever the player bounces on `from` it lands on the new one, from a platform end to the other's.
        // From the floor anything goes: the player can bounce on it for as long as it takes to get under the next one.
        // Low down, the next one is also closer sideways than it has to be, but for the first on each side of a fork.
        let limit = from.w >= GameWorld.width ? .infinity
            : Self.reach(rising: gap) * (path.side != nil ? 1 : Self.startSpread + (1 - Self.startSpread) * d) - (from.w - w) / 2
        let middle = (from.span.lowerBound + from.span.upperBound) / 2
        let sideways = min(limit - (from.span.upperBound - from.span.lowerBound) / 2 - amplitude, GameWorld.width / 2)
        // Of the places that can be reached, one that keeps its lane beside the other path and is off to one side, so the
        // climb zigzags instead of going straight up; or else the one that comes nearest to that.
        var best: (x: Double, value: Double, isClear: Bool, isInLane: Bool)?
        for _ in 0..<60 where sideways > 0 {
            let c = Self.wrap(middle + Double.random(in: -sideways...sideways, using: &rng))
            guard c >= w / 2 + amplitude, c <= GameWorld.width - w / 2 - amplitude else { continue }
            let span = (c - amplitude)...(c + amplitude)
            guard Self.farthest(from.span, span) <= limit, Self.catches(path.springs, span, at: p.y),
                  !holes.contains(where: { Self.isOnTheWay($0, from: from, span: span, y: p.y, w: w) }) else { continue }
            var value = Self.distance(c, from.x) >= Self.sidestep * w ? 1.0 : 0
            // Not over the edge and in from the other side, where the way on is harder to see; and a path on its own stays
            // off the edges, with room for a fork on both sides.
            if abs(c - middle) <= GameWorld.width / 2 { value += 100 }
            if other == nil, Self.forkRoom.contains(c) { value += 50 }
            var isClear = true, isInLane = true
            if let other {
                isClear = self.isClear(c, p.y, w, slide: amplitude)
                isInLane = keepsItsLane(path, beside: other, at: c, amplitude: amplitude)
                value += (isClear ? 200 : 0) + (isInLane ? 200 : min(Self.distance(c, other.last.x), Self.lanes.lowerBound))
            }
            if value > best?.value ?? -1 { best = (c, value, isClear, isInLane) }
            if value >= (other == nil ? 151 : 501) { break }
        }
        if other != nil, best.map({ $0.isClear && ($0.isInLane || path.side == nil) }) != true {
            if retry < 6 { return addPlatform(to: index, retry: retry + 1) }
            // No room to set off to this side: no fork here, then, just the other path.
            if path.side != nil {
                paths.remove(at: index)
                return
            }
        }
        if let best {
            p.x = best.x
            if moving {
                p.kind = .moving
                p.minX = best.x - amplitude
                p.maxX = best.x + amplitude
                // Slower on a short slide, so it doesn't jitter: at least 1.4 s each way.
                p.speed = min(30 + 40 * d, 2 * amplitude / 1.4)
                p.x = Double.random(in: p.minX...p.maxX, using: &rng)
                p.direction = Bool.random(using: &rng) ? 1 : -1
            }
        }
        // Rarely nothing fits: right above the middle of the last one's span, or as near toward the spring from
        // there as it takes.
        if best == nil {
            p.x = middle
            for spring in path.springs {
                let toward = Self.shortest(spring.x - middle)
                for i in 0...10 {
                    let c = min(max(Self.wrap(middle + toward * Double(i) / 10), w / 2), GameWorld.width - w / 2)
                    if Self.farthest(from.span, c...c) <= Self.reach(rising: gap) - (from.w - w) / 2,
                       Self.catches(path.springs, c...c, at: p.y) {
                        p.x = c
                        break
                    }
                }
            }
        }
        // Whatever it took, the way there is clear, and so is bouncing on it (it's all still above the view).
        holes.removeAll { Self.isOnTheWay($0, from: from, span: p.span, y: p.y, w: w) }
        bugs.removeAll { b in
            b.y + Self.bugH > p.y && !Self.leavesRoom(on: p, b.path.span, halfWidth: Self.bugW / 2, bottom: b.y)
        }
        if p.kind == .plain, p.wear == .lasting, stretch != .bugs || prize, canThrow(from: p.y), prize || chance(Self.springChance) {
            let room = w / 2 - Self.springW / 2 - 3
            p.spring = Double.random(in: -room...room, using: &rng)
            paths[index].springs.append((p.x + p.spring!, p.y + Self.springH))
            paths[index].prize = false
        }
        // Often a breaking one in between, anywhere sideways, more and more often. Two paths have enough on show.
        if gap >= 18, chance((0.12 + 0.38 * d) * (other == nil ? 1 : 0.5)) {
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
        hops.append(Hop(from: from, to: p))
        addHazard(over: p, from: from, in: stretch, difficulty: d)
        platforms.append(p)
        paths[index].last = p
        paths[index].left -= 1
        paths[index].side = nil
        paths[index].springs.removeAll { p.y >= $0.top + Self.springHeight }
    }

    /// Whether a platform centered at `c` keeps a path beside the other one: `lanes` apart, starting off to its own side,
    /// and once it has had its platforms, nearer and nearer, until they can join.
    private func keepsItsLane(_ path: Path, beside other: Path, at c: Double, amplitude: Double) -> Bool {
        if let side = path.side {
            let off = Self.shortest(c - path.last.x) * side
            // The first to set off leaves the other half of the way to it.
            guard off >= Self.lanes.lowerBound / 2 else { return false }
            if other.side != nil { return true }
        }
        let apart = Self.distance(c, other.last.x)
        guard path.left > 0 || path.side != nil else {
            return apart >= 40 && apart <= max(80, Self.distance(path.last.x, other.last.x) - 12)
        }
        // Slid toward each other, they still don't touch.
        return Self.lanes.contains(apart) && apart - amplitude - (other.last.maxX - other.last.minX) / 2 >= Self.startWidth + 12
    }

    /// Joins the two paths in one platform that can be reached from the last of either, if there's a place for one.
    private mutating func join() -> Bool {
        let (low, high) = paths[0].last.y < paths[1].last.y ? (paths[0].last, paths[1].last) : (paths[1].last, paths[0].last)
        let d = Self.difficulty(at: low.y), gaps = Self.gapRange(difficulty: d)
        let least = max(gaps.lowerBound, high.y - low.y + 16)
        guard least <= gaps.upperBound else { return false }
        let w = Self.startWidth + (Self.endWidth - Self.startWidth) * d
        for _ in 0..<60 {
            let y = low.y + Double.random(in: least...gaps.upperBound, using: &rng)
            let c = Double.random(in: (w / 2)...(GameWorld.width - w / 2), using: &rng)
            guard paths.allSatisfy({ path in
                Self.farthest(path.last.span, c...c) <= Self.reach(rising: y - path.last.y) - (path.last.w - w) / 2
                    && Self.catches(path.springs, c...c, at: y)
                    && !holes.contains { Self.isOnTheWay($0, from: path.last, span: c...c, y: y, w: w) }
            }), isClear(c, y, w) else { continue }
            let p = Platform(kind: .plain, x: c, y: y, w: w)
            guard bugs.allSatisfy({
                $0.y + Self.bugH <= y || Self.leavesRoom(on: p, $0.path.span, halfWidth: Self.bugW / 2, bottom: $0.y)
            }) else { continue }
            hops += paths.map { Hop(from: $0.last, to: p) }
            platforms.append(p)
            paths = [Path(last: p, left: 0, springs: paths.flatMap(\.springs).filter { y < $0.top + Self.springHeight })]
            return true
        }
        return false
    }

    /// What comes next on the only path, its stretch being done: mostly a fork, now and then a trick with no way around it
    /// and then a calm platform or two. A trick not met yet comes first, as soon as it's high enough for it, by itself: on
    /// both sides of a fork.
    private mutating func nextStretch() {
        let last = paths[0].last, d = Self.difficulty(at: last.y)
        let y = last.y + Self.gapRange(difficulty: d).lowerBound
        // It forks from a platform that stays put and lasts, to look around from.
        let canFork = last.kind == .plain && last.wear == .lasting && last.spring == nil && last.w < Double(GameWorld.width)
            && Self.forkRoom.contains(last.x)
        if met < Self.tricks.count, y >= Self.tricks[met].from, canFork {
            met += 1
            fork(Self.tricks[met - 1].stretch, Self.tricks[met - 1].stretch)
        } else if canFork, chance(Self.forkChance) {
            // A harder path and an easier one, which has a trick too more and more often.
            let hard = met > 0 ? trick(difficulty: d) : .calm
            fork(hard, met > 0 && chance(0.1 + 0.5 * d) ? trick(difficulty: d) : .calm)
        } else if canFork, met > 0 {
            paths[0].stretch = trick(difficulty: d)
            paths[0].left = Int.random(in: 3...5, using: &rng)
        } else {
            paths[0].stretch = .calm
            paths[0].left = 1
        }
    }

    /// One of the tricks met so far: mixed more and more often, and bugs and holes twice as often as the rest.
    private mutating func trick(difficulty d: Double) -> Stretch {
        if met == Self.tricks.count, chance(0.25 + 0.5 * d) { return .mixed }
        let known = Self.tricks.prefix(min(met, Self.tricks.count - 1)).map(\.stretch)
        let pool = known + known.filter { $0 == .bugs || $0 == .holes }
        return pool[Int.random(in: 0..<pool.count, using: &rng)]
    }

    /// Splits the way up in two from its last platform, with what each path has on it. The first, the harder one, may end in
    /// a spring. Which is on which side is up to chance.
    private mutating func fork(_ hard: Stretch, _ easy: Stretch) {
        let side = Bool.random(using: &rng) ? 1.0 : -1
        paths = [(hard, side), (easy, -side)].map { stretch, side in
            var path = paths[0]
            path.stretch = stretch
            path.left = Int.random(in: Self.forkLength, using: &rng)
            path.side = side
            return path
        }
        paths[0].prize = hard != .calm && chance(Self.prizeChance)
        forkHasHole = false
    }

    /// A hole in the middle of a fork, once there are holes and there's room for one: a way around it on either side.
    private mutating func addHoleBetween() {
        guard !forkHasHole, paths.count == 2, paths.allSatisfy({ $0.side == nil }) else { return }
        let a = paths[0].last, b = paths[1].last
        let across = Self.shortest(b.x - a.x), y = min(a.y, b.y)
        guard y >= Self.tricks.first(where: { $0.stretch == .holes })!.from, isPastThrows(y) else { return }
        for _ in 0..<24 {
            let hole = Hole(x: Self.wrap(a.x + across * Double.random(in: 0.35...0.65, using: &rng)), y: y + Double.random(in: -50...20, using: &rng))
            if fits(hole) {
                holes.append(hole)
                forkHasHole = true
                return
            }
        }
    }

    /// Whether a platform centered anywhere in `span` with its top at `y` can be landed on coming down from each spring's
    /// throw. Checked up to a gap below the top of the throw: at least one of those is in what the view keeps after it,
    /// so there's a platform to come down on.
    private static func catches(_ springs: [(x: Double, top: Double)], _ span: ClosedRange<Double>, at y: Double) -> Bool {
        springs.allSatisfy { spring in
            guard y < spring.top + springHeight - endGap.upperBound else { return true }
            let t = airTime(height: y - spring.top, velocity: springVelocity)
            return farthest(spring.x...spring.x, span) + (springW + playerW) / 2 <= sideways(in: t) - reachMargin
        }
    }

    /// Whether a platform at `y` may have a spring. One throw at a time: not until past the top of the last ones', whose
    /// landings the platforms are made for. Nor with a bug or a hole up there.
    private func canThrow(from y: Double) -> Bool {
        y >= Self.springFrom && paths.allSatisfy { $0.springs.allSatisfy { y > $0.top + Self.springHeight } }
            && holes.allSatisfy { $0.y + Self.holeRadius < y } && bugs.allSatisfy { $0.y + Self.bugH < y }
    }

    /// Whether `y` is past every spring's throw and the bounce after it: no bugs or holes in those.
    private func isPastThrows(_ y: Double) -> Bool {
        platforms.allSatisfy { $0.spring == nil || y > $0.y + Self.springH + Self.springHeight + Self.bounceHeight }
    }

    /// Sometimes a bug over `p`, or a hole just past it, in the stretches that have them. A bug goes back and forth
    /// between the platform before, `from`, and `p`; both last, so there's somewhere to shoot it from, or to wait for it
    /// to move off. A hole is on the far side of `p`, out of the way in.
    private mutating func addHazard(over p: Platform, from: Platform, in stretch: Stretch, difficulty d: Double) {
        let bug: Bool
        switch stretch {
        case .bugs: bug = true
        case .holes: bug = false
        case .mixed: bug = Bool.random(using: &rng)
        case .calm, .sliding, .vanishing, .fuses: return
        }
        guard chance(stretch == .mixed ? 0.65 : 0.9), p.kind == .plain, p.spring == nil,
              from.w < Double(GameWorld.width), isPastThrows(p.y) else { return }
        let across = Self.shortest(p.x - from.x), side = across >= 0 ? 1.0 : -1.0
        if bug {
            guard p.wear == .lasting, from.wear == .lasting, from.kind == .plain, abs(across) >= 24,
                  bugs.allSatisfy({ abs(p.y + Self.bugLift - $0.y) > 70 || Self.distance(p.x, ($0.path.minX + $0.path.maxX) / 2) > 90 })
            else { return }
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
            for _ in 0..<8 {
                let hole = Hole(x: p.x + side * (p.w / 2 + Self.playerW / 2 + Self.holeRadius + Double.random(in: 6...18, using: &rng)),
                                y: p.y + Double.random(in: 4...26, using: &rng))
                if fits(hole) {
                    holes.append(hole)
                    return
                }
            }
        }
    }

    /// Whether a hole has room: in the game area, on no path's way up, and not over a platform's bounce.
    private func fits(_ hole: Hole) -> Bool {
        hole.x >= Self.holeRadius + 2 && hole.x <= GameWorld.width - Self.holeRadius - 2
            && holes.allSatisfy { Self.distance($0.x, hole.x) > 3 * Self.holeRadius || abs($0.y - hole.y) > 3 * Self.holeRadius }
            && !hops.contains { Self.isOnTheWay(hole, from: $0.from, span: $0.to.span, y: $0.to.y, w: $0.to.w) }
            && leavesRoomToBounce(hole.x...hole.x, halfWidth: Self.holeRadius, bottom: hole.y - Self.holeRadius)
    }

    /// Whether the player can bounce in place on any platform made so far (not counting the one a hazard is put over, or
    /// `other`), wherever it slides, without touching a hazard over `span` whose bottom is at `bottom`.
    private func leavesRoomToBounce(_ span: ClosedRange<Double>, halfWidth: Double, bottom: Double,
                                    besides other: Platform? = nil) -> Bool {
        platforms.allSatisfy { q in
            q.kind == .breaking || q == other || Self.leavesRoom(on: q, span, halfWidth: halfWidth, bottom: bottom)
        }
    }

    private static func leavesRoom(on q: Platform, _ span: ClosedRange<Double>, halfWidth: Double, bottom: Double) -> Bool {
        guard q.y + bounceHeight + playerH > bottom else { return true }
        // The nearest the two get, around the wrap.
        let between = shortest((span.lowerBound + span.upperBound) / 2 - (q.span.lowerBound + q.span.upperBound) / 2)
        let reach = (span.upperBound - span.lowerBound + q.span.upperBound - q.span.lowerBound) / 2
        return abs(between) - reach >= halfWidth + playerW / 2
    }

    /// Whether the way from `from` to a platform `w` wide at `y`, centered somewhere in `span`, goes past `hole`.
    private static func isOnTheWay(_ hole: Hole, from: Platform, span: ClosedRange<Double>, y: Double, w: Double) -> Bool {
        guard from.w < GameWorld.width, hole.y + holeRadius > from.y, hole.y - holeRadius < y + bounceHeight + playerH else { return false }
        let room = max(w, from.w) / 2 + playerW / 2 + holeRadius
        let start = (from.span.lowerBound + from.span.upperBound) / 2, slide = (from.span.upperBound - from.span.lowerBound) / 2
        let toward = shortest((span.lowerBound + span.upperBound) / 2 - start), amplitude = (span.upperBound - span.lowerBound) / 2
        let at = shortest(hole.x - start)
        return at > min(-slide, toward - amplitude) - room && at < max(slide, toward + amplitude) + room
    }

    /// Whether a platform `w` wide at (`x`, `y`), sliding by `slide`, keeps clear of the ones near that height (and of
    /// `other`, not made yet), wherever a moving one slides: none overlap or sit just above or below each other.
    private func isClear(_ x: Double, _ y: Double, _ w: Double, slide: Double = 0, besides other: Platform? = nil) -> Bool {
        (platforms + (other.map { [$0] } ?? [])).allSatisfy { o in
            abs(o.y - y) >= Self.clearance.vertical
                || Self.distance(x, min(max(x, o.span.lowerBound), o.span.upperBound)) >= (w + o.w) / 2 + slide + Self.clearance.sideways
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
