import Testing
@testable import ContextWindowGames

private let frame = 1.0 / 60

private func advance(_ g: inout ScribbleHop, seconds: Double) {
    for _ in 0..<Int((seconds / frame).rounded()) { g.step(dt: frame) }
}

/// A started game with only `platforms`, the view at the bottom and nothing more to come for a while.
private func scene(_ platforms: [ScribbleHop.Platform], x: Double = GameWorld.width / 2, y: Double = 60,
                   vy: Double = 0) -> ScribbleHop {
    var g = ScribbleHop(seed: 1)
    g.press()
    g.platforms = platforms
    g.x = x
    g.y = y
    g.vy = vy
    return g
}

/// Steps until the player bounces (or a second passes).
private func untilBounce(_ g: inout ScribbleHop) {
    for _ in 0..<60 {
        let falling = g.vy < 0
        g.step(dt: frame)
        if falling, g.vy > 0 { return }
    }
}

private func plain(x: Double = GameWorld.width / 2, y: Double, w: Double = 40) -> ScribbleHop.Platform {
    ScribbleHop.Platform(kind: .plain, x: x, y: y, w: w)
}

/// Every platform a seed makes up to `height`, bottom to top.
private func platforms(seed: UInt64, upTo height: Double) -> [ScribbleHop.Platform] {
    var g = ScribbleHop(seed: seed)
    g.cameraY = height
    g.fill()
    return g.platforms.sorted { $0.y < $1.y }
}

/// Every hop up a seed makes up to `height`, on every path, but for the ones from the floor.
private func hops(seed: UInt64, upTo height: Double) -> [ScribbleHop.Hop] {
    var g = ScribbleHop(seed: seed)
    g.cameraY = height
    g.fill()
    return g.hops.filter { $0.from.w < GameWorld.width }
}

@Test func scribbleHopFrozenUntilFirstPress() {
    var g = ScribbleHop(seed: 1)
    g.arrow(.right)
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.x == GameWorld.width / 2)
    #expect(g.y == ScribbleHop.startTop)
    #expect(g.score == 0)
}

@Test func scribbleHopStartsBouncing() {
    var g = ScribbleHop(seed: 1)
    g.press()
    #expect(g.isStarted)
    #expect(g.vy == ScribbleHop.bounceVelocity)
    g.press()   // Space shoots from here on, and doesn't touch the bounce
    #expect(g.vy == ScribbleHop.bounceVelocity)
    #expect(g.shots.count == 1)
    advance(&g, seconds: 0.2)
    #expect(g.y > ScribbleHop.startTop + 30)
    #expect(g.score > 0)
}

@Test func scribbleHopBounceHeightFitsTheView() {
    #expect(ScribbleHop.bounceHeight >= 58 && ScribbleHop.bounceHeight < 75)
    #expect(ScribbleHop.endGap.upperBound < ScribbleHop.bounceHeight - 10)
    // At its peak the player sees the platform it bounced from and, low down, the one before that below it.
    #expect(ScribbleHop.anchor - ScribbleHop.bounceHeight >= ScribbleHop.startGap.upperBound)
    // Above, the next two platforms are in view: the second is at most two gaps above the one bounced from.
    #expect(ScribbleHop.viewHeight - ScribbleHop.anchor + ScribbleHop.bounceHeight >= 2 * ScribbleHop.endGap.upperBound)
    // And well before getting up to a bug: from the top of a bounce, one over the platform two gaps above the player's
    // feet is wholly in view.
    #expect(ScribbleHop.viewHeight - ScribbleHop.anchor >= 2 * ScribbleHop.endGap.upperBound + ScribbleHop.bugLift + ScribbleHop.bugH)
}

/// It's taller than the other arcade games, which all keep the usual height.
@Test func scribbleHopHasATallerView() {
    #expect(ScribbleHop.viewHeight > GameWorld.height)
    #expect(SpiralDrop.viewHeight == GameWorld.height)
    let top = ScribbleHop(seed: 3).shapes().map { $0.y + $0.h }.max() ?? 0
    #expect(top > GameWorld.height && top <= ScribbleHop.viewHeight)   // it draws all the way up
}

@Test func scribbleHopHoldingSteersAndLettingGoEasesOff() {
    var g = scene([plain(y: 20, w: 320)], y: 20, vy: ScribbleHop.bounceVelocity)
    g.arrow(.right)
    g.step(dt: frame)
    #expect(g.vx > 0 && g.vx < ScribbleHop.topSpeed)   // speeds up, not at once
    advance(&g, seconds: 0.3)
    #expect(g.vx == ScribbleHop.topSpeed)
    g.arrowReleased(.right)
    g.step(dt: frame)
    #expect(g.vx > 0 && g.vx < ScribbleHop.topSpeed)   // eases off, doesn't stop dead
    advance(&g, seconds: 0.3)
    #expect(g.vx == 0)

    g.arrow(.left)
    advance(&g, seconds: 0.3)
    #expect(g.vx == -ScribbleHop.topSpeed)
    g.arrow(.right)   // both held: they cancel out
    advance(&g, seconds: 0.3)
    #expect(g.vx == 0)
}

