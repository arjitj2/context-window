import Foundation

/// The app you're looking at. macOS sometimes reports no real app in front (`loginwindow`, or nothing)
/// while an app's window is plainly on top, for example for a while after an app launches. Context
/// Window itself never counts either: it has no windows of its own to work in. In those cases the owner
/// of the topmost ordinary window stands in.
public enum FrontApp {
    public static let loginWindow = "com.apple.loginwindow"

    /// `reported` is macOS's frontmost app, `own` is Context Window's bundle id, and `topWindowOwner`
    /// gives the bundle id of the app owning the topmost ordinary window (asked only when needed).
    public static func resolve(reported: String?, own: String?, topWindowOwner: () -> String?) -> String? {
        if let reported, reported != loginWindow, reported != own { return reported }
        return topWindowOwner() ?? reported
    }
}
