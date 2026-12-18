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

/// Past the speed cap and the hardest rows: every row can still be got through.
@Test(arguments: 1...10)
func railwayRunnersAutopilotLastsAtTopSpeed(seed: UInt64) {
    let game = play(RailwayRunners(seed: seed), seconds: RailwayRunners.rampTime + 20)
    #expect(!game.isOver)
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

@Test(arguments: 1...20)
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
