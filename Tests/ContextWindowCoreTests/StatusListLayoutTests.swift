import Testing
@testable import ContextWindowCore

@Test func listHeightFollowsItsLines() {
    #expect(StatusListLayout.lines(rows: 0, hidden: 0) == 1)   // "No agents running"
    #expect(StatusListLayout.lines(rows: 2, hidden: 0) == 2)
    #expect(StatusListLayout.lines(rows: 3, hidden: 4) == 4)   // + "… +4 more"
    #expect(StatusListLayout.height(lines: 2) - StatusListLayout.height(lines: 1) == StatusListLayout.rowHeight)
    #expect(StatusListLayout.height(lines: 1) < StatusListLayout.height(lines: 4))
}
