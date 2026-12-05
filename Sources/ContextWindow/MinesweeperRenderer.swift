import AppKit
import ContextWindowGames

/// Draws Minesweeper (the board or the level picker, and its header) inside the game area, and tells
/// which cell or picker row a click hit. All decisions about what happens live in `MinesweeperGame`.
struct MinesweeperRenderer {
    /// 16 columns of 20 pt (hard) make a 320 pt board, inside the panel's 336 pt game area.
    static let cellSize: CGFloat = 20
    private static let maxRows = MinesweeperLevel.allCases.map(\.rows).max() ?? 12
    /// Height of the game area while Minesweeper is up: the tallest board plus a little room, the same
    /// for every level so the panel doesn't change size between boards.
    static let areaHeight: CGFloat = CGFloat(maxRows) * cellSize + 10
    private static let rowHeight: CGFloat = 22

    let area: NSRect

    func boardRect(for board: MinesweeperBoard?) -> NSRect {
        guard let board else { return .zero }
        let w = CGFloat(board.field.cols) * Self.cellSize, h = CGFloat(board.field.rows) * Self.cellSize
        return NSRect(x: (area.midX - w / 2).rounded(), y: (area.midY - h / 2).rounded(), width: w, height: h)
    }

    // MARK: Hit testing

    func cell(at point: NSPoint, board: MinesweeperBoard) -> Int? {
        let b = boardRect(for: board)
        guard b.contains(point) else { return nil }
        let col = min(board.field.cols - 1, Int((point.x - b.minX) / Self.cellSize))
        let row = min(board.field.rows - 1, Int((b.maxY - point.y) / Self.cellSize))
        return row * board.field.cols + col
    }

    /// The picker row under `point`, while the picker is up (on its own, or laid over the board after a mine).
    func level(at point: NSPoint, session: MinesweeperSession) -> MinesweeperLevel? {
        guard let headline = Self.pickerHeadline(session) else { return nil }
        return pickerLayout(headline: headline).rows.first { $0.rect.contains(point) }?.level
    }

    // MARK: Drawing

    func drawHeader(_ game: MinesweeperGame, left: NSPoint, rightX: CGFloat) {
        if game.session.screen == .confirmingAbandon {
            text(MinesweeperText.abandonPrompt, at: left, size: 12, weight: .semibold, color: .systemOrange)
            return
        }
        text(MinesweeperText.title, at: left, size: 12, weight: .semibold)
        let right = MinesweeperText.headerRight(game.session, totalWon: game.store.totalWon)
        text(right, at: NSPoint(x: rightX, y: left.y), size: 12, weight: .regular, alignRight: true)
    }

    func draw(_ game: MinesweeperGame, isKey: Bool) {
        let session = game.session
        let lost = session.screen == .lost
        if let board = session.board {
            // Dimmed during an abandon confirmation, and after a mine, under the picker card.
            let dim: CGFloat? = session.screen == .confirmingAbandon ? 0.35 : lost ? 0.5 : nil
            let context = NSGraphicsContext.current?.cgContext
            if let dim {
                context?.setAlpha(dim)
                context?.beginTransparencyLayer(auxiliaryInfo: nil)
            }
            drawBoard(board, lost: lost, showCursor: isKey && !lost)
            if dim != nil {
                context?.endTransparencyLayer()
                context?.setAlpha(1)
            }
        }
        if let headline = Self.pickerHeadline(session) {
            drawPicker(game, headline: headline, overBoard: lost)
        }
    }

    private func cellRect(_ i: Int, in b: NSRect, cols: Int) -> NSRect {
        NSRect(x: b.minX + CGFloat(i % cols) * Self.cellSize, y: b.maxY - CGFloat(i / cols + 1) * Self.cellSize,
               width: Self.cellSize, height: Self.cellSize)
    }

    /// Calm number colours that stay readable on the dark panel.
    private static let numberColors: [NSColor] = [
        .clear,
        NSColor(srgbRed: 0.49, green: 0.70, blue: 0.95, alpha: 1),   // 1 blue
        NSColor(srgbRed: 0.53, green: 0.80, blue: 0.55, alpha: 1),   // 2 green
        NSColor(srgbRed: 0.93, green: 0.55, blue: 0.48, alpha: 1),   // 3 coral
        NSColor(srgbRed: 0.72, green: 0.62, blue: 0.90, alpha: 1),   // 4 lavender
        NSColor(srgbRed: 0.90, green: 0.70, blue: 0.40, alpha: 1),   // 5 amber
        NSColor(srgbRed: 0.43, green: 0.78, blue: 0.76, alpha: 1),   // 6 teal
        NSColor(white: 0.85, alpha: 1),                              // 7
        NSColor(white: 0.62, alpha: 1),                              // 8
    ]

