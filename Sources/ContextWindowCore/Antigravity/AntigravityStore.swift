import Foundation
import SQLite3

/// Read-only queries on Antigravity's SQLite files (undocumented): conversation titles from
/// ~/.gemini/antigravity/conversation_summaries.db, and approval waits from a conversation's own
/// ~/.gemini/antigravity/conversations/<id>.db. Never writes, and gives up after 100 ms if a file is busy.
public enum AntigravityStore {
    /// `steps.status` for a step waiting on the user's approval (CORTEX_STEP_STATUS_WAITING).
    static let waitingStatus = 9
    /// `steps.step_type` for a message from the user (CORTEX_STEP_TYPE_USER_INPUT): a turn's first step.
    static let userInputType = 14

    public struct Summary: Equatable, Sendable {
        public let title: String
        /// Set for a subagent: another conversation started it and reports on it.
        public let parentID: String?
        public init(title: String, parentID: String?) {
            self.title = title
            self.parentID = parentID
        }
    }

    /// Every conversation in the summaries file, by id. nil when the file can't be read.
    public static func summaries(at url: URL) -> [String: Summary]? {
        query(url, "SELECT conversation_id, title, parent_conversation_id FROM conversation_summaries") { row in
            (row.text(0), Summary(title: row.text(1), parentID: row.text(2).isEmpty ? nil : row.text(2)))
        }.map { Dictionary($0, uniquingKeysWith: { _, last in last }) }
    }

    /// Whether a step of the conversation's current turn (since the user's latest message) waits for approval.
    /// nil when the file can't be read.
    public static func isWaitingForApproval(conversationDB url: URL) -> Bool? {
        let sql = """
            SELECT EXISTS (SELECT 1 FROM steps WHERE status = \(waitingStatus)
              AND idx >= COALESCE((SELECT MAX(idx) FROM steps WHERE step_type = \(userInputType)), 0))
            """
        return query(url, sql) { $0.int(0) != 0 }?.first
    }

    struct Row {
        let statement: OpaquePointer
        func text(_ column: Int32) -> String {
            sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
        }
        func int(_ column: Int32) -> Int {
            Int(sqlite3_column_int64(statement, column))
        }
    }

    static func query<T>(_ url: URL, _ sql: String, _ row: (Row) -> T) -> [T]? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else { return nil }
        sqlite3_busy_timeout(db, 100)
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return nil }
        var out: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: out.append(row(Row(statement: statement)))
            case SQLITE_DONE: return out
            default: return nil
            }
        }
    }
}
