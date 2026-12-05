import Testing
@testable import ContextWindowGames

private func advance(_ g: inout Runner, seconds: Double) {
    var t = 0.0
    while t < seconds { g.step(dt: 1.0 / 60); t += 1.0 / 60 }
}

@Test func runnerFrozenUntilFirstPress() {
    var g = Runner(seed: 1)
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.score == 0)
    #expect(g.y == 20)
}

@Test func runnerJumpsOnlyFromGround() {
    var g = Runner(seed: 1)
    g.press()
    #expect(g.isStarted)
    #expect(g.vy == 330)
    g.step(dt: 0.05)
    #expect(g.y > 20)
    let before = g.vy
    g.press()
    #expect(g.vy == before)
}

@Test func runnerCollisionEnds() {
    var g = Runner(seed: 1)
    g.press()
    g.release()  // a tap
    advance(&g, seconds: 0.7)
    #expect(g.y == 20)
    g.hazards = [Runner.Hazard(x: 30, w: 12, h: 20)]
    g.step(dt: 0.001)
    #expect(g.isOver)
}

@Test func runnerPressWhenOverRestarts() {
    var g = Runner(seed: 1)
    g.press()
    g.release()  // a tap
    advance(&g, seconds: 0.7)
    g.hazards = [Runner.Hazard(x: 30, w: 12, h: 20)]
    g.step(dt: 0.001)
    g.press()
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.score == 0)
}

@Test func runnerScoresDistanceAndDrawsPlayer() {
    var g = Runner(seed: 1)
    g.press()
    g.release()  // a tap
    advance(&g, seconds: 0.7)
    #expect(g.score > 0)
    #expect(g.shapes().contains { $0.kind == .player })
}

/// Seconds from takeoff until the runner lands again.
private func airtime(holdFor hold: Double) -> Double {
    var g = Runner(seed: 1)
    g.hazards = []
    g.press()
    var t = 0.0
    var released = false
    repeat {
        if !released, t >= hold { g.release(); released = true }
        g.hazards = []
        g.step(dt: 1.0 / 120)
        t += 1.0 / 120
    } while g.y > 20 && t < 5
    return t
}

@Test func holdingJumpStaysAirborneLonger() {
    let tap = airtime(holdFor: 0)
    let held = airtime(holdFor: 1)
    #expect(held > tap * 1.3)
}

@Test func holdBoostIsCapped() {
    #expect(abs(airtime(holdFor: 1) - airtime(holdFor: 3)) < 0.02)
}

/// Highest point reached during one jump.
private func peak(holdFor hold: Double) -> Double {
    var g = Runner(seed: 1)
    g.press()
    var t = 0.0, top = g.y
    repeat {
        if t >= hold { g.release() }
        g.hazards = []
        g.step(dt: 1.0 / 120)
        top = max(top, g.y)
        t += 1.0 / 120
    } while g.y > 20 && t < 5
    return top
}

@Test func holdingDoesNotRaisePeak() {
    #expect(abs(peak(holdFor: 1) - peak(holdFor: 0)) < 1)
}
