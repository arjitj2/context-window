import Testing
@testable import ContextWindowGames

private func advance(_ g: inout RailwayRunners, seconds: Double) {
    var t = 0.0
    while t < seconds { g.step(dt: 1.0 / 60); t += 1.0 / 60 }
}

/// A started game with nothing on the track.
private func emptyTrack(seed: UInt64 = 1) -> RailwayRunners {
    var g = RailwayRunners(seed: seed)
    g.press()
    g.obstacles = []
    return g
}

@Test func railwayRunnersFrozenUntilFirstPress() {
    var g = RailwayRunners(seed: 1)
    g.arrow(.right)
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.score == 0)
    #expect(g.lane == 1)
}

@Test func railwayRunnersFirstPressStartsWithoutJumping() {
    var g = RailwayRunners(seed: 1)
    g.press()
    #expect(g.isStarted)
    #expect(g.vy == 0)
    g.press()
    #expect(g.vy == RailwayRunners.jumpVelocity)
}

@Test func railwayRunnersJumpsOnlyFromTheGround() {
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

@Test func railwayRunnersSteersOneTrackAtATimeAndStopsAtTheEdges() {
    var g = emptyTrack()
    g.arrow(.left)
    #expect(g.lane == 0)
    g.arrow(.left)
    #expect(g.lane == 0)
    advance(&g, seconds: 0.2)
    #expect(g.x == RailwayRunners.laneX(0))
    g.arrow(.right)
    g.arrow(.right)
    g.arrow(.right)
    #expect(g.lane == 2)
    advance(&g, seconds: 0.3)
    #expect(g.x == RailwayRunners.laneX(2))
}

@Test func railwayRunnersChangingTrackTakesAboutATenthOfASecond() {
    var g = emptyTrack()
    g.arrow(.right)
    advance(&g, seconds: 0.06)
    #expect(g.x > 0 && g.x < RailwayRunners.laneWidth)
    advance(&g, seconds: 0.08)
    #expect(g.x == RailwayRunners.laneWidth)
}

@Test func railwayRunnersTrainOnYourTrackEndsTheRun() {
    var g = emptyTrack()
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func railwayRunnersTrainCannotBeJumped() {
    var g = emptyTrack()
    g.press()
    advance(&g, seconds: 0.25)   // the top of the jump
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func railwayRunnersTrainOnAnotherTrackIsSafe() {
    var g = emptyTrack()
    g.obstacles = [RailwayRunners.Obstacle(lane: 0, z: 2, depth: 100, kind: .train),
                   RailwayRunners.Obstacle(lane: 2, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(!g.isOver)
}

@Test func railwayRunnersMovingIntoATrainEndsTheRun() {
    var g = emptyTrack()
    g.obstacles = [RailwayRunners.Obstacle(lane: 2, z: -20, depth: 400, kind: .train)]
    g.arrow(.right)
    advance(&g, seconds: 0.1)
    #expect(g.isOver)
}

@Test func railwayRunnersHurdleEndsTheRunOnTheGround() {
    var g = emptyTrack()
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: 2, depth: RailwayRunners.hurdleDepth, kind: .hurdle)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func railwayRunnersJumpClearsAHurdle() {
    var g = emptyTrack()
    // The hurdle reaches the player 0.15 s into the jump and is past by about 0.25 s.
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: RailwayRunners.playerDepth + RailwayRunners.startSpeed * 0.15, depth: RailwayRunners.hurdleDepth, kind: .hurdle)]
    g.press()
    for _ in 0..<30 {
        g.step(dt: 1.0 / 60)
        g.obstacles.removeAll { $0.kind == .train || $0.lane != 1 || $0.z > 200 }
    }
    #expect(!g.isOver)
}

@Test func railwayRunnersPressWhenOverRestarts() {
    var g = emptyTrack()
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(g.isOver)
    g.press()
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.score == 0)
    #expect(g.lane == 1)
}

@Test func railwayRunnersSpeedsUpToACap() {
    var g = emptyTrack()
    // Keep the track clear so the run lasts past the ramp.
    for _ in 0..<(60 * 10) {
        g.step(dt: 1.0 / 60)
        g.obstacles = []
    }
    #expect(g.speed > RailwayRunners.startSpeed)
    #expect(g.speed < RailwayRunners.maxSpeed)
    for _ in 0..<(60 * 40) {
        g.step(dt: 1.0 / 60)
        g.obstacles = []
    }
    #expect(!g.isOver)
    #expect(g.speed == RailwayRunners.maxSpeed)
    #expect(g.score > 0)
}

@Test func railwayRunnersSteerKeys() {
    #expect(MiniGameKeys.arrow(keyCode: 123) == .left)
    #expect(MiniGameKeys.arrow(keyCode: 124) == .right)
    #expect(MiniGameKeys.arrow(keyCode: 125) == .down)
    #expect(MiniGameKeys.arrow(keyCode: 126) == .up)
    #expect(MiniGameKeys.arrow(keyCode: 49) == nil)
    #expect(RailwayRunners(seed: 1).usesArrows)
    #expect(!Runner(seed: 1).usesArrows)
}

@Test(arguments: 1...10)
func railwayRunnersEveryRowLeavesATrackWithoutATrain(seed: UInt64) {
    var g = RailwayRunners(seed: seed)
    g.press()
    // Step a long run with the player lifted out of the way, checking every depth for a train-free track.
    for _ in 0..<(60 * 50) {
        g.step(dt: 1.0 / 60)
        for z in stride(from: 0.0, to: RailwayRunners.farZ, by: 4) {
            let covered = Set(g.obstacles.filter { $0.kind == .train && $0.z <= z && z <= $0.z + $0.depth }.map(\.lane))
            #expect(covered.count < RailwayRunners.lanes)
        }
        g.obstacles.removeAll { $0.z < 30 }   // the player never meets anything
    }
}

@Test(arguments: 1...10)
func railwayRunnersTrainsEndWellBeforeTheNextRow(seed: UInt64) {
    var g = RailwayRunners(seed: seed)
    g.press()
    for _ in 0..<(60 * 50) {
        g.step(dt: 1.0 / 60)
        // Where each thing starts: a roof run starts at its ramp. Trains in a roof run overlap on purpose (see
        // the roof-run tests); every other train ends well before whatever comes next.
        let rowStarts = Set(g.obstacles.map { $0.ramp ? $0.z - RailwayRunners.rampLength : $0.z }).sorted()
        for train in g.obstacles where train.kind == .train && train.chain == 0 {
            guard let next = rowStarts.first(where: { $0 > train.z + 0.001 }) else { continue }
            // Speed grows a little between a row being made and it arriving, so allow for the cap.
            #expect(next - (train.z + train.depth) >= RailwayRunners.clearTime * g.speed * 0.85)
        }
        g.obstacles.removeAll { $0.z < 30 }
    }
}

@Test func railwayRunnersShapesStayInTheGameArea() {
    var g = RailwayRunners(seed: 3)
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

@Test func railwayRunnersUpArrowJumps() {
    var g = emptyTrack()
    g.arrow(.up)
    #expect(g.vy == RailwayRunners.jumpVelocity)
}

@Test func railwayRunnersDownRollsForAWhile() {
    var g = emptyTrack()
    g.arrow(.down)
    #expect(g.isRolling)
    #expect(g.height == RailwayRunners.rollH)
    advance(&g, seconds: RailwayRunners.rollTime + 0.05)
    #expect(!g.isRolling)
    #expect(g.height == RailwayRunners.playerH)
}

@Test func railwayRunnersJumpEndsARoll() {
    var g = emptyTrack()
    g.arrow(.down)
    g.press()
    #expect(!g.isRolling)
    #expect(g.vy == RailwayRunners.jumpVelocity)
}

@Test func railwayRunnersDownInTheAirDropsIntoARoll() {
    var g = emptyTrack()
    g.press()
    advance(&g, seconds: 0.2)
    #expect(g.y > 20)
    g.arrow(.down)
    #expect(g.vy <= -RailwayRunners.slamVelocity)
    advance(&g, seconds: 0.08)
    #expect(g.y == 0)
    #expect(g.isRolling)
}

@Test func railwayRunnersGateNeedsARoll() {
    let gate = RailwayRunners.Obstacle(lane: 1, z: 2, depth: RailwayRunners.gateDepth, kind: .gate)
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

@Test func railwayRunnersRollDoesNotClearAHurdle() {
    var g = emptyTrack()
    g.arrow(.down)
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: 2, depth: RailwayRunners.hurdleDepth, kind: .hurdle)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

/// Steps with only `keep` on the track (new rows are cleared as they come).
private func run(_ g: inout RailwayRunners, seconds: Double, keep: (RailwayRunners.Obstacle) -> Bool) {
    var t = 0.0
    while t < seconds, !g.isOver {
        g.step(dt: 1.0 / 60)
        g.obstacles.removeAll { !keep($0) }
        t += 1.0 / 60
    }
}

@Test func railwayRunnersRampLeadsOntoTheRoofAndOffTheEnd() {
    var g = emptyTrack()
    let z = RailwayRunners.rampLength + 30
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: z, depth: 300, kind: .train, ramp: true)]
    let isTrain = { (o: RailwayRunners.Obstacle) in o.kind == .train && o.depth == 300 }
    // Halfway up the ramp.
    run(&g, seconds: (30 + RailwayRunners.rampLength / 2) / g.speed, keep: isTrain)
    #expect(!g.isOver)
    #expect(g.y > 10 && g.y < RailwayRunners.trainH)
    // On the roof.
    run(&g, seconds: 0.5, keep: isTrain)
    #expect(!g.isOver)
    #expect(g.y == RailwayRunners.trainH)
    // Off the far end and back down on the track.
    run(&g, seconds: 1.5, keep: isTrain)
    #expect(!g.isOver)
    #expect(g.y == 0)
}

@Test func railwayRunnersRampLiftsAtTopSpeedToo() {
    var g = emptyTrack()
    for _ in 0..<(60 * 30) { g.step(dt: 1.0 / 60); g.obstacles = [] }
    #expect(g.speed == RailwayRunners.maxSpeed)
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: RailwayRunners.rampLength + 20, depth: 200, kind: .train, ramp: true)]
    var t = 0.0
    while t < 0.5, !g.isOver {
        g.step(dt: 1.0 / 30)   // the longest step the game takes
        g.obstacles.removeAll { $0.depth != 200 }
        t += 1.0 / 30
    }
    #expect(!g.isOver)
    #expect(g.y == RailwayRunners.trainH)
}

