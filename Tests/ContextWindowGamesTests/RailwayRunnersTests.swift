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

/// However a jump is timed, on the way up or down, it doesn't end on the roof of a train that's met head on.
@Test(arguments: [0.0, 140.0], 0..<30)
func railwayRunnersJumpingAtATrainDoesntPutYouOnItsRoof(approach: Double, frames: Int) {
    var g = emptyTrack()
    g.time = 160
    let train = RailwayRunners.Obstacle(lane: 1, z: RailwayRunners.playerDepth + 3 + (g.speed + approach) * Double(frames) / 60,
                                        depth: 300, kind: .train, approach: approach)
    g.obstacles = [train]
    g.press()
    for _ in 0..<40 where !g.isOver {
        g.step(dt: 1.0 / 60)
        #expect(g.y < RailwayRunners.trainH)
    }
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
    #expect(g.speed < RailwayRunners.fullSpeed)
    for _ in 0..<(60 * 40) {
        g.step(dt: 1.0 / 60)
        g.obstacles = []
    }
    #expect(!g.isOver)
    #expect(g.speed == RailwayRunners.fullSpeed)
    #expect(g.score > 0)
}

@Test func railwayRunnersSpeedCreepsUpLater() {
    let creep = RailwayRunners.creepTime
    #expect(RailwayRunners.speed(at: creep.lowerBound) == RailwayRunners.fullSpeed)
    let halfway = RailwayRunners.speed(at: (creep.lowerBound + creep.upperBound) / 2)
    #expect(halfway > RailwayRunners.fullSpeed && halfway < RailwayRunners.topSpeed)
    #expect(RailwayRunners.speed(at: creep.upperBound) == RailwayRunners.topSpeed)
    #expect(RailwayRunners.speed(at: 1000) == RailwayRunners.topSpeed)
}

/// At top speed a slow frame covers more than a hurdle's depth.
@Test(arguments: 0..<15)
func railwayRunnersALongStepDoesntPassThroughAHurdle(offset: Int) {
    var g = emptyTrack()
    g.time = 160
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: 7 + Double(offset), depth: RailwayRunners.hurdleDepth, kind: .hurdle)]
    for _ in 0..<3 { g.step(dt: 1.0 / 30) }
    #expect(g.isOver)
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
    #expect(g.speed == RailwayRunners.fullSpeed)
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

/// Whether any train has its lamps on (coins are drawn in the same gold).
private func showsLamps(_ g: RailwayRunners) -> Bool {
    var g = g
    g.coinsAhead = []
    return g.shapes().contains { $0.kind == .pickup }
}

/// The light on the track ahead of moving trains.
private func glow(_ g: RailwayRunners) -> [GameShape] { g.shapes().filter { $0.kind == .glow } }

@Test func railwayRunnersOncomingTrainClosesInFaster() {
    var g = emptyTrack()
    g.obstacles = [RailwayRunners.Obstacle(lane: 0, z: 500, depth: 100, kind: .train),
                   RailwayRunners.Obstacle(lane: 2, z: 500, depth: 100, kind: .train, approach: 100)]
    advance(&g, seconds: 0.5)
    let parked = g.obstacles.first { $0.lane == 0 && $0.depth == 100 }!, oncoming = g.obstacles.first { $0.approach > 0 }!
    #expect(abs(parked.z - oncoming.z - 50) < 2)
    // Its lamps show before anything else tells it apart.
    #expect(showsLamps(g))
}

/// Everything rushes at the player, so a train has to come a good deal faster than that to be seen moving.
@Test(arguments: [30, lateOn])
func railwayRunnersOncomingTrainsAreClearlyFasterThanParkedOnes(time: Double) {
    let g = laid(.oncoming, seed: 1, time: time)
    #expect(!g.obstacles.filter { $0.approach > 0 }.isEmpty)
    for o in g.obstacles where o.approach > 0 {
        let sight = RailwayRunners.farZ, moving = sight / (g.speed + o.approach), parked = sight / g.speed
        #expect(moving < 0.62 * parked)
        #expect(moving > 0.8)   // and still time to see it and get out of its way
    }
}

