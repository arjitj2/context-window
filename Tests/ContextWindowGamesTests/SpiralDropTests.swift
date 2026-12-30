import Testing
@testable import ContextWindowGames

private let dt = 1.0 / 60

private func advance(_ g: inout SpiralDrop, seconds: Double) {
    for _ in 0..<Int((seconds / dt).rounded()) { g.step(dt: dt) }
}

private func started(seed: UInt64 = 1) -> SpiralDrop {
    var g = SpiralDrop(seed: seed)
    g.press()
    return g
}

private func level(gapAt gap: Range<Int>, hazardAt hazard: Range<Int> = 0..<0) -> SpiralDrop.Level {
    var cells = Array(repeating: SpiralDrop.Cell.plain, count: SpiralDrop.slots)
    for s in gap { cells[SpiralDrop.index(s)] = .gap }
    for s in hazard { cells[SpiralDrop.index(s)] = .hazard }
    return SpiralDrop.Level(cells: cells)
}

/// Steps until the ball has met the level it's over (bounced, fallen through, broken it or ended the run).
private func untilItMeetsALevel(_ g: inout SpiralDrop) {
    let before = (g.score, g.isOver)
    for _ in 0..<120 {
        let wasRising = g.vy > 0
        g.step(dt: dt)
        if g.isOver || g.score != before.0 || (!wasRising && g.vy > 0) { return }
    }
}

@Test func spiralDropIsFrozenUntilTheFirstPress() {
    var g = SpiralDrop(seed: 1)
    g.arrow(.right)
    advance(&g, seconds: 1)
    #expect(!g.isStarted)
    #expect(g.rotation == 0)
    #expect(g.y == 0)
    g.press()
    #expect(g.isStarted)
    #expect(g.vy == SpiralDrop.bounceVelocity)
}

@Test func spiralDropTurnsWhileAnArrowIsHeldAndStopsWhenLetGo() {
    var g = started()
    g.arrow(.right)
    advance(&g, seconds: 0.5)
    // → sweeps the front right: the angle under the ball goes down by the hold's turn.
    let turned = SpiralDrop.signed(-g.rotation)
    #expect(abs(turned - SpiralDrop.turnDistance(in: 0.5)) < 0.01)
    g.arrowReleased(.right)
    let stopped = g.rotation
    advance(&g, seconds: 0.5)
    #expect(g.rotation == stopped)
}

@Test func spiralDropLeftTurnsTheOtherWay() {
    var g = started()
    g.arrow(.left)
    advance(&g, seconds: 0.3)
    #expect(abs(g.rotation - SpiralDrop.turnDistance(in: 0.3)) < 0.01)
    // Both held: no turn.
    g.arrow(.right)
    let held = g.rotation
    advance(&g, seconds: 0.3)
    #expect(g.rotation == held)
    // ↑ and ↓ do nothing.
    g.arrowReleased(.left)
    g.arrowReleased(.right)
    g.arrow(.up)
    g.arrow(.down)
    advance(&g, seconds: 0.3)
    #expect(g.rotation == held)
}

@Test func spiralDropATapTurnsALittleAndAlwaysTheSameAmount() {
    // A short tap turns about 10°, and a held arrow reaches full speed within a fifth of a second.
    let tap = SpiralDrop.turnDistance(in: 0.08) * 180 / .pi
    #expect(tap > 7 && tap < 13)
    #expect(SpiralDrop.turnSpeed(after: SpiralDrop.turnRamp) == SpiralDrop.turnSpeed)
    var turns: [Double] = []
    for seed in UInt64(1)...3 {
        var g = started(seed: seed)
        advance(&g, seconds: 0.2)
        g.arrow(.right)
        advance(&g, seconds: 0.08)
        g.arrowReleased(.right)
        turns.append(SpiralDrop.signed(-g.rotation))
    }
    #expect(turns.allSatisfy { abs($0 - turns[0]) < 1e-9 })
}

@Test func spiralDropBouncesTheSameHeightOnPlainLevels() {
    var g = started()
    var peaks: [Double] = []
    var top = g.y
    for _ in 0..<Int(2 / dt) {
        let rising = g.vy > 0
        g.step(dt: dt)
        top = max(top, g.y)
        if rising, g.vy <= 0 { peaks.append(top); top = g.y }
    }
    #expect(peaks.count >= 3)
    #expect(peaks.allSatisfy { abs($0 - SpiralDrop.bounceHeight) < 4 })
    #expect(g.score == 0)   // level 0's gap is away from the ball, which never turned
}