@Test func scribbleHopUpAndDownDoNothing() {
    var g = scene([plain(y: 20, w: 320)], y: 20, vy: ScribbleHop.bounceVelocity)
    g.arrow(.up)
    g.arrow(.down)
    advance(&g, seconds: 0.2)
    #expect(g.vx == 0)
    #expect(g.x == GameWorld.width / 2)
}

@Test func scribbleHopSidesWrap() {
    var g = scene([plain(y: 20, w: 320)], x: GameWorld.width - 2, y: 20, vy: ScribbleHop.bounceVelocity)
    g.vx = ScribbleHop.topSpeed
    g.arrow(.right)
    advance(&g, seconds: 0.1)
    #expect(g.x > 0 && g.x < 30)
    g.arrowReleased(.right)
    g.arrow(.left)
    advance(&g, seconds: 0.4)
    #expect(g.x > GameWorld.width - 80)
    #expect(!g.isOver)
}

@Test func scribbleHopLandsAcrossTheWrap() {
    // A platform at the right edge catches a player whose middle is just past the left edge.
    var g = scene([plain(x: GameWorld.width - 20, y: 40)], x: 2, y: 50, vy: -50)
    advance(&g, seconds: 0.2)
    #expect(g.vy > 0)
}

@Test func scribbleHopBouncesOnlyWhenFalling() {
    // Rising from below, the player passes up through the platform.
    var g = scene([plain(y: 60)], y: 30, vy: 250)
    advance(&g, seconds: 0.2)
    #expect(g.y > 60)
    #expect(g.vy < 250 - ScribbleHop.gravity * 0.15)   // slowed by gravity alone, no bounce
    // Coming back down, it lands and bounces.
    advance(&g, seconds: 0.8)
    #expect(g.vy > 0)
    #expect(g.y >= 60)
}

@Test func scribbleHopMissingAPlatformFallsPastIt() {
    var g = scene([plain(x: 40, y: 60)], x: 200, y: 70, vy: -10)
    advance(&g, seconds: 0.2)
    #expect(g.y < 60)
    #expect(g.vy < 0)
}

@Test func scribbleHopBreakingPlatformsCrumbleWithoutABounce() {
    let breaking = ScribbleHop.Platform(kind: .breaking, x: GameWorld.width / 2, y: 60, w: 40)
    var g = scene([breaking, plain(y: 20, w: GameWorld.width)], y: 70, vy: -10)
    advance(&g, seconds: 0.25)
    #expect(g.y < 60)
    #expect(g.vy < 0)
    #expect(g.platforms[0].broken != nil)
    // The pieces fall away, then are gone.
    advance(&g, seconds: 1)
    #expect(g.platforms.count == 1)
    #expect(g.platforms[0].kind == .plain)
}

@Test func scribbleHopBreakingPlatformAboveASolidOneStillLandsOnTheSolidOne() {
    let breaking = ScribbleHop.Platform(kind: .breaking, x: GameWorld.width / 2, y: 62, w: 40)
    var g = scene([breaking, plain(y: 60)], y: 70, vy: -100)
    advance(&g, seconds: 0.2)
    #expect(g.vy > 0)
    #expect(g.platforms[0].broken != nil)
}

@Test func scribbleHopSpringBouncesMuchHigher() {
    var spring = plain(y: 40)
    spring.spring = 0
    var g = scene([spring], y: 50, vy: -10)
    untilBounce(&g)
    #expect(g.vy > ScribbleHop.springVelocity - 15)
    #expect(g.y == 40 + ScribbleHop.springH)
    #expect(g.platforms[0].sprung != nil)

    // Landing on the same platform away from the spring is an ordinary bounce.
    var h = scene([spring], x: GameWorld.width / 2 + 16, y: 50, vy: -10)
    untilBounce(&h)
    #expect(h.vy > ScribbleHop.bounceVelocity - 15 && h.vy <= ScribbleHop.bounceVelocity)
    #expect(h.y == 40)
    #expect(ScribbleHop.springVelocity * ScribbleHop.springVelocity / (2 * ScribbleHop.gravity) > 3 * ScribbleHop.bounceHeight)
}

