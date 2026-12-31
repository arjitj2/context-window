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

@Test func railwayRunnersHurdleOnARoofNeedsAJump() {
    let roof = RailwayRunners.Obstacle(lane: 1, z: RailwayRunners.rampLength + 10, depth: 600, kind: .train, ramp: true)
    let hurdle = RailwayRunners.Obstacle(lane: 1, z: RailwayRunners.rampLength + 250, depth: RailwayRunners.hurdleDepth,
                                         kind: .hurdle, base: RailwayRunners.trainH)
    func play(jump: Bool, lane: Int = 1) -> RailwayRunners {
        var g = emptyTrack()
        g.obstacles = [roof, hurdle]
        var jumped = !jump
        for _ in 0..<130 where !g.isOver {
            if !jumped, let h = g.obstacles.first(where: { $0.kind == .hurdle }), h.z < g.speed * 0.2 {
                g.press()
                jumped = true
            }
            g.step(dt: 1.0 / 60)
            g.obstacles.removeAll { $0.depth != 600 && $0.base == 0 }
        }
        return g
    }
    #expect(play(jump: false).isOver)
    #expect(!play(jump: true).isOver)

    // On the ground under it, it's out of reach.
    var below = emptyTrack()
    below.obstacles = [RailwayRunners.Obstacle(lane: 1, z: 2, depth: 8, kind: .gate, base: RailwayRunners.trainH)]
    below.step(dt: 0.001)
    #expect(!below.isOver)
}

@Test func railwayRunnersOncomingTrainClosesInFaster() {
    var g = emptyTrack()
    g.obstacles = [RailwayRunners.Obstacle(lane: 0, z: 500, depth: 100, kind: .train),
                   RailwayRunners.Obstacle(lane: 2, z: 500, depth: 100, kind: .train, approach: 100)]
    advance(&g, seconds: 0.5)
    let parked = g.obstacles.first { $0.lane == 0 && $0.depth == 100 }!, oncoming = g.obstacles.first { $0.approach > 0 }!
    #expect(abs(parked.z - oncoming.z - 50) < 2)
    // Its lamps show before anything else tells it apart.
    #expect(g.shapes().contains { $0.kind == .pickup })
}

@Test func railwayRunnersStartsFasterAndReachesTopSpeedSooner() {
    var g = emptyTrack()
    #expect(RailwayRunners.startSpeed >= 190)
    for _ in 0..<(60 * 23) { g.step(dt: 1.0 / 60); g.obstacles = [] }
    #expect(g.speed == RailwayRunners.maxSpeed)
}

// MARK: Set pieces

/// A fresh run at full speed with nothing on the track but `piece`, starting `z` ahead.
private func laid(_ piece: RailwayRunners.Piece, seed: UInt64, at z: Double = 250) -> RailwayRunners {
    var g = RailwayRunners(seed: seed)
    g.press()
    for _ in 0..<(60 * 30) { g.step(dt: 1.0 / 60); g.obstacles = []; g.coinsAhead = [] }
    g.track.nextZ = z
    g.lay(piece)
    return g
}

/// When each train is met and passed (s) by a player running at `g`'s speed: an oncoming one is met sooner than
/// it stands, and passes faster.
private func trains(_ g: RailwayRunners) -> [(lane: Int, from: Double, to: Double, ramp: Bool)] {
    g.obstacles.filter { $0.kind == .train }.map {
        let v = g.speed + $0.approach
        return ($0.lane, $0.z / v, ($0.z + $0.depth) / v, $0.ramp)
    }.sorted { $0.from < $1.from }
}

/// The time it takes to cross into the next lane, with some to spare.
private let crossing = 0.28

@Test(arguments: RailwayRunners.Piece.allCases, 1...25)
func railwayRunnersGroundNeverDeadEnds(piece: RailwayRunners.Piece, seed: UInt64) {
    let all = trains(laid(piece, seed: seed))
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
        #expect(open, "\(piece) \(seed): lane \(t.lane) shuts at \(t.from)")
    }
}

