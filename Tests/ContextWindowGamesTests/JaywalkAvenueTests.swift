import Testing
@testable import ContextWindowGames

private typealias J = JaywalkAvenue

private func advance(_ g: inout J, seconds: Double) {
    var t = 0.0
    while t < seconds - 1e-9 { g.step(dt: 1.0 / 60); t += 1.0 / 60 }
}

/// A started game on open grass all the way along (the columns the tests need replaced as they go).
private func openStreet(seed: UInt64 = 1) -> J {
    var g = J(seed: seed)
    g.press()
    g.columns = g.columns.map { _ in J.Column(terrain: .grass) }
    return g
}

/// A road or river column whose single mover doesn't move and covers `y ..< y + length`.
private func still(_ terrain: J.Terrain, y: Double, length: Double, speed: Double = 0) -> J.Column {
    var c = J.Column(terrain: terrain)
    c.speed = speed
    c.period = 600
    c.movers = [J.Mover(offset: y + 460, length: length)]
    return c
}

private let row3 = Double(J.startRow) * J.cell

// MARK: Starting and hopping

@Test func jaywalkAvenueFrozenUntilTheFirstKey() {
    var g = J(seed: 1)
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.score == 0)
    #expect(g.scroll == 0)
}

@Test func jaywalkAvenueFirstPressOnlyStarts() {
    var g = J(seed: 1)
    g.press()
    #expect(g.isStarted)
    #expect(g.hop == nil)
    #expect(g.column == J.startColumn)
    g.press()
    #expect(g.hop != nil)
}

@Test func jaywalkAvenueAnArrowAlsoStartsTheRunWithoutHopping() {
    var g = J(seed: 1)
    g.arrow(.up)
    #expect(g.isStarted)
    #expect(g.hop == nil)
    #expect(g.py == row3)
}

@Test func jaywalkAvenueHopTakesAboutATenthOfASecondAndMovesBetweenCells() {
    var g = openStreet()
    g.press()
    advance(&g, seconds: 0.05)
    #expect(g.px > 60 && g.px < 80)
    advance(&g, seconds: 0.07)
    #expect(g.hop == nil)
    #expect(g.px == 80)
    #expect(g.score == 1)
}

@Test func jaywalkAvenueOneHopPerPressWithNoRepeat() {
    var g = openStreet()
    g.arrow(.right)
    advance(&g, seconds: 1)
    #expect(g.column == J.startColumn + 1)
}

@Test func jaywalkAvenueAPressMidHopIsTakenWhenItLandsButOnlyOne() {
    var g = openStreet()
    g.press()
    g.press()
    g.press()
    advance(&g, seconds: 1)
    #expect(g.column == J.startColumn + 2)
}

@Test func jaywalkAvenueArrowsHopEveryWay() {
    var g = openStreet()
    g.arrow(.up)
    advance(&g, seconds: 0.2)
    #expect(g.py == row3 + J.cell)
    g.arrow(.down)
    advance(&g, seconds: 0.2)
    g.arrow(.down)
    advance(&g, seconds: 0.2)
    #expect(g.py == row3 - J.cell)
    g.arrow(.left)
    advance(&g, seconds: 0.2)
    #expect(g.column == J.startColumn - 1)
    #expect(g.score == 0)   // the score is the farthest column, not the current one
}

@Test func jaywalkAvenueCannotHopOffTheTopOrBottom() {
    var g = openStreet()
    for _ in 0..<5 {
        g.arrow(.up)
        advance(&g, seconds: 0.2)
    }
    #expect(g.py == Double(J.rows - 1) * J.cell)
    #expect(g.hop == nil)
}

@Test func jaywalkAvenueTreesBlockAHop() {
    var g = openStreet()
    g.columns[J.startColumn + 1].blocked[J.startRow] = true
    g.columns[J.startColumn].blocked[J.startRow + 1] = true
    g.press()
    #expect(g.hop == nil)
    g.arrow(.up)
    #expect(g.hop == nil)
    g.arrow(.down)
    #expect(g.hop != nil)
}

// MARK: Cars, water, logs, trains

@Test func jaywalkAvenueACarEndsTheRun() {
    var g = openStreet()
    g.columns[J.startColumn + 1] = still(.road, y: row3 - 10, length: 36)
    g.press()
    advance(&g, seconds: 0.2)
    #expect(g.isOver)
}

@Test func jaywalkAvenueAGapBetweenCarsIsSafe() {
    var g = openStreet()
    g.columns[J.startColumn + 1] = still(.road, y: row3 + 30, length: 36)
    g.press()
    advance(&g, seconds: 0.5)
    #expect(!g.isOver)
}

@Test func jaywalkAvenueACarDrivingIntoYouEndsTheRun() {
    var g = openStreet()
    g.columns[J.startColumn + 1] = still(.road, y: row3 - 60, length: 36, speed: 80)
    g.press()
    advance(&g, seconds: 0.3)
    #expect(!g.isOver)
    advance(&g, seconds: 0.5)
    #expect(g.isOver)
}