    private func drawBoard(_ board: MinesweeperBoard, lost: Bool, showCursor: Bool) {
        let b = boardRect(for: board)
        let field = board.field, cols = field.cols
        NSColor.black.withAlphaComponent(0.12).setFill()
        b.fill()

        if showCursor {
            // The cursor's row and column, lightly shaded, as on Sudoku.
            let row = board.cursor / cols, col = board.cursor % cols
            NSColor.white.withAlphaComponent(0.05).setFill()
            NSRect(x: b.minX, y: b.maxY - CGFloat(row + 1) * Self.cellSize, width: b.width, height: Self.cellSize).fill()
            NSRect(x: b.minX + CGFloat(col) * Self.cellSize, y: b.minY, width: Self.cellSize, height: b.height).fill()
        }

        for i in 0..<field.cellCount {
            let r = cellRect(i, in: b, cols: cols)
            let tile = r.insetBy(dx: 1, dy: 1)
            if board.isOpen(i) {
                // Open: flat and darker, with its number.
                NSColor.black.withAlphaComponent(0.22).setFill()
                NSBezierPath(roundedRect: tile, xRadius: 2, yRadius: 2).fill()
                let n = field.number(at: i)
                if n > 0 {
                    text("\(n)", at: NSPoint(x: r.midX, y: r.midY), size: 12, weight: .bold, color: Self.numberColors[n], centered: true)
                }
                continue
            }
            if lost, i == board.exploded {
                NSColor.systemRed.withAlphaComponent(0.55).setFill()
                NSBezierPath(roundedRect: tile, xRadius: 2, yRadius: 2).fill()
            } else {
                // Closed: slightly raised, lighter, with a highlight along the top edge.
                NSColor.white.withAlphaComponent(board.showsStart && i == board.puzzle.start ? 0.10 : 0.13).setFill()
                NSBezierPath(roundedRect: tile, xRadius: 2, yRadius: 2).fill()
                NSColor.white.withAlphaComponent(0.07).setFill()
                NSRect(x: tile.minX + 1, y: tile.maxY - 2, width: tile.width - 2, height: 1).fill()
            }
            if board.showsStart, i == board.puzzle.start {
                // The cell to open first: a soft accent ring.
                NSColor.controlAccentColor.withAlphaComponent(0.55).setStroke()
                let ring = NSBezierPath(ovalIn: NSRect(x: r.midX - 4.5, y: r.midY - 4.5, width: 9, height: 9))
                ring.lineWidth = 1.5
                ring.stroke()
            }
            let mine = field.isMine(i)
            if lost, mine, !board.isFlagged(i) {
                drawMine(in: r)
            } else if board.isFlagged(i) {
                drawFlag(in: r)
                if lost, !mine { drawCross(in: r) }   // a flag on a safe cell, shown once the board is over
            }
        }

        if showCursor {
            NSColor.controlAccentColor.setStroke()
            let outline = NSBezierPath(rect: cellRect(board.cursor, in: b, cols: cols).insetBy(dx: 1, dy: 1))
            outline.lineWidth = 2
            outline.stroke()
        }
    }

    /// A small accent pennant on a short pole.
    private func drawFlag(in r: NSRect) {
        NSColor.labelColor.withAlphaComponent(0.7).setFill()
        NSRect(x: r.midX - 2, y: r.midY - 5, width: 1.5, height: 10).fill()
        NSColor.systemOrange.setFill()
        let pennant = NSBezierPath()
        pennant.move(to: NSPoint(x: r.midX - 0.5, y: r.midY + 5))
        pennant.line(to: NSPoint(x: r.midX + 5, y: r.midY + 2.5))
        pennant.line(to: NSPoint(x: r.midX - 0.5, y: r.midY))
        pennant.close()
        pennant.fill()
    }

    private func drawMine(in r: NSRect) {
        NSColor.labelColor.withAlphaComponent(0.85).setFill()
        NSBezierPath(ovalIn: NSRect(x: r.midX - 4, y: r.midY - 4, width: 8, height: 8)).fill()
        let spikes = NSBezierPath()
        spikes.move(to: NSPoint(x: r.midX - 6, y: r.midY)); spikes.line(to: NSPoint(x: r.midX + 6, y: r.midY))
        spikes.move(to: NSPoint(x: r.midX, y: r.midY - 6)); spikes.line(to: NSPoint(x: r.midX, y: r.midY + 6))
        spikes.lineWidth = 1.5
        NSColor.labelColor.withAlphaComponent(0.85).setStroke()
        spikes.stroke()
    }