@Test func spiralDropFallsThroughAGapAndScores() {
    var g = started()
    g.levels[0] = level(gapAt: 0..<10)
    g.rotation = SpiralDrop.angle(ofSlot: 5)
    untilItMeetsALevel(&g)
    #expect(g.score == 1)
    #expect(g.streak == 1)
    #expect(g.next == 1)
    #expect(!g.isOver)
}

@Test func spiralDropLandingOnOrangeEndsTheRun() {
    var g = started()
    g.levels[0] = level(gapAt: 40..<50, hazardAt: 0..<10)
    g.rotation = SpiralDrop.angle(ofSlot: 5)
    untilItMeetsALevel(&g)
    #expect(g.isOver)
    #expect(g.score == 0)
    let rotation = g.rotation
    g.arrow(.right)
    advance(&g, seconds: 0.5)
    #expect(g.rotation == rotation)   // nothing moves after the end
    g.press()
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.score == 0)
}

@Test func spiralDropTurningOverOrangeInTheAirIsFine() {
    var g = started()
    // Orange right under the ball, but it turns off it before coming down.
    g.levels[0] = level(gapAt: 40..<50, hazardAt: 0..<4)
    g.rotation = SpiralDrop.angle(ofSlot: 2)
    g.arrow(.left)
    advance(&g, seconds: 0.2)
    g.arrowReleased(.left)
    #expect(SpiralDrop.slot(at: g.rotation) >= 4)
    untilItMeetsALevel(&g)
    #expect(!g.isOver)
}

@Test func spiralDropSmashesTheLevelAfterThreeFallsInARow() {
    var g = started()
    for i in 0..<3 { g.levels[i] = level(gapAt: 0..<10) }
    // The fourth level is all orange where the ball comes down; a charged ball breaks it anyway.
    g.levels[3] = level(gapAt: 40..<50, hazardAt: 0..<20)
    g.rotation = SpiralDrop.angle(ofSlot: 5)
    for _ in 0..<3 { untilItMeetsALevel(&g) }
    #expect(g.score == 3)
    #expect(g.isCharged)
    untilItMeetsALevel(&g)
    #expect(!g.isOver)
    #expect(g.score == 4)
    #expect(g.levels[3].broken)
    #expect(!g.isCharged)
    #expect(g.vy == SpiralDrop.bounceVelocity)
    #expect(g.shapes().contains { $0.kind == .pickup })   // the broken level's pieces
    // Then it falls past the broken level to the next one and bounces there as usual.
    g.levels[4] = level(gapAt: 40..<50)
    untilItMeetsALevel(&g)
    #expect(!g.isOver)
    #expect(g.score == 4)
    #expect(g.next == 4)
}

@Test func spiralDropTwoFallsDoNotSmash() {
    var g = started()
    for i in 0..<2 { g.levels[i] = level(gapAt: 0..<10) }
    g.levels[2] = level(gapAt: 40..<50, hazardAt: 0..<20)
    g.rotation = SpiralDrop.angle(ofSlot: 5)
    for _ in 0..<3 { untilItMeetsALevel(&g) }
    #expect(g.isOver)
    #expect(g.score == 2)
}