@Test(arguments: 1...25)
func railwayRunnersSlalomOpensADifferentLaneEveryTime(seed: UInt64) {
    let g = laid(.slalom, seed: seed)
    let walls = Dictionary(grouping: g.obstacles, by: \.z).sorted { $0.key < $1.key }.map { Set($0.value.map(\.lane)) }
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
    #expect(g.obstacles.allSatisfy { $0.kind == .train && $0.approach > 0 })
    let waves = Dictionary(grouping: g.obstacles, by: \.z).sorted { $0.key < $1.key }.map { Set($0.value.map(\.lane)) }
    #expect((3...5).contains(waves.count))
    // Every lane one wave left open is closed by the next.
    for (a, b) in zip(waves, waves.dropFirst()) {
        #expect(b.count < 3)
        #expect(a.union(b) == [0, 1, 2])
    }
}

@Test(arguments: 1...6)
func railwayRunnersOncomingTrainsNeverDriveThroughAnything(seed: UInt64) {
    var g = RailwayRunners(seed: seed)
    g.press()
    var met = 0
    for i in 0..<(60 * 80) {
        g.step(dt: 1.0 / 60)
        g.obstacles.removeAll { $0.z < 30 }   // the player never meets anything
        guard i % 6 == 0 else { continue }
        for o in g.obstacles where o.approach > 0 {
            met += 1
            #expect(!g.obstacles.contains { $0.approach == 0 && $0.lane == o.lane && $0.z < o.z + o.depth && o.z < $0.z + $0.depth })
        }
    }
    #expect(met > 0)
}

@Test(arguments: 1...20)
func railwayRunnersPiecesKeepChanging(seed: UInt64) {
    var g = RailwayRunners(seed: seed)
    g.press()
    var firstOncoming = Double.infinity, firstExtra = Double.infinity
    for _ in 0..<(60 * 80) {
        g.step(dt: 1.0 / 60)
        // When what's ahead will be met.
        for o in g.obstacles {
            let met = g.time + o.z / (g.speed + o.approach)
            if o.approach > 0 { firstOncoming = min(firstOncoming, met) }
            if o.ramp || o.kind == .gate { firstExtra = min(firstExtra, met) }
        }
        g.obstacles.removeAll { $0.z < 30 }
    }
    let pieces = Array(g.track.laid.drop { $0 == .row })
    #expect(!pieces.contains(.row))
    #expect(Set(pieces).count == RailwayRunners.Piece.allCases.count - 1)
    for (a, b) in zip(pieces, pieces.dropFirst()) { #expect(a != b) }
    // A breather after every three or four.
    for part in pieces.split(separator: .breather).dropLast() { #expect((3...4).contains(part.count)) }
    // It starts plain: gates and ramps come later, oncoming trains later still.
    #expect(firstExtra >= RailwayRunners.piecesTime - 1)
    #expect(firstOncoming >= RailwayRunners.oncomingTime - 1)
}

@Test(arguments: 1...50)
func railwayRunnersNoPieceTwiceInARow(seed: UInt64) {
    var track = RailwayRunners.Track(seed: seed)
    for i in 0..<200 {
        track.nextZ = 700
        track.layNext(time: 10 + Double(i) * 4, speed: RailwayRunners.maxSpeed)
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
    #expect(g.obstacles.contains { $0.chain == 0 && $0.base == 0 })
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
        // The side with more coins is the one with something in the way.
        func count(_ lane: Int) -> Int {
            g.coinsAhead.filter { $0.x == RailwayRunners.laneX(lane) && fork[0].z <= $0.z && $0.z <= fork[0].z + fork[0].depth }.count
        }
        let busy = g.obstacles.first { $0.base > 0 && $0.lane != 1 && fork[0].z < $0.z && $0.z < fork[0].z + fork[0].depth }
        #expect(busy != nil)
        if let busy { #expect(count(busy.lane) > 2 * count(2 - busy.lane)) }
    }
    #expect((8...35).contains(forks))
}

@Test(arguments: 1...20)
func railwayRunnersRoofRunsCanBeRiddenEndToEnd(seed: UInt64) {
    var g = laid(.roofs, seed: seed)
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
