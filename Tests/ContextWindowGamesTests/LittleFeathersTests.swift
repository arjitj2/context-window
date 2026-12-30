import Testing
@testable import ContextWindowGames

private typealias Hump = LittleFeathers.Hump

/// Long, even hills: down from 90 to 10 over x 0…400, up to 90 by 800, down to 10 by 1200, and so on.
private let evenHills: [Hump] = [Hump(x0: -400, x1: 0, y0: 10, y1: 90)] + (0..<8).map { i in
    let x = Double(i) * 400
    return i % 2 == 0 ? Hump(x0: x, x1: x + 400, y0: 90, y1: 10) : Hump(x0: x, x1: x + 400, y0: 10, y1: 90)
}

/// A started game on `evenHills` with the bird on the ground at `x`, going `speed`, and the night far behind.
private func onHills(x: Double, speed: Double, holding: Bool = false) -> LittleFeathers {
    var g = LittleFeathers(seed: 1)
    g.press()
    g.humps = evenHills
    g.x = x
    g.y = g.height(at: x)
    g.speed = speed
    g.holding = holding
    g.nightX = x - 1000
    return g
}

/// The same, with the bird in the air `above` px over the hill at `x`, flying (`vx`, `vy`) for `flight` s so far.
private func inAir(x: Double, above: Double, vx: Double, vy: Double, flight: Double = 1) -> LittleFeathers {
    var g = onHills(x: x, speed: 0)
    g.onGround = false
    g.y = g.height(at: x) + above
    g.vx = vx
    g.vy = vy
    g.flight = flight
    return g
}

private func advance(_ g: inout LittleFeathers, seconds: Double) {
    for _ in 0..<Int(seconds * 60) { g.step(dt: 1.0 / 60) }
}

/// Steps until the bird is back on the hill (or two seconds pass).
private func land(_ g: inout LittleFeathers) {
    for _ in 0..<120 where !g.onGround { g.step(dt: 1.0 / 60) }
}

@Test func littleFeathersFrozenUntilFirstPress() {
    var g = LittleFeathers(seed: 1)
    let before = g.shapes()
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.score == 0)
    #expect(g.shapes() == before)
}

@Test func littleFeathersFirstPressOnlyStartsTheRun() {
    var g = LittleFeathers(seed: 1)
    g.press()
    #expect(g.isStarted)
    #expect(!g.holding)
    g.release()
    g.press()
    #expect(g.holding)
    g.release()
    #expect(!g.holding)
}

@Test func littleFeathersStartsOnAPeakAndMoves() {
    var g = LittleFeathers(seed: 1)
    g.press()
    #expect(g.onGround)
    #expect(abs(g.slope(at: g.x)) < 0.01)
    advance(&g, seconds: 1)
    #expect(g.score > 0)
}

@Test func littleFeathersDivingGainsSpeedDownhill() {
    var light = onHills(x: 40, speed: 150)
    var heavy = onHills(x: 40, speed: 150, holding: true)
    advance(&light, seconds: 0.5)
    advance(&heavy, seconds: 0.5)
    #expect(light.onGround && heavy.onGround)
    #expect(light.speed > 150)
    #expect(heavy.speed > light.speed + 15)
    #expect(heavy.x > light.x)
}

@Test func littleFeathersHoldingUphillLosesMoreSpeed() {
    var light = onHills(x: 420, speed: 300)
    var heavy = onHills(x: 420, speed: 300, holding: true)
    advance(&light, seconds: 0.5)
    advance(&heavy, seconds: 0.5)
    #expect(heavy.speed < light.speed - 15)
}

@Test func littleFeathersNeverCrawlsSlowerThanTheMinimum() {
    var g = onHills(x: 450, speed: 80, holding: true)   // heavy, up a long hill
    advance(&g, seconds: 2)
    #expect(g.speed >= LittleFeathers.minSpeed)
    #expect(g.x > 450 + LittleFeathers.minSpeed)
}

@Test func littleFeathersLettingGoBeforeACrestLaunches() {
    var light = onHills(x: 700, speed: 420)
    var heavy = onHills(x: 700, speed: 420, holding: true)
    advance(&light, seconds: 0.1)
    advance(&heavy, seconds: 0.3)
    #expect(!light.onGround)
    #expect(light.vy > 0)
    #expect(heavy.onGround)   // held, the bird presses into the hill
}

@Test func littleFeathersSlowBirdStaysOnTheHill() {
    var g = onHills(x: 700, speed: 150)
    advance(&g, seconds: 0.3)
    #expect(g.onGround)
}

@Test func littleFeathersDivingFallsFaster() {
    var glide = inAir(x: 200, above: 60, vx: 200, vy: 0)
    var dive = glide
    dive.holding = true
    glide.step(dt: 1.0 / 30)
    dive.step(dt: 1.0 / 30)
    #expect(dive.vy < glide.vy)
    #expect(dive.y < glide.y)
}