@Test(arguments: [UInt64(1), 7, 42])
func spiralDropLevelsAreFairAndGetHarder(seed: UInt64) {
    var g = started(seed: seed)
    // Pull levels down by falling through every one of them.
    while g.levels.count < 200 {
        let gap = g.levels[g.next].cells.firstIndex(of: .gap) ?? 0
        g.rotation = SpiralDrop.angle(ofSlot: gap)
        untilItMeetsALevel(&g)
    }
    for (i, level) in g.levels.enumerated() {
        let cells = level.cells
        #expect(cells.contains(.gap), "level \(i) has no gap")
        #expect(cells.contains(.plain))
        if i < SpiralDrop.safeLevels { #expect(!cells.contains(.hazard), "level \(i) is in the first, safe ones") }
        guard i > 0 else { continue }
        // Orange keeps clear of the cells under a gap in the level above.
        let above = g.levels[i - 1].cells
        for s in cells.indices where cells[s] == .hazard {
            let near = (s - SpiralDrop.clearUnderGap)...(s + SpiralDrop.clearUnderGap)
            #expect(!near.contains { above[SpiralDrop.index($0)] == .gap }, "level \(i), cell \(s)")
        }
    }
    func widest(_ cells: [SpiralDrop.Cell]) -> Int {
        SpiralDrop.runs(cells).filter { $0.cell == .gap }.map(\.count).max() ?? 0
    }
    func orange(_ range: Range<Int>) -> Int { g.levels[range].map { $0.cells.filter { $0 == .hazard }.count }.reduce(0, +) }
    #expect(g.levels[1..<10].allSatisfy { widest($0.cells) >= SpiralDrop.startGap.lowerBound - 1 })
    #expect(g.levels[100..<200].allSatisfy { widest($0.cells) <= SpiralDrop.endGap.upperBound })
    #expect(orange(150..<200) > orange(6..<56))
}

@Test func spiralDropIsDeterministic() {
    func run() -> (Int, Double, [GameShape]) {
        var g: any MiniGame = SpiralDrop(seed: 5)
        for _ in 0..<Int(20 / dt) {
            Autopilot.drive(&g)
            g.step(dt: dt)
        }
        return (g.score, (g as! SpiralDrop).rotation, g.shapes())
    }
    let a = run(), b = run()
    #expect(a.0 == b.0)
    #expect(a.1 == b.1)
    #expect(a.2 == b.2)
}

@Test func spiralDropShapesStayInTheGameArea() {
    var g: any MiniGame = SpiralDrop(seed: 3)
    var sawHazard = false
    for frame in 0..<Int(30 / dt) {
        Autopilot.drive(&g)
        g.step(dt: dt)
        guard frame % 20 == 0 else { continue }
        let shapes = g.shapes()
        #expect(shapes.filter { $0.kind == .player }.count == 1)
        #expect(shapes.contains { $0.kind == .block })
        sawHazard = sawHazard || shapes.contains { $0.kind == .hazard }
        for s in shapes {
            #expect(s.x >= 0 && s.x + s.w <= GameWorld.width)
            #expect(s.y >= 0 && s.y + s.h <= GameWorld.height)
            #expect(s.w > 0 && s.h > 0)
        }
    }
    #expect(sawHazard)
}

@Test func spiralDropTurningSweepsTheFrontPiecesAcross() {
    var g = started()
    let before = g.shapes().filter { $0.kind == .block }.map(\.x)
    g.arrow(.right)
    advance(&g, seconds: 0.1)
    let after = g.shapes().filter { $0.kind == .block }.map(\.x)
    #expect(before != after)
}

@Test func spiralDropKeepsHeldArrowsAcrossARestart() {
    var g = started()
    g.levels[0] = level(gapAt: 40..<50, hazardAt: 0..<72)
    untilItMeetsALevel(&g)
    #expect(g.isOver)
    g.arrow(.left)
    g.press()
    #expect(g.turning == -1)
}

/// The playability check: a simulated novice (reacting 0.3 s late, with sloppy key timing) passes a fair number of
/// levels, and its runs rarely end in the first few seconds. Doing nothing, or holding one arrow, does far worse.
@Test func spiralDropSuitsANovice() {
    let seeds = UInt64(1)...40
    let novice = seeds.map { seed in
        var player = SimulatedPlayer(.novice, seed: seed)
        return playSpiralDrop(seed: seed) { g, dt in player.act(&g, dt: dt) }
    }
    let decent = seeds.map { seed in
        var player = SimulatedPlayer(.decent, seed: seed)
        return playSpiralDrop(seed: seed) { g, dt in player.act(&g, dt: dt) }
    }
    let mashing = seeds.map { seed in
        playSpiralDrop(seed: seed) { g, _ in if !g.isStarted { g.press(); g.arrow(.right) } }
    }
    let still = playSpiralDrop(seed: 1, limit: 30) { g, _ in if !g.isStarted { g.press() } }
    func median(_ runs: [PlayedRun]) -> Int { runs.map(\.levels).sorted()[runs.count / 2] }

    #expect((12...32).contains(median(novice)))
    #expect(novice.filter { $0.seconds < 8 }.count <= 4)
    #expect(median(decent) >= 40)
    #expect(median(mashing) * 2 <= median(novice))
    #expect(still.levels == 0)
}
