import Foundation

/// Reads lines appended to a file since the last call. Holds back a trailing partial line
/// until its newline arrives, and starts over if the file shrinks.
public final class LineTailer {
    public let url: URL
    private var offset: UInt64 = 0
    private var partial = Data()

    public init(url: URL, startAtEnd: Bool) {
        self.url = url
        if startAtEnd { offset = Self.size(of: url) ?? 0 }
    }

    public func readNewLines() -> [String] {
        guard let size = Self.size(of: url) else { return [] }
        if size < offset {
            offset = 0
            partial.removeAll()
        }
        guard size > offset, let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        try? handle.seek(toOffset: offset)
        let chunk = handle.readData(ofLength: Int(size - offset))
        offset += UInt64(chunk.count)
        partial.append(chunk)

        var lines: [String] = []
        while let newline = partial.firstIndex(of: 0x0A) {
            let lineData = partial[partial.startIndex..<newline]
            partial.removeSubrange(partial.startIndex...newline)
            if let line = String(data: lineData, encoding: .utf8), !line.isEmpty { lines.append(line) }
        }
        return lines
    }

    private static func size(of url: URL) -> UInt64? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? UInt64
    }
}
