import AppKit
import ContextWindowCore

/// Menu bar item: a count of ready conversations, a line on what the panel is doing and why, the pause items, Show a game, a Settings submenu, Report a
/// problem, Star on GitHub, Share Context Window, Quit. The icon dims while paused. Holding ⌥ while opening it adds the debug probes. Every state is re-read each time the menu opens.
final class StatusMenu: NSObject, NSMenuDelegate {
    struct Actions {
        var pause: (Pause.Length) -> Void
        var resume: () -> Void
        var showGame: () -> Void
        /// What the panel is doing and why ("Game: appears once you stop typing"); nil while paused.
        var reason: () -> String?
        var corner: () -> Corner
        var setCorner: (Corner) -> Void
        var glance: () -> GlanceSetting
        var setGlance: (GlanceSetting) -> Void
        var shortcutLabel: () -> String
        var editShortcut: () -> Void
        /// .on when registered, .mixed while macOS waits for approval in Login Items, .off otherwise.
        var openAtLogin: () -> NSControl.StateValue
        var toggleOpenAtLogin: () -> Void
        var isConnected: (HookSetup) -> Bool
        var connect: (HookSetup) -> Void
        var disconnect: (HookSetup) -> Void
        var cloudEnabled: () -> Bool
        var enableCloud: () -> Void
        var editConfig: () -> Void
        var showDebugLog: () -> Void
        var reportProblem: () -> Void
        var starOnGitHub: () -> Void
        var canCheckForUpdates: () -> Bool
        var checkForUpdates: () -> Void
        var automaticallyChecksForUpdates: () -> Bool
        var toggleAutomaticUpdateChecks: () -> Void
        var probeClaude: () -> Void
        var probeCodex: () -> Void
    }

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let actions: Actions
    private var queue = ConversationQueue()
    private var pause = Pause()
    /// Kept while its share sheet is up.
    private var sharePicker: NSSharingServicePicker?

