import Foundation

/// Which row of the status list is selected (where ↩ goes). It follows Enter's default target until the
/// user moves it with ↑/↓; a choice that leaves the list falls back to the default.
public struct ListSelection: Equatable, Sendable {
    public private(set) var chosen: ConversationID?

    public init() {}

    public func selected(in queue: ConversationQueue, pinned: ConversationID?) -> ConversationID? {
        if let chosen, queue.conversations[chosen] != nil { return chosen }
        return queue.returnTarget(preferring: pinned)?.id
    }

    public mutating func move(by delta: Int, in queue: ConversationQueue, pinned: ConversationID?) {
        let all = queue.stack(pinned: pinned, limit: .max).rows.map(\.id)
        guard !all.isEmpty else { return }
        let current = selected(in: queue, pinned: pinned).flatMap { all.firstIndex(of: $0) } ?? 0
        chosen = all[min(max(current + delta, 0), all.count - 1)]
    }

    public mutating func reset() {
        chosen = nil
    }

    /// The `limit` rows to show, scrolled so the selection is visible; `hidden` counts the rest.
    public static func window(_ rows: [Conversation], selected: ConversationID?, limit: Int) -> (rows: [Conversation], hidden: Int) {
        guard rows.count > limit else { return (rows, 0) }
        let index = selected.flatMap { s in rows.firstIndex { $0.id == s } } ?? 0
        let start = min(max(index - (limit - 1), 0), rows.count - limit)
        return (Array(rows[start..<(start + limit)]), rows.count - limit)
    }
}