@Test func jaywalkAvenueWaterEndsTheRunWhenYouLand() {
    var g = openStreet()
    var river = J.Column(terrain: .river)
    river.period = 600
    g.columns[J.startColumn + 1] = river
    g.press()
    advance(&g, seconds: 0.05)
    #expect(!g.isOver)   // in the air over the water
    advance(&g, seconds: 0.1)
    #expect(g.isOver)
}

@Test func jaywalkAvenueALogCarriesYou() {
    var g = openStreet()
    g.columns[J.startColumn + 1] = still(.river, y: row3 - 50, length: 300, speed: 30)
    g.press()
    advance(&g, seconds: 0.2)
    #expect(!g.isOver)
    let before = g.py
    advance(&g, seconds: 0.5)
    #expect(abs(g.py - before - 15) < 0.6)
    #expect(!g.isOver)
}

@Test func jaywalkAvenueBeingCarriedOffTheEdgeEndsTheRun() {
    var g = openStreet()
    g.columns[J.startColumn + 1] = still(.river, y: row3 - 50, length: 400, speed: 60)
    g.press()
    advance(&g, seconds: 0.8)
    #expect(!g.isOver)
    advance(&g, seconds: 1.2)
    #expect(g.isOver)
    #expect(g.py + J.cell / 2 > GameWorld.height)
}

@Test func jaywalkAvenueHoppingAlongALogIntoTheWaterEndsTheRun() {
    var g = openStreet()
    g.columns[J.startColumn + 1] = still(.river, y: row3 - 2, length: 16)
    g.press()
    advance(&g, seconds: 0.2)
    #expect(!g.isOver)
    g.arrow(.up)
    advance(&g, seconds: 0.2)
    #expect(g.isOver)
}

@Test(arguments: 1...20)
func jaywalkAvenueTheWarningComesBeforeEveryTrain(seed: UInt64) {
    var g = J(seed: seed)
    g.makeColumns(200)
    for col in g.columns where col.terrain == .rails {
        var t = 0.0, warnedFor = 0.0, trains = 0
        var wasPassing = false
        while t < 30 {
            let passing = col.trainY(at: t) != nil
            // (A train in the first second of the run can come part way through its warning, far ahead.)
            if passing, !wasPassing, t >= J.warning {
                #expect(warnedFor >= J.warning - 0.02)
                trains += 1
            }
            warnedFor = col.isWarning(at: t) ? warnedFor + 0.01 : 0
            #expect(!(passing && col.isWarning(at: t)))
            wasPassing = passing
            t += 0.01
        }
        #expect(trains >= 3)
    }
}

@Test func jaywalkAvenueATrainEndsTheRunAfterItsWarning() {
    var g = openStreet()
    var rails = J.Column(terrain: .rails)
    rails.speed = 1
    rails.trainEvery = 5
    rails.trainPhase = 4.5   // the warning starts 0.5 s in; the train comes at 1.5 s
    g.columns[J.startColumn + 1] = rails
    g.press()
    advance(&g, seconds: 0.4)
    #expect(!rails.isWarning(at: g.time))
    advance(&g, seconds: 0.2)
    #expect(rails.isWarning(at: g.time))
    advance(&g, seconds: 0.8)
    #expect(!g.isOver)
    advance(&g, seconds: 0.6)
    #expect(g.isOver)
}

// MARK: The scrolling edge

@Test func jaywalkAvenueTheEdgeCatchesAPlayerWhoStands() {
    var g = openStreet()
    advance(&g, seconds: 5)
    #expect(!g.isOver)
    #expect(g.scroll > 0)
    advance(&g, seconds: 20)
    #expect(g.isOver)
    #expect(g.px + J.cell / 2 < g.scroll + 1)
}

@Test func jaywalkAvenueTheViewCatchesUpWithAPlayerFarAhead() {
    var g = openStreet()
    g.makeColumns(40)
    g.columns = g.columns.map { _ in J.Column(terrain: .grass) }
    for _ in 0..<12 {
        g.press()
        advance(&g, seconds: 0.12)
    }
    #expect(g.px + J.cell / 2 - g.scroll < GameWorld.width - J.cell)
    #expect(g.scroll > J.startScroll * g.time + 20)
}

@Test func jaywalkAvenueSpaceRestartsAfterTheRunEnds() {
    var g = openStreet()
    advance(&g, seconds: 30)
    #expect(g.isOver)
    g.arrow(.right)
    #expect(g.isOver)   // arrows don't restart
    g.press()   // a new street, already running, back at the start
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.time == 0)
    #expect(g.score == 0)
}

// MARK: Always passable

