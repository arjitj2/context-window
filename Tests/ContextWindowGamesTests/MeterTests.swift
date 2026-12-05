import Testing
@testable import ContextWindowGames

@Test func meterFrozenUntilFirstPress() {
    var g = Meter(seed: 5)
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.needle == 0)
}

@Test func meterFirstPressOnlyStarts() {
    var g = Meter(seed: 5)
    g.press()
    #expect(g.isStarted)
    #expect(!g.isOver)
    #expect(g.score == 0)
    g.step(dt: 0.1)
    #expect(g.needle > 0)
}

@Test func meterNeedleBouncesInsideGauge() {
    var g = Meter(seed: 5)
    g.press()
    var turned = false
    for _ in 0..<600 {
        g.step(dt: 1.0 / 60)
        #expect(g.needle >= 0 && g.needle <= 1)
        if g.direction < 0 { turned = true }
    }
    #expect(turned)
}

@Test func meterHitScoresAndTightens() {
    var g = Meter(seed: 5)
    g.press()
    let width = g.zoneWidth, speed = g.speed
    g.needle = g.zoneCenter
    g.press()
    #expect(!g.isOver)
    #expect(g.score == 1)
    #expect(g.zoneWidth < width)
    #expect(g.speed > speed)
}

@Test func meterZoneEdgeCounts() {
    var g = Meter(seed: 5)
    g.press()
    g.needle = g.zoneCenter + g.zoneWidth / 2
    g.press()
    #expect(g.score == 1)
}

@Test func meterMissEndsRun() {
    var g = Meter(seed: 5)
    g.press()
    g.needle = g.zoneCenter > 0.5 ? 0 : 1
    g.press()
    #expect(g.isOver)
    #expect(g.score == 0)
}

@Test func meterPressAfterGameOverRestarts() {
    var g = Meter(seed: 5)
    g.press()
    g.needle = g.zoneCenter
    g.press()
    g.needle = g.zoneCenter > 0.5 ? 0 : 1
    g.press()
    #expect(g.isOver)
    g.press()
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.score == 0)
    #expect(g.zoneWidth == Meter.startZone)
}

@Test func meterDifficultyCaps() {
    var g = Meter(seed: 5)
    g.press()
    for _ in 0..<60 {
        g.needle = g.zoneCenter
        g.press()
        #expect(g.zoneCenter - g.zoneWidth / 2 >= 0 && g.zoneCenter + g.zoneWidth / 2 <= 1)
    }
    #expect(g.score == 60)
    #expect(g.zoneWidth == Meter.minZone)
    #expect(g.speed == Meter.maxSpeed)
}

@Test func meterNextZoneMovesAway() {
    for seed in UInt64(1)...50 {
        var g = Meter(seed: seed)
        g.press()
        for _ in 0..<10 {
            let stopped = g.zoneCenter
            g.needle = stopped
            g.press()
            #expect(abs(g.zoneCenter - stopped) >= Meter.minJump)
        }
    }
}
