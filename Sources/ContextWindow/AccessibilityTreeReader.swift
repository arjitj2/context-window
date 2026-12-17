import AppKit
import ApplicationServices
import ContextWindowCore

/// Reads one app's accessibility tree about once a second (off the main thread) and hands the flattened
/// nodes to `onTree`. Used for Claude Desktop, Codex and Antigravity, whose cloud threads run no hooks or logs
/// on this Mac. Needs the Accessibility permission. Only reads, except `pressNode`, used when the user presses ↩.
final class AccessibilityTreeReader {
    static let interval: TimeInterval = 1
    private static let maxNodes = 15_000
    private static let maxDepth = 70
    private static let attributes = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute,
        "AXDOMIdentifier", "AXDOMClassList", kAXChildrenAttribute, "AXURL",
    ] as [CFString]

    let bundleID: String
    /// Whether to ask Electron for its full tree (AXManualAccessibility). Antigravity exposes its page without
    /// it, and its window list breaks when it's set, so it's off there.
    let enablesFullTree: Bool
    var onTree: (([UINode]) -> Void)?
    var onTrustChange: ((Bool) -> Void)?

    private let queue: DispatchQueue
    private var timer: Timer?
    private var enabledPID: pid_t?
    private var reading = false
    private var lastElements: [AXUIElement] = []
    private var lastTrusted: Bool?

    init(bundleID: String, enablesFullTree: Bool = true) {
        self.bundleID = bundleID
        self.enablesFullTree = enablesFullTree
        queue = DispatchQueue(label: "ContextWindow.AXReader.\(bundleID)")
    }

    var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows macOS's Accessibility prompt if not yet granted. Returns whether it's granted now.
    @discardableResult
    func requestPermission() -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in self?.tick() }
    }

    /// Presses the element at `index` in the latest read (e.g. a sidebar row), bringing the app forward.
    func pressNode(at index: Int) -> Bool {
        guard index < lastElements.count else { return false }
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.activate()
        return AXUIElementPerformAction(lastElements[index], kAXPressAction as CFString) == .success
    }

    private func tick() {
        let trusted = isTrusted
        if trusted != lastTrusted {
            lastTrusted = trusted
            onTrustChange?(trusted)
        }
        guard !reading, trusted, let target = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else { return }
        let pid = target.processIdentifier
        let app = AXUIElementCreateApplication(pid)
        if enablesFullTree, enabledPID != pid {
            // Electron only builds its accessibility tree when an assistive app asks for it.
            AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            enabledPID = pid
        }
        reading = true
        queue.async { [weak self] in
            var nodes: [UINode] = []
            var elements: [AXUIElement] = []
            Self.read(app, into: &nodes, elements: &elements)
            DispatchQueue.main.async {
                guard let self else { return }
                self.reading = false
                self.lastElements = elements
                self.onTree?(nodes)
            }
        }
    }

    private static func read(_ app: AXUIElement, into nodes: inout [UINode], elements: inout [AXUIElement]) {
        var windows: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windows)
        var budget = maxNodes
        for window in (windows as? [AXUIElement]) ?? [] {
            walk(window, depth: 0, nodes: &nodes, elements: &elements, budget: &budget)
        }
    }

    private static func walk(_ element: AXUIElement, depth: Int, nodes: inout [UINode], elements: inout [AXUIElement], budget: inout Int) {
        guard budget > 0, depth < maxDepth else { return }
        budget -= 1
        var values: CFArray?
        AXUIElementCopyMultipleAttributeValues(element, attributes as CFArray, AXCopyMultipleAttributeOptions(), &values)
        let v = (values as? [Any]) ?? []
        func string(_ i: Int) -> String? {
            guard i < v.count else { return nil }
            if let s = v[i] as? String { return s }
            if let list = v[i] as? [String] { return list.joined(separator: " ") }
            return nil
        }
        let url = v.count > 8 ? (v[8] as? URL)?.absoluteString : nil
        nodes.append(UINode(depth: depth, role: string(0) ?? "?", subrole: string(1), title: string(2), desc: string(3),
                            value: string(4), dom: string(5), cls: string(6), url: url))
        elements.append(element)
        for child in (v.count > 7 ? v[7] as? [AXUIElement] : nil) ?? [] {
            walk(child, depth: depth + 1, nodes: &nodes, elements: &elements, budget: &budget)
        }
    }
}
