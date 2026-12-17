import Testing
@testable import ContextWindowGames

private func advance(_ g: inout LaneRunner, seconds: Double) {
    var t = 0.0
    while t < seconds { g.step(dt: 1.0 / 60); t += 1.0 / 60 }
}

/// A started game with nothing on the track.
private func emptyTrack(seed: UInt64 = 1) -> LaneRunner {
    var g = LaneRunner(seed: seed)
    g.press()
    g.obstacles = []
    return g
}

@Test func laneRunnerFrozenUntilFirstPress() {
    var g = LaneRunner(seed: 1)
    g.arrow(.right)
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.score == 0)
    #expect(g.lane == 1)
}

@Test func laneRunnerFirstPressStartsWithoutJumping() {
    var g = LaneRunner(seed: 1)
    g.press()
    #expect(g.isStarted)
    #expect(g.vy == 0)
    g.press()
    #expect(g.vy == LaneRunner.jumpVelocity)
}

@Test func laneRunnerJumpsOnlyFromTheGround() {
    var g = emptyTrack()
    g.press()
    g.step(dt: 0.05)
    #expect(g.y > 0)
    let before = g.vy
    g.press()
    #expect(g.vy == before)
    advance(&g, seconds: 0.6)
    #expect(g.y == 0)
    #expect(g.isOnSurface)
}

@Test func laneRunnerSteersOneTrackAtATimeAndStopsAtTheEdges() {
    var g = emptyTrack()
    g.arrow(.left)
    #expect(g.lane == 0)
    g.arrow(.left)
    #expect(g.lane == 0)
    advance(&g, seconds: 0.2)
    #expect(g.x == LaneRunner.laneX(0))
    g.arrow(.right)
    g.arrow(.right)
    g.arrow(.right)
    #expect(g.lane == 2)
    advance(&g, seconds: 0.3)
    #expect(g.x == LaneRunner.laneX(2))
}

@Test func laneRunnerChangingTrackTakesAboutATenthOfASecond() {
    var g = emptyTrack()
    g.arrow(.right)
    advance(&g, seconds: 0.06)
    #expect(g.x > 0 && g.x < LaneRunner.laneWidth)
    advance(&g, seconds: 0.08)
    #expect(g.x == LaneRunner.laneWidth)
}

