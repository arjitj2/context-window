import Testing
@testable import ContextWindowGames

@Test func stackerFirstPressOnlyStarts() {
    var g = Stacker()
    g.press()
    #expect(g.isStarted)
    #expect(g.tower.count == 1)
}

@Test func perfectDropKeepsWidth() {
    var g = Stacker()
    g.press()
    g.slider.x = g.tower.last!.x + 1
    g.press()
    #expect(g.tower.last!.width == 120)
    #expect(g.score == 1)
}

@Test func offsetDropTrims() {
    var g = Stacker()
    g.press()
    g.slider.x = g.tower.last!.x + 30
    g.press()
    #expect(g.tower.last!.width == 90)
    #expect(g.slider.width == 90)
}

@Test func missEnds() {
    var g = Stacker()
    g.press()
    g.slider.x = g.tower.last!.x + 120
    g.press()
    #expect(g.isOver)
}

@Test func sliderBouncesInsideWorld() {
    var g = Stacker()
    g.press()
    for _ in 0..<600 { g.step(dt: 1.0 / 60) }
    #expect(g.slider.x >= 0)
    #expect(g.slider.x + g.slider.width <= GameWorld.width)
}

private func stacker(afterPerfectDrops n: Int) -> Stacker {
    var g = Stacker()
    g.press()
    for _ in 0..<n {
        g.slider.x = g.tower.last!.x
        g.press()
    }
    return g
}

@Test func speedRampsGently() {
    #expect(stacker(afterPerfectDrops: 0).speed == 120)
    #expect(stacker(afterPerfectDrops: 10).speed == 180)
}

@Test func speedIsCapped() {
    #expect(stacker(afterPerfectDrops: 17).speed == 220)
    #expect(stacker(afterPerfectDrops: 40).speed == 220)
}