@Test func railwayRunnersHopsAcrossRoofs() {
    var g = emptyTrack()
    let long = { (o: RailwayRunners.Obstacle) in o.kind == .train && o.depth >= 400 }
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: RailwayRunners.rampLength + 10, depth: 500, kind: .train, ramp: true),
                   RailwayRunners.Obstacle(lane: 2, z: RailwayRunners.rampLength + 40, depth: 400, kind: .train)]
    run(&g, seconds: 1.0, keep: long)
    #expect(g.y == RailwayRunners.trainH)
    g.arrow(.right)
    run(&g, seconds: 0.3, keep: long)
    #expect(!g.isOver)
    #expect(g.lane == 2)
    #expect(g.y == RailwayRunners.trainH)
}

@Test func railwayRunnersSteppingOffARoofFalls() {
    var g = emptyTrack()
    let long = { (o: RailwayRunners.Obstacle) in o.kind == .train && o.depth == 500 }
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: RailwayRunners.rampLength + 10, depth: 500, kind: .train, ramp: true)]
    run(&g, seconds: 1.0, keep: long)
    #expect(g.y == RailwayRunners.trainH)
    g.arrow(.left)
    run(&g, seconds: 0.6, keep: long)
    #expect(!g.isOver)
    #expect(g.y == 0)
}

