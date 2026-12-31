import Testing
@testable import ContextWindowGames

/// Runs `game` for `seconds` at 60 fps with the autopilot pressing Space before each step, as the clips do.
private func play(_ game: any MiniGame, seconds: Double) -> any MiniGame {
    var game = game
    let dt = 1.0 / 60
    for _ in 0..<Int(seconds / dt) {
        Autopilot.drive(&game)
        game.step(dt: dt)
    }
    return game
}

/// The site's clips are about 5 s; the autopilots should comfortably outlast that.
private let clipMargin = 12.0

@Test(arguments: 1...20)
func stackerAutopilotKeepsStacking(seed: UInt64) {
    // Stacker has no randomness; the seed only varies how long it plays.
    let game = play(Stacker(), seconds: clipMargin + Double(seed) / 10)
    #expect(!game.isOver)
    #expect(game.score >= 8)
}

@Test(arguments: 1...20)
func flapAutopilotGetsThroughThePipes(seed: UInt64) {
    let game = play(Flap(seed: seed), seconds: clipMargin)
    #expect(!game.isOver)
    #expect(game.score >= 7)
}

@Test(arguments: 1...20)
func caveAutopilotFollowsTheTunnel(seed: UInt64) {
    let game = play(Cave(seed: seed), seconds: clipMargin)
    #expect(!game.isOver)
    #expect(game.score >= 100)
}

@Test(arguments: 1...20)
func orbitAutopilotDodges(seed: UInt64) {
    let game = play(Orbit(seed: seed), seconds: clipMargin)
    #expect(!game.isOver)
    #expect(game.score >= 5)
}

@Test(arguments: 1...20)
func meterAutopilotStopsInTheZone(seed: UInt64) {
    let game = play(Meter(seed: seed), seconds: clipMargin)
    #expect(!game.isOver)
    #expect(game.score >= 5)
}

@Test(arguments: 1...20)
func railwayRunnersAutopilotDodgesTrainsAndHurdles(seed: UInt64) {
    let game = play(RailwayRunners(seed: seed), seconds: clipMargin)
    #expect(!game.isOver)
    #expect(game.score >= 200)
}

/// The run gets harder until two and a half minutes in: every part of it can still be got through.
@Test(arguments: [0.0, 40, 90, 150], 1...6)
func railwayRunnersAutopilotLastsHoweverHardItGets(from: Double, seed: UInt64) {
    var game = RailwayRunners(seed: seed)
    if from > 0 {
        game.press()
        game.time = from
        game.obstacles = []
        game.track.nextZ = RailwayRunners.farZ
    }
    #expect(!play(game, seconds: 45).isOver)
}

/// Little Feathers' clip runs from 10.2 s to 15.7 s (scripts/render-game-clips.sh).
private let littleFeathersClipEnd = 15.7

@Test(arguments: 1...20)
func littleFeathersAutopilotOutlastsTheClip(seed: UInt64) {
    let game = play(LittleFeathers(seed: seed), seconds: littleFeathersClipEnd)
    #expect(!game.isOver)
    #expect(game.score >= 400)
}

/// Run to the end (or two minutes): the autopilot's score, then holding Space all the time, then never.
private func littleFeathersScores(seed: UInt64) -> (auto: Int, held: Int, never: Int) {
    func lazy(hold: Bool) -> Int {
        var g = LittleFeathers(seed: seed)
        g.press()
        if hold { g.press() }
        for _ in 0..<7200 where !g.isOver { g.step(dt: 1.0 / 60) }
        return g.score
    }
    var game: any MiniGame = LittleFeathers(seed: seed)
    for _ in 0..<7200 where !game.isOver {
        Autopilot.drive(&game)
        game.step(dt: 1.0 / 60)
    }
    return (game.score, lazy(hold: true), lazy(hold: false))
}

@Test(arguments: 1...20)
func littleFeathersAutopilotBeatsHoldingAlwaysOrNever(seed: UInt64) {
    let s = littleFeathersScores(seed: seed)
    #expect(s.auto > 3 * max(s.held, s.never))
}

@Test func littleFeathersAutopilotDivesDownhillAndLetsGoUphill() {
    var g = LittleFeathers(seed: 1)
    g.press()
    g.humps = [LittleFeathers.Hump(x0: -200, x1: 200, y0: 90, y1: 10), LittleFeathers.Hump(x0: 200, x1: 600, y0: 10, y1: 90)]
    g.x = 100
    #expect(LittleFeathersAutopilot.shouldHold(g))
    g.x = 300
    #expect(!LittleFeathersAutopilot.shouldHold(g))
}

