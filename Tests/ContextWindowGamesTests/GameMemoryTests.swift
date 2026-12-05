import Foundation
import Testing
@testable import ContextWindowGames

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("cw-games-\(UUID().uuidString)/games.json")
}
private func emptyDefaults() -> UserDefaults { UserDefaults(suiteName: "cw-test-\(UUID().uuidString)")! }

@Test func recordingARunUpdatesBestAndHistory() {
    let memory = GameMemory(file: tempFile(), legacyDefaults: emptyDefaults())
    let first = memory.record(score: 12, game: "Runner", at: Date(timeIntervalSince1970: 1))
    let second = memory.record(score: 5, game: "Runner", at: Date(timeIntervalSince1970: 2))
    #expect(first)
    #expect(!second)
    #expect(memory.best("Runner") == 12)
    #expect(memory.recentRuns.map(\.score) == [12, 5])
}

@Test func everythingSurvivesARestart() {
    let file = tempFile()
    let memory = GameMemory(file: file, legacyDefaults: emptyDefaults())
    memory.record(score: 30, game: "Flap", at: Date(timeIntervalSince1970: 1))
    memory.lastGame = "Stacker"
    let reopened = GameMemory(file: file, legacyDefaults: emptyDefaults())
    #expect(reopened.lastGame == "Stacker")
    #expect(reopened.best("Flap") == 30)
    #expect(reopened.recentRuns.count == 1)
}

@Test func historyKeepsOnlyRecentRuns() {
    let memory = GameMemory(file: tempFile(), legacyDefaults: emptyDefaults())
    for i in 0..<(GameMemory.historyLimit + 10) { memory.record(score: i, game: "Runner", at: Date(timeIntervalSince1970: Double(i))) }
    #expect(memory.recentRuns.count == GameMemory.historyLimit)
    #expect(memory.recentRuns.last?.score == GameMemory.historyLimit + 9)
}

@Test func missingOrCorruptFileStartsFresh() {
    let file = tempFile()
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? Data("{not json".utf8).write(to: file)
    let memory = GameMemory(file: file, legacyDefaults: emptyDefaults())
    #expect(memory.lastGame == nil)
    #expect(memory.best("Runner") == 0)
}

@Test func importsBestScoresFromBefore() {
    let defaults = emptyDefaults()
    defaults.set(400, forKey: "best.Runner")
    defaults.set(4, forKey: "best.Flap")
    let memory = GameMemory(file: tempFile(), legacyDefaults: defaults)
    #expect(memory.best("Runner") == 400)
    #expect(memory.best("Flap") == 4)
}
