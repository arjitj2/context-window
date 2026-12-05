import Foundation
import Testing
@testable import ContextWindowCore

@Test func returnsOnlyCompleteLines() {
    let url = makeTempDir().appendingPathComponent("f.jsonl")
    write("a\nb", to: url)
    let tailer = LineTailer(url: url, startAtEnd: false)
    #expect(tailer.readNewLines() == ["a"])
    append("c\n", to: url)
    #expect(tailer.readNewLines() == ["bc"])
}

@Test func startAtEndSkipsExisting() {
    let url = makeTempDir().appendingPathComponent("f.jsonl")
    write("old\n", to: url)
    let tailer = LineTailer(url: url, startAtEnd: true)
    #expect(tailer.readNewLines() == [])
    append("new\n", to: url)
    #expect(tailer.readNewLines() == ["new"])
}

@Test func truncationRestarts() {
    let url = makeTempDir().appendingPathComponent("f.jsonl")
    write("aaa\n", to: url)
    let tailer = LineTailer(url: url, startAtEnd: false)
    #expect(tailer.readNewLines() == ["aaa"])
    write("b\n", to: url)
    #expect(tailer.readNewLines() == ["b"])
}

@Test func missingFileIsEmpty() {
    let url = makeTempDir().appendingPathComponent("nope.jsonl")
    let tailer = LineTailer(url: url, startAtEnd: true)
    #expect(tailer.readNewLines() == [])
    write("x\n", to: url)
    #expect(tailer.readNewLines() == ["x"])
}