@Test func scribbleHopMovingPlatformsSlideBetweenTheirEnds() {
    var p = ScribbleHop.Platform(kind: .moving, x: 100, y: 60, w: 40, minX: 80, maxX: 120, speed: 40, direction: 1)
    p.slide(0.25)
    #expect(abs(p.x - 110) < 1e-9)
    p.slide(0.25)   // to the end
    #expect(abs(p.x - 120) < 1e-9)
    p.slide(0.5)   // and back
    #expect(abs(p.x - 100) < 1e-9)
    #expect(p.direction == -1)
    #expect(abs(p.center(after: 0.5) - 80) < 1e-9)
    var g = scene([p], y: 100)
    let before = g.platforms[0].x
    advance(&g, seconds: 0.1)
    #expect(g.platforms[0].x != before)
}

@Test func scribbleHopViewFollowsTheHighestPointAndNeverGoesDown() {
    var g = ScribbleHop(seed: 4)
    g.press()
    var lowest = 0.0, previous = g.cameraY
    for _ in 0..<600 {
        ScribbleHopAutopilot.drive(&g)
        g.step(dt: frame)
        #expect(g.cameraY >= previous)
        previous = g.cameraY
        lowest = min(lowest, g.y - g.cameraY)
    }
    #expect(g.cameraY > 200)
    // While climbing the player stays in view, and its highest point sits at `anchor`.
    #expect(lowest >= 0)
}

@Test func scribbleHopFallingBelowTheViewEndsTheRun() {
    var g = scene([], y: 100)
    g.cameraY = 80
    advance(&g, seconds: 0.2)
    #expect(!g.isOver)   // still partly in view
    advance(&g, seconds: 1)
    #expect(g.isOver)
    let score = g.score
    g.arrow(.left)
    g.step(dt: 1)
    #expect(g.score == score)
    // Shooting to the last doesn't skip the score: Space waits a moment.
    var hasty = scene([], y: 0)
    hasty.cameraY = 80
    hasty.step(dt: frame)
    #expect(hasty.isOver)
    hasty.press()
    #expect(hasty.isOver)
    advance(&g, seconds: ScribbleHop.restartDelay)
    // Then Space restarts, already bouncing, still steering with the arrow held.
    g.press()
    #expect(!g.isOver && g.isStarted)
    #expect(g.score == 0)
    advance(&g, seconds: 0.1)
    #expect(g.vx < 0)
}

@Test func scribbleHopIsDeterministic() {
    var a = ScribbleHop(seed: 9), b = ScribbleHop(seed: 9)
    a.press()
    b.press()
    for _ in 0..<600 {
        ScribbleHopAutopilot.drive(&a)
        ScribbleHopAutopilot.drive(&b)
        a.step(dt: frame)
        b.step(dt: frame)
    }
    #expect(a.shapes() == b.shapes())
    #expect(a.score == b.score)
    #expect(platforms(seed: 9, upTo: 2000) == platforms(seed: 9, upTo: 2000))
    #expect(platforms(seed: 9, upTo: 2000) != platforms(seed: 10, upTo: 2000))
}

@Test func scribbleHopGetsSparserAndFasterWithMoreBreakingPlatforms() {
    #expect(ScribbleHop.burnTime(at: ScribbleHop.rampHeight) < ScribbleHop.burnTime(at: 0))
    #expect(ScribbleHop.creep(difficulty: 1) > ScribbleHop.creep(difficulty: 0))
    var low = (solid: 0, breaking: 0), high = (solid: 0, breaking: 0)
    for seed in 1...20 as ClosedRange<UInt64> {
        for p in platforms(seed: seed, upTo: 2 * ScribbleHop.rampHeight) where p.y > 30 {
            let isLow = p.y < 600
            guard isLow || (p.y > ScribbleHop.rampHeight && p.y < 2 * ScribbleHop.rampHeight - 300) else { continue }
            let solid = p.kind != .breaking ? 1 : 0, breaking = p.kind == .breaking ? 1 : 0
            if isLow {
                low.solid += solid; low.breaking += breaking
            } else {
                high.solid += solid; high.breaking += breaking
            }
        }
    }
    // Per unit of height, low (30 to 600) and high (the second `rampHeight`, less the last screens, made only in part).
    let top = 2 * ScribbleHop.rampHeight - 300
    let lowDensity = Double(low.solid) / 570, highDensity = Double(high.solid) / (top - ScribbleHop.rampHeight)
    #expect(highDensity < lowDensity * 0.7)
    #expect(Double(high.breaking) / Double(high.solid) > 2 * Double(low.breaking) / Double(low.solid))
}