@Test func laneRunnerTrainOnYourTrackEndsTheRun() {
    var g = emptyTrack()
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func laneRunnerTrainCannotBeJumped() {
    var g = emptyTrack()
    g.press()
    advance(&g, seconds: 0.25)   // the top of the jump
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func laneRunnerTrainOnAnotherTrackIsSafe() {
    var g = emptyTrack()
    g.obstacles = [LaneRunner.Obstacle(lane: 0, z: 2, depth: 100, kind: .train),
                   LaneRunner.Obstacle(lane: 2, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(!g.isOver)
}

@Test func laneRunnerMovingIntoATrainEndsTheRun() {
    var g = emptyTrack()
    g.obstacles = [LaneRunner.Obstacle(lane: 2, z: -20, depth: 400, kind: .train)]
    g.arrow(.right)
    advance(&g, seconds: 0.1)
    #expect(g.isOver)
}

@Test func laneRunnerHurdleEndsTheRunOnTheGround() {
    var g = emptyTrack()
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: 2, depth: LaneRunner.hurdleDepth, kind: .hurdle)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func laneRunnerJumpClearsAHurdle() {
    var g = emptyTrack()
    // The hurdle reaches the player 0.15 s into the jump and is past by about 0.25 s.
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: LaneRunner.playerDepth + LaneRunner.startSpeed * 0.15, depth: LaneRunner.hurdleDepth, kind: .hurdle)]
    g.press()
    for _ in 0..<30 {
        g.step(dt: 1.0 / 60)
        g.obstacles.removeAll { $0.kind == .train || $0.lane != 1 || $0.z > 200 }
    }
    #expect(!g.isOver)
}

@Test func laneRunnerPressWhenOverRestarts() {
    var g = emptyTrack()
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(g.isOver)
    g.press()
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.score == 0)
    #expect(g.lane == 1)
}

@Test func laneRunnerSpeedsUpToACap() {
    var g = emptyTrack()
    // Keep the track clear so the run lasts past the ramp.
    for _ in 0..<(60 * 10) {
        g.step(dt: 1.0 / 60)
        g.obstacles = []
    }
    #expect(g.speed > LaneRunner.startSpeed)
    #expect(g.speed < LaneRunner.maxSpeed)
    for _ in 0..<(60 * 40) {
        g.step(dt: 1.0 / 60)
        g.obstacles = []
    }
    #expect(!g.isOver)
    #expect(g.speed == LaneRunner.maxSpeed)
    #expect(g.score > 0)
}

@Test func laneRunnerSteerKeys() {
    #expect(MiniGameKeys.arrow(keyCode: 123) == .left)
    #expect(MiniGameKeys.arrow(keyCode: 124) == .right)
    #expect(MiniGameKeys.arrow(keyCode: 125) == .down)
    #expect(MiniGameKeys.arrow(keyCode: 126) == .up)
    #expect(MiniGameKeys.arrow(keyCode: 49) == nil)
    #expect(LaneRunner(seed: 1).usesArrows)
    #expect(!Runner(seed: 1).usesArrows)
}

@Test(arguments: 1...10)
func laneRunnerEveryRowLeavesATrackWithoutATrain(seed: UInt64) {
    var g = LaneRunner(seed: seed)
    g.press()
    // Step a long run with the player lifted out of the way, checking every depth for a train-free track.
    for _ in 0..<(60 * 50) {
        g.step(dt: 1.0 / 60)
        for z in stride(from: 0.0, to: LaneRunner.farZ, by: 4) {
            let covered = Set(g.obstacles.filter { $0.kind == .train && $0.z <= z && z <= $0.z + $0.depth }.map(\.lane))
            #expect(covered.count < LaneRunner.lanes)
        }
        g.obstacles.removeAll { $0.z < 30 }   // the player never meets anything
    }
}

@Test(arguments: 1...10)
func laneRunnerTrainsEndWellBeforeTheNextRow(seed: UInt64) {
    var g = LaneRunner(seed: seed)
    g.press()
    for _ in 0..<(60 * 50) {
        g.step(dt: 1.0 / 60)
        let rowStarts = Set(g.obstacles.map(\.z)).sorted()
        for train in g.obstacles where train.kind == .train {
            guard let next = rowStarts.first(where: { $0 > train.z + 0.001 }) else { continue }
            // Speed grows a little between a row being made and it arriving, so allow for the cap.
            #expect(next - (train.z + train.depth) >= LaneRunner.clearTime * g.speed * 0.85)
        }
        g.obstacles.removeAll { $0.z < 30 }
    }
}

@Test func laneRunnerShapesStayInTheGameArea() {
    var g = LaneRunner(seed: 3)
    g.press()
    advance(&g, seconds: 1)
    let shapes = g.shapes()
    #expect(shapes.contains { $0.kind == .player })
    #expect(shapes.contains { $0.kind == .ground })
    for s in shapes where s.kind == .player {
        #expect(s.x >= 0 && s.x + s.w <= GameWorld.width)
        #expect(s.y >= 0 && s.y + s.h <= GameWorld.height)
    }
}

// MARK: Jump, roll, gates, ramps and roofs

@Test func laneRunnerUpArrowJumps() {
    var g = emptyTrack()
    g.arrow(.up)
    #expect(g.vy == LaneRunner.jumpVelocity)
}

@Test func laneRunnerDownRollsForAWhile() {
    var g = emptyTrack()
    g.arrow(.down)
    #expect(g.isRolling)
    #expect(g.height == LaneRunner.rollH)
    advance(&g, seconds: LaneRunner.rollTime + 0.05)
    #expect(!g.isRolling)
    #expect(g.height == LaneRunner.playerH)
}

@Test func laneRunnerJumpEndsARoll() {
    var g = emptyTrack()
    g.arrow(.down)
    g.press()
    #expect(!g.isRolling)
    #expect(g.vy == LaneRunner.jumpVelocity)
}

@Test func laneRunnerDownInTheAirDropsIntoARoll() {
    var g = emptyTrack()
    g.press()
    advance(&g, seconds: 0.2)
    #expect(g.y > 20)
    g.arrow(.down)
    #expect(g.vy <= -LaneRunner.slamVelocity)
    advance(&g, seconds: 0.08)
    #expect(g.y == 0)
    #expect(g.isRolling)
}

@Test func laneRunnerGateNeedsARoll() {
    let gate = LaneRunner.Obstacle(lane: 1, z: 2, depth: LaneRunner.gateDepth, kind: .gate)
    var standing = emptyTrack()
    standing.obstacles = [gate]
    standing.step(dt: 0.001)
    #expect(standing.isOver)

    var rolling = emptyTrack()
    rolling.arrow(.down)
    rolling.obstacles = [gate]
    rolling.step(dt: 0.001)
    #expect(!rolling.isOver)

    var jumping = emptyTrack()
    jumping.press()
    advance(&jumping, seconds: 0.25)   // the top of the jump
    jumping.obstacles = [gate]
    jumping.step(dt: 0.001)
    #expect(jumping.isOver)
}

@Test func laneRunnerRollDoesNotClearAHurdle() {
    var g = emptyTrack()
    g.arrow(.down)
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: 2, depth: LaneRunner.hurdleDepth, kind: .hurdle)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

/// Steps with only `keep` on the track (new rows are cleared as they come).
private func run(_ g: inout LaneRunner, seconds: Double, keep: (LaneRunner.Obstacle) -> Bool) {
    var t = 0.0
    while t < seconds, !g.isOver {
        g.step(dt: 1.0 / 60)
        g.obstacles.removeAll { !keep($0) }
        t += 1.0 / 60
    }
}

@Test func laneRunnerRampLeadsOntoTheRoofAndOffTheEnd() {
    var g = emptyTrack()
    let z = LaneRunner.rampLength + 30
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: z, depth: 300, kind: .train, ramp: true)]
    let isTrain = { (o: LaneRunner.Obstacle) in o.kind == .train && o.depth == 300 }
    // Halfway up the ramp.
    run(&g, seconds: (30 + LaneRunner.rampLength / 2) / g.speed, keep: isTrain)
    #expect(!g.isOver)
    #expect(g.y > 10 && g.y < LaneRunner.trainH)
    // On the roof.
    run(&g, seconds: 0.5, keep: isTrain)
    #expect(!g.isOver)
    #expect(g.y == LaneRunner.trainH)
    // Off the far end and back down on the track.
    run(&g, seconds: 1.5, keep: isTrain)
    #expect(!g.isOver)
    #expect(g.y == 0)
}

