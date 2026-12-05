import AppKit
import ApplicationServices
import ContextWindowCore

/// Debug tool: snapshots an agent app's accessibility tree (Claude Desktop or Codex) so we can find
/// "this thread is working" markers, e.g. after an app redesign. Read-only. Writes to
/// ~/Library/Application Support/ContextWindow/ax-probe/<app>-<timestamp>/snap-NNN.txt
final class AXProbe {
    static let duration: TimeInterval = 90
    static let interval: TimeInterval = 1.5
    private static let maxNodes = 12_000
    private static let maxDepth = 60
    private static let attributes = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute,
        "AXIdentifier", "AXDOMIdentifier", "AXDOMClassList", kAXChildrenAttribute,
    ] as [CFString]

    private let queue = DispatchQueue(label: "ContextWindow.AXProbe")
    private var running = false
    private let focusedSession: () -> String?
    private let agent: Agent

    init(agent: Agent, focusedSession: @escaping () -> String?) {
        self.agent = agent
        self.focusedSession = focusedSession
    }

    private var appName: String { agent == .claude ? "Claude" : "Codex" }

    /// Returns a message for the user (permission needed, Claude not running, or where snapshots go).
    func start() -> String {
        guard !running else { return "The probe is already running." }
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(prompt) else {
            return "Grant Context Window Accessibility in System Settings → Privacy & Security → Accessibility, then choose Probe \(appName) again."
        }
        guard let target = NSRunningApplication.runningApplications(withBundleIdentifier: DeepLinker.bundleID(for: agent)).first else {
            return "\(appName) isn't running."
        }
        let app = AXUIElementCreateApplication(target.processIdentifier)
        // Electron only builds its accessibility tree when asked.
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)

        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let dir = Paths.live.supportDir.appendingPathComponent("ax-probe/\(agent.rawValue)-\(stamp)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        running = true
        DebugLog.write("probe: started → \(dir.path)")

        let shots = Int(Self.duration / Self.interval)
        for i in 0..<shots {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * Self.interval) { [weak self] in
                guard let self else { return }
                let focus = self.focusedSession() ?? "-"
                let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
                self.queue.async {
                    let text = Self.snapshot(app, header: "time=\(Date()) focused=\(focus) front=\(front)")
                    try? text.write(to: dir.appendingPathComponent(String(format: "snap-%03d.txt", i)), atomically: true, encoding: .utf8)
                    if i == shots - 1 {
                        DispatchQueue.main.async {
                            self.running = false
                            DebugLog.write("probe: finished, \(shots) snapshots in \(dir.path)")
                        }
                    }
                }
            }
        }
        return agent == .claude
            ? "Probing Claude for \(Int(Self.duration)) s. Open a cloud thread now, send a prompt, and let it finish."
            : "Probing Codex for \(Int(Self.duration)) s. Start or open a cloud task now, and let it run to completion."
    }

    // MARK: Tree dump

    private static func snapshot(_ app: AXUIElement, header: String) -> String {
        var lines = [header]
        var budget = maxNodes
        var windows: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windows)
        for window in (windows as? [AXUIElement]) ?? [] {
            dump(window, depth: 0, into: &lines, budget: &budget)
        }
        if budget <= 0 { lines.append("… truncated at \(maxNodes) nodes") }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func dump(_ element: AXUIElement, depth: Int, into lines: inout [String], budget: inout Int) {
        guard budget > 0, depth < maxDepth else { return }
        budget -= 1
        var values: CFArray?
        AXUIElementCopyMultipleAttributeValues(element, attributes as CFArray, AXCopyMultipleAttributeOptions(), &values)
        let v = (values as? [Any]) ?? []
        func string(_ i: Int) -> String? {
            guard i < v.count else { return nil }
            if let s = v[i] as? String, !s.isEmpty { return clip(s) }
            if let list = v[i] as? [String], !list.isEmpty { return clip(list.joined(separator: " ")) }
            if let n = v[i] as? NSNumber { return n.stringValue }
            return nil
        }
        var parts = [String(repeating: " ", count: depth) + (string(0) ?? "?")]
        if let sub = string(1) { parts[0] += "[\(sub)]" }
        let labels = ["title", "desc", "value", "id", "dom", "class"]
        for (offset, label) in labels.enumerated() {
            if let s = string(offset + 2) { parts.append("\(label)=\"\(s)\"") }
        }
        lines.append(parts.joined(separator: " "))
        let children = (v.count > 8 ? v[8] as? [AXUIElement] : nil) ?? []
        for child in children { dump(child, depth: depth + 1, into: &lines, budget: &budget) }
    }

    private static func clip(_ s: String) -> String {
        let flat = s.replacingOccurrences(of: "\n", with: " ")
        return flat.count > 60 ? String(flat.prefix(60)) + "…" : flat
    }
}