/// The rule the platforms are made by: each bounceable one is low enough above the one before it on its path to land
/// on, and close enough sideways to get to in the air, whatever the player was doing when it bounced.
@Test(arguments: 1...40 as ClosedRange<UInt64>)
func scribbleHopNextBounceablePlatformIsAlwaysReachable(seed: UInt64) {
    let hops = hops(seed: seed, upTo: 2 * ScribbleHop.rampHeight)
    #expect(hops.count > 100)
    for (a, b) in hops.map({ ($0.from, $0.to) }) {
        let rise = b.y - a.y
        #expect(rise > 0 && rise <= ScribbleHop.endGap.upperBound)
        let apart = ScribbleHop.farthest(a.span, b.span) + (a.w - b.w) / 2
        #expect(apart <= ScribbleHop.reach(rising: rise), "\(a) -> \(b)")
        for p in [a, b] {
            #expect(p.span.lowerBound >= p.w / 2 && p.span.upperBound <= GameWorld.width - p.w / 2)
        }
    }
}

/// After a spring's throw the view has moved up, past the platforms below: one that's still in view can be reached
/// coming down, from wherever on the spring the throw started.
@Test(arguments: 1...40 as ClosedRange<UInt64>)
func scribbleHopSpringAlwaysLeavesAPlatformToComeDownOn(seed: UInt64) {
    let all = platforms(seed: seed, upTo: 2 * ScribbleHop.rampHeight)
    let springs = all.filter { $0.spring != nil && $0.y < 2 * ScribbleHop.rampHeight - 300 }
    #expect(springs.count >= 1)
    for s in springs {
        let x = s.x + s.spring!, top = s.y + ScribbleHop.springH
        let peak = top + ScribbleHop.springHeight
        let viewBottom = peak - ScribbleHop.anchor
        let landable = all.filter { $0.kind != .breaking && $0.y >= viewBottom && $0.y <= peak - 2 }.contains { q in
            let t = ScribbleHop.airTime(height: q.y - top, velocity: ScribbleHop.springVelocity)
            return ScribbleHop.farthest(x...x, q.span) + (ScribbleHop.springW + ScribbleHop.playerW) / 2
                <= ScribbleHop.sideways(in: t)
        }
        #expect(landable, "seed \(seed): spring at \(s.y)")
    }
}

/// The same, played out: the player bounces off the near end of one platform going full speed the wrong way,
/// then holds toward the next one, placed where its moving ends are farthest apart, and lands on it.
@Test(arguments: 1...10 as ClosedRange<UInt64>)
func scribbleHopNextBounceablePlatformCanBeLandedOn(seed: UInt64) {
    for (a, b) in hops(seed: seed, upTo: 2 * ScribbleHop.rampHeight).map({ ($0.from, $0.to) }) {
        var far = (a: a.x, b: b.x, d: -1.0)
        for ax in [a.span.lowerBound, a.span.upperBound] {
            for bx in [b.span.lowerBound, b.span.upperBound] where ScribbleHop.distance(ax, bx) > far.d {
                far = (ax, bx, ScribbleHop.distance(ax, bx))
            }
        }
        let rise = b.y - a.y
        let toward = ScribbleHop.shortest(far.b - far.a) >= 0 ? 1.0 : -1.0
        let start = ScribbleHop.startTop
        var g = scene([plain(x: far.a, y: start, w: a.w), plain(x: far.b, y: start + rise, w: b.w)],
                      x: ScribbleHop.wrap(far.a - toward * ((a.w + ScribbleHop.playerW) / 2 - 0.01)), y: start,
                      vy: ScribbleHop.bounceVelocity)
        g.vx = -toward * ScribbleHop.topSpeed
        var landed: Double?
        for _ in 0..<120 {
            let delta = ScribbleHop.shortest(far.b - g.x)
            let glide = g.vx * delta > 0 && g.vx * g.vx / (2 * ScribbleHop.easeOff) >= abs(delta)
            let want = abs(delta) < 2 || glide ? 0.0 : (delta > 0 ? 1 : -1)
            if want > 0 { g.arrow(.right) } else { g.arrowReleased(.right) }
            if want < 0 { g.arrow(.left) } else { g.arrowReleased(.left) }
            let falling = g.vy < 0
            g.step(dt: frame)
            if falling, g.vy > 0 { landed = g.y; break }
        }
        #expect(landed == start + rise, "seed \(seed): from \(a) to \(b)")
    }
}

@Test func scribbleHopShapesStayInTheGameArea() {
    for x in [0.5, 4, GameWorld.width / 2, GameWorld.width - 3] {
        var g = ScribbleHop(seed: 3)
        g.press()
        advance(&g, seconds: 0.3)
        g.x = x
        let shapes = g.shapes()
        #expect(shapes.contains { $0.kind == .player })
        #expect(shapes.contains { $0.kind == .block })
        for s in shapes {
            #expect(s.x >= 0 && s.x + s.w <= GameWorld.width + 1e-9)
            #expect(s.y >= 0 && s.y + s.h <= ScribbleHop.viewHeight + 1e-9)
            #expect(s.w > 0 && s.h > 0)
        }
    }
}