@Test(arguments: 1...50)
func jaywalkAvenueEveryColumnIsPassable(seed: UInt64) {
    var g = J(seed: seed)
    g.makeColumns(400)
    var reachable = Array(repeating: true, count: J.rows)
    var riverRun = 0
    // From the start on (the few trees behind it don't matter).
    for (i, col) in g.columns.enumerated() where i >= J.startColumn {
        switch col.terrain {
        case .grass:
            let entries = (0..<J.rows).filter { reachable[$0] && !col.blocked[$0] }
            #expect(!entries.isEmpty, "column \(i)")
            // No dead ends: every stretch of rows reachable in the column before has an open cell ahead of it.
            var r = 0
            while r < J.rows {
                guard reachable[r] else { r += 1; continue }
                var end = r
                while end + 1 < J.rows, reachable[end + 1] { end += 1 }
                #expect((r...end).contains { !col.blocked[$0] }, "column \(i)")
                r = end + 1
            }
            var next = Array(repeating: false, count: J.rows)
            for r in entries {
                var a = r
                while a >= 0, !col.blocked[a] { next[a] = true; a -= 1 }
                a = r
                while a < J.rows, !col.blocked[a] { next[a] = true; a += 1 }
            }
            reachable = next
        case .road, .river:
            #expect(col.speed != 0)
            #expect(!col.movers.isEmpty)
            let longest = col.movers.map(\.length).max() ?? 0
            #expect(col.period >= GameWorld.height + longest)
            let sorted = col.movers.map { (J.wrap($0.offset, col.period), $0.length) }.sorted { $0.0 < $1.0 }
            for (k, m) in sorted.enumerated() {
                let next = k + 1 < sorted.count ? sorted[k + 1].0 : sorted[0].0 + col.period
                let gap = next - (m.0 + m.1)
                // Roads leave room to stand between cars; rivers never go long without a log.
                if col.terrain == .road { #expect(gap >= 45 - 1e-6, "column \(i)") }
                if col.terrain == .river { #expect(gap <= 65 + 1e-6 && gap >= 15 - 1e-6, "column \(i)") }
            }
            reachable = Array(repeating: true, count: J.rows)
        case .rails:
            #expect(col.trainEvery >= 3)
            reachable = Array(repeating: true, count: J.rows)
        }
        if col.terrain == .river, g.columns[i - 1].terrain == .grass { #expect(!g.columns[i - 1].blocked.contains(true)) }
        if i > 0, g.columns[i - 1].terrain == .rails { #expect(col.terrain == .grass, "column \(i)") }
        riverRun = col.terrain == .river ? riverRun + 1 : 0
        #expect(riverRun <= 2)
    }
}

@Test func jaywalkAvenueTheStreetGetsHarderFurtherOn() {
    var near = 0, far = 0, nearSpeed = 0.0, farSpeed = 0.0, nearRoads = 0, farRoads = 0
    for seed in 1...30 as ClosedRange<UInt64> {
        var g = J(seed: seed)
        g.makeColumns(260)
        for (i, c) in g.columns.enumerated() where i >= J.openingColumns {
            let dangerous = c.terrain == .road || c.terrain == .river
            if i < 50 { near += dangerous ? 1 : 0 } else if i >= 200 { far += dangerous ? 1 : 0 }
            if c.terrain == .road {
                if i < 50 { nearSpeed += abs(c.speed); nearRoads += 1 }
                if i >= 200 { farSpeed += abs(c.speed); farRoads += 1 }
            }
        }
    }
    #expect(far * 44 > near * 60)   // 44 columns near the start, 60 far on
    #expect(farSpeed / Double(farRoads) > nearSpeed / Double(nearRoads) + 20)
}

// MARK: Determinism and drawing

@Test func jaywalkAvenueIsDeterministic() {
    func run() -> (Int, [GameShape]) {
        var g = J(seed: 7)
        g.press()
        for i in 0..<300 {
            if i % 20 == 0 { g.press() }
            if i % 50 == 10 { g.arrow(.up) }
            g.step(dt: 1.0 / 60)
        }
        return (g.score, g.shapes())
    }
    let a = run(), b = run()
    #expect(a.0 == b.0)
    #expect(a.1 == b.1)
}

@Test func jaywalkAvenueSeedsMakeDifferentStreets() {
    #expect(J(seed: 1).columns != J(seed: 2).columns)
}

@Test(arguments: 1...10)
func jaywalkAvenueShapesStayInTheGame(seed: UInt64) {
    var g = J(seed: seed)
    var game: any MiniGame = g
    for _ in 0..<(60 * 8) {
        Autopilot.drive(&game)
        game.step(dt: 1.0 / 60)
    }
    g = game as! J
    let shapes = g.shapes()
    #expect(shapes.contains { $0.kind == .player })
    #expect(shapes.contains { $0.kind == .ground })
    for s in shapes {
        #expect(s.w > 0 && s.h > 0)
        #expect(s.x > -J.cell && s.x < GameWorld.width + J.cell)
    }
    for s in shapes where s.kind == .player {
        #expect(s.x >= -2 && s.x + s.w <= GameWorld.width)
        #expect(s.y >= -4 && s.y + s.h <= GameWorld.height + 4)
    }
    // Something to dodge and something to ride are in view by now.
    #expect(shapes.contains { $0.kind == .hazard })
    #expect(shapes.contains { $0.kind == .accent })
}

@Test func jaywalkAvenueKeysLine() {
    let g = J(seed: 1)
    #expect(g.usesArrows)
    #expect(g.keyHints == [KeyHint("→ space", "hop"), KeyHint("↑↓←", "move")])
}
