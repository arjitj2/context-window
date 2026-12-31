import Foundation

/// Reads a few top-level fields of a large JSON object without parsing the rest, which is most of the cost:
/// the other values are only scanned to find where they end.
enum JSONFields {
    /// The fields among `keys` that are present. nil when `data` isn't one complete JSON object
    /// (what's inside a skipped value isn't checked).
    static func read(_ keys: Set<String>, from data: Data) -> [String: Any]? {
        let wanted = keys.map { (key: $0, bytes: Array($0.utf8)) }
        return data.withUnsafeBytes { buffer in
            var scanner = Scanner(bytes: buffer)
            var fields: [String: Any] = [:]
            guard scanner.take("{") else { return nil }
            if !scanner.take("}") {
                repeat {
                    guard scanner.take("\""), let name = scanner.restOfString(), scanner.take(":"),
                          let value = scanner.value() else { return nil }
                    guard let key = wanted.first(where: { $0.bytes.elementsEqual(buffer[name]) })?.key else { continue }
                    guard let parsed = try? JSONSerialization.jsonObject(with: Data(buffer[value]), options: .fragmentsAllowed)
                    else { return nil }
                    fields[key] = parsed
                } while scanner.take(",")
                guard scanner.take("}") else { return nil }
            }
            return scanner.isAtEnd() ? fields : nil
        }
    }

    private struct Scanner {
        let bytes: UnsafeRawBufferPointer
        var position = 0

        init(bytes: UnsafeRawBufferPointer) { self.bytes = bytes }

        mutating func skipSpace() {
            while position < bytes.count, [0x20, 0x0A, 0x0D, 0x09].contains(bytes[position]) { position += 1 }
        }

        mutating func isAtEnd() -> Bool {
            skipSpace()
            return position == bytes.count
        }

        /// Moves past `character` if it comes next.
        mutating func take(_ character: Unicode.Scalar) -> Bool {
            skipSpace()
            guard position < bytes.count, bytes[position] == UInt8(ascii: character) else { return false }
            position += 1
            return true
        }

        /// From just after an opening quote to past the closing one. Returns what's between them.
        mutating func restOfString() -> Range<Int>? {
            let start = position
            while position < bytes.count {
                switch bytes[position] {
                case UInt8(ascii: "\\"): position += 2
                case UInt8(ascii: "\""):
                    position += 1
                    return start..<(position - 1)
                default: position += 1
                }
            }
            return nil
        }

        /// Moves past one value, up to the comma or brace that ends it.
        mutating func value() -> Range<Int>? {
            let start = position
            var depth = 0
            while position < bytes.count {
                switch bytes[position] {
                case UInt8(ascii: "\""):
                    position += 1
                    guard restOfString() != nil else { return nil }
                    continue
                case UInt8(ascii: "{"), UInt8(ascii: "["): depth += 1
                case UInt8(ascii: "}"), UInt8(ascii: "]"):
                    if depth == 0 { return start..<position }
                    depth -= 1
                case UInt8(ascii: ","):
                    if depth == 0 { return start..<position }
                default: break
                }
                position += 1
            }
            return nil
        }
    }
}
