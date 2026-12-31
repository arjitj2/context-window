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
    private var cachedFiles: [String: CachedFile] = [:]
    /// Number of refreshes, for tests.
    public private(set) var refreshCount = 0

    private struct Entry {
        let record: ClaudeSessionRecord
        let lastFocusedAt: Double?
        let cliSessionIDs: [String]
    }

    private struct CachedFile {
        let stamp: FileStamp
        let entry: Entry?
    }

    /// Differs when a file was written to or replaced.
    private struct FileStamp: Equatable {
        let inode: UInt64
        let size: Int64
        let modifiedSeconds: Int
        let modifiedNanoseconds: Int

        init?(path: String) {
            var info = stat()
            guard stat(path, &info) == 0 else { return nil }
            inode = info.st_ino
            size = info.st_size
            modifiedSeconds = info.st_mtimespec.tv_sec
            modifiedNanoseconds = info.st_mtimespec.tv_nsec
        }
    }

    public init(directory: URL) {
        self.directory = directory
    }

    /// Reads the records that are new or changed since the last refresh and rebuilds the lookups. Runs on the
    /// main thread, which also draws the games, so unchanged records aren't read again.
    public func refresh() {
        refreshCount += 1
        directoryStamps = currentDirectoryStamps()
        var files: [String: CachedFile] = [:]
        var map: [String: ClaudeSessionRecord] = [:]
        var latestFocus: (id: String, at: Double)?
        var byTitle: [String: String] = [:]
        var spawned: Set<String> = []
        for account in Self.children(of: directory) {
            for org in Self.children(of: account) {
                for file in Self.children(of: org) where file.lastPathComponent.hasPrefix("local_") && file.pathExtension == "json" {
                    guard let cached = cachedFile(at: file.path) else { continue }
                    files[file.path] = cached
                    guard let entry = cached.entry else { continue }
                    let record = entry.record
                    if !record.title.isEmpty { byTitle[record.title] = record.localID }
                    if record.isSpawned { spawned.insert(record.localID) }
                    if let focused = entry.lastFocusedAt, focused > (latestFocus?.at ?? -1) {
                        latestFocus = (record.localID, focused)
                    }
                    for cli in entry.cliSessionIDs { map[cli] = record }
                }
            }
        }
        cachedFiles = files
        byCLISession = map
        focusedLocalID = latestFocus?.id
        localIDByTitle = byTitle
        spawnedLocalIDs = spawned
    }

    /// The file's contents from the last refresh if it hasn't changed since, else read now. nil when it can't be read.
    private func cachedFile(at path: String) -> CachedFile? {
        // Stamped before reading, so a write during the read shows as a change next time.
        guard let stamp = FileStamp(path: path) else { return nil }
        if let cached = cachedFiles[path], cached.stamp == stamp { return cached }
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return CachedFile(stamp: stamp, entry: Self.entry(from: data))
    }

    /// Everything the index uses. The rest of a record (connector settings, mostly) is hundreds of KB.
    private static let recordFields: Set<String> = ["sessionId", "title", "cwd", "isArchived", "lastFocusedAt", "cliSessionId",
                                                    "lastAssistantCliSessionId", "spawnedFrom", "startChain"]

    /// nil for an archived record, or one that isn't complete JSON.
    private static func entry(from data: Data) -> Entry? {
        guard let json = JSONFields.read(recordFields, from: data),
              let localID = json["sessionId"] as? String,
              (json["isArchived"] as? Bool) != true
        else { return nil }
        let record = ClaudeSessionRecord(localID: localID, title: json["title"] as? String ?? "",
                                         cwd: json["cwd"] as? String, isArchived: false, isSpawned: isSpawned(json))
        return Entry(record: record, lastFocusedAt: json["lastFocusedAt"] as? Double,
                     cliSessionIDs: ["cliSessionId", "lastAssistantCliSessionId"].compactMap { json[$0] as? String })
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
