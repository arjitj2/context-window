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
