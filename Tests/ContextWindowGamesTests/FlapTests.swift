import Testing
@testable import ContextWindowGames

@Test func flapFrozenUntilFirstPress() {
    var g = Flap(seed: 2)
    let y = g.y
    g.step(dt: 1)
    #expect(g.y == y)
    #expect(!g.isStarted)
}

@Test func flapSetsUpwardVelocity() {
    var g = Flap(seed: 2)
    g.press()
    #expect(g.vy == Flap.flapVelocity)
}

@Test func flapFloorEnds() {
    var g = Flap(seed: 2)
    g.press()
    var steps = 0
    while !g.isOver, steps < 600 {
        g.pipes = []
        g.step(dt: 1.0 / 30)
        steps += 1
    }
    #expect(g.isOver)
    #expect(g.y <= 0)
}

@Test func flapScoresPassingPipe() {
    var g = Flap(seed: 2)
    g.press()
    g.pipes = [Flap.Pipe(x: 40, gapY: g.y + 21, passed: false)]
    for _ in 0..<3 { g.step(dt: 1.0 / 30) }
    #expect(!g.isOver)
    #expect(g.score == 1)
}

@Test func gapLeavesRoomBeyondOneFlap() {
    let flapHeight = Flap.flapVelocity * Flap.flapVelocity / (2 * Flap.gravity)
    // Tuned by feel: 1.7 flaps was too tight, 2.1 too easy.
    #expect(Flap.gap >= 1.85 * flapHeight && Flap.gap <= 2.0 * flapHeight)
}

/// Every pipe a run will meet, across many seeds.
private func allGaps(seeds: ClosedRange<UInt64> = 1...200) -> [[Double]] {
    seeds.map { seed in
        var g = Flap(seed: seed)
        g.press()
        var seen: [Double] = []
        var lastX = -1.0
        for _ in 0..<1200 {
            g.y = 64
            g.vy = 0
            g.step(dt: 1.0 / 30)
            lastX -= Flap.pipeSpeed / 30  // the last pipe we recorded scrolled left too
            for p in g.pipes where p.x > lastX + 1 {
                seen.append(p.gapY)
                lastX = p.x
            }
        }
        return seen
    }
}

@Test func gapsKeepClearOfGroundAndCeiling() {
    for run in allGaps() {
        for gapY in run {
            #expect(gapY - Flap.gap / 2 >= 2 * Flap.birdSize)                     // ≥ 24 px of pipe under the gap
            #expect(gapY + Flap.gap / 2 <= GameWorld.height - 2 * Flap.birdSize)  // and over it
        }
    }
}

@Test func consecutiveGapsMoveGradually() {
    let runs = allGaps()
    #expect(runs.allSatisfy { $0.count > 20 })  // the helper really sees a run's worth of pipes
    for run in runs {
        for (prev, next) in zip(run, run.dropFirst()) {
            #expect(abs(next - prev) <= 20)
        }
    }
}

@Test func ceilingIsASoftLimit() {
    var g = Flap(seed: 2)
    g.press()
    for _ in 0..<90 {
        g.pipes = []
        g.press()  // flap constantly: would fly off the top
        g.step(dt: 1.0 / 30)
    }
    #expect(!g.isOver)
    #expect(g.y + Flap.birdSize <= GameWorld.height)
}