/// Through its clip (scripts/render-game-clips.sh plays it from 46.5 s, deep in the tower, for 5.5 s).
@Test(arguments: 1...20)
func spiralDropAutopilotTurnsToTheGaps(seed: UInt64) {
    let game = play(SpiralDrop(seed: seed), seconds: 46.5 + 5.5)
    #expect(!game.isOver)
    #expect(game.score >= 40)
}

@Test(arguments: 1...20)
func flipAutopilotClearsObstacles(seed: UInt64) {
    let game = play(Flip(seed: seed), seconds: clipMargin)
    #expect(!game.isOver)
    #expect(game.score >= 150)
}

@Test func runnerGoesThroughTheSharedAutopilot() {
    let game = play(Runner(seed: 1), seconds: clipMargin)
    #expect(game.isStarted)
    #expect(!game.isOver)
}

@Test func anEndedRunIsLeftAlone() {
    var flap = Flap(seed: 1)
    flap.press()
    for _ in 0..<600 { flap.step(dt: 1.0 / 60) }   // no more flaps: it falls to the ground
    #expect(flap.isOver)
    var game: any MiniGame = flap
    Autopilot.drive(&game)
    #expect(game.isOver)
}

@Test func stackerDropsOnlyNearItsAim() {
    var g = Stacker()
    g.press()
    #expect(!StackerAutopilot.shouldDrop(g))   // the slider starts at the left edge, the tower is centered
    g.slider.x = g.tower[0].x
    #expect(StackerAutopilot.shouldDrop(g))
}

@Test func flapWaitsWhileRising() {
    var g = Flap(seed: 1)
    g.press()
    g.y = 0.1
    #expect(!FlapAutopilot.shouldFlap(g))   // still moving up from the flap
    g.vy = -10
    #expect(FlapAutopilot.shouldFlap(g))
}

@Test func caveHoldsBelowTheMiddleAndLetsGoAbove() {
    var g = Cave(seed: 1)
    g.press()
    g.y = 10
    g.vy = 0
    #expect(CaveAutopilot.shouldHold(g))
    g.y = 110
    #expect(!CaveAutopilot.shouldHold(g))
}

@Test func orbitReversesBeforeADeadlyObstacleAhead() {
    var g = Orbit(seed: 1)
    g.press()
    g.obstacles = [Orbit.Obstacle(angle: Orbit.wrap(g.angle + 0.35), age: 1)]
    #expect(OrbitAutopilot.shouldReverse(g))
    g.obstacles = [Orbit.Obstacle(angle: Orbit.wrap(g.angle - 0.35), age: 1)]   // behind
    #expect(!OrbitAutopilot.shouldReverse(g))
    g.obstacles = [Orbit.Obstacle(angle: Orbit.wrap(g.angle + 0.35), age: 3.15)]   // gone before the dot gets there
    #expect(!OrbitAutopilot.shouldReverse(g))
}

@Test func meterStopsOnlyPastTheMiddleOfTheZone() {
    var g = Meter(seed: 1)
    g.press()
    g.direction = 1
    g.needle = g.zoneCenter - 0.01
    #expect(!MeterAutopilot.shouldStop(g))
    g.needle = g.zoneCenter + 0.01
    #expect(MeterAutopilot.shouldStop(g))
}

@Test func flipWaitsWhileTheNextObstacleIsFar() {
    var g = Flip(seed: 1)
    g.press()   // starts the run and flips to the ceiling
    for _ in 0..<30 { g.step(dt: 1.0 / 60) }
    #expect(g.upsideDown && g.onSurface)
    g.obstacles = [Flip.Obstacle(x: 300, w: 16, h: 30, onCeiling: true)]
    #expect(!FlipAutopilot.shouldFlip(g))
    g.obstacles = [Flip.Obstacle(x: 70, w: 16, h: 30, onCeiling: true)]
    #expect(FlipAutopilot.shouldFlip(g))
}

