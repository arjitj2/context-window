import Testing
@testable import ContextWindowGames

/// Runs `runner` for `seconds` at 60 fps, letting the autopilot (or nobody) press Space.
private func play(_ runner: inout Runner, seconds: Double, autopilot: Bool) {
    let dt = 1.0 / 60
    for _ in 0..<Int(seconds / dt) {
        if autopilot { RunnerAutopilot.drive(&runner) }
        runner.step(dt: dt)
    }
}

@Test func autopilotStartsTheGame() {
    var g = Runner(seed: 1)
    RunnerAutopilot.drive(&g)
    #expect(g.isStarted)
}

@Test(arguments: 1...20)
func autopilotSurvivesTheDemo(seed: UInt64) {
    // The demo plays about 10 s; give it a margin.
    var g = Runner(seed: seed)
    play(&g, seconds: 15, autopilot: true)
    #expect(!g.isOver)
    #expect(g.score > 200)
}

@Test func withoutTheAutopilotTheRunEnds() {
    var g = Runner(seed: 1)
    g.press()
    g.release()
    play(&g, seconds: 30, autopilot: false)
    #expect(g.isOver)
}

@Test func noJumpWhileInTheAir() {
    var g = Runner(seed: 1)
    g.press()
    g.step(dt: 0.05)
    #expect(!RunnerAutopilot.shouldJump(g))
}

@Test func noJumpWhileTheNextHazardIsFarAway() {
    let g = Runner(seed: 1)   // first hazard spawns 40 px past the right edge
    #expect(!RunnerAutopilot.shouldJump(g))
}