@Test func scribbleHopPlayerShowsAtBothSidesAsItWraps() {
    var g = ScribbleHop(seed: 3)
    g.press()
    g.x = 1
    let players = g.shapes().filter { $0.kind == .player }
    #expect(players.contains { $0.x == 0 })
    #expect(players.contains { $0.x + $0.w == GameWorld.width })
}

@Test func scribbleHopNextPlatformsShowAboveTheBouncingPlayer() {
    // Bouncing near the bottom of the view, at least the next two platforms are on screen.
    for seed in 1...10 as ClosedRange<UInt64> {
        let g = ScribbleHop(seed: seed)
        let above = g.platforms.filter { $0.kind != .breaking && $0.y > ScribbleHop.startTop && $0.y < ScribbleHop.viewHeight }
        #expect(above.count >= 2)
    }
}

/// The hop up to the platform a bug patrols over.
private func hop(to bug: ScribbleHop.Bug, in g: ScribbleHop) -> ScribbleHop.Hop? {
    g.hops.first { abs($0.to.y + ScribbleHop.bugLift - bug.y) < 0.01 && (bug.path.minX...bug.path.maxX).contains($0.to.x) }
}

// MARK: Played by a person

/// The difficulty, as `ScribbleHopHumanPlayer` stand-ins for people play it on 30 seeds: a novice's runs mostly last
/// 8–25 s, a decent player's about half a minute, a skilled one's around 45 s, and even a skilled one always falls
/// in the end. Not steering, or holding one arrow down, climbs far less.
@Test func scribbleHopSuitsAPersonsPlaying() {
    let seeds = Array(1...30 as ClosedRange<UInt64>)
    func median(_ xs: [Double]) -> Double { xs.sorted()[xs.count / 2] }
    let novice = seeds.map { seed in
        var player = ScribbleHopHumanPlayer(skill: .novice, seed: seed)
        return playRun(seed: seed, limit: 120) { player.play(&$0, dt: $1) }
    }
    let decent = seeds.map { seed in
        var player = ScribbleHopHumanPlayer(skill: .decent, seed: seed)
        return playRun(seed: seed, limit: 120) { player.play(&$0, dt: $1) }
    }
    let skilled = seeds.map { seed in
        var player = ScribbleHopHumanPlayer(skill: .skilled, seed: seed)
        return playRun(seed: seed, limit: 200) { player.play(&$0, dt: $1) }
    }
    #expect((8...25).contains(median(novice.map(\.seconds))))
    #expect(novice.filter { $0.seconds < 8 }.count <= 11)
    #expect((22...50).contains(median(decent.map(\.seconds))))
    #expect((35...75).contains(median(skilled.map(\.seconds))))
    #expect(skilled.allSatisfy { $0.seconds < 150 })

    let still = seeds.map { seed in playRun(seed: seed, limit: 60) { g, _ in if !g.isStarted { g.press() } } }
    let leaning = seeds.map { seed in
        playRun(seed: seed, limit: 60) { g, _ in
            if !g.isStarted { g.press() }
            g.arrow(.right)
        }
    }
    let noviceScore = median(novice.map { Double($0.score) })
    #expect(median(still.map { Double($0.score) }) < noviceScore / 5)
    #expect(median(leaning.map { Double($0.score) }) < noviceScore / 3)
}

/// The view stays sparse, with two paths in it: a few platforms on each to pick from, not a ladder. Counted once a second on the autopilot's climb.
@Test func scribbleHopShowsAFewPlatformsAtATime() {
    var counts: [Int] = []
    for seed in UInt64(1)...10 {
        var g = ScribbleHop(seed: seed)
        g.press()
        for f in 0..<(60 * 40) {
            ScribbleHopAutopilot.drive(&g)
            g.step(dt: 1.0 / 60)
            if g.isOver { break }
            if f % 60 == 0, f > 120 {
                counts.append(g.platforms.filter { $0.broken == nil && $0.y >= g.cameraY && $0.y <= g.cameraY + ScribbleHop.viewHeight }.count)
            }
        }
    }
    #expect(counts.sorted()[counts.count / 2] <= 14)
}

// MARK: What makes it hard

@Test func scribbleHopVanishingPlatformLastsOneBounce() {
    var p = plain(y: 40)
    p.wear = .once
    var g = scene([p], y: 50, vy: -10)
    untilBounce(&g)
    #expect(g.vy > ScribbleHop.bounceVelocity - 15)   // a full bounce
    #expect(g.platforms[0].broken != nil)
    advance(&g, seconds: 1.2)
    #expect(g.y < 40)   // nothing there the second time
}