@Test func railwayRunnersTrainWithoutARampStillEndsTheRun() {
    var g = emptyTrack()
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: 40, depth: 200, kind: .train)]
    run(&g, seconds: 1, keep: { $0.kind == .train && $0.depth == 200 })
    #expect(g.isOver)
}

@Test(arguments: 1...10)
func railwayRunnersGatesAndRampsComeOnlyOnceUpToSpeed(seed: UInt64) {
    var g = RailwayRunners(seed: seed)
    g.press()
    var early = false, late = false
    for _ in 0..<(60 * 40) {
        g.step(dt: 1.0 / 60)
        // Only rows made after the start: the ones that spawn far away.
        let fresh = g.obstacles.filter { $0.z > RailwayRunners.farZ }
        let extra = fresh.contains { $0.kind == .gate || $0.ramp }
        if g.time < RailwayRunners.extrasTime - 0.1 { early = early || extra } else { late = late || extra }
        g.obstacles.removeAll { $0.z < 30 }
    }
    #expect(!early)
    #expect(late)
}

@Test func railwayRunnersStartsFasterAndReachesTopSpeedSooner() {
    var g = emptyTrack()
    #expect(RailwayRunners.startSpeed >= 190)
    for _ in 0..<(60 * 23) { g.step(dt: 1.0 / 60); g.obstacles = [] }
    #expect(g.speed == RailwayRunners.maxSpeed)
}