@Test func littleFeathersSmoothLandingOnADownslopeGainsSpeed() {
    // Coming down along the slope at x = 200 (slope about -0.31).
    var g = inAir(x: 200, above: 4, vx: 300, vy: -95)
    land(&g)
    #expect(g.onGround)
    #expect(g.lastLanding == .smooth)
    #expect(g.speed > 340)
}

@Test func littleFeathersLandingOnAnUpslopeCostsSpeed() {
    var g = inAir(x: 600, above: 4, vx: 300, vy: -100)
    land(&g)
    #expect(g.lastLanding == .hard)
    #expect(g.speed < (LittleFeathers.landingPenalty + 0.05) * (300.0 * 300 + 100 * 100).squareRoot())
}

@Test func littleFeathersSteepLandingOnADownslopeCostsSpeed() {
    var g = inAir(x: 200, above: 4, vx: 60, vy: -400)
    land(&g)
    #expect(g.lastLanding == .hard)
    #expect(g.speed < (LittleFeathers.landingPenalty + 0.05) * (60.0 * 60 + 400 * 400).squareRoot())
}

@Test func littleFeathersShortHopLandsQuietly() {
    var g = inAir(x: 200, above: 2, vx: 300, vy: -95, flight: 0.05)
    land(&g)
    #expect(g.lastLanding == .quiet)
    #expect(g.speed < 330)   // no boost
}

@Test func littleFeathersNightEndsTheRunWhenItReachesTheBird() {
    var g = onHills(x: 100, speed: 200)
    g.step(dt: 1.0 / 60)
    #expect(!g.isOver)
    g.nightX = g.x
    g.step(dt: 1.0 / 60)
    #expect(g.isOver)
}

@Test func littleFeathersNightMovesAndStaysClose() {
    var g = LittleFeathers(seed: 1)
    g.press()
    let start = g.nightX
    g.step(dt: 1.0 / 60)
    #expect(g.nightX > start)
    g.nightX = g.x - 5000
    g.step(dt: 1.0 / 60)
    #expect(g.nightX >= g.x - LittleFeathers.nightLeash - 0.001)
}

@Test func littleFeathersNeverPressingIsCaughtAndAPressRestarts() {
    var g = LittleFeathers(seed: 1)
    g.press()
    advance(&g, seconds: 30)
    #expect(g.isOver)
    let score = g.score
    g.step(dt: 1)
    #expect(g.score == score)   // frozen once over
    g.press()
    #expect(g.isStarted && !g.isOver)
    #expect(g.score == 0)
    #expect(!g.holding)
}

@Test func littleFeathersHillsAreSmoothAndAlternate() {
    var g = LittleFeathers(seed: 3)
    g.press()
    for _ in 0..<20 {
        g.holding.toggle()
        advance(&g, seconds: 0.5)
        for (a, b) in zip(g.humps, g.humps.dropFirst()) {
            #expect(a.x1 == b.x0)
            #expect(a.y1 == b.y0)
            #expect((a.y1 > a.y0) != (b.y1 > b.y0))
            #expect(abs(a.slope(a.x1)) < 1e-9 && abs(b.slope(b.x0)) < 1e-9)
        }
    }
}

@Test func littleFeathersHillsStretchAsTheRunGoesOn() {
    #expect(LittleFeathers.humpLength(at: 0) == LittleFeathers.startLength)
    #expect(LittleFeathers.humpLength(at: LittleFeathers.stretchDistance * 2) == LittleFeathers.endLength)
}

@Test func littleFeathersIsDeterministicPerSeed() {
    func run(_ seed: UInt64) -> [GameShape] {
        var g = LittleFeathers(seed: seed)
        g.press()
        for i in 0..<600 {
            if i % 40 == 0 { g.press() }
            if i % 40 == 20 { g.release() }
            g.step(dt: 1.0 / 60)
        }
        return g.shapes()
    }
    #expect(run(7) == run(7))
    #expect(LittleFeathers(seed: 7).humps != LittleFeathers(seed: 8).humps)
}

@Test(arguments: 1...5)
func littleFeathersShapesStayInTheGameArea(seed: UInt64) {
    var game: any MiniGame = LittleFeathers(seed: seed)
    for i in 0..<1800 {
        Autopilot.drive(&game)
        game.step(dt: 1.0 / 60)
        if i % 10 == 0 {
            for s in game.shapes() {
                #expect(s.x >= 0 && s.x + s.w <= GameWorld.width + 1e-9)
                #expect(s.y >= 0 && s.y + s.h <= GameWorld.height + 1e-9)
                #expect(s.w > 0 && s.h > 0)
            }
        }
    }
}

@Test func littleFeathersShowsAMarkerAboveTheTop() {
    var g = inAir(x: 200, above: 0, vx: 200, vy: 0)
    g.y = 220
    let players = g.shapes().filter { $0.kind == .player }
    #expect(players.count == 1)
    #expect(players[0].y + players[0].h <= GameWorld.height)
    #expect(players[0].y >= GameWorld.height - 10)
    #expect(abs(players[0].x + players[0].w / 2 - LittleFeathers.birdScreenX) < 1)
}

/// The night's edge as drawn: the one line down the whole game area.
private func nightEdge(_ g: LittleFeathers) -> GameShape? {
    g.shapes().first { ($0.kind == .nightEdge || $0.kind == .hazard) && $0.h == GameWorld.height }
}

