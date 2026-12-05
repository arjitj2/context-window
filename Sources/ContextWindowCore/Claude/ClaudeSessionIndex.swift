import Foundation

public struct ClaudeSessionRecord: Equatable, Sendable {
    public let localID: String
    public let title: String
    public let cwd: String?
    public let isArchived: Bool
    /// Started by another Claude session (a side session it runs and reports on), not by the user.
    public var isSpawned: Bool = false
}

/// Maps Claude Code CLI session ids (what hooks report) to Claude Desktop Code-tab sessions.
/// Reads the Desktop app's undocumented records: <dir>/<account>/<org>/local_<uuid>.json
public final class ClaudeSessionIndex {
    private let directory: URL
    private var byCLISession: [String: ClaudeSessionRecord] = [:]
    private var focusedLocalID: String?
    private var localIDByTitle: [String: String] = [:]
    private var spawnedLocalIDs: Set<String> = []
    private var directoryStamps: [String: Date] = [:]
    /// Number of full rescans, for tests.
    public private(set) var refreshCount = 0

    public init(directory: URL) {
        self.directory = directory
    }

    public func refresh() {
        refreshCount += 1
        directoryStamps = currentDirectoryStamps()
        var map: [String: ClaudeSessionRecord] = [:]
        var latestFocus: (id: String, at: Double)?
        var byTitle: [String: String] = [:]
        var spawned: Set<String> = []
        let fm = FileManager.default
        for account in Self.children(of: directory) {
            for org in Self.children(of: account) {
                for file in Self.children(of: org) where file.lastPathComponent.hasPrefix("local_") && file.pathExtension == "json" {
                    guard let data = fm.contents(atPath: file.path),
                          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let localID = json["sessionId"] as? String,
                          (json["isArchived"] as? Bool) != true
                    else { continue }
                    let record = ClaudeSessionRecord(localID: localID, title: json["title"] as? String ?? "",
                                                     cwd: json["cwd"] as? String, isArchived: false,
                                                     isSpawned: Self.isSpawned(json))
                    if !record.title.isEmpty { byTitle[record.title] = localID }
                    if record.isSpawned { spawned.insert(localID) }
                    if let focused = json["lastFocusedAt"] as? Double, focused > (latestFocus?.at ?? -1) {
                        latestFocus = (localID, focused)
                    }
                    for key in ["cliSessionId", "lastAssistantCliSessionId"] {
                        if let cli = json[key] as? String { map[cli] = record }
                    }
                }
            }
        }
        byCLISession = map
        focusedLocalID = latestFocus?.id
        localIDByTitle = byTitle
        spawnedLocalIDs = spawned
    }

    /// True for a local session another session started (see `ClaudeSessionRecord.isSpawned`).
    public func isSpawned(localID: String) -> Bool {
        spawnedLocalIDs.contains(localID)
    }

    /// The local Code session with this title, if any (non-archived).
    public func localID(forTitle title: String) -> String? {
        localIDByTitle[title]
    }

    /// The Desktop session the user switched to most recently (from each record's `lastFocusedAt`).
    public func mostRecentlyFocusedLocalID() -> String? {
        focusedLocalID
    }

    public func record(forCLISession id: String) -> ClaudeSessionRecord? {
        byCLISession[id]
    }

    /// True when a session record file may have been added or removed since the last refresh
    /// (a directory's modification time changed). Cheap: a few stat calls.
    public func directoriesChanged() -> Bool {
        currentDirectoryStamps() != directoryStamps
    }

    private func currentDirectoryStamps() -> [String: Date] {
        var stamps: [String: Date] = [:]
        let dirs = [directory] + Self.children(of: directory) + Self.children(of: directory).flatMap(Self.children(of:))
        for dir in dirs {
            if let date = (try? FileManager.default.attributesOfItem(atPath: dir.path))?[.modificationDate] as? Date,
               (try? dir.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                stamps[dir.path] = date
            }
        }
        return stamps
    }

    /// `spawnedFrom` names the session that started this one; `startChain.depth` counts how far down it is.
    static func isSpawned(_ json: [String: Any]) -> Bool {
        if let parent = json["spawnedFrom"] as? [String: Any], parent["sessionId"] != nil { return true }
        return ((json["startChain"] as? [String: Any])?["depth"] as? Int ?? 0) > 0
    }

    private static func children(of url: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
    }
}