// MARK: Roof runs and coins

/// A fresh run at full speed with nothing on the track but one roof run starting `z` ahead.
private func roofRun(seed: UInt64, at z: Double = 200) -> (RailwayRunners, [RailwayRunners.Obstacle]) {
    var g = RailwayRunners(seed: seed)
    g.press()
    for _ in 0..<(60 * 30) { g.step(dt: 1.0 / 60); g.obstacles = []; g.coinsAhead = [] }
    g.spawnRoofRun(at: z)
    let chain = g.obstacles.filter { $0.chain > 0 }.sorted { $0.z < $1.z }
    return (g, chain)
}

@Test(arguments: 1...40)
func railwayRunnersRoofRunsHangTogether(seed: UInt64) {
    let (g, chain) = roofRun(seed: seed)
    #expect(chain.count >= 3 && chain.count <= 5)
    #expect(chain[0].ramp)
    #expect(chain.dropFirst().allSatisfy { !$0.ramp })
    for (a, b) in zip(chain, chain.dropFirst()) {
        let end = a.z + a.depth
        if b.lane == a.lane {
            // A gap you jump: a jump lasts 0.5 s.
            #expect(b.z > end)
            #expect(b.z - end <= RailwayRunners.roofGap.upperBound * g.speed + 0.001)
        } else {
            // Stepping across into the middle while both are under you.
            #expect(b.lane == 1 && abs(a.lane - b.lane) == 1)
            #expect(end - b.z >= RailwayRunners.roofOverlap.lowerBound * g.speed - 0.001)
            #expect(b.z > a.z)
        }
    }
    // Every roof has coins, and the ground beside the run has hurdles and gates but no trains.
    for t in chain {
        #expect(g.coinsAhead.contains { $0.lane == t.lane && t.z <= $0.z && $0.z <= t.z + t.depth })
    }
    #expect(g.obstacles.filter { $0.chain == 0 }.allSatisfy { $0.kind != .train })
    #expect(g.obstacles.contains { $0.chain == 0 })
}