@Test(arguments: 1...10)
func railwayRunnersAutopilotRidesRoofRuns(seed: UInt64) {
    var game = RailwayRunners(seed: seed)
    var roofTime = 0.0, coins = 0
    let dt = 1.0 / 60
    for _ in 0..<Int(40 / dt) {
        RailwayRunnersAutopilot.drive(&game)
        game.step(dt: dt)
        if game.y >= RailwayRunners.trainH - 0.01 { roofTime += dt }
        coins = game.coins
    }
    #expect(!game.isOver)
    // Roof runs come from 8 s in; over 32 s the autopilot spends a good while up top and picks up coins.
    #expect(roofTime >= 4)
    #expect(coins >= 20)
}

/// Scribble Hop's clip starts this far in (`from_of` in scripts/render-game-clips.sh), on burning platforms, just before a fork past a hole.
private let scribbleHopClipFrom = 24.0

@Test(arguments: 1...20)
func scribbleHopAutopilotOutlastsTheClipAndKeepsClimbing(seed: UInt64) {
    var game: any MiniGame = ScribbleHop(seed: seed)
    var scores: [Int] = []
    let dt = 1.0 / 60
    // At least 45 s, to get well into the mixed tricks.
    for i in 0..<Int(max(scribbleHopClipFrom + 5.5 + clipMargin, 45) / dt) {
        Autopilot.drive(&game)
        game.step(dt: dt)
        if i % 600 == 599 { scores.append(game.score) }
    }
    #expect(!game.isOver)
    // Higher every 10 s: it may wait a few bounces for a shot at a bug, but always gets on.
    for (a, b) in zip(scores, scores.dropFirst()) { #expect(b > a + 15) }
    #expect(game.score >= 280)
}

@Test func scribbleHopAutopilotSteersWithHeldArrows() {
    var g = ScribbleHop(seed: 1)
    g.press()
    g.platforms = [ScribbleHop.Platform(kind: .plain, x: 260, y: 40, w: 40)]
    g.y = 60
    g.vy = 0
    ScribbleHopAutopilot.drive(&g)
    #expect(g.heldRight && !g.heldLeft)
    // Over it and slow: lets go.
    g.x = 260
    ScribbleHopAutopilot.drive(&g)
    #expect(!g.heldRight && !g.heldLeft)
}

@Test func scribbleHopAutopilotSkipsBreakingPlatformsAndPrefersSprings() {
    var g = ScribbleHop(seed: 1)
    g.press()
    g.y = 100
    g.vy = 0
    g.platforms = [ScribbleHop.Platform(kind: .breaking, x: 160, y: 90, w: 40),
                   ScribbleHop.Platform(kind: .plain, x: 120, y: 60, w: 40)]
    // On the plain one (somewhere well inside its near end), not the breaking one it's over.
    #expect(abs((ScribbleHopAutopilot.aim(g) ?? 0) - 120) < 20)
    var spring = ScribbleHop.Platform(kind: .plain, x: 190, y: 40, w: 40)
    spring.spring = 5
    g.platforms.append(spring)
    #expect(ScribbleHopAutopilot.aim(g) == 195)
}

@Test(arguments: 1...20)
func jaywalkAvenueAutopilotCrossesTheStreet(seed: UInt64) {
    let game = play(JaywalkAvenue(seed: seed), seconds: clipMargin)
    #expect(!game.isOver)
    #expect(game.score >= 20)
}

/// Well past the clip and into the harder columns.
@Test(arguments: 1...10)
func jaywalkAvenueAutopilotLastsHalfAMinute(seed: UInt64) {
    let game = play(JaywalkAvenue(seed: seed), seconds: 30)
    #expect(!game.isOver)
    #expect(game.score >= 60)
}

@Test func jaywalkAvenueAutopilotSeesDeadEndsBetweenTrees() {
    var g = JaywalkAvenue(seed: 1)
    g.press()
    g.columns = g.columns.map { _ in JaywalkAvenue.Column(terrain: .grass) }
    #expect(JaywalkAvenueAutopilot.rowsToWayOn(g) == 0)
    // The cell ahead is open, but the one after it is a tree with trees above and below: a dead end.
    let c = JaywalkAvenue.startColumn, r = JaywalkAvenue.startRow
    g.columns[c + 1].blocked[r + 1] = true
    g.columns[c + 1].blocked[r - 1] = true
    g.columns[c + 2].blocked[r] = true
    #expect(JaywalkAvenueAutopilot.rowsToWayOn(g) == 2)
}
