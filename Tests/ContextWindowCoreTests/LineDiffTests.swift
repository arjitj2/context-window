import Foundation
import Testing
@testable import ContextWindowCore

@Test func lineDiffMarksAddedAndRemovedLines() {
    let lines = LineDiff.lines(old: "a\nb\nc\n", new: "a\nB\nc\nd\n", context: 5)
    #expect(lines == [.same("a"), .removed("b"), .added("B"), .same("c"), .added("d")])
}

@Test func lineDiffFoldsLongUnchangedRuns() {
    let old = (1...10).map(String.init).joined(separator: "\n")
    let new = old + "\n11"
    #expect(LineDiff.lines(old: old, new: new, context: 2) == [.skipped(8), .same("9"), .same("10"), .added("11")])
}

@Test func lineDiffOfIdenticalTextIsOneSkip() {
    #expect(LineDiff.lines(old: "a\nb", new: "a\nb") == [.skipped(2)])
    #expect(LineDiff.lines(old: "", new: "") == [])
}

@Test func connectPreviewShowsOnlyTheHooksAgainstTheNormalizedFile() throws {
    let settings = Data(#"{"model":"opus","permissions":{"allow":["Bash(ls)"]}}"#.utf8)
    let hook = URL(fileURLWithPath: "/tmp/cw-hook")
    let before = String(decoding: try ClaudeHookInstaller.normalized(settings), as: UTF8.self)
    let after = String(decoding: try ClaudeHookInstaller.install(into: settings, hookBinary: hook), as: UTF8.self)
    let lines = LineDiff.full(old: LineDiff.split(before), new: LineDiff.split(after))
    #expect(!lines.contains { if case .removed = $0 { return true } else { return false } })
    let added = lines.compactMap { if case .added(let line) = $0 { return line } else { return nil } }
    #expect(added.filter { $0.contains("cw-hook") }.count == ClaudeHookInstaller.events.count)
    #expect(!added.contains { $0.contains("opus") })
}