@Test func littleFeathersNightIsAlwaysInViewAndShowsTheLeadLeft() throws {
    var g = onHills(x: 300, speed: 200)
    var last = 0.0
    // From as far behind as it gets to right at the bird, it's in view and moves steadily toward the bird.
    for lead in stride(from: LittleFeathers.nightLeash, through: LittleFeathers.birdW, by: -10) {
        g.nightX = g.x - lead
        let edge = try #require(nightEdge(g))
        #expect(edge.x > last)
        #expect(edge.x + edge.w <= LittleFeathers.birdScreenX - LittleFeathers.birdW / 2)
        last = edge.x
    }
    g.nightX = g.x - LittleFeathers.birdW / 2
    #expect(g.lead == 0)
    #expect(g.nightScreenX == LittleFeathers.birdScreenX - LittleFeathers.birdW / 2)
}

@Test func littleFeathersNightTurnsOrangeWhenItsClose() {
    var g = onHills(x: 300, speed: 200)
    g.nightX = g.x - LittleFeathers.nightLeash
    #expect(nightEdge(g)?.kind == .nightEdge)
    g.nightX = g.x - 40
    #expect(nightEdge(g)?.kind == .hazard)
}

@Test func littleFeathersNightDarkensTheHillsBehindIt() {
    var g = onHills(x: 300, speed: 200)
    g.nightX = g.x - LittleFeathers.nightLeash / 2
    let shapes = g.shapes(), edge = g.nightScreenX
    #expect(edge > 30)
    #expect(shapes.contains { $0.kind == .night && $0.x == 0 && $0.h == GameWorld.height })
    #expect(shapes.contains { $0.kind == .nightHill && $0.x < edge })
    #expect(!shapes.contains { $0.kind == .path && $0.x + $0.w < edge - 2 })
}

// MARK: Playing it like a person

private func median(_ xs: [Double]) -> Double { xs.sorted()[xs.count / 2] }

/// Seconds a run lasts holding Space all the time (`hold`) or never after the start.
private func lazyRun(seed: UInt64, hold: Bool) -> Double {
    var g = LittleFeathers(seed: seed)
    g.press()
    if hold { g.press() }
    var t = 0.0
    while !g.isOver, t < 300 { g.step(dt: 1.0 / 60); t += 1.0 / 60 }
    return t
}

/// A novice (late, sloppy, not yet diving in the air) lasts 15–40 s and is rarely caught in the first 8 s; a
/// decent player lasts 45 s or more; holding Space all the time or never does clearly worse than either.
@Test func littleFeathersDifficultySuitsPeople() {
    let seeds = UInt64(1)...30
    // A first-timer dives only on the hills; once it learns to dive in the air too, it lasts much longer.
    let firstTime = seeds.map { LittleFeathersPlayer.novice.play(seed: $0).seconds }
    var learned = LittleFeathersPlayer.novice
    learned.divesInAir = true
    let novice = seeds.map { learned.play(seed: $0).seconds }
    let decent = seeds.map { LittleFeathersPlayer.decent.play(seed: $0).seconds }
    let held = seeds.map { lazyRun(seed: $0, hold: true) }
    let never = seeds.map { lazyRun(seed: $0, hold: false) }
    #expect((10...30).contains(median(firstTime)))
    #expect(firstTime.filter { $0 < 8 }.count <= 2)
    #expect((30...70).contains(median(novice)))
    #expect(median(decent) >= 45)
    #expect(median(held) < median(firstTime) * 0.8)
    #expect(median(never) < median(firstTime) * 0.8)
}

/// Played well, the bird flies: a typical flight goes well over a hill's height above the hills and lasts seconds.
@Test func littleFeathersFlightsAreHighAndLong() {
    var apexes: [Double] = [], times: [Double] = []
    for seed in UInt64(1)...10 {
        var g = LittleFeathers(seed: seed)
        g.press()
        var apex = 0.0
        while !g.isOver, g.time < 45 {
            let wasAir = !g.onGround
            LittleFeathersAutopilot.drive(&g)
            g.step(dt: 1.0 / 60)
            if !g.onGround {
                apex = wasAir ? max(apex, g.y - g.height(at: g.x)) : 0
            } else if wasAir, g.flight > 0.25 {
                apexes.append(apex)
                times.append(g.flight)
            }
        }
    }
    #expect(median(apexes) >= 100)
    #expect(median(times) >= 1.3)
}

/// Pulled back for a high flight, the camera keeps the bird in view, and comes back in once it's down.
@Test func littleFeathersCameraFollowsTheBirdUp() {
    #expect(LittleFeathers.zoom(forTop: 60) == 1)
    #expect(LittleFeathers.zoom(forTop: 300) < 1)
    #expect(LittleFeathers.zoom(forTop: 300) * 300 <= GameWorld.height - LittleFeathers.zoomHeadroom + 1e-9)
    #expect(LittleFeathers.zoom(forTop: 10_000) == LittleFeathers.minZoom)
}
