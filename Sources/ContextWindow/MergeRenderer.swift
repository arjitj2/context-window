import AppKit
import ContextWindowGames

/// Draws Merge (the 4×4 board and its header) inside the game area. All decisions live in `MergeGame`.
struct MergeRenderer {
    static let cellSize: CGFloat = 44
    static let gap: CGFloat = 5
    static let boardSize = CGFloat(MergeBoard.size) * cellSize + CGFloat(MergeBoard.size + 1) * gap
    /// Height of the game area while Merge is up: the board plus a little room.
    static let areaHeight: CGFloat = boardSize + 10

    let area: NSRect

    var boardRect: NSRect {
        NSRect(x: (area.midX - Self.boardSize / 2).rounded(), y: (area.midY - Self.boardSize / 2).rounded(),
               width: Self.boardSize, height: Self.boardSize)
    }

    func drawHeader(_ game: MergeGame, left: NSPoint, rightX: CGFloat) {
        if game.confirmingAbandon {
            text(MergeText.abandonPrompt, at: left, size: 12, weight: .semibold, color: .systemOrange)
            return
        }
        text(MergeText.title, at: left, size: 12, weight: .semibold)
        text(MergeText.headerRight(score: game.board.score, best: game.best), at: NSPoint(x: rightX, y: left.y),
             size: 12, weight: .regular, alignRight: true)
    }

    func draw(_ game: MergeGame, isKey: Bool) {
        let over = game.isOver
        let dim: CGFloat? = game.confirmingAbandon ? 0.35 : over ? 0.45 : nil
        let context = NSGraphicsContext.current?.cgContext
        if let dim {
            context?.setAlpha(dim)
            context?.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        drawBoard(game.board)
        if dim != nil {
            context?.endTransparencyLayer()
            context?.setAlpha(1)
        }
        if over, isKey { drawPrompt("\(MergeText.noMoves) · x new game", centeredAt: NSPoint(x: area.midX, y: area.midY)) }
    }

    private func drawBoard(_ board: MergeBoard) {
        let b = boardRect
        NSColor.black.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: b, xRadius: 6, yRadius: 6).fill()
        for i in 0..<MergeBoard.cellCount {
            let row = i / MergeBoard.size, col = i % MergeBoard.size
            let r = NSRect(x: b.minX + Self.gap + CGFloat(col) * (Self.cellSize + Self.gap),
                           y: b.maxY - CGFloat(row + 1) * (Self.cellSize + Self.gap),
                           width: Self.cellSize, height: Self.cellSize)
            let value = board.cells[i]
            Self.fill(for: value).setFill()
            NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4).fill()
            guard value > 0 else { continue }
            let digits = String(value).count
            let size: CGFloat = digits <= 2 ? 18 : digits == 3 ? 15 : digits == 4 ? 12 : 10
            text(String(value), at: NSPoint(x: r.midX, y: r.midY), size: size, weight: .bold,
                 color: value <= 4 ? .labelColor : NSColor.black.withAlphaComponent(0.78), centered: true)
        }
    }

    /// Empty cells and the two small tiles are greys; from 8 up each doubling gets the next colour, in the same
    /// calm tones as the rest of the panel, ending in gold at 2048 and beyond.
    private static let ramp: [NSColor] = [
        NSColor(srgbRed: 0.90, green: 0.70, blue: 0.40, alpha: 1),   // 8 amber
        NSColor(srgbRed: 0.95, green: 0.58, blue: 0.30, alpha: 1),   // 16 orange
        NSColor(srgbRed: 0.93, green: 0.48, blue: 0.42, alpha: 1),   // 32 coral
        NSColor(srgbRed: 0.90, green: 0.38, blue: 0.40, alpha: 1),   // 64 red
        NSColor(srgbRed: 0.72, green: 0.62, blue: 0.90, alpha: 1),   // 128 lavender
        NSColor(srgbRed: 0.49, green: 0.70, blue: 0.95, alpha: 1),   // 256 blue
        NSColor(srgbRed: 0.43, green: 0.78, blue: 0.76, alpha: 1),   // 512 teal
        NSColor(srgbRed: 0.53, green: 0.80, blue: 0.55, alpha: 1),   // 1024 green
        NSColor(srgbRed: 0.98, green: 0.82, blue: 0.35, alpha: 1),   // 2048+ gold
    ]

    private static func fill(for value: Int) -> NSColor {
        switch value {
        case 0: return NSColor.white.withAlphaComponent(0.05)
        case 2: return NSColor.white.withAlphaComponent(0.14)
        case 4: return NSColor.white.withAlphaComponent(0.24)
        default:
            let step = value.trailingZeroBitCount - 3   // 8 → 0
            return ramp[min(max(step, 0), ramp.count - 1)]
        }
    }

    /// A short line on a dark rounded backing, readable over the board.
    private func drawPrompt(_ string: String, centeredAt center: NSPoint) {
        let attributes = attrs(size: 13, weight: .semibold, color: .labelColor)
        let size = (string as NSString).size(withAttributes: attributes)
        let pill = NSRect(x: center.x - size.width / 2 - 14, y: center.y - size.height / 2 - 8,
                          width: size.width + 28, height: size.height + 16)
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: pill, xRadius: 8, yRadius: 8).fill()
        text(string, at: center, size: 13, weight: .semibold, centered: true)
    }

    // MARK: Text

    private func attrs(size: CGFloat, weight: NSFont.Weight, color: NSColor) -> [NSAttributedString.Key: Any] {
        [.font: Fonts.mono(size, weight), .foregroundColor: color]
    }

    private func text(_ string: String, at point: NSPoint, size: CGFloat, weight: NSFont.Weight, color: NSColor = .labelColor,
                      centered: Bool = false, alignRight: Bool = false) {
        let attributes = attrs(size: size, weight: weight, color: color)
        let measured = (string as NSString).size(withAttributes: attributes)
        var p = point
        if centered { p = NSPoint(x: point.x - measured.width / 2, y: point.y - measured.height / 2) }
        if alignRight { p.x -= measured.width }
        (string as NSString).draw(at: p, withAttributes: attributes)
    }
}
