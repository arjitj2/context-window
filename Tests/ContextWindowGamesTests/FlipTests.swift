import Testing
@testable import ContextWindowGames

/// Plays well: flips to the free surface when an obstacle comes close on the current one.
private func autopilot(_ g: inout Flip, seconds: Double) {
    var t = 0.0
    while t < seconds, !g.isOver {
        if let next = g.obstacles.first(where: { $0.x + $0.w > Flip.playerX }),
           next.x - Flip.playerX < g.speed * 0.5, next.onCeiling == g.upsideDown, g.onSurface {
            g.press()
        }
        g.step(dt: 1.0 / 60)
        t += 1.0 / 60
    }
}

@Test func flipFrozenUntilFirstPress() {
    var g = Flip(seed: 6)
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.score == 0)
    #expect(g.y == Flip.floorY)
}

@Test func flipPressFlipsToCeilingAndBack() {
    var g = Flip(seed: 6)
    g.press()
    #expect(g.isStarted)
    #expect(g.upsideDown)
    for _ in 0..<60 { g.obstacles = []; g.step(dt: 1.0 / 60) }
    #expect(g.y == Flip.ceilingY)
    g.press()
    #expect(!g.upsideDown)
    for _ in 0..<60 { g.obstacles = []; g.step(dt: 1.0 / 60) }
    #expect(g.y == Flip.floorY)
}

@Test func flipCannotFlipMidAir() {
    var g = Flip(seed: 6)
    g.press()
    g.obstacles = []
    g.step(dt: 0.1)
    #expect(g.y > Flip.floorY && g.y < Flip.ceilingY)
    g.press()
    #expect(g.upsideDown)
}

@Test func flipCrossesInUnderHalfASecond() {
    var g = Flip(seed: 6)
    g.press()
    var t = 0.0
    while g.y < Flip.ceilingY { g.obstacles = []; g.step(dt: 1.0 / 120); t += 1.0 / 120 }
    #expect(t < 0.5)
}

@Test func flipObstacleEndsRun() {
    var g = Flip(seed: 6)
    g.press()
    g.press()  // still on the floor: flips back before leaving it
    g.obstacles = [Flip.Obstacle(x: Flip.playerX, w: 14, h: 20, onCeiling: false)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func flipCeilingObstacleEndsRunUpsideDown() {
    var g = Flip(seed: 6)
    g.press()
    for _ in 0..<60 { g.obstacles = []; g.step(dt: 1.0 / 60) }
    g.obstacles = [Flip.Obstacle(x: Flip.playerX, w: 14, h: 20, onCeiling: true)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func flipPressAfterGameOverRestarts() {
    var g = Flip(seed: 6)
    g.press()
    g.press()
    g.obstacles = [Flip.Obstacle(x: Flip.playerX, w: 14, h: 20, onCeiling: false)]
    g.step(dt: 0.001)
    #expect(g.isOver)
    g.press()
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.score == 0)
}

@Test func flipScoresDistanceAndSpeedsUp() {
    var g = Flip(seed: 6)
    g.press()
    autopilot(&g, seconds: 3)
    #expect(!g.isOver)
    #expect(g.score > 30)
    autopilot(&g, seconds: 40)
    #expect(!g.isOver)
    #expect(g.speed > Flip.startSpeed)
    #expect(g.speed <= Flip.maxSpeed)
}

@Test func flipTightensOverTheRun() {
    var g = Flip(seed: 9)
    g.press()
    var early: [Double] = [], late: [Double] = []
    var switchesEarly = 0, switchesLate = 0
    for _ in 0..<(80 * 4) {
        autopilot(&g, seconds: 0.25)
        let gaps = zip(g.obstacles, g.obstacles.dropFirst()).map { ($1.x - ($0.x + $0.w)) / g.speed }
        let switches = zip(g.obstacles, g.obstacles.dropFirst()).filter { $0.onCeiling != $1.onCeiling }.count
        if g.time < 10 { early += gaps; switchesEarly += switches } else if g.time > 50 { late += gaps; switchesLate += switches }
    }
    #expect(!g.isOver)
    #expect(g.speed == Flip.maxSpeed)
    #expect(g.ramp == 1)
    // Gaps measured in seconds of running shrink; switching surfaces gets more common.
    let earlyGap: Double = early.reduce(0, +) / Double(early.count)
    let lateGap: Double = late.reduce(0, +) / Double(late.count)
    let earlySwitch: Double = Double(switchesEarly) / Double(early.count)
    let lateSwitch: Double = Double(switchesLate) / Double(late.count)
    #expect(lateGap < earlyGap * 0.8)
    #expect(lateSwitch > earlySwitch)
}

@Test func flipObstaclesComeOnBothSurfacesAndAlwaysLeaveTimeToFlip() {
    for seed in UInt64(1)...30 {
        var g = Flip(seed: seed)
        g.press()
        var floor = 0, ceiling = 0
        for _ in 0..<240 {
            autopilot(&g, seconds: 0.25)
            for (a, b) in zip(g.obstacles, g.obstacles.dropFirst()) {
                // Room for the player plus a full flip at the current speed between any two obstacles.
                #expect(b.x - (a.x + a.w) >= g.speed * 0.4 + Flip.playerW)
            }
            floor += g.obstacles.filter { !$0.onCeiling }.count
            ceiling += g.obstacles.filter(\.onCeiling).count
        }
        #expect(!g.isOver)
        #expect(floor > 0 && ceiling > 0)
    }
}
