import Foundation

/// Watches Codex rollout logs and emits events for Codex Desktop threads.
/// Every existing log is tracked from its current end, so a resumed thread whose file lives in an older
/// day folder is still seen. Today's and yesterday's folders are checked for new files on every poll;
/// the whole tree is rescanned every `fullScanInterval`.
public final class CodexMonitor {
    static let fullScanInterval: TimeInterval = 30

    private struct Tracked {
        let tailer: LineTailer
        var meta: CodexSessionMeta?
        var metaChecked: Bool
    }

    private let paths: Paths
    private let titles: CodexTitleIndex
    private let now: () -> Date
    private var files: [String: Tracked] = [:]
    private var order: [String] = []
    private var didInitialScan = false
    private var lastFullScan = Date.distantPast
    private var titlesRefreshedThisPoll = false

    public init(paths: Paths, titles: CodexTitleIndex, now: @escaping () -> Date = Date.init) {
        self.paths = paths
        self.titles = titles
        self.now = now
        titles.refresh()
    }

    public func poll() -> [(event: AgentEvent, info: ConversationInfo, logPath: String)] {
        titlesRefreshedThisPoll = false
        discoverFiles()

        var out: [(event: AgentEvent, info: ConversationInfo, logPath: String)] = []
        for path in order {
            guard var tracked = files[path] else { continue }
            let lines = tracked.tailer.readNewLines()
            if lines.isEmpty { continue }
            if tracked.meta == nil, !tracked.metaChecked {
                tracked.meta = Self.firstLine(of: tracked.tailer.url).flatMap(CodexLogParser.meta(fromLine:))
                tracked.metaChecked = true
            }
            for line in lines {
                if tracked.meta == nil, let meta = CodexLogParser.meta(fromLine: line) {
                    tracked.meta = meta
                    continue
                }
                guard let meta = tracked.meta, CodexLogParser.isDesktop(meta), !meta.isSubagent,
                      let (signal, at) = CodexLogParser.signal(fromLine: line)
                else { continue }
                out.append((AgentEvent(conversation: ConversationID(agent: .codex, id: meta.id), signal: signal, at: at),
                            info(for: meta), path))
            }
            files[path] = tracked
        }
        return out  // file order, then line order: never re-sorted, so equal timestamps can't swap
    }

    private func discoverFiles() {
        let fullScan = !didInitialScan || now().timeIntervalSince(lastFullScan) >= Self.fullScanInterval
        let candidates = fullScan ? allLogFiles() : recentDayLogFiles()
        if fullScan { lastFullScan = now() }
        for url in candidates where files[url.path] == nil {
            // Files present before the first scan start at their end (history is skipped); later ones from the start.
            files[url.path] = Tracked(tailer: LineTailer(url: url, startAtEnd: !didInitialScan), meta: nil, metaChecked: false)
            order.append(url.path)
        }
        didInitialScan = true
    }

    private func info(for meta: CodexSessionMeta) -> ConversationInfo {
        if titles.title(for: meta.id) == nil, !titlesRefreshedThisPoll {
            titles.refresh()
            titlesRefreshedThisPoll = true
        }
        return ConversationInfo(title: titles.title(for: meta.id) ?? "", folder: meta.cwd)
    }

    private func recentDayLogFiles() -> [URL] {
        let calendar = Calendar.current
        let today = now()
        let days = [calendar.date(byAdding: .day, value: -1, to: today)!, today]
        return days.flatMap { day -> [URL] in
            let c = calendar.dateComponents([.year, .month, .day], from: day)
            let dir = paths.codexSessionsDir.appendingPathComponent(String(format: "%04d/%02d/%02d", c.year!, c.month!, c.day!))
            let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            return items.filter { $0.pathExtension == "jsonl" }.sorted { $0.path < $1.path }
        }
    }

    private func allLogFiles() -> [URL] {
        guard let walker = FileManager.default.enumerator(at: paths.codexSessionsDir, includingPropertiesForKeys: nil) else { return [] }
        return walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "jsonl" }.sorted { $0.path < $1.path }
    }

    /// Reads the first line of a file. session_meta lines can be large (they embed instructions), so read until newline, capped at 8 MB.
    private static func firstLine(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var data = Data()
        while data.count < 8 << 20 {
            guard let chunk = try? handle.read(upToCount: 64 << 10), !chunk.isEmpty else { break }
            if let newline = chunk.firstIndex(of: 0x0A) {
                data.append(chunk[chunk.startIndex..<newline])
                return String(data: data, encoding: .utf8)
            }
            data.append(chunk)
        }
        return String(data: data, encoding: .utf8)
    }
}
