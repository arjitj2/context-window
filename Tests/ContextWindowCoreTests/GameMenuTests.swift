import Testing
@testable import ContextWindowCore

@Test func tabTapSwitchesOnRelease() {
    var hold = TabHold()
    hold.press(at: 10, backward: false)
    do { let opened = hold.shouldOpen(at: 10.2); #expect(!opened) }
    do { let released = hold.release(at: 10.2); #expect(released == .switchGame(1)) }
    do { let released = hold.release(at: 10.3); #expect(released == TabHold.Release.none) }
}

@Test func shiftTabTapGoesBack() {
    var hold = TabHold()
    hold.press(at: 0, backward: true)
    do { let released = hold.release(at: 0.1); #expect(released == .switchGame(-1)) }
}

@Test func tabHoldOpensTheMenuOnce() {
    var hold = TabHold()
    hold.press(at: 5, backward: false)
    do { let opened = hold.shouldOpen(at: 5 + TabHold.delay - 0.01); #expect(!opened) }
    do { let opened = hold.shouldOpen(at: 5.4); #expect(opened) }
    do { let opened = hold.shouldOpen(at: 6); #expect(!opened) }
    // Letting go plays the highlighted game, as ⌘Tab does; then nothing is down.
    do { let released = hold.release(at: 6); #expect(released == .chooseFromMenu) }
    do { let released = hold.release(at: 7); #expect(released == TabHold.Release.none) }
}

@Test func tabHeldPastTheDelayWithoutAFrameOpensOnRelease() {
    var hold = TabHold()
    hold.press(at: 0, backward: false)
    do { let released = hold.release(at: 1); #expect(released == .openMenu) }
}

@Test func tabKeyRepeatKeepsTheFirstPress() {
    var hold = TabHold()
    hold.press(at: 0, backward: false)
    hold.press(at: 0.3, backward: true)
    do { let opened = hold.shouldOpen(at: TabHold.delay); #expect(opened) }
}

@Test func tabHoldCancelAfterTheListOpenedForgetsTheHold() {
    var hold = TabHold()
    hold.press(at: 0, backward: false)
    do { let opened = hold.shouldOpen(at: 1); #expect(opened) }
    hold.cancel()
    do { let released = hold.release(at: 2); #expect(released == TabHold.Release.none) }
}

@Test func tabHoldCancel() {
    var hold = TabHold()
    hold.press(at: 0, backward: false)
    hold.cancel()
    #expect(!hold.isDown)
    do { let opened = hold.shouldOpen(at: 1); #expect(!opened) }
    do { let released = hold.release(at: 1); #expect(released == TabHold.Release.none) }
}

@Test func menuStartsOnTheCurrentGame() {
    let menu = GameMenu(columns: [6, 6, 4], current: 7)
    #expect(menu.highlighted == 7)
    #expect(menu.count == 16)
    #expect(menu.rows == 6)
}

@Test func menuPositionsRunDownEachColumnInOrder() {
    let menu = GameMenu(columns: [6, 6, 4], current: 0)
    #expect(menu.position(of: 0) == (0, 0))
    #expect(menu.position(of: 5) == (0, 5))
    #expect(menu.position(of: 6) == (1, 0))
    #expect(menu.position(of: 15) == (2, 3))
}

@Test func menuTabWrapsThroughTheWholeList() {
    var menu = GameMenu(columns: [6, 6, 4], current: 5)
    menu.move(.next)
    #expect(menu.highlighted == 6)   // on to the next category
    menu.move(.previous)
    #expect(menu.highlighted == 5)
    menu.highlight(15)
    menu.move(.next)
    #expect(menu.highlighted == 0)
    menu.move(.previous)
    #expect(menu.highlighted == 15)
}

@Test func menuUpDownWrapWithinTheCategory() {
    var menu = GameMenu(columns: [6, 6, 4], current: 11)
    menu.move(.down)
    #expect(menu.highlighted == 6)
    menu.move(.up)
    #expect(menu.highlighted == 11)
    menu.highlight(12)
    menu.move(.up)
    #expect(menu.highlighted == 15)
    menu.move(.down)
    #expect(menu.highlighted == 12)
}

@Test func menuLeftRightGoToTheCategoryBesideOnTheSameRow() {
    var menu = GameMenu(columns: [6, 6, 4], current: 1)
    menu.move(.right)
    #expect(menu.highlighted == 7)
    menu.move(.right)
    #expect(menu.highlighted == 13)
    menu.move(.right)
    #expect(menu.highlighted == 1)
    menu.move(.left)
    #expect(menu.highlighted == 13)
}

@Test func menuLeftRightIntoAShorterCategoryLandsOnItsLastGame() {
    var menu = GameMenu(columns: [6, 6, 4], current: 11)
    menu.move(.right)
    #expect(menu.highlighted == 15)
    menu.move(.left)
    #expect(menu.highlighted == 9)
}

@Test func menuHighlightIgnoresOutOfRange() {
    var menu = GameMenu(columns: [3, 2], current: 0)
    menu.highlight(3)
    #expect(menu.highlighted == 3)
    menu.highlight(9)
    #expect(menu.highlighted == 3)
}

@Test func menuKeys() {
    #expect(GameMenu.action(keyCode: 123, shift: false) == .move(.left))
    #expect(GameMenu.action(keyCode: 124, shift: false) == .move(.right))
    #expect(GameMenu.action(keyCode: 125, shift: false) == .move(.down))
    #expect(GameMenu.action(keyCode: 126, shift: false) == .move(.up))
    #expect(GameMenu.action(keyCode: 48, shift: false) == .move(.next))
    #expect(GameMenu.action(keyCode: 48, shift: true) == .move(.previous))
    #expect(GameMenu.action(keyCode: 36, shift: false) == .choose)
    #expect(GameMenu.action(keyCode: 49, shift: false) == .choose)
    #expect(GameMenu.action(keyCode: 53, shift: false) == .close)
    #expect(GameMenu.action(keyCode: 0, shift: false) == nil)
}

@Test func menuIgnoresTabStillHeldFromOpeningIt() {
    #expect(GameMenu.action(keyCode: 48, shift: false, isRepeat: true) == nil)
    #expect(GameMenu.action(keyCode: 48, shift: true, isRepeat: true) == nil)
    // A fresh Tab press, and held arrows, still move.
    #expect(GameMenu.action(keyCode: 48, shift: false, isRepeat: false) == .move(.next))
    #expect(GameMenu.action(keyCode: 125, shift: false, isRepeat: true) == .move(.down))
}
