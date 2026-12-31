import Foundation
import Testing
@testable import ContextWindowCore

// Refreshing runs on the main thread, which also draws the games: only new and changed records are read.

private struct Records {
    let dir = makeTempDir()

    func url(_ name: String) -> URL { dir.appendingPathComponent("acct/org/local_\(name).json") }

    func save(_ name: String, title: String, focusedAt: Int = 0, archived: Bool = false) {
        write(#"{"sessionId":"local_\#(name)","cliSessionId":"cli-\#(name)","lastAssistantCliSessionId":"last-\#(name)","#
              + #""title":"\#(title)","lastFocusedAt":\#(focusedAt),"isArchived":\#(archived)}"#, to: url(name))
    }

    func index() -> ClaudeSessionIndex {
        let index = ClaudeSessionIndex(directory: dir)
        index.refresh()
        return index
    }

    func setPermissions(_ mode: Int, _ name: String) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url(name).path)
    }
}

@Test func indexDoesNotReadAnUnchangedRecordAgain() throws {
    let records = Records()
    records.save("a", title: "Alpha", focusedAt: 5)
    let index = records.index()
    try records.setPermissions(0o000, "a")   // reading it again would fail and lose the record
    index.refresh()
    #expect(index.localID(forTitle: "Alpha") == "local_a")
    #expect(index.record(forCLISession: "cli-a")?.title == "Alpha")
    #expect(index.record(forCLISession: "last-a")?.title == "Alpha")
    #expect(index.mostRecentlyFocusedLocalID() == "local_a")
}

@Test func indexReadsAChangedRecordAgain() {
    let records = Records()
    records.save("a", title: "Alpha", focusedAt: 5)
    records.save("b", title: "Beta", focusedAt: 4)
    let index = records.index()
    records.save("b", title: "Beta renamed", focusedAt: 6)
    index.refresh()
    #expect(index.localID(forTitle: "Beta") == nil)
    #expect(index.localID(forTitle: "Beta renamed") == "local_b")
    #expect(index.record(forCLISession: "cli-b")?.title == "Beta renamed")
    #expect(index.mostRecentlyFocusedLocalID() == "local_b")
}

@Test func indexReadsARecordChangedWithoutChangingSize() {
    let records = Records()
    records.save("a", title: "Alpha")
    let index = records.index()
    records.save("a", title: "Omega")
    index.refresh()
    #expect(index.localID(forTitle: "Omega") == "local_a")
}

@Test func indexPicksUpAnAddedRecord() {
    let records = Records()
    records.save("a", title: "Alpha")
    let index = records.index()
    records.save("b", title: "Beta")
    index.refresh()
    #expect(index.localID(forTitle: "Alpha") == "local_a")
    #expect(index.localID(forTitle: "Beta") == "local_b")
}

@Test func indexDropsARemovedRecord() throws {
    let records = Records()
    records.save("a", title: "Alpha", focusedAt: 5)
    records.save("b", title: "Beta", focusedAt: 4)
    let index = records.index()
    try FileManager.default.removeItem(at: records.url("a"))
    index.refresh()
    #expect(index.localID(forTitle: "Alpha") == nil)
    #expect(index.record(forCLISession: "cli-a") == nil)
    #expect(index.mostRecentlyFocusedLocalID() == "local_b")
}

@Test func indexDropsANewlyArchivedRecordAndTakesItBack() {
    let records = Records()
    records.save("a", title: "Alpha", focusedAt: 5)
    records.save("b", title: "Beta", focusedAt: 4)
    let index = records.index()
    records.save("a", title: "Alpha", focusedAt: 5, archived: true)
    index.refresh()
    #expect(index.localID(forTitle: "Alpha") == nil)
    #expect(index.record(forCLISession: "cli-a") == nil)
    #expect(index.mostRecentlyFocusedLocalID() == "local_b")
    records.save("a", title: "Alpha", focusedAt: 5)
    index.refresh()
    #expect(index.localID(forTitle: "Alpha") == "local_a")
}

@Test func indexRetriesARecordItCouldNotRead() throws {
    let records = Records()
    records.save("a", title: "Alpha")
    try records.setPermissions(0o000, "a")
    let index = records.index()
    #expect(index.localID(forTitle: "Alpha") == nil)
    try records.setPermissions(0o644, "a")   // leaves the modification date alone
    index.refresh()
    #expect(index.localID(forTitle: "Alpha") == "local_a")
}

@Test func indexReadsAHalfWrittenRecordOnceItIsComplete() {
    let records = Records()
    write(#"{"sessionId":"local_a","title":"Alpha","#, to: records.url("a"))
    let index = records.index()
    #expect(index.localID(forTitle: "Alpha") == nil)
    records.save("a", title: "Alpha")
    index.refresh()
    #expect(index.localID(forTitle: "Alpha") == "local_a")
}
