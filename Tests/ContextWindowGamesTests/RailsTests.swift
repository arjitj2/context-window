import Testing
@testable import ContextWindowGames

private func advance(_ g: inout Rails, seconds: Double) {
    var t = 0.0
    while t < seconds { g.step(dt: 1.0 / 60); t += 1.0 / 60 }
}

/// A started game with nothing on the track.
private func emptyTrack(seed: UInt64 = 1) -> Rails {
    var g = Rails(seed: seed)
    g.press()
    g.obstacles = []
    return g
}

@Test func railsFrozenUntilFirstPress() {
    var g = Rails(seed: 1)
    g.steer(1)
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.score == 0)
    #expect(g.lane == 1)
}

@Test func railsFirstPressStartsWithoutJumping() {
    var g = Rails(seed: 1)
    g.press()
    #expect(g.isStarted)
    #expect(g.vy == 0)
    g.press()
    #expect(g.vy == Rails.jumpVelocity)
}

@Test func railsJumpsOnlyFromTheGround() {
    var g = emptyTrack()
    g.press()
    g.step(dt: 0.05)
    #expect(g.y > 0)
    let before = g.vy
    g.press()
    #expect(g.vy == before)
    advance(&g, seconds: 0.6)
    #expect(g.y == 0)
    #expect(g.isOnGround)
}

@Test func railsSteersOneTrackAtATimeAndStopsAtTheEdges() {
    var g = emptyTrack()
    g.steer(-1)
    #expect(g.lane == 0)
    g.steer(-1)
    #expect(g.lane == 0)
    advance(&g, seconds: 0.2)
    #expect(g.x == Rails.laneX(0))
    g.steer(1)
    g.steer(1)
    g.steer(1)
    #expect(g.lane == 2)
    advance(&g, seconds: 0.3)
    #expect(g.x == Rails.laneX(2))
}

@Test func railsChangingTrackTakesAboutATenthOfASecond() {
    var g = emptyTrack()
    g.steer(1)
    advance(&g, seconds: 0.06)
    #expect(g.x > 0 && g.x < Rails.laneWidth)
    advance(&g, seconds: 0.08)
    #expect(g.x == Rails.laneWidth)
}

@Test func railsTrainOnYourTrackEndsTheRun() {
    var g = emptyTrack()
    g.obstacles = [Rails.Obstacle(lane: 1, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func railsTrainCannotBeJumped() {
    var g = emptyTrack()
    g.press()
    advance(&g, seconds: 0.25)   // the top of the jump
    g.obstacles = [Rails.Obstacle(lane: 1, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func railsTrainOnAnotherTrackIsSafe() {
    var g = emptyTrack()
    g.obstacles = [Rails.Obstacle(lane: 0, z: 2, depth: 100, kind: .train),
                   Rails.Obstacle(lane: 2, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(!g.isOver)
}

@Test func railsMovingIntoATrainEndsTheRun() {
    var g = emptyTrack()
    g.obstacles = [Rails.Obstacle(lane: 2, z: -20, depth: 400, kind: .train)]
    g.steer(1)
    advance(&g, seconds: 0.1)
    #expect(g.isOver)
}

@Test func railsHurdleEndsTheRunOnTheGround() {
    var g = emptyTrack()
    g.obstacles = [Rails.Obstacle(lane: 1, z: 2, depth: Rails.hurdleDepth, kind: .hurdle)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func railsJumpClearsAHurdle() {
    var g = emptyTrack()
    // The hurdle reaches the player 0.15 s into the jump and is past by about 0.25 s.
    g.obstacles = [Rails.Obstacle(lane: 1, z: Rails.playerDepth + Rails.startSpeed * 0.15, depth: Rails.hurdleDepth, kind: .hurdle)]
    g.press()
    for _ in 0..<30 {
        g.step(dt: 1.0 / 60)
        g.obstacles.removeAll { $0.kind == .train || $0.lane != 1 || $0.z > 200 }
    }
    #expect(!g.isOver)
}

@Test func railsPressWhenOverRestarts() {
    var g = emptyTrack()
    g.obstacles = [Rails.Obstacle(lane: 1, z: 2, depth: 100, kind: .train)]
    g.step(dt: 0.001)
    #expect(g.isOver)
    g.press()
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.score == 0)
    #expect(g.lane == 1)
}

@Test func railsSpeedsUpToACap() {
    var g = emptyTrack()
    // Keep the track clear so the run lasts past the ramp.
    for _ in 0..<(60 * 10) {
        g.step(dt: 1.0 / 60)
        g.obstacles = []
    }
    #expect(g.speed > Rails.startSpeed)
    #expect(g.speed < Rails.maxSpeed)
    for _ in 0..<(60 * 40) {
        g.step(dt: 1.0 / 60)
        g.obstacles = []
    }
    #expect(!g.isOver)
    #expect(g.speed == Rails.maxSpeed)
    #expect(g.score > 0)
}

@Test func railsSteerKeys() {
    #expect(MiniGameKeys.steer(keyCode: 123) == -1)
    #expect(MiniGameKeys.steer(keyCode: 124) == 1)
    #expect(MiniGameKeys.steer(keyCode: 125) == nil)
    #expect(MiniGameKeys.steer(keyCode: 49) == nil)
    #expect(Rails(seed: 1).steers)
    #expect(!Runner(seed: 1).steers)
}

@Test(arguments: 1...10)
func railsEveryRowLeavesATrackWithoutATrain(seed: UInt64) {
    var g = Rails(seed: seed)
    g.press()
    // Step a long run with the player lifted out of the way, checking every depth for a train-free track.
    for _ in 0..<(60 * 50) {
        g.step(dt: 1.0 / 60)
        for z in stride(from: 0.0, to: Rails.farZ, by: 4) {
            let covered = Set(g.obstacles.filter { $0.kind == .train && $0.z <= z && z <= $0.z + $0.depth }.map(\.lane))
            #expect(covered.count < Rails.lanes)
        }
        g.obstacles.removeAll { $0.z < 30 }   // the player never meets anything
    }
}

@Test(arguments: 1...10)
func railsTrainsEndWellBeforeTheNextRow(seed: UInt64) {
    var g = Rails(seed: seed)
    g.press()
    for _ in 0..<(60 * 50) {
        g.step(dt: 1.0 / 60)
        let rowStarts = Set(g.obstacles.map(\.z)).sorted()
        for train in g.obstacles where train.kind == .train {
            guard let next = rowStarts.first(where: { $0 > train.z + 0.001 }) else { continue }
            // Speed grows a little between a row being made and it arriving, so allow for the cap.
            #expect(next - (train.z + train.depth) >= Rails.clearTime * g.speed * 0.85)
        }
        g.obstacles.removeAll { $0.z < 30 }
    }
}

@Test func railsShapesStayInTheGameArea() {
    var g = Rails(seed: 3)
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