@Test func laneRunnerRampLiftsAtTopSpeedToo() {
    var g = emptyTrack()
    for _ in 0..<(60 * 30) { g.step(dt: 1.0 / 60); g.obstacles = [] }
    #expect(g.speed == LaneRunner.maxSpeed)
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: LaneRunner.rampLength + 20, depth: 200, kind: .train, ramp: true)]
    var t = 0.0
    while t < 0.5, !g.isOver {
        g.step(dt: 1.0 / 30)   // the longest step the game takes
        g.obstacles.removeAll { $0.depth != 200 }
        t += 1.0 / 30
    }
    #expect(!g.isOver)
    #expect(g.y == LaneRunner.trainH)
}

@Test func laneRunnerHopsAcrossRoofs() {
    var g = emptyTrack()
    let long = { (o: LaneRunner.Obstacle) in o.kind == .train && o.depth >= 400 }
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: LaneRunner.rampLength + 10, depth: 500, kind: .train, ramp: true),
                   LaneRunner.Obstacle(lane: 2, z: LaneRunner.rampLength + 40, depth: 400, kind: .train)]
    run(&g, seconds: 1.0, keep: long)
    #expect(g.y == LaneRunner.trainH)
    g.arrow(.right)
    run(&g, seconds: 0.3, keep: long)
    #expect(!g.isOver)
    #expect(g.lane == 2)
    #expect(g.y == LaneRunner.trainH)
}

@Test func laneRunnerSteppingOffARoofFalls() {
    var g = emptyTrack()
    let long = { (o: LaneRunner.Obstacle) in o.kind == .train && o.depth == 500 }
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: LaneRunner.rampLength + 10, depth: 500, kind: .train, ramp: true)]
    run(&g, seconds: 1.0, keep: long)
    #expect(g.y == LaneRunner.trainH)
    g.arrow(.left)
    run(&g, seconds: 0.6, keep: long)
    #expect(!g.isOver)
    #expect(g.y == 0)
}

@Test func laneRunnerTrainWithoutARampStillEndsTheRun() {
    var g = emptyTrack()
    g.obstacles = [LaneRunner.Obstacle(lane: 1, z: 40, depth: 200, kind: .train)]
    run(&g, seconds: 1, keep: { $0.kind == .train && $0.depth == 200 })
    #expect(g.isOver)
}

@Test(arguments: 1...10)
func laneRunnerGatesAndRampsComeOnlyOnceUpToSpeed(seed: UInt64) {
    var g = LaneRunner(seed: seed)
    g.press()
    var early = false, late = false
    for _ in 0..<(60 * 40) {
        g.step(dt: 1.0 / 60)
        // Only rows made after the start: the ones that spawn far away.
        let fresh = g.obstacles.filter { $0.z > LaneRunner.farZ }
        let extra = fresh.contains { $0.kind == .gate || $0.ramp }
        if g.time < LaneRunner.extrasTime - 0.1 { early = early || extra } else { late = late || extra }
        g.obstacles.removeAll { $0.z < 30 }
    }
    #expect(!early)
    #expect(late)
}

@Test func laneRunnerStartsFasterAndReachesTopSpeedSooner() {
    var g = emptyTrack()
    #expect(LaneRunner.startSpeed >= 190)
    for _ in 0..<(60 * 23) { g.step(dt: 1.0 / 60); g.obstacles = [] }
    #expect(g.speed == LaneRunner.maxSpeed)
}
