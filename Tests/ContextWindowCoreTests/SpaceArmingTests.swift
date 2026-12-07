import Foundation
import Testing
@testable import ContextWindowCore

@Test func armsWhenShowingIdleAndNotPlaying() {
    #expect(SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: false, secondsSinceLastKey: 2))
}

@Test func disarmsWhileTyping() {
    #expect(!SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: false, secondsSinceLastKey: 0.4))
    #expect(!SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: false, secondsSinceLastKey: 1.49))
    #expect(SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: false, secondsSinceLastKey: 1.5))
}

@Test func disarmsWhenHiddenPlayingOrDisabled() {
    #expect(!SpaceArming.shouldArm(enabled: true, panelVisible: false, playing: false, secondsSinceLastKey: 9))
    #expect(!SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: true, secondsSinceLastKey: 9))
    #expect(!SpaceArming.shouldArm(enabled: false, panelVisible: true, playing: false, secondsSinceLastKey: 9))
}

@Test func configSpaceToPlayDefaultsOnAndCanBeTurnedOff() {
    #expect(Config().spaceToPlay)
    let url = makeTempDir().appendingPathComponent("c.json")
    write(#"{"spaceToPlay": false}"#, to: url)
    #expect(!Config.load(from: url).spaceToPlay)
}

@Test func staysDisarmedWhileTheMessageBoxHasADraft() {
    // You paused mid-sentence, the game appeared, and your next key is the space between two words.
    #expect(!SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: false, secondsSinceLastKey: 9,
                                   secondsSinceShown: 5, composingDraft: true))
    #expect(SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: false, secondsSinceLastKey: 9,
                                  secondsSinceShown: 5, composingDraft: false))
}

@Test func aDraftIsWordsInAFocusedTextBox() {
    #expect(SpaceArming.isDraft(role: "AXTextArea", value: "fix the"))
    #expect(SpaceArming.isDraft(role: "AXTextField", value: "x"))
    // Claude's empty message box reads as a lone newline.
    #expect(!SpaceArming.isDraft(role: "AXTextArea", value: "\n"))
    #expect(!SpaceArming.isDraft(role: "AXTextArea", value: nil))
    #expect(!SpaceArming.isDraft(role: "AXButton", value: "Send"))
    #expect(!SpaceArming.isDraft(role: nil, value: "text"))
}
