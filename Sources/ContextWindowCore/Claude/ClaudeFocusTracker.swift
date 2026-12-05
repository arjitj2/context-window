import Foundation

/// Which thread is open in Claude Desktop, read from its log (~/Library/Logs/Claude/main.log), which
/// records every switch: `[CCD] LocalSessions.setFocusedSession: sessionId=<local_… | session_… | null>`.
/// Covers local Code sessions and cloud sessions (`session_…`); `null` means no Code thread is open.
/// Undocumented: if no such line is ever seen, `hasSignal` stays false and callers fall back.
public final class ClaudeFocusTracker {
    static let marker = "LocalSessions.setFocusedSession: sessionId="
    static let startupScanBytes: UInt64 = 1 << 20

    public private(set) var hasSignal = false
    private var current: String?
    private let tailer: LineTailer

    public init(log: URL) {
        tailer = LineTailer(url: log, startAtEnd: true)
        if let last = Self.lastFocus(in: log) {
            current = last
            hasSignal = true
        }
    }

    /// The open thread's id, or nil when none (or unknown). Reads any new log lines first.
    public func focusedSession() -> String? {
        for line in tailer.readNewLines() {
            if let focus = Self.focus(fromLine: line) {
                current = focus
                hasSignal = true
            }
        }
        return current
    }

    /// `.some(id)` / `.some(nil)` for a focus line, nil for any other line.
    public static func focus(fromLine line: String) -> String?? {
        guard let range = line.range(of: marker) else { return nil }
        let value = line[range.upperBound...].prefix { !$0.isWhitespace }
        return value.isEmpty || value == "null" ? .some(nil) : .some(String(value))
    }

    private static func lastFocus(in log: URL) -> String?? {
        guard let handle = try? FileHandle(forReadingFrom: log) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > startupScanBytes ? size - startupScanBytes : 0)
        guard let data = try? handle.readToEnd(), let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n").reversed() {
            if let focus = focus(fromLine: String(line)) { return focus }
        }
        return nil
    }
}
