import Foundation

/// Remembers the last game played, best scores and recent runs in a readable JSON file
/// (~/Library/Application Support/ContextWindow/games.json), so a restart picks up where you left off.
public final class GameMemory {
    public static let historyLimit = 50

    public struct Run: Codable, Equatable {
        public let game: String
        public let score: Int
        public let at: Date
    }

    private struct Stored: Codable {
        var lastGame: String?
        var best: [String: Int] = [:]
        var recentRuns: [Run] = []
    }

    private let file: URL
    private var stored: Stored

    /// `legacyDefaults`: where best scores lived before games.json; imported once if the file doesn't exist yet.
    public init(file: URL, legacyDefaults: UserDefaults = .standard) {
        self.file = file
        if let data = try? Data(contentsOf: file), let decoded = try? Self.decoder.decode(Stored.self, from: data) {
            stored = decoded
        } else {
            stored = Stored()
            for game in ["Runner", "Stacker", "Flap"] {
                let old = legacyDefaults.integer(forKey: "best.\(game)")
                if old > 0 { stored.best[game] = old }
            }
        }
    }

    public var lastGame: String? {
        get { stored.lastGame }
        set {
            stored.lastGame = newValue
            save()
        }
    }

    public var recentRuns: [Run] { stored.recentRuns }

    public func best(_ game: String) -> Int {
        stored.best[game] ?? 0
    }

    /// Logs a finished run. Returns true when it's a new best.
    @discardableResult
    public func record(score: Int, game: String, at: Date = Date()) -> Bool {
        stored.recentRuns.append(Run(game: game, score: score, at: at))
        if stored.recentRuns.count > Self.historyLimit { stored.recentRuns.removeFirst(stored.recentRuns.count - Self.historyLimit) }
        let isBest = score > best(game)
        if isBest { stored.best[game] = score }
        save()
        return isBest
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? Self.encoder.encode(stored) { try? data.write(to: file, options: .atomic) }
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