@Test func scribbleHopFuseBurnsFromReachingItsHeightThenItsGone() {
    var p = plain(y: 100)
    p.wear = .fuse
    var g = scene([plain(y: 20, w: 320), p], x: 40, y: 20, vy: ScribbleHop.bounceVelocity)
    advance(&g, seconds: 0.5)
    #expect(g.platforms.first { $0.wear == .fuse }?.burned == nil)   // not that high yet
    g.y = 104
    g.vy = 0
    g.x = GameWorld.width / 2
    untilBounce(&g)
    #expect(g.vy > 0 && g.y >= 100)   // holds while it burns
    #expect(g.platforms.first { $0.wear == .fuse }?.burned != nil)
    let burn = ScribbleHop.burnTime(at: 100)
    advance(&g, seconds: burn)
    #expect(g.platforms.first { $0.wear == .fuse }?.broken != nil || !g.platforms.contains { $0.wear == .fuse })
}

private func bug(x: Double, y: Double) -> ScribbleHop.Bug {
    ScribbleHop.Bug(path: ScribbleHop.Platform(kind: .moving, x: x, y: y, w: ScribbleHop.bugW))
}

@Test func scribbleHopBugEndsTheRunFromBelowButIsSquashedFromAbove() {
    var up = scene([], y: 40, vy: 200)
    up.bugs = [bug(x: up.x, y: 80)]
    advance(&up, seconds: 0.3)
    #expect(up.isOver)

    var down = scene([], y: 110, vy: 0)
    down.bugs = [bug(x: down.x, y: 80)]
    untilBounce(&down)
    #expect(!down.isOver)
    #expect(down.vy > ScribbleHop.bounceVelocity - 15)
    #expect(down.bugs[0].squashed != nil)

    // From the side, too low to come down on it.
    var side = scene([plain(y: 60, w: 320)], x: 100, y: 62, vy: 0)
    side.bugs = [bug(x: 104, y: 64)]
    side.step(dt: frame)
    #expect(side.isOver)
}

@Test func scribbleHopBugSlidingInUnderneathIsSquashedToo() {
    var g = scene([], y: 87, vy: -20)
    g.bugs = [bug(x: g.x, y: 80)]   // feet already below its back, above its middle
    g.step(dt: frame)
    #expect(!g.isOver)
    #expect(g.bugs[0].squashed != nil)
    #expect(g.vy > 0)
}

@Test func scribbleHopSpaceShootsStraightUpAtBugs() {
    var g = scene([plain(y: 20, w: 320)], y: 20, vy: ScribbleHop.bounceVelocity)
    g.bugs = [bug(x: g.x, y: 110), bug(x: g.x, y: 130), bug(x: g.x + 30, y: 100)]
    g.press()
    #expect(g.shots.count == 1)
    g.press()   // too soon for another
    #expect(g.shots.count == 1)
    advance(&g, seconds: 0.15)
    // Only the first one in its way, and that uses the shot up.
    #expect(g.bugs.map { $0.squashed != nil } == [true, false, false])
    #expect(g.shots.isEmpty)
    #expect(!g.isOver)
    advance(&g, seconds: 0.05)
    g.press()
    #expect(g.shots.count == 1)
}

@Test func scribbleHopShotsOutrunTheBounceAndLeaveAtTheTop() {
    #expect(ScribbleHop.shotSpeed > ScribbleHop.bounceVelocity * 1.5)
    var g = scene([plain(y: 20, w: 320), plain(y: 70, w: 320)], y: 20)
    g.press()
    let from = g.shots[0].y
    g.step(dt: frame)
    #expect(g.shots[0].y > from)
    #expect(g.shots[0].x == g.x)
    advance(&g, seconds: 0.4)   // past the platform above, and out
    #expect(g.shots.isEmpty)
}

/// Bugs cross the way up, so there's something to shoot at: from the platform before a bug's own, it comes within a
/// shot's reach, and part of that platform is out of its way.
@Test(arguments: 1...20 as ClosedRange<UInt64>)
func scribbleHopBugsComeOverThePlatformBefore(seed: UInt64) {
    var g = ScribbleHop(seed: seed)
    g.cameraY = 2 * ScribbleHop.rampHeight
    g.fill()
    for b in g.bugs {
        guard let before = hop(to: b, in: g)?.from else {
            Issue.record("no platform under \(b)")
            continue
        }
        let nearest = min(max(before.x, b.path.minX), b.path.maxX)
        #expect(ScribbleHop.distance(before.x, nearest) <= ScribbleHop.bugKeepsOff + 0.01)
        #expect(b.path.maxX - b.path.minX < 140)
        let clear = (ScribbleHop.bugW + ScribbleHop.playerW) / 2 - ScribbleHop.graze
        #expect([-1.0, 1].contains { end in
            let x = before.x + end * (before.w / 2 + ScribbleHop.playerW / 2)
            return ScribbleHop.distance(x, min(max(x, b.path.minX), b.path.maxX)) > clear
        })
    }
}

