import Testing
@testable import ContextWindowGames

@Test func switchingPausesAndKeepsGames() {
    var r = GameRotation(count: 3)
    r.next()
    #expect(r.current == 1 && r.isPaused(0))
    r.previous()
    #expect(r.current == 0)
    #expect(r.resume() == true)          // first Space only unpauses
    #expect(r.resume() == false)         // next Space plays
    r.previous()
    #expect(r.current == 2)              // wraps
}

@Test func nextWrapsAndPausesTheGameLeft() {
    var r = GameRotation(count: 3, current: 2)
    r.next()
    #expect(r.current == 0)
    #expect(r.isPaused(2))
    #expect(!r.isPaused(0))
}

@Test func pauseMarksAGameAndResumeClearsOnlyTheCurrent() {
    var r = GameRotation(count: 3)
    r.pause(0)
    r.pause(1)
    #expect(r.isPaused(0) && r.isPaused(1))
    #expect(r.resume() == true)
    #expect(!r.isPaused(0))
    #expect(r.isPaused(1))
}

@Test func arcadeKeyHints() {
    #expect(Runner(seed: 1).keyHints == [KeyHint("space", "jump · hold to float")])
    #expect(Stacker().keyHints == [KeyHint("space", "drop")])
    #expect(Flap(seed: 1).keyHints == [KeyHint("space", "flap")])
}

@Test func selectJumpsStraightToAGameAndPausesTheOneLeft() {
    var r = GameRotation(count: 12)
    r.select(9)
    #expect(r.current == 9)
    #expect(r.isPaused(0))
    r.select(9)
    #expect(r.current == 9)
    #expect(!r.isPaused(9))
    r.select(42)
    #expect(r.current == 9)
}
