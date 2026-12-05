import AppKit
import Sparkle

/// Sparkle 2 updates. The feed, public EdDSA key, daily automatic check and its interval come from Info.plist
/// (`SUFeedURL`, `SUPublicEDKey`, `SUEnableAutomaticChecks`, `SUScheduledCheckInterval`); system profiling stays
/// off (Sparkle's default). Sparkle draws its own windows for found updates, progress and errors.
final class Updater: NSObject, SPUStandardUserDriverDelegate {
    private var controller: SPUStandardUpdaterController!

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    private var updater: SPUUpdater { controller.updater }

    /// False while a check or an install is already under way.
    var canCheckForUpdates: Bool { updater.canCheckForUpdates }

    func checkForUpdates() {
        // A menu bar app is never frontmost on its own; bring Sparkle's window forward with it.
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    var automaticallyChecksForUpdates: Bool {
        get { updater.automaticallyChecksForUpdates }
        set { updater.automaticallyChecksForUpdates = newValue }
    }

    // MARK: SPUStandardUserDriverDelegate

    /// Context Window has no Dock icon, so a scheduled check that finds an update shows Sparkle's window
    /// without taking focus away from what you're doing (Sparkle's "gentle reminders").
    var supportsGentleScheduledUpdateReminders: Bool { true }
}