/// Lit, it looks lit: flames over it, higher as it burns, less gold, and a flash before it goes.
@Test func scribbleHopBurningPlatformLooksOnFire() {
    var p = plain(x: 60, y: 60)
    p.wear = .fuse
    func look(_ burned: Double?) -> [GameShape] {
        p.burned = burned
        return scene([p], x: 250).shapes()
    }
    func gold(_ s: [GameShape]) -> Double { s.filter { $0.kind == .pickup }.map(\.w).reduce(0, +) }
    func flames(_ s: [GameShape]) -> Double { s.filter { $0.kind == .fire }.map { $0.y + $0.h }.max() ?? 0 }
    let total = ScribbleHop.burnTime(at: 60)
    #expect(gold(look(nil)) == p.w)
    #expect(!look(nil).contains { $0.kind == .fire })
    #expect(flames(look(0.05)) > 60)
    #expect(gold(look(total * 0.5)) < p.w * 0.6)
    #expect(flames(look(total * 0.7)) > flames(look(0.05)) + 3)
    let last = stride(from: total - ScribbleHop.lastFlash, to: total, by: frame).map { look($0) }
    #expect(last.contains { $0.contains { $0.kind == .player && $0.w == p.w } })
}

@Test func scribbleHopHoleEndsTheRun() {
    var g = scene([], y: 100, vy: 0)
    g.holes = [ScribbleHop.Hole(x: g.x, y: 80)]
    advance(&g, seconds: 0.4)
    #expect(g.isOver)
    var past = scene([], y: 100, vy: 0)
    past.holes = [ScribbleHop.Hole(x: past.x + 30, y: 80)]
    advance(&past, seconds: 0.4)
    #expect(!past.isOver)
}

@Test func scribbleHopBouncingInPlaceIsntSafeForever() {
    var g = scene([plain(y: 300, w: 320)], y: 300, vy: ScribbleHop.bounceVelocity)
    var t = 0.0
    while !g.isOver, t < 60 {
        g.step(dt: frame)
        t += frame
    }
    #expect(g.isOver)
    #expect(t > 4 && t < 25)   // time to wait for a bug to move off, not to stay
}

/// Each trick first turns up at its own height, in order, so it's met by itself before they mix.
@Test func scribbleHopTricksComeInOneAtATime() {
    var first: [String: Double] = [:]
    func note(_ name: String, _ y: Double) { first[name] = min(first[name] ?? .infinity, y) }
    for seed in UInt64(1)...40 {
        var g = ScribbleHop(seed: seed)
        g.cameraY = 2500
        g.fill()
        for p in g.platforms where p.kind != .breaking {
            if p.kind == .moving { note("moving", p.y) }
            if p.wear == .once { note("once", p.y) }
            if p.wear == .fuse { note("fuse", p.y) }
            if p.wear != .lasting { #expect(p.spring == nil) }
        }
        for b in g.bugs { note("bug", b.y) }
        for h in g.holes { note("hole", h.y) }
    }
    let order = ["moving", "once", "bug", "fuse", "hole"].compactMap { first[$0] }
    #expect(order.count == 5)
    #expect(order == order.sorted())
    #expect((first["moving"] ?? 0) >= ScribbleHop.movingFrom)
}

/// However a run goes, there's somewhere to bounce and wait: bouncing in the middle of a platform touches no hole, and
/// no bug but one patrolling to or from that very platform.
@Test(arguments: 1...40 as ClosedRange<UInt64>)
func scribbleHopHazardsLeaveRoomToBounce(seed: UInt64) {
    var g = ScribbleHop(seed: seed)
    g.cameraY = 2 * ScribbleHop.rampHeight
    g.fill()
    #expect(g.bugs.count + g.holes.count > 5)
    func before(_ b: ScribbleHop.Bug) -> ScribbleHop.Platform? {
        hop(to: b, in: g)?.from
    }
    for p in g.platforms where p.kind == .plain && p.w < GameWorld.width {
        for up in stride(from: 0.0, through: ScribbleHop.bounceHeight, by: 4) {
            #expect(!g.holes.contains { ScribbleHop.touches(hole: $0, x: p.x, y: p.y + up) }, "hole over \(p)")
            for b in g.bugs where hop(to: b, in: g)?.to != p && before(b)?.y != p.y {
                let nearest = min(max(p.x, b.path.minX), b.path.maxX)
                #expect(!ScribbleHop.touches(bugX: nearest, bugY: b.y, x: p.x, y: p.y + up), "bug \(b) over \(p)")
            }
        }
    }
}

/// No hole is on the way from the middle of one platform to the middle of the next, at any height of the bounce.
@Test(arguments: 1...40 as ClosedRange<UInt64>)
func scribbleHopHolesAreOffTheWay(seed: UInt64) {
    var g = ScribbleHop(seed: seed)
    g.cameraY = 2 * ScribbleHop.rampHeight
    g.fill()
    for (a, b) in g.hops.map({ ($0.from, $0.to) }) where a.w < GameWorld.width && a.kind == .plain && b.kind == .plain {
        let way = ScribbleHop.shortest(b.x - a.x)
        for h in g.holes where h.y > a.y - ScribbleHop.holeRadius && h.y < a.y + ScribbleHop.bounceHeight + ScribbleHop.playerH {
            for part in stride(from: 0.0, through: 1, by: 0.1) {
                #expect(ScribbleHop.distance(a.x + way * part, h.x) > ScribbleHop.holeRadius + ScribbleHop.playerW / 2 - 2 * ScribbleHop.graze,
                        "\(h) between \(a) and \(b)")
            }
        }
    }
}