/// A train on its own among parked ones is still long enough to look like a train.
@Test(arguments: [RailwayRunners.Piece.slalom, .mixed], [50, 95, lateOn])
func railwayRunnersMovingTrainsAreLongEnough(piece: RailwayRunners.Piece, time: Double) {
    let moving = (1...60).flatMap { laid(piece, seed: UInt64($0), time: time).obstacles.filter { $0.approach > 0 } }
    #expect(!moving.isEmpty)
    for o in moving { #expect(o.depth >= 1.5 * RailwayRunners.trainW) }
}

@Test func railwayRunnersHeadlightsLightTheTrackInOnePatch() {
    var g = emptyTrack()
    g.obstacles = [RailwayRunners.Obstacle(lane: 1, z: 400, depth: 100, kind: .train)]
    #expect(glow(g).isEmpty)
    g.obstacles[0].approach = 100
    // Slices that touch, wider and fainter (fewer layers) the farther they are from the train.
    let light = glow(g)
    var slices: [(shape: GameShape, layers: Int)] = []
    for s in light { if slices.last?.shape == s { slices[slices.count - 1].layers += 1 } else { slices.append((s, 1)) } }
    #expect(slices.count > 10)
    for (a, b) in zip(slices, slices.dropFirst()) {
        #expect(abs(a.shape.y - (b.shape.y + b.shape.h)) < 0.001)
        #expect(b.shape.w > a.shape.w)
        #expect(b.layers <= a.layers)
    }
    #expect(slices.first!.layers == RailwayRunners.beamLayers && slices.last!.layers == 1)
}

@Test func railwayRunnersTrainFlashesItsLampsThenPullsOut() {
    var g = emptyTrack()
    let start = RailwayRunners.Obstacle(lane: 0, z: 500, depth: 90, kind: .train, approach: 100, startsAt: 400)
    g.obstacles = [start]
    let isIt = { (o: RailwayRunners.Obstacle) in o.depth == 90 }
    // Standing still, its lamps go on and off, and the track ahead of it stays dark.
    var lit = 0, frames = 0
    while g.obstacles[0].z > 405 {
        run(&g, seconds: 0.01, keep: isIt)
        #expect(!g.obstacles[0].isMoving)
        frames += 1
        if showsLamps(g) { lit += 1 }
        #expect(glow(g).isEmpty)
    }
    #expect(lit > 0 && lit < frames)
    // Then it drives, with its lamps on.
    run(&g, seconds: 0.1, keep: isIt)
    #expect(g.obstacles[0].isMoving)
    let z = g.obstacles[0].z, distance = g.distance
    for _ in 0..<30 {
        run(&g, seconds: 0.01, keep: isIt)
        #expect(showsLamps(g))
        #expect(!glow(g).isEmpty)
    }
    #expect(z - g.obstacles[0].z > (g.distance - distance) * 1.3)
}

@Test func railwayRunnersKnowsWhereATrainThatPullsOutWillBe() {
    var g = emptyTrack()
    g.time = 160
    g.obstacles = [RailwayRunners.Obstacle(lane: 0, z: 500, depth: 90, kind: .train, approach: 100, startsAt: 400)]
    let expected = g.obstacles[0].z(ahead: 0.6, speed: g.speed)
    for _ in 0..<36 { run(&g, seconds: 0.01, keep: { $0.depth == 90 }) }
    #expect(abs(g.obstacles[0].z - expected) < 3)
}

@Test func railwayRunnersStartsFasterAndReachesTopSpeedSooner() {
    var g = emptyTrack()
    #expect(RailwayRunners.startSpeed >= 190)
    for _ in 0..<(60 * 23) { g.step(dt: 1.0 / 60); g.obstacles = [] }
    #expect(g.speed == RailwayRunners.fullSpeed)
}

// MARK: Set pieces

/// Well into the run, when nothing gets any harder.
private let lateOn = 160.0

/// A run `time` seconds in with nothing on the track but `piece`, starting `z` ahead: out of sight, like in a run.
private func laid(_ piece: RailwayRunners.Piece, seed: UInt64, time: Double = 30, at z: Double = RailwayRunners.Track.outOfSight) -> RailwayRunners {
    var g = RailwayRunners(seed: seed)
    g.press()
    g.time = time
    g.obstacles = []
    g.coinsAhead = []
    g.track.nextZ = z
    g.lay(piece)
    return g
}

/// When each train is met and passed (s) by a player running at `g`'s speed: one that drives at them is met sooner
/// than it stands, and passes faster.
private func trains(_ g: RailwayRunners) -> [(lane: Int, from: Double, to: Double, ramp: Bool)] {
    g.obstacles.filter { $0.kind == .train }.map { o in
        func reached(_ z: Double) -> Double {
            let still = o.approach > 0 ? max(0, (o.z - o.startsAt) / g.speed) : 0
            return still + (z - g.speed * still) / (g.speed + o.approach)
        }
        return (o.lane, reached(o.z), reached(o.z + o.depth), o.ramp)
    }.sorted { $0.from < $1.from }
}

/// The trains met together, in order.
private func walls(_ g: RailwayRunners) -> [[(lane: Int, from: Double, to: Double, ramp: Bool)]] {
    Dictionary(grouping: trains(g)) { Int(($0.from * 50).rounded()) }.sorted { $0.key < $1.key }.map(\.value)
}

/// The time it takes to cross into the next lane, with some to spare.
private let crossing = 0.28

@Test(arguments: RailwayRunners.Piece.allCases, 1...25)
func railwayRunnersGroundNeverDeadEnds(piece: RailwayRunners.Piece, seed: UInt64) {
    expectAWayOn(piece, seed: seed, time: 30)
    expectAWayOn(piece, seed: seed, time: lateOn)
}

private func expectAWayOn(_ piece: RailwayRunners.Piece, seed: UInt64, time: Double) {
    let all = trains(laid(piece, seed: seed, time: time))
    for t in all where !t.ramp {
        // How long this lane is open before the train, and whether a lane beside it is open for long enough of that.
        let opened = all.filter { $0.lane == t.lane && $0.from < t.from }.map(\.to).max() ?? 0
        guard t.from - opened > crossing else { continue }   // a gap to jump between two roofs
        let ways = [t.lane - 1, t.lane + 1].filter { (0..<RailwayRunners.lanes).contains($0) }
        let open = ways.contains { way in
            var free = 0.0, longest = 0.0
            for at in stride(from: opened, to: t.from, by: 0.01) {
                free = all.contains { $0.lane == way && $0.from <= at && at <= $0.to } ? 0 : free + 0.01
                longest = max(longest, free)
            }
            return longest >= crossing
        }
        #expect(open, "\(piece) \(seed) at \(time) s: lane \(t.lane) shuts at \(t.from)")
    }
}

/// However far into the run: it gets harder in other ways.
@Test(arguments: [RailwayRunners.Piece.slalom, .mixed, .oncoming], 1...40)
func railwayRunnersLeavesTimeToCrossTwoLanes(piece: RailwayRunners.Piece, seed: UInt64) {
    for time in [30, lateOn] {
        let walls = walls(laid(piece, seed: seed, time: time))
        #expect(walls.count >= 2)
        for (a, b) in zip(walls, walls.dropFirst()) {
            func open(_ wall: [(lane: Int, from: Double, to: Double, ramp: Bool)]) -> Set<Int> {
                Set(0..<RailwayRunners.lanes).subtracting(wall.map(\.lane))
            }
            let clear = b.map(\.from).min()! - a.map(\.to).max()!
            // From the left lane to the right one, or back: two taps, and twice as far to go.
            let far = open(a).contains { lane in !open(b).contains { abs($0 - lane) <= 1 } }
            #expect(clear >= (far ? RailwayRunners.farClearTime : RailwayRunners.clearTime) - 0.01)
        }
    }
}

@Test(arguments: 1...25)
func railwayRunnersSlalomOpensADifferentLaneEveryTime(seed: UInt64) {
    let g = laid(.slalom, seed: seed)
    let walls = walls(g).map { Set($0.map(\.lane)) }
    #expect((3...5).contains(walls.count))
    for w in walls { #expect(w.count == 2) }
    for (a, b) in zip(walls, walls.dropFirst()) { #expect(a != b) }
}

@Test(arguments: 1...25)
func railwayRunnersMixedLeavesNoLaneEmpty(seed: UInt64) {
    let g = laid(.mixed, seed: seed)
    let fronts = Set(g.obstacles.filter { $0.kind == .train }.map(\.z)).sorted()
    #expect((2...3).contains(fronts.count))
    for z in fronts {
        let row = g.obstacles.filter { $0.z >= z && $0.z < z + g.speed * 0.4 }
        #expect(Set(row.map(\.lane)) == [0, 1, 2])
    }
}

@Test(arguments: 1...25)
func railwayRunnersSqueezeNeedsAJumpAndARoll(seed: UInt64) {
    let g = laid(.squeeze, seed: seed)
    #expect(g.obstacles.contains { $0.kind == .hurdle })
    #expect(g.obstacles.contains { $0.kind == .gate })
    // None of them stand in a train.
    for o in g.obstacles where o.kind != .train {
        #expect(!g.obstacles.contains { $0.kind == .train && $0.lane == o.lane && $0.z < o.z + o.depth && o.z < $0.z + $0.depth })
    }
}

@Test(arguments: 1...25)
func railwayRunnersOncomingTrainsTakeTheLaneYoureIn(seed: UInt64) {
    let g = laid(.oncoming, seed: seed)
    #expect(g.obstacles.allSatisfy { $0.kind != .train || $0.approach > 0 })
    let waves = walls(g).map { Set($0.map(\.lane)) }
    #expect((3...5).contains(waves.count))
    // Every lane one wave left open is closed by the next.
    for (a, b) in zip(waves, waves.dropFirst()) {
        #expect(b.count < 3)
        #expect(a.union(b) == [0, 1, 2])
    }
}

@Test(arguments: [15.0, 50, 95, lateOn], 1...6)
func railwayRunnersMovingTrainsNeverDriveThroughAnything(from: Double, seed: UInt64) {
    var g = RailwayRunners(seed: seed)
    g.press()
    g.obstacles = []
    g.time = from
    g.track.nextZ = RailwayRunners.farZ
    var met = 0
    for i in 0..<(60 * 35) {
        g.step(dt: 1.0 / 60)
        g.obstacles.removeAll { $0.z < 30 }   // the player never meets anything
        guard i % 6 == 0 else { continue }
        for o in g.obstacles where o.approach > 0 {
            met += 1
            // Out of sight it may still be over what it's leaving.
            #expect(!g.obstacles.contains { $0.approach == 0 && $0.lane == o.lane && $0.z < o.z + o.depth && o.z < $0.z + $0.depth
                    && max($0.z, o.z) < RailwayRunners.farZ })
        }
    }
    if from >= 50 { #expect(met > 0) }
}

/// Deals pieces for `seconds` of a run, calling `each` with when each one is met and the track after it.
private func deal(seed: UInt64, seconds: Double, _ each: (Double, RailwayRunners.Track) -> Void) {
    var track = RailwayRunners.Track(seed: seed), time = 0.0
    while time < seconds {
        let speed = RailwayRunners.speed(at: time), met = time + track.nextZ / speed
        track.layNext(time: time, speed: speed)
        each(met, track)
        let ahead = max(track.nextZ - 700, 0)
        time += ahead / speed
        track.nextZ -= ahead
    }
}

@Test(arguments: 1...20)
func railwayRunnersPiecesKeepChanging(seed: UInt64) {
    var pieces: [RailwayRunners.Piece] = [], sinceBreather = 0
    deal(seed: seed, seconds: 150) { met, track in
        let piece = track.laid.last!
        // It starts plain: other pieces come later, oncoming trains later still.
        if met < RailwayRunners.piecesTime { #expect(piece == .row) } else { pieces.append(piece) }
        if piece == .oncoming { #expect(met >= RailwayRunners.oncomingTime) }
        guard met >= RailwayRunners.piecesTime else { return }
        if piece == .breather {
            // Every three or four pieces at first; a rush holds it back, and later on there are more between them.
            if met < RailwayRunners.firstRush { #expect((3...4).contains(sinceBreather)) }
            sinceBreather = 0
        } else {
            sinceBreather += 1
            #expect(sinceBreather <= RailwayRunners.lateBreatherEvery.upperBound + RailwayRunners.rushPieces.upperBound)
        }
    }
    #expect(!pieces.contains(.row))
    #expect(Set(pieces).count == RailwayRunners.Piece.allCases.count - 1)
    for (a, b) in zip(pieces, pieces.dropFirst()) { #expect(a != b) }
}

@Test(arguments: 1...20)
func railwayRunnersRushesGrowAndEndInABreather(seed: UInt64) {
    var lengths: [Int] = [], starts: [Double] = [], wasRushing = false
    deal(seed: seed, seconds: 170) { met, track in
        let piece = track.laid.last!
        if track.rushLeft > 0 {
            if wasRushing { lengths[lengths.count - 1] += 1 } else { lengths.append(1); starts.append(met) }
            #expect(piece != .breather && piece != .roofs)
        } else if wasRushing {
            #expect(piece == .breather)
        }
        wasRushing = track.rushLeft > 0
    }
    #expect(lengths.count >= 4)
    #expect(Array(lengths.prefix(3)) == [3, 4, 5])
    #expect(lengths.dropFirst(3).dropLast().allSatisfy { $0 == 5 })
    for (i, start) in starts.enumerated() {
        #expect(start >= RailwayRunners.firstRush + RailwayRunners.rushEvery * Double(i))
    }
}

/// How many of 60 slaloms and mixed rows, laid `time` seconds in, have what `has` looks for.
private func share(at time: Double, of piece: RailwayRunners.Piece, _ has: (RailwayRunners) -> Bool) -> Int {
    (1...60).filter { has(laid(piece, seed: UInt64($0), time: time)) }.count
}

@Test func railwayRunnersTrainsPullOutLaterOnAndOncomingOnesStrayLaterStill() {
    func pullsOut(_ g: RailwayRunners) -> Bool { g.obstacles.contains { $0.approach > 0 && $0.startsAt < RailwayRunners.Track.outOfSight } }
    func strays(_ g: RailwayRunners) -> Bool { g.obstacles.contains { $0.approach > 0 && $0.startsAt >= RailwayRunners.Track.outOfSight } }
    for piece in [RailwayRunners.Piece.slalom, .mixed] {
        #expect(share(at: RailwayRunners.pullOutTime - 5, of: piece, pullsOut) == 0)
        #expect(share(at: RailwayRunners.pullOutTime + 5, of: piece, pullsOut) > 20)
        #expect(share(at: RailwayRunners.strayTime - 5, of: piece, strays) == 0)
        #expect(share(at: RailwayRunners.strayTime + 5, of: piece, strays) > 20)
    }
}

/// Later on there's a hurdle or a gate in the lane a slalom opens, but always past where you change lanes to it.
@Test func railwayRunnersChainsMovesLaterOn() {
    func chained(_ g: RailwayRunners) -> Bool { g.obstacles.contains { $0.kind != .train } }
    #expect(share(at: 20, of: .slalom, chained) == 0)
    #expect(share(at: lateOn, of: .slalom, chained) > 40)
    for seed in 1...40 as ClosedRange<UInt64> {
        let g = laid(.slalom, seed: seed, time: lateOn), walls = walls(g)
        for o in g.obstacles where o.kind != .train {
            let at = (o.z + o.depth / 2) / g.speed, wall = walls.last { $0[0].from < at }!
            #expect(!wall.contains { $0.lane == o.lane })
            #expect(at - wall[0].from >= RailwayRunners.entryTime - 0.02)
        }
    }
}

/// Later on, coins line the harder of two ways: the lane with a hurdle and a gate, not the one with either.
@Test func railwayRunnersCoinsTemptYouTheHarderWayLaterOn() {
    func tempts(_ g: RailwayRunners) -> Bool {
        walls(g).contains { wall in
            guard wall.count == 1 else { return false }
            let ways = (0..<RailwayRunners.lanes).filter { $0 != wall[0].lane }
            let inside = (wall[0].from * g.speed - 5)...(wall[0].from * g.speed + g.speed * 0.95)
            func standing(_ lane: Int) -> Int { g.obstacles.filter { $0.kind != .train && $0.lane == lane && inside.contains($0.z) }.count }
            func coins(_ lane: Int) -> Int { g.coinsAhead.filter { $0.x == RailwayRunners.laneX(lane) && inside.contains($0.z) }.count }
            return ways.contains { hard in
                let easy = ways.first { $0 != hard }!
                return standing(hard) == 2 && standing(easy) == 1 && coins(hard) >= 8 && coins(easy) == 0
            }
        }
    }
    #expect(share(at: RailwayRunners.temptTime - 5, of: .mixed, tempts) == 0)
    #expect(share(at: lateOn, of: .mixed, tempts) > 15)
}

@Test(arguments: 1...50)
func railwayRunnersNoPieceTwiceInARow(seed: UInt64) {
    var track = RailwayRunners.Track(seed: seed)
    for i in 0..<200 {
        track.nextZ = 700
        track.layNext(time: 10 + Double(i) * 4, speed: RailwayRunners.fullSpeed)
    }
    // Not even with a breather between them.
    let pieces = track.laid.filter { $0 != .breather }
    for (a, b) in zip(pieces, pieces.dropFirst()) { #expect(a != b) }
}

@Test func railwayRunnersBreatherIsOnlyCoins() {
    let g = laid(.breather, seed: 3)
    #expect(g.obstacles.isEmpty)
    // The trail swings from lane to lane.
    #expect(Set(g.coinsAhead.map(\.x)).count >= 2)
}

// MARK: Roof runs and coins

@Test(arguments: 1...60)
func railwayRunnersRoofRunsZigzag(seed: UInt64) {
    let g = laid(.roofs, seed: seed)
    let chain = g.obstacles.filter { $0.chain > 0 }.sorted { $0.z < $1.z }
    #expect(chain[0].ramp)
    #expect(chain.allSatisfy { $0.kind == .train && $0.chain == chain[0].chain })
    let s = g.speed
    var sideways = 0
    for t in chain.dropFirst() {
        // Every train can be reached from one before it: across to it while alongside, or over a short gap.
        let from = chain.filter { $0.z < t.z && abs($0.lane - t.lane) <= 1 }.max { $0.z + $0.depth < $1.z + $1.depth }!
        let gap = (t.z - from.z - from.depth) / s
        #expect(gap <= RailwayRunners.roofGap.upperBound + 0.001)
        if from.lane == t.lane {
            #expect(gap > 0)
        } else {
            sideways += 1
            #expect(gap > 0 || -gap >= RailwayRunners.roofOverlap.lowerBound - 0.001)
            // Straight on isn't a way out: nothing comes in the lane left behind until it's too far to jump.
            if let ahead = chain.first(where: { $0.lane == from.lane && $0.z > from.z }) {
                #expect((ahead.z - from.z - from.depth) / s >= RailwayRunners.roofBreak - 0.001)
            }
        }
    }
    #expect(sideways >= 2)
    // Every roof has coins, and the ground beside the run has hurdles and gates but no trains.
    for t in chain {
        #expect(g.coinsAhead.contains {
            $0.x == RailwayRunners.laneX(t.lane) && $0.y >= RailwayRunners.trainH && t.z <= $0.z && $0.z <= t.z + t.depth
        })
    }
    #expect(g.obstacles.filter { $0.chain == 0 }.allSatisfy { $0.kind != .train })
    // Nothing stands on a roof, or inside a train.
    for o in g.obstacles where o.kind != .train {
        #expect(!chain.contains { $0.lane == o.lane && $0.z < o.z + o.depth && o.z < $0.z + $0.depth })
    }
    #expect(g.obstacles.contains { $0.chain == 0 })
}

@Test func railwayRunnersRoofsSometimesFork() {
    var forks = 0
    for seed in 1...40 as ClosedRange<UInt64> {
        let g = laid(.roofs, seed: seed)
        let sides = Dictionary(grouping: g.obstacles.filter { $0.chain > 0 }, by: \.z).values.filter { $0.count == 2 }
        #expect(sides.count <= 1)
        guard let fork = sides.first else { continue }
        forks += 1
        #expect(Set(fork.map(\.lane)) == [0, 2])
        // The side with more coins is the one with a gap to jump.
        let long = fork.max { $0.depth < $1.depth }!, short = fork.min { $0.depth < $1.depth }!
        let end = long.z + long.depth
        #expect(short.depth < long.depth * 0.6)
        #expect(g.obstacles.contains { $0.kind == .train && $0.lane == short.lane && $0.z > short.z + short.depth && $0.z < end })
        func count(_ lane: Int) -> Int {
            g.coinsAhead.filter { $0.x == RailwayRunners.laneX(lane) && long.z <= $0.z && $0.z <= end }.count
        }
        #expect(count(short.lane) > 2 * count(long.lane))
    }
    #expect((8...35).contains(forks))
}

@Test(arguments: 1...20)
func railwayRunnersRoofRunsCanBeRiddenEndToEnd(seed: UInt64) {
    var g = laid(.roofs, seed: seed, at: 250)
    let length = (g.obstacles.filter { $0.chain > 0 }.map { $0.z + $0.depth }.max()! - 250) / g.speed
    let coinsBefore = g.coins
    var up = 0.0
    for _ in 0..<Int((length + 0.7) * 60) {
        RailwayRunnersAutopilot.drive(&g)
        g.step(dt: 1.0 / 60)
        g.obstacles.removeAll { $0.chain == 0 && $0.z > RailwayRunners.farZ }
        if g.y >= RailwayRunners.trainH - 0.01 { up += 1.0 / 60 }
    }
    #expect(!g.isOver)
    #expect(up >= 0.7 * length)
    #expect(g.coins - coinsBefore >= 25)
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