    private func drawCross(in r: NSRect) {
        let cross = NSBezierPath()
        cross.move(to: NSPoint(x: r.minX + 4, y: r.minY + 4)); cross.line(to: NSPoint(x: r.maxX - 4, y: r.maxY - 4))
        cross.move(to: NSPoint(x: r.minX + 4, y: r.maxY - 4)); cross.line(to: NSPoint(x: r.maxX - 4, y: r.minY + 4))
        cross.lineWidth = 1.5
        NSColor.systemRed.setStroke()
        cross.stroke()
    }

    // MARK: Picker

    /// The line above "Next board?": the clear just made, "Boom." after a mine, or none.
    private enum PickerHeadline: Equatable {
        case none
        case won(MinesweeperWin)
        case boom
    }

    /// The picker's headline, or nil when the picker isn't up.
    private static func pickerHeadline(_ session: MinesweeperSession) -> PickerHeadline? {
        switch session.screen {
        case .picker(let justWon): justWon.map(PickerHeadline.won) ?? PickerHeadline.none
        case .lost: .boom
        case .playing, .confirmingAbandon: nil
        }
    }

    private struct PickerLayout {
        var headlineY: CGFloat?
        var questionY: CGFloat
        var rows: [(level: MinesweeperLevel, rect: NSRect)]
        var blockX: CGFloat
    }

    private static let blockWidth: CGFloat = 260

    private func pickerLayout(headline: PickerHeadline) -> PickerLayout {
        let lines = (headline == .none ? 1 : 2) + 1 + MinesweeperLevel.allCases.count
        var y = area.midY + CGFloat(lines) * Self.rowHeight / 2 - Self.rowHeight
        var headlineY: CGFloat?
        if headline != .none {
            headlineY = y
            y -= Self.rowHeight
        }
        let questionY = y
        y -= Self.rowHeight * 2
        let blockX = (area.midX - Self.blockWidth / 2).rounded()
        var rows: [(MinesweeperLevel, NSRect)] = []
        for level in MinesweeperLevel.allCases {
            rows.append((level, NSRect(x: blockX - 6, y: y, width: Self.blockWidth + 12, height: Self.rowHeight)))
            y -= Self.rowHeight
        }
        return PickerLayout(headlineY: headlineY, questionY: questionY, rows: rows, blockX: blockX)
    }

    /// `overBoard`: drawn on a see-through card over the board left by a mine.
    private func drawPicker(_ game: MinesweeperGame, headline: PickerHeadline, overBoard: Bool) {
        let layout = pickerLayout(headline: headline)
        if overBoard, let last = layout.rows.last {
            let top = (layout.headlineY ?? layout.questionY) + Self.rowHeight
            let card = NSRect(x: layout.blockX - 18, y: last.rect.minY - 10,
                              width: Self.blockWidth + 36, height: top - last.rect.minY + 20)
            let shape = NSBezierPath(roundedRect: card, xRadius: 8, yRadius: 8)
            NSColor.black.withAlphaComponent(0.55).setFill()
            shape.fill()
            NSColor.white.withAlphaComponent(0.12).setStroke()
            shape.lineWidth = 1
            shape.stroke()
        }
        if let y = layout.headlineY {
            let center = NSPoint(x: area.midX, y: y + Self.rowHeight / 2)
            switch headline {
            case .won(let win):
                text(MinesweeperText.wonLine(win, best: game.store.stats(win.level).best), at: center,
                     size: 13, weight: .semibold, color: .systemGreen, centered: true)
            case .boom:
                text(MinesweeperText.boom, at: center, size: 13, weight: .semibold, color: .systemRed, centered: true)
            case .none:
                break
            }
        }
        text(MinesweeperText.nextBoard, at: NSPoint(x: area.midX, y: layout.questionY + Self.rowHeight / 2), size: 13,
             weight: .semibold, centered: true)
        for row in layout.rows {
            let ready = game.isReady(row.level)
            let line = MinesweeperText.pickerRow(row.level, stats: game.store.stats(row.level), ready: ready)
            let attributes = attrs(size: 12, weight: .regular, color: ready ? .labelColor : .secondaryLabelColor)
            let height = (line as NSString).size(withAttributes: attributes).height
            (line as NSString).draw(at: NSPoint(x: layout.blockX, y: row.rect.midY - height / 2), withAttributes: attributes)
        }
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
