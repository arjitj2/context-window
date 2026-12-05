import Foundation

/// The prefilled "Report a problem…" GitHub issue. It carries the app and macOS versions and says
/// where debug.log is; it never attaches the log or anything else from the Mac.
public enum ProblemReport {
    public static let newIssue = URL(string: "https://github.com/arjitj2/context-window/issues/new")!

    public static func body(appVersion: String, build: String, macOS: String) -> String {
        """
        **What happened?**


        **What did you expect?**


        **Steps to reproduce**


        ---
        Context Window \(appVersion) (\(build)) · macOS \(macOS)

        If it helps, attach the relevant part of `~/Library/Application Support/ContextWindow/debug.log` \
        (menu bar icon → Settings ▸ Show debug log in Finder). Read it first: it lists conversation titles.
        """
    }

    public static func url(appVersion: String, build: String, macOS: String) -> URL {
        var parts = URLComponents(url: newIssue, resolvingAgainstBaseURL: false)!
        parts.queryItems = [URLQueryItem(name: "body", value: body(appVersion: appVersion, build: build, macOS: macOS))]
        return parts.url!
    }
}
