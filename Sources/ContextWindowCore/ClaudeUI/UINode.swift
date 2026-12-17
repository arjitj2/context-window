import Foundation

/// One element of an accessibility tree, flattened in pre-order with its depth.
public struct UINode: Equatable, Sendable {
    public var depth: Int
    public var role: String
    public var subrole: String?
    public var title: String?
    public var desc: String?
    public var value: String?
    public var dom: String?
    public var cls: String?
    /// A link's target (AXURL).
    public var url: String?

    public init(depth: Int, role: String, subrole: String? = nil, title: String? = nil, desc: String? = nil,
                value: String? = nil, dom: String? = nil, cls: String? = nil, url: String? = nil) {
        self.depth = depth
        self.role = role
        self.subrole = subrole
        self.title = title
        self.desc = desc
        self.value = value
        self.dom = dom
        self.cls = cls
        self.url = url
    }

    /// Parses the probe's text format: one node per line, indented by depth,
    /// `Role[Subrole] title="…" desc="…" value="…" id="…" dom="…" class="…"`. The first line is a header.
    public static func parseProbeText(_ text: String) -> [UINode] {
        var nodes: [UINode] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: true).dropFirst() {
            let depth = line.prefix { $0 == " " }.count
            let body = line.dropFirst(depth)
            guard let roleToken = body.split(separator: " ", maxSplits: 1).first else { continue }
            var node = UINode(depth: depth, role: String(roleToken))
            if let open = roleToken.firstIndex(of: "["), roleToken.hasSuffix("]") {
                node.role = String(roleToken[..<open])
                node.subrole = String(roleToken[roleToken.index(after: open)..<roleToken.index(before: roleToken.endIndex)])
            }
            for (key, value) in attributes(String(body)) {
                switch key {
                case "title": node.title = value
                case "desc": node.desc = value
                case "value": node.value = value
                case "dom": node.dom = value
                case "class": node.cls = value
                case "url": node.url = value
                default: break
                }
            }
            nodes.append(node)
        }
        return nodes
    }

    private static func attributes(_ s: String) -> [(String, String)] {
        let regex = try! NSRegularExpression(pattern: #"(\w+)="([^"]*)""#)
        let range = NSRange(s.startIndex..., in: s)
        return regex.matches(in: s, range: range).compactMap { m in
            guard let k = Range(m.range(at: 1), in: s), let v = Range(m.range(at: 2), in: s) else { return nil }
            return (String(s[k]), String(s[v]))
        }
    }
}

extension Array where Element == UINode {
    /// Indices of the descendants of the node at `index` (pre-order, deeper than it, until the next sibling).
    func descendants(of index: Int) -> ArraySlice<UINode> {
        let depth = self[index].depth
        var end = index + 1
        while end < count, self[end].depth > depth { end += 1 }
        return self[(index + 1)..<end]
    }
}