/// Rides a roof run: lines up with the ramp, steps across where the next train overlaps, and jumps where the
/// next one is in the same lane after a gap. Only the run's trains are kept on the track.
private func ride(_ g: inout RailwayRunners, chain: [RailwayRunners.Obstacle]) -> (roofTime: Double, fell: Bool) {
    let id = chain[0].chain
    while g.lane != chain[0].lane { g.arrow(g.lane < chain[0].lane ? .right : .left) }
    var roof = 0.0, fell = false, wasUp = false
    let dt = 1.0 / 60
    while !g.isOver, g.obstacles.contains(where: { $0.chain == id && $0.z + $0.depth > -10 }) {
        g.obstacles.removeAll { $0.chain != id }
        let trains = g.obstacles.sorted { $0.z < $1.z }
        let mid = RailwayRunners.playerDepth / 2
        if g.y >= RailwayRunners.trainH - 0.01, g.isOnSurface,
           let here = trains.first(where: { $0.lane == g.lane && $0.z <= mid && mid <= $0.z + $0.depth }) {
            let next = trains.first { $0.z > here.z }
            if let next, next.lane != here.lane, next.z <= mid {
                g.arrow(next.lane > g.lane ? .right : .left)
            } else if let next, next.lane == here.lane, here.z + here.depth - mid < g.speed * 0.06 {
                g.press()
            }
        }
        g.step(dt: dt)
        let up = g.y > 1
        if g.y >= RailwayRunners.trainH - 0.01 { roof += dt }
        // Coming down to the track before the last train is behind means the ride fell off.
        if wasUp, !up, g.obstacles.contains(where: { $0.chain == id && $0.z > RailwayRunners.playerDepth }) { fell = true }
        wasUp = wasUp || up
    }
    return (roof, fell || g.isOver)
}

@Test(arguments: 1...40)
func railwayRunnersRoofRunsCanBeRiddenEndToEnd(seed: UInt64) {
    var (g, chain) = roofRun(seed: seed)
    let coinsBefore = g.coins
    let total = chain.map { $0.z + $0.depth }.max()! - chain[0].z
    let (roof, fell) = ride(&g, chain: chain)
    #expect(!fell)
    #expect(!g.isOver)
    // Most of the run is spent up on the roofs (the rest is in the air between them).
    #expect(roof >= 0.7 * total / g.speed)
    #expect(roof >= 2.5)
    // Off the end of the last roof and back down on the track.
    for _ in 0..<30 { g.step(dt: 1.0 / 60); g.obstacles = [] }
    #expect(g.y == 0)
    #expect(g.coins - coinsBefore >= 15)
}

@Test(arguments: 1...10)
func railwayRunnersRoofRunsComeOnceUpToSpeed(seed: UInt64) {
    var g = RailwayRunners(seed: seed)
    g.press()
    var early = false, runs = Set<Int>()
    for _ in 0..<(60 * 60) {
        g.step(dt: 1.0 / 60)
        for o in g.obstacles where o.chain > 0 {
            runs.insert(o.chain)
            if g.time < RailwayRunners.extrasTime - 0.1, o.z > RailwayRunners.farZ { early = true }
        }
        g.obstacles.removeAll { $0.z < 30 }
    }
    #expect(!early)
    #expect(runs.count >= 3)
}

@Test func railwayRunnersCoinsAddToTheScore() {
    var g = emptyTrack()
    let before = g.score
    g.coinsAhead = [RailwayRunners.Coin(lane: 1, z: 10, y: RailwayRunners.coinLift)]
    advance(&g, seconds: 0.1)
    #expect(g.coins == 1)
    #expect(g.coinsAhead.isEmpty)
    #expect(g.score >= before + RailwayRunners.coinValue)
}

@Test func railwayRunnersCoinInAnotherLaneOrOverheadIsMissed() {
    var g = emptyTrack()
    g.coinsAhead = [RailwayRunners.Coin(lane: 0, z: 10, y: RailwayRunners.coinLift),
                    RailwayRunners.Coin(lane: 1, z: 10, y: RailwayRunners.trainH + RailwayRunners.coinLift)]
    advance(&g, seconds: 0.2)
    #expect(g.coins == 0)
}