// MARK: Forks

/// Most of the climb has two ways up: a path to the left and one to the right, a few platforms long, that come back
/// together. Neither is a dead end.
@Test(arguments: 1...20 as ClosedRange<UInt64>)
func scribbleHopForksLeftAndRight(seed: UInt64) {
    let height = 2 * ScribbleHop.rampHeight
    let hops = hops(seed: seed, upTo: height)
    let ways = Dictionary(grouping: hops, by: \.from.y), into = Dictionary(grouping: hops, by: \.to.y)
    let forks = ways.filter { $0.value.count == 2 }.keys.sorted(), joins = into.filter { $0.value.count == 2 }.keys.sorted()
    #expect(forks.count >= 10)
    #expect(ways.values.allSatisfy { $0.count <= 2 })
    var forked = 0.0
    for (fork, join) in zip(forks, joins) {
        #expect(join > fork)
        forked += join - fork
        let sides = ways[fork]!.map { ScribbleHop.shortest($0.to.x - $0.from.x) }
        #expect(sides[0] * sides[1] < 0, "seed \(seed): both ways on one side at \(fork)")
        #expect(ScribbleHop.distance(ways[fork]![0].to.x, ways[fork]![1].to.x) > ScribbleHop.startWidth + 10)
    }
    #expect(forked > height * 0.6)
    // Every platform leads on, but for the ones at the very top, whose next ones aren't made yet.
    for hop in hops where hop.to.y < height { #expect(ways[hop.to.y] != nil, "dead end at \(hop.to)") }
}

/// Two platforms at about the same height are two choices, not one: they never overlap, wherever they slide.
@Test(arguments: 1...20 as ClosedRange<UInt64>)
func scribbleHopPathsDontOverlap(seed: UInt64) {
    let solids = platforms(seed: seed, upTo: 2 * ScribbleHop.rampHeight).filter { $0.kind != .breaking && $0.w < GameWorld.width }
    for (i, a) in solids.enumerated() {
        for b in solids[(i + 1)...].prefix(while: { $0.y - a.y < ScribbleHop.clearance.vertical }) {
            let centers = (a.span.lowerBound + a.span.upperBound - b.span.lowerBound - b.span.upperBound) / 2
            let slides = (a.span.upperBound - a.span.lowerBound + b.span.upperBound - b.span.lowerBound) / 2
            #expect(abs(ScribbleHop.shortest(centers)) - slides >= (a.w + b.w) / 2, "seed \(seed): \(a) and \(b)")
        }
    }
}

/// Some holes sit in the middle of a fork, with a path around them on either side; and the two sides are often of
/// different kinds, one with a trick and one without.
@Test func scribbleHopForksGoAroundHolesAndDiffer() {
    var around = 0, differing = 0
    for seed in UInt64(1)...20 {
        var g = ScribbleHop(seed: seed)
        g.cameraY = 2 * ScribbleHop.rampHeight
        g.fill()
        let solids = g.platforms.filter { $0.kind != .breaking && $0.w < GameWorld.width }
        for h in g.holes {
            let sides = solids.filter { abs($0.y - h.y) < 40 }.map { ScribbleHop.shortest($0.x - h.x) }
            if sides.contains(where: { $0 > 0 && $0 < 110 }), sides.contains(where: { $0 < 0 && $0 > -110 }) { around += 1 }
        }
        for ways in Dictionary(grouping: g.hops, by: \.from.y).values where ways.count == 2 {
            if (ways[0].to.wear == .lasting) != (ways[1].to.wear == .lasting) { differing += 1 }
        }
    }
    #expect(around >= 60)
    #expect(differing >= 40)
}
