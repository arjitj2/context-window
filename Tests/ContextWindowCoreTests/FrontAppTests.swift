import Testing
@testable import ContextWindowCore

@Suite struct FrontAppTests {
    let claude = "com.anthropic.claudefordesktop"
    let own = "com.arjitj2.contextwindow"

    @Test func aRealFrontAppIsUsedWithoutLookingAtWindows() {
        var asked = false
        let front = FrontApp.resolve(reported: "com.google.Chrome", own: own) { asked = true; return claude }
        #expect(front == "com.google.Chrome")
        #expect(!asked)
    }

    @Test func loginWindowInFrontFallsBackToTheTopWindowsApp() {
        #expect(FrontApp.resolve(reported: FrontApp.loginWindow, own: own) { claude } == claude)
        #expect(PanelMode.for(frontmostBundleID: FrontApp.resolve(reported: FrontApp.loginWindow, own: own) { claude }) == .game)
    }

    @Test func nothingOrContextWindowInFrontFallsBackToTheTopWindowsApp() {
        #expect(FrontApp.resolve(reported: nil, own: own) { claude } == claude)
        #expect(FrontApp.resolve(reported: own, own: own) { claude } == claude)
    }

    @Test func noTopWindowKeepsWhatMacOSReported() {
        #expect(FrontApp.resolve(reported: FrontApp.loginWindow, own: own) { nil } == FrontApp.loginWindow)
        #expect(FrontApp.resolve(reported: nil, own: own) { nil } == nil)
    }
}
