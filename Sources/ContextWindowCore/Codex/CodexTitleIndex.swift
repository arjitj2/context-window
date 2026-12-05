import Foundation

/// Thread titles from ~/.codex/session_index.jsonl. Later entries for an id win.
public final class CodexTitleIndex {
    private let url: URL
    private var titles: [String: String] = [:]
    private var idByTitle: [String: String] = [:]

    public init(url: URL) {
        self.url = url
    }

    public func refresh() {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        var map: [String: String] = [:]
        var byTitle: [String: String] = [:]
        for line in text.split(separator: "\n") {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let id = object["id"] as? String, let name = object["thread_name"] as? String
            else { continue }
            map[id] = name
            byTitle[name] = id
        }
        titles = map
        idByTitle = byTitle
    }

    public func title(for id: String) -> String? {
        titles[id]
    }

    /// The local thread with this name (the most recently listed one if several share it).
    public func id(forTitle title: String) -> String? {
        idByTitle[title]
    }

    public var allTitles: Set<String> { Set(titles.values) }
}
