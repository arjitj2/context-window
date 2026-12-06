import Foundation

/// One line of a diff, as the Connect window shows it.
public enum DiffLine: Equatable, Sendable {
    case same(String)
    case added(String)
    case removed(String)
    /// A run of unchanged lines left out, with how many.
    case skipped(Int)
}

/// A line-by-line diff (longest common subsequence), for previewing a settings file change.
public enum LineDiff {
    /// The lines of `new` against `old`, keeping `context` unchanged lines around each change and folding
    /// longer unchanged runs into `.skipped`.
    public static func lines(old: String, new: String, context: Int = 2) -> [DiffLine] {
        collapse(full(old: split(old), new: split(new)), context: context)
    }

    static func split(_ text: String) -> [String] {
        var lines = text.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    static func full(old: [String], new: [String]) -> [DiffLine] {
        let n = old.count, m = new.count
        // lcs[i][j]: length of the longest common subsequence of old[i...] and new[j...].
        var lcs = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                lcs[i][j] = old[i] == new[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
            }
        }
        var out: [DiffLine] = []
        var i = 0, j = 0
        while i < n || j < m {
            if i < n, j < m, old[i] == new[j] {
                out.append(.same(old[i])); i += 1; j += 1
            } else if i < n, j == m || lcs[i + 1][j] >= lcs[i][j + 1] {
                out.append(.removed(old[i])); i += 1  // removals first, as diffs usually show them
            } else {
                out.append(.added(new[j])); j += 1
            }
        }
        return out
    }

    static func collapse(_ lines: [DiffLine], context: Int) -> [DiffLine] {
        let changed = lines.indices.filter { if case .same = lines[$0] { return false } else { return true } }
        guard !changed.isEmpty else { return lines.isEmpty ? [] : [.skipped(lines.count)] }
        var keep = Set<Int>()
        for index in changed {
            for k in max(0, index - context)...min(lines.count - 1, index + context) { keep.insert(k) }
        }
        var out: [DiffLine] = []
        var skipped = 0
        for (index, line) in lines.enumerated() {
            if keep.contains(index) {
                if skipped > 0 { out.append(.skipped(skipped)); skipped = 0 }
                out.append(line)
            } else {
                skipped += 1
            }
        }
        if skipped > 0 { out.append(.skipped(skipped)) }
        return out
    }
}