    init(actions: Actions) {
        self.actions = actions
        super.init()
        if let button = item.button {
            button.image = Self.icon
            button.imagePosition = .imageLeading
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        render()
    }

    func update(queue: ConversationQueue, pause: Pause) {
        self.queue = queue
        self.pause = pause
        render()
    }

    private var readyCount: Int { queue.conversations.values.filter { $0.state != .working }.count }
    private var workingCount: Int { queue.conversations.values.filter { $0.state == .working }.count }

    private func render() {
        let ready = readyCount
        // The icon alone when nothing is ready; otherwise the icon and the count. Without the bundled
        // image (a bare `swift run`), a text glyph stands in.
        let count = ready > 0 ? "\(ready)" : ""
        item.button?.title = Self.icon == nil ? (count.isEmpty ? "◧" : "◧ \(count)") : count
        item.button?.imagePosition = count.isEmpty ? .imageOnly : .imageLeading
        let paused = pause.isActive(at: Date())
        item.button?.appearsDisabled = paused
        item.button?.toolTip = paused ? "Context Window (paused)" : "Context Window"
    }

    /// The window-with-a-filled-corner mark, 18 pt, as a template image so macOS tints it for light and
    /// dark menu bars and when highlighted.
    private static let icon: NSImage? = {
        guard let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        image.accessibilityDescription = "Context Window"
        return image
    }()

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let status = NSMenuItem(title: "\(workingCount) working · \(readyCount) ready", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if let reason = actions.reason() {
            let line = NSMenuItem(title: reason, action: nil, keyEquivalent: "")
            line.isEnabled = false
            menu.addItem(line)
        }
        menu.addItem(.separator())
        if let paused = pause.description(at: Date()) {
            let line = NSMenuItem(title: Self.title(paused), action: nil, keyEquivalent: "")
            line.isEnabled = false
            menu.addItem(line)
            menu.addItem(entry("Resume", #selector(resume)))
        } else {
            for (title, length) in [("Pause", Pause.Length.untilResumed), ("Pause for 1 hour", .oneHour),
                                    ("Pause until tomorrow", .untilTomorrow)] {
                let item = entry(title, #selector(startPause(_:)))
                item.representedObject = Self.lengths.firstIndex(of: length)
                menu.addItem(item)
            }
        }
        menu.addItem(entry("Show a game now", #selector(showGame)))
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        settings.submenu = settingsMenu()
        menu.addItem(settings)
        menu.addItem(entry("Report a problem…", #selector(reportProblem)))
        menu.addItem(entry("Star on GitHub", #selector(starOnGitHub)))
        menu.addItem(entry("Share Context Window", #selector(share)))
        if NSEvent.modifierFlags.contains(.option) {
            menu.addItem(.separator())
            menu.addItem(entry("Probe Claude (90 s, debug)", #selector(probeClaude)))
            menu.addItem(entry("Probe Codex (90 s, debug)", #selector(probeCodex)))
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Context Window", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func settingsMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false  // isEnabled is set per item (Check for Updates… is off during a check)
        let corner = NSMenuItem(title: "Corner", action: nil, keyEquivalent: "")
        let corners = NSMenu()
        let current = actions.corner()
        for option in Corner.allCases {
            let item = entry(option.title, #selector(pickCorner(_:)))
            item.representedObject = option.rawValue
            item.state = option == current ? .on : .off
            corners.addItem(item)
        }
        corner.submenu = corners
        menu.addItem(corner)
        let glance = NSMenuItem(title: "Glance in other apps", action: nil, keyEquivalent: "")
        let glances = NSMenu()
        let glanceNow = actions.glance()
        for option in GlanceSetting.allCases {
            let item = entry(option.title, #selector(pickGlance(_:)))
            item.representedObject = option.rawValue
            item.state = option == glanceNow ? .on : .off
            glances.addItem(item)
        }
        glance.submenu = glances
        menu.addItem(glance)
        menu.addItem(entry("Keyboard shortcut: \(actions.shortcutLabel())…", #selector(editShortcut)))
        let login = entry("Open at login", #selector(toggleOpenAtLogin))
        login.state = actions.openAtLogin()
        if login.state == .mixed { login.title = "Open at login (needs approval in Login Items)" }
        menu.addItem(login)
        menu.addItem(.separator())
        for setup in HookSetup.allCases {
            let item = actions.isConnected(setup) ? entry("Disconnect from \(setup.name)", #selector(disconnect(_:)))
                                                  : entry("Connect to \(setup.name)…", #selector(connect(_:)))
            item.representedObject = setup.rawValue
            menu.addItem(item)
        }
        if actions.cloudEnabled() {
            let cloud = NSMenuItem(title: "Cloud threads", action: nil, keyEquivalent: "")
            cloud.state = .on
            cloud.isEnabled = false
            menu.addItem(cloud)
        } else {
            menu.addItem(entry("Turn on cloud threads…", #selector(enableCloud)))
        }
        menu.addItem(.separator())
        let check = entry("Check for Updates…", #selector(checkForUpdates))
        check.isEnabled = actions.canCheckForUpdates()
        menu.addItem(check)
        let automatic = entry("Automatically check for updates", #selector(toggleAutomaticUpdateChecks))
        automatic.state = actions.automaticallyChecksForUpdates() ? .on : .off
        menu.addItem(automatic)
        menu.addItem(.separator())
        menu.addItem(entry("Edit config file…", #selector(editConfig)))
        menu.addItem(entry("Show debug log in Finder", #selector(showDebugLog)))
        menu.addItem(.separator())
        let version = NSMenuItem(title: Self.versionLine, action: nil, keyEquivalent: "")
        version.isEnabled = false
        menu.addItem(version)
        return menu
    }

    private static let lengths: [Pause.Length] = [.untilResumed, .oneHour, .untilTomorrow]

    private static func title(_ paused: Pause.Description) -> String {
        switch paused {
        case .untilResumed: "Paused"
        case .untilTomorrow(let end): "Paused until " + time(end) + " tomorrow"
        case .untilTime(let end): "Paused until " + time(end)
        case .untilDate(let end): "Paused until " + DateFormatter.localizedString(from: end, dateStyle: .medium, timeStyle: .short)
        }
    }

    private static func time(_ date: Date) -> String {
        DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
    }

    private static var versionLine: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Context Window \(version) (\(build))"
    }

    private func entry(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func startPause(_ sender: NSMenuItem) {
        guard let index = sender.representedObject as? Int, Self.lengths.indices.contains(index) else { return }
        actions.pause(Self.lengths[index])
    }
    @objc private func resume() { actions.resume() }
    @objc private func showGame() { actions.showGame() }
    @objc private func pickCorner(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let corner = Corner(rawValue: raw) else { return }
        actions.setCorner(corner)
    }
    @objc private func editShortcut() { actions.editShortcut() }
    @objc private func pickGlance(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let setting = GlanceSetting(rawValue: raw) else { return }
        actions.setGlance(setting)
    }
    @objc private func toggleOpenAtLogin() { actions.toggleOpenAtLogin() }
    @objc private func connect(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let setup = HookSetup(rawValue: raw) else { return }
        actions.connect(setup)
    }
    @objc private func disconnect(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let setup = HookSetup(rawValue: raw) else { return }
        actions.disconnect(setup)
    }
    @objc private func enableCloud() { actions.enableCloud() }
    @objc private func editConfig() { actions.editConfig() }
    @objc private func showDebugLog() { actions.showDebugLog() }
    @objc private func reportProblem() { actions.reportProblem() }
    @objc private func starOnGitHub() { actions.starOnGitHub() }
    /// The macOS share sheet, hung from the menu bar icon, with a link to the site.
    @objc private func share() {
        // The next turn of the run loop, once the menu has finished closing.
        DispatchQueue.main.async { [self] in
            guard let button = item.button else { return }
            let picker = NSSharingServicePicker(items: [ProjectLinks.site])
            sharePicker = picker
            picker.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
    @objc private func checkForUpdates() { actions.checkForUpdates() }
    @objc private func toggleAutomaticUpdateChecks() { actions.toggleAutomaticUpdateChecks() }
    @objc private func probeClaude() { actions.probeClaude() }
    @objc private func probeCodex() { actions.probeCodex() }
}
