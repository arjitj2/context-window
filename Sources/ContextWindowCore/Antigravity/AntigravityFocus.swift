import Foundation

/// Which Antigravity conversation is open, from its window title. Antigravity titles its window with the open
/// conversation's title, cut to about 25 characters with "..." at the end, and with its own name elsewhere.
public enum AntigravityFocus {
    static let appTitles: Set<String> = ["Antigravity", ""]

    /// The open conversation's id, or `StayCheck.noThread` on a screen with no conversation. nil when unknown: no
    /// title, a title that matches no conversation with a known title (a new one may not have its title yet), or
    /// one that several match.
    public static func conversation(windowTitle: String?, titles: [String: String]) -> String? {
        guard let raw = windowTitle else { return nil }
        let title = raw.trimmingCharacters(in: .whitespaces)
        if appTitles.contains(title) { return StayCheck.noThread }
        let exact = titles.filter { $0.value == title }.map(\.key)
        if exact.count == 1 { return exact[0] }
        if exact.count > 1 { return nil }
        guard let stem = truncatedStem(title) else { return nil }
        let matches = titles.filter { $0.value.hasPrefix(stem) }.map(\.key)
        return matches.count == 1 ? matches[0] : nil
    }

    /// The kept start of a title Antigravity cut short ("Review Notion Documentati..."), or nil if it wasn't cut.
    static func truncatedStem(_ title: String) -> String? {
        for suffix in ["...", "…"] where title.hasSuffix(suffix) {
            // Antigravity sometimes leaves a space before the dots ("Setting Up Cloud Project ...").
            let stem = String(title.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            return stem.isEmpty ? nil : stem
        }
        return nil
    }
}
