import ContextWindowCore
import Foundation

/// Plain-text log at ~/Library/Application Support/ContextWindow/debug.log, for answering
/// "why didn't the game show up?". Only changes are written; the file is reset at launch past 512 KB.
enum DebugLog {
    private static let url = Paths.live.debugLog
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    static func start() {
        if let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? UInt64, size > 512 << 10 {
            try? Data().write(to: url)
        }
        write("— Context Window started")
    }

    static func write(_ message: String) {
        let line = "\(formatter.string(from: Date()))  \(message)\n"
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }
}
