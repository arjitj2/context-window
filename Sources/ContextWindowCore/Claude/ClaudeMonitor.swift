import Foundation

/// Turns new events.jsonl lines into agent events for Claude Desktop Code-tab sessions.
/// Sessions Claude Desktop doesn't know about (CLI, `claude -p`, SDK runs) are dropped, and so are
/// sessions another session started (side sessions): they show under their parent in Claude, not as rows here.
/// An event whose session record isn't indexed yet is held for `pendingTTL` and retried, so a brand-new
/// session's first turn isn't lost. Known misses don't trigger rescans unless a new record file appears.
public final class ClaudeMonitor {
    static let pendingTTL: TimeInterval = 10

    private let tailer: LineTailer
    private let index: ClaudeSessionIndex
    private let now: () -> Date
    private var pending: [(hook: ClaudeHookEvent, heldAt: Date)] = []
    private var knownMisses: Set<String> = []
    /// Transcripts of conversations seen via hooks, read for thinking/text blocks (what the user is reading).
    private var transcripts: [String: (tailer: LineTailer, id: ConversationID, info: ConversationInfo)] = [:]
    static let maxTranscripts = 20

    public init(paths: Paths, index: ClaudeSessionIndex, startAtEnd: Bool = true, now: @escaping () -> Date = Date.init) {
        self.tailer = LineTailer(url: paths.eventsFile, startAtEnd: startAtEnd)
        self.index = index
        self.now = now
        index.refresh()
    }

    public func poll() -> [(event: AgentEvent, info: ConversationInfo, transcriptPath: String?)] {
        let fresh = tailer.readNewLines().compactMap(ClaudeHookEvent.parse(line:)).map { (hook: $0, heldAt: now()) }
        let candidates = pending + fresh
        guard !candidates.isEmpty else { return transcriptOutput() }

        let unmatchedIDs = Set(candidates.filter { index.record(forCLISession: $0.hook.cliSessionID) == nil }.map(\.hook.cliSessionID))
        if !unmatchedIDs.isEmpty, !unmatchedIDs.isSubset(of: knownMisses) || index.directoriesChanged() {
            index.refresh()
            knownMisses.formUnion(unmatchedIDs)
        }

        var out: [(event: AgentEvent, info: ConversationInfo, transcriptPath: String?)] = []
        pending = []
        for item in candidates {
            guard let record = index.record(forCLISession: item.hook.cliSessionID) else {
                if now().timeIntervalSince(item.heldAt) < Self.pendingTTL { pending.append(item) }
                continue
            }
            knownMisses.remove(item.hook.cliSessionID)
            if record.isSpawned { continue }   // another session runs it and reports on it
            let id = ConversationID(agent: .claude, id: record.localID)
            let info = ConversationInfo(title: record.title, folder: record.cwd)
            let event = AgentEvent(conversation: id, signal: Self.signal(for: item.hook.kind), at: item.hook.at)
            out.append((event, info, item.hook.transcriptPath))
            if let path = item.hook.transcriptPath { track(path, id: id, info: info) }
        }
        return out + transcriptOutput()
    }

    private func track(_ path: String, id: ConversationID, info: ConversationInfo) {
        if transcripts[path] == nil {
            if transcripts.count >= Self.maxTranscripts, let oldest = transcripts.keys.first { transcripts[oldest] = nil }
            transcripts[path] = (LineTailer(url: URL(fileURLWithPath: path), startAtEnd: true), id, info)
        } else {
            transcripts[path]?.info = info
        }
    }

    /// Thinking or text blocks the main agent finished writing (Claude Code logs each block once complete).
    private func transcriptOutput() -> [(event: AgentEvent, info: ConversationInfo, transcriptPath: String?)] {
        var out: [(event: AgentEvent, info: ConversationInfo, transcriptPath: String?)] = []
        for (path, entry) in transcripts {
            for line in entry.tailer.readNewLines() {
                guard let at = Self.outputTime(fromTranscriptLine: line) else { continue }
                out.append((AgentEvent(conversation: entry.id, signal: .output, at: at), entry.info, path))
            }
        }
        return out
    }

    static func outputTime(fromTranscriptLine line: String) -> Date? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              object["type"] as? String == "assistant", (object["isSidechain"] as? Bool) != true,
              let content = (object["message"] as? [String: Any])?["content"] as? [[String: Any]],
              content.contains(where: { ["text", "thinking"].contains($0["type"] as? String) }),
              let stamp = object["timestamp"] as? String
        else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: stamp)
    }

    private static func signal(for kind: ClaudeHookEvent.Kind) -> AgentSignal {
        switch kind {
        case .promptSubmitted: .working
        case .needsInput: .needsYou
        case .stopped: .done
        case .toolUse: .toolUse
        }
    }
}
