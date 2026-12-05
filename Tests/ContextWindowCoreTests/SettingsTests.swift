import Foundation
import Testing
@testable import ContextWindowCore

@Test func cornerReadsTheFourValuesAndFallsBackToBottomRight() {
    let dir = makeTempDir()
    for corner in Corner.allCases {
        let url = dir.appendingPathComponent("\(corner.rawValue).json")
        write(#"{"corner": "\#(corner.rawValue)"}"#, to: url)
        #expect(Config.load(from: url).corner == corner)
    }
    let odd = dir.appendingPathComponent("odd.json")
    write(#"{"corner": "middle", "popupDelaySeconds": 2}"#, to: odd)
    let config = Config.load(from: odd)
    #expect(config.corner == .bottomRight)
    #expect(config.popupDelaySeconds == 2)  // a bad corner doesn't throw away the rest
    let wrongType = dir.appendingPathComponent("type.json")
    write(#"{"corner": 3, "spaceToPlay": false}"#, to: wrongType)
    #expect(Config.load(from: wrongType).corner == .bottomRight)
    #expect(Config.load(from: wrongType).spaceToPlay == false)
}

@Test func cornerRawValuesMatchConfigFile() {
    #expect(Corner.allCases.map(\.rawValue) == ["topLeft", "topRight", "bottomLeft", "bottomRight"])
    #expect(Corner.topLeft.title == "Top left")
}

@Test func settingOneKeyKeepsTheOthers() throws {
    let existing = Data(#"{"popupDelaySeconds": 2, "somethingNew": [1, 2], "corner": "bottomRight"}"#.utf8)
    let data = try Config.setting(.corner, to: Corner.topLeft.rawValue, in: existing)
    let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(object["corner"] as? String == "topLeft")
    #expect(object["popupDelaySeconds"] as? Double == 2)
    #expect(object["somethingNew"] as? [Int] == [1, 2])
    #expect(object.count == 3)
}

@Test func settingAKeyWithNoOrBadFileStartsEmpty() throws {
    for existing in [nil, Data("{".utf8), Data("[1]".utf8)] {
        let data = try Config.setting(.corner, to: "topRight", in: existing)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object.keys.sorted() == ["corner"])
    }
}

@Test func hookIsStaleWhenMissingOrDifferent() {
    let a = Data("hook v1".utf8), b = Data("hook v2".utf8)
    #expect(HookRefresh.isStale(installed: nil, bundled: a))
    #expect(HookRefresh.isStale(installed: a, bundled: b))
    #expect(!HookRefresh.isStale(installed: a, bundled: a))
    #expect(!HookRefresh.isStale(installed: a, bundled: nil))
    #expect(!HookRefresh.isStale(installed: nil, bundled: nil))
}

@Test func hookRefreshCopiesOnlyWhenConnectedAndStale() throws {
    let dir = makeTempDir()
    let bundled = dir.appendingPathComponent("App/cw-hook")
    let installed = dir.appendingPathComponent("support/bin/cw-hook")
    write("new hook", to: bundled)

    // Not connected: nothing is installed.
    #expect(try !HookRefresh.refreshIfStale(connected: false, bundled: bundled, installed: installed))
    #expect(!FileManager.default.fileExists(atPath: installed.path))

    // Connected, missing: installed, executable.
    #expect(try HookRefresh.refreshIfStale(connected: true, bundled: bundled, installed: installed))
    #expect(try Data(contentsOf: installed) == Data("new hook".utf8))
    let mode = try FileManager.default.attributesOfItem(atPath: installed.path)[.posixPermissions] as? Int
    #expect(mode == 0o755)

    // Same bytes: left alone.
    #expect(try !HookRefresh.refreshIfStale(connected: true, bundled: bundled, installed: installed))

    // The app was updated: the old copy is replaced.
    write("newer hook", to: bundled)
    #expect(try HookRefresh.refreshIfStale(connected: true, bundled: bundled, installed: installed))
    #expect(try Data(contentsOf: installed) == Data("newer hook".utf8))

    // No bundled binary (e.g. running from .build): nothing changes.
    #expect(try !HookRefresh.refreshIfStale(connected: true, bundled: dir.appendingPathComponent("none"), installed: installed))
    #expect(try Data(contentsOf: installed) == Data("newer hook".utf8))
}

@Test func problemReportCarriesVersionsAndNoLog() throws {
    let url = ProblemReport.url(appVersion: "1.0.0", build: "7", macOS: "15.2.0")
    let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
    #expect(parts.host == "github.com")
    #expect(parts.path == "/arjitj2/context-window/issues/new")
    let body = try #require(parts.queryItems?.first { $0.name == "body" }?.value)
    #expect(body.contains("Context Window 1.0.0 (7) · macOS 15.2.0"))
    #expect(body.contains("debug.log"))
    #expect(parts.queryItems?.count == 1)
}
