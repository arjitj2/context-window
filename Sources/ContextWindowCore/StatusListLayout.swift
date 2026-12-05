/// Height of the status list under the game: one line per row (plus "… +N more"), then the key hints.
/// The panel grows and shrinks with it, so there's never empty space under a short list.
public enum StatusListLayout {
    public static let maxRows = 3
    public static let rowHeight = 15.0
    /// Space from the top edge to the first row, and from the last row down past the hint line.
    public static let topInset = 20.0
    public static let bottomInset = 26.0

    public static func lines(rows: Int, hidden: Int) -> Int {
        max(rows, 1) + (hidden > 0 ? 1 : 0)
    }

    public static func height(lines: Int) -> Double {
        topInset + Double(max(lines, 1) - 1) * rowHeight + bottomInset
    }
}
