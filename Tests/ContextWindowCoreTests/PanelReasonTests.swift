import Foundation
import Testing
@testable import ContextWindowCore

@Test func gameReasonsFollowWhatHoldsItBack() {
    #expect(PanelReason.game(visible: true, playing: true, holds: [nil]) == .playing)
    #expect(PanelReason.game(visible: true, playing: false, holds: [nil]) == .gameShowing)
    #expect(PanelReason.game(visible: false, playing: false, holds: [.tooSoon]) == .gameAboutToShow)
    #expect(PanelReason.game(visible: false, playing: false, holds: [.userTyping]) == .gameWaitingForTyping)
    #expect(PanelReason.game(visible: false, playing: false, holds: [.dismissed]) == .gameDismissed)
    #expect(PanelReason.game(visible: false, playing: false, holds: [.onOtherThread]) == .gameNotWorkingHere)
    #expect(PanelReason.game(visible: false, playing: false, holds: []) == .nothingGoingOn)
}

@Test func theThreadYouAreOnDecidesTheGameReason() {
    // Another thread being held for being elsewhere doesn't hide why this one is waiting.
    #expect(PanelReason.game(visible: false, playing: false, holds: [.onOtherThread, .userTyping]) == .gameWaitingForTyping)
}

@Test func glanceReasonsFollowItsRules() {
    func reason(visible: Bool = false, setting: GlanceSetting = .always, dismissed: Bool = false,
                threads: Bool = true, ready: Bool = false, typing: Bool = false) -> PanelReason {
        .glance(visible: visible, setting: setting, dismissed: dismissed, hasThreads: threads, hasReady: ready, typing: typing)
    }
    #expect(reason(visible: true) == .glanceShowing)
    #expect(reason(threads: false) == .nothingGoingOn)
    #expect(reason(setting: .off) == .glanceOff)
    #expect(reason(dismissed: true) == .glanceDismissed)
    #expect(reason(setting: .whenReady) == .glanceWaitingForReady)
    #expect(reason(setting: .whenReady, ready: true, typing: true) == .glanceWaitingForTyping)
    #expect(reason() == .glanceAboutToShow)
    #expect(PanelReason.glanceDismissed.text == "Glance: hidden until you switch apps or a thread finishes")
}
