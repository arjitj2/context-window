import Testing
@testable import ContextWindowGames

/// Flies the run perfectly: the player is parked in the middle of the tunnel every step.
private func autopilot(_ g: inout Cave, seconds: Double) {
    var t = 0.0
    while t < seconds, !g.isOver {
        if let c = g.columns.first(where: { $0.x + Cave.columnWidth > Cave.playerX }) {
            g.y = c.center - Cave.playerSize / 2
            g.vy = 0
        }
        g.step(dt: 1.0 / 60)
        t += 1.0 / 60
    }
}

@Test func caveFrozenUntilFirstPress() {
    var g = Cave(seed: 3)
    let y = g.y
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.y == y)
    #expect(g.score == 0)
}

@Test func caveHoldRisesReleaseSinks() {
    var g = Cave(seed: 3)
    let start = g.y
    g.press()
    #expect(g.isStarted)
    for _ in 0..<12 { g.step(dt: 1.0 / 60) }
    #expect(g.y > start)
    let top = g.y
    g.release()
    for _ in 0..<30 { g.step(dt: 1.0 / 60) }
    #expect(g.y < top)
    #expect(!g.isOver)
}

@Test func caveWallEndsRun() {
    var g = Cave(seed: 3)
    g.press()
    g.release()
    // Close the tunnel above the player's head.
    g.columns = g.columns.map { Cave.Column(x: $0.x, center: 20, gap: 20) }
    g.step(dt: 1.0 / 60)
    #expect(g.isOver)
}

@Test func caveHoldingForeverHitsTheTop() {
    var g = Cave(seed: 3)
    g.press()
    for _ in 0..<600 where !g.isOver { g.step(dt: 1.0 / 60) }
    #expect(g.isOver)
}

@Test func cavePressAfterGameOverRestarts() {
    var g = Cave(seed: 3)
    g.press()
    for _ in 0..<600 where !g.isOver { g.step(dt: 1.0 / 60) }
    #expect(g.isOver)
    g.press()
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.score == 0)
    #expect(g.holding)
}

@Test func caveScoresDistance() {
    var g = Cave(seed: 3)
    g.press()
    autopilot(&g, seconds: 2)
    #expect(!g.isOver)
    #expect(g.score > 15)
    let before = g.score
    autopilot(&g, seconds: 1)
    #expect(g.score > before)
}

@Test func caveSpeedsUpAndNarrows() {
    var g = Cave(seed: 3)
    g.press()
    autopilot(&g, seconds: 30)
    #expect(!g.isOver)
    #expect(g.speed > Cave.startSpeed)
    #expect(g.speed <= Cave.maxSpeed)
    #expect(g.columns.last!.gap < Cave.startGap - 20)
    autopilot(&g, seconds: 60)
    #expect(g.columns.allSatisfy { $0.gap >= Cave.minGap })
}

@Test func caveTunnelStaysInsideAndBendsGently() {
    for seed in UInt64(1)...30 {
        var g = Cave(seed: seed)
        g.press()
        for _ in 0..<80 {  // 40 s, checking every screenful of tunnel as it scrolls by
            autopilot(&g, seconds: 0.5)
            for c in g.columns {
                #expect(c.center - c.gap / 2 >= Cave.wallMargin - 0.001)
                #expect(c.center + c.gap / 2 <= GameWorld.height - Cave.wallMargin + 0.001)
            }
            for (a, b) in zip(g.columns, g.columns.dropFirst()) {
                #expect(abs(b.center - a.center) <= Cave.maxSlope * Cave.columnWidth + 0.001)
            }
        }
        #expect(!g.isOver)
    }
}

@Test func caveWindsBetweenSeeds() {
    var a = Cave(seed: 1), b = Cave(seed: 2)
    a.press(); b.press()
    autopilot(&a, seconds: 5)
    autopilot(&b, seconds: 5)
    #expect(a.columns.map(\.center) != b.columns.map(\.center))
}
