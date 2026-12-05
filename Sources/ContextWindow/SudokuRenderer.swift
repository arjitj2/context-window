import AppKit
import ContextWindowGames

/// Draws Sudoku (the board or the level picker, and its header) inside the game area, and tells which
/// cell or picker row a click hit. All decisions about what happens live in `SudokuGame`.
struct SudokuRenderer {
    static let cellSize: CGFloat = 23
    static let boardSide: CGFloat = cellSize * 9
    /// Height of the game area while Sudoku is up: the board plus a little room above and below.
    static let areaHeight: CGFloat = boardSide + 10
    private static let rowHeight: CGFloat = 22

    /// The game area (between the header and the game's keys line), in view coordinates (y up).
    let area: NSRect

    var boardRect: NSRect {
        NSRect(x: (area.midX - Self.boardSide / 2).rounded(), y: (area.midY - Self.boardSide / 2).rounded(),
               width: Self.boardSide, height: Self.boardSide)
    }

    // MARK: Hit testing

    func cell(at point: NSPoint) -> Int? {
        let b = boardRect
        guard b.contains(point) else { return nil }
        let col = min(8, Int((point.x - b.minX) / Self.cellSize))
        let row = min(8, Int((b.maxY - point.y) / Self.cellSize))
        return row * 9 + col
    }

    func level(at point: NSPoint, justSolved: SolveSummary?) -> SudokuLevel? {
        pickerLayout(justSolved: justSolved).rows.first { $0.rect.contains(point) }?.level
    }

    // MARK: Drawing

    func drawHeader(_ game: SudokuGame, left: NSPoint, rightX: CGFloat) {
        if game.session.screen == .confirmingAbandon {
            text(SudokuText.abandonPrompt, at: left, size: 12, weight: .semibold, color: .systemOrange)
            return
        }
        text(SudokuText.title, at: left, size: 12, weight: .semibold)
        let right = SudokuText.headerRight(game.session, totalSolved: game.store.totalSolved)
        text(right, at: NSPoint(x: rightX, y: left.y), size: 12, weight: .regular, alignRight: true)
    }

    func draw(_ game: SudokuGame, isKey: Bool) {
        let session = game.session
        if let board = session.board {
            let dim = session.screen == .confirmingAbandon
            if dim {
                NSGraphicsContext.current?.cgContext.setAlpha(0.35)
                NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
            }
            drawBoard(board, highlight: session.highlightedCells, showCursor: isKey)
            if dim {
                NSGraphicsContext.current?.cgContext.endTransparencyLayer()
                NSGraphicsContext.current?.cgContext.setAlpha(1)
            }
        } else if case .picker(let justSolved) = session.screen {
            drawPicker(game, justSolved: justSolved)
        }
    }

    private func cellRect(_ i: Int) -> NSRect {
        let b = boardRect
        return NSRect(x: b.minX + CGFloat(i % 9) * Self.cellSize, y: b.maxY - CGFloat(i / 9 + 1) * Self.cellSize,
                      width: Self.cellSize, height: Self.cellSize)
    }

    private func drawBoard(_ board: SudokuBoard, highlight: Set<Int>, showCursor: Bool) {
        let b = boardRect
        NSColor.black.withAlphaComponent(0.12).setFill()
        b.fill()

        // Where the hint says to look: a faint warm wash, under the cursor's shading.
        NSColor.systemYellow.withAlphaComponent(0.14).setFill()
        for i in highlight { cellRect(i).fill() }

        if showCursor {
            let row = board.cursor / 9, col = board.cursor % 9, box = (row / 3) * 3 + col / 3
            NSColor.white.withAlphaComponent(0.07).setFill()
            for i in 0..<81 where i / 9 == row || i % 9 == col || ((i / 9) / 3) * 3 + (i % 9) / 3 == box {
                cellRect(i).fill()
            }
        }

        // Thin lines between cells, heavier ones around each 3×3 box.
        for k in 0...9 {
            let heavy = k % 3 == 0
            (heavy ? NSColor.labelColor.withAlphaComponent(0.55) : NSColor.labelColor.withAlphaComponent(0.15)).setFill()
            let w: CGFloat = heavy ? 2 : 1
            let offset = CGFloat(k) * Self.cellSize - w / 2
            NSRect(x: b.minX + offset, y: b.minY - 1, width: w, height: b.height + 2).fill()
            NSRect(x: b.minX - 1, y: b.maxY - offset - w, width: b.width + 2, height: w).fill()
        }

        let clashes = board.clashes
        for i in 0..<81 {
            let r = cellRect(i)
            let value = board.value(at: i)
            if value != 0 {
                let clue = board.isClue(i)
                let color: NSColor = clue ? .labelColor : clashes.contains(i) ? .systemRed : .systemBlue
                text("\(value)", at: NSPoint(x: r.midX, y: r.midY), size: 14, weight: clue ? .bold : .regular,
                     color: color, centered: true)
            } else {
                let sub = Self.cellSize / 3
                for mark in board.marks(at: i) {
                    let p = NSPoint(x: r.minX + (CGFloat((mark - 1) % 3) + 0.5) * sub,
                                    y: r.maxY - (CGFloat((mark - 1) / 3) + 0.5) * sub)
                    text("\(mark)", at: p, size: 7, weight: .regular, color: .secondaryLabelColor, centered: true)
                }
            }
        }

        if showCursor {
            NSColor.controlAccentColor.setStroke()
            let outline = NSBezierPath(rect: cellRect(board.cursor).insetBy(dx: 1, dy: 1))
            outline.lineWidth = 2
            outline.stroke()
        }
    }

    // MARK: Picker

    private struct PickerLayout {
        var solvedY: CGFloat?
        var questionY: CGFloat
        var rows: [(level: SudokuLevel, rect: NSRect)]
        var blockX: CGFloat
    }

    private static let blockWidth: CGFloat = 260

    private func pickerLayout(justSolved: SolveSummary?) -> PickerLayout {
        let lines = (justSolved == nil ? 1 : 2) + 1 + SudokuLevel.allCases.count   // one blank line before the rows
        var y = area.midY + CGFloat(lines) * Self.rowHeight / 2 - Self.rowHeight
        var solvedY: CGFloat?
        if justSolved != nil {
            solvedY = y
            y -= Self.rowHeight
        }
        let questionY = y
        y -= Self.rowHeight * 2
        let blockX = (area.midX - Self.blockWidth / 2).rounded()
        var rows: [(SudokuLevel, NSRect)] = []
        for level in SudokuLevel.allCases {
            rows.append((level, NSRect(x: blockX - 6, y: y, width: Self.blockWidth + 12, height: Self.rowHeight)))
            y -= Self.rowHeight
        }
        return PickerLayout(solvedY: solvedY, questionY: questionY, rows: rows, blockX: blockX)
    }

    private func drawPicker(_ game: SudokuGame, justSolved: SolveSummary?) {
        let layout = pickerLayout(justSolved: justSolved)
        if let summary = justSolved, let y = layout.solvedY {
            text(SudokuText.solvedLine(summary), at: NSPoint(x: area.midX, y: y + Self.rowHeight / 2), size: 13,
                 weight: .semibold, color: .systemGreen, centered: true)
        }
        text(SudokuText.nextPuzzle, at: NSPoint(x: area.midX, y: layout.questionY + Self.rowHeight / 2), size: 13,
             weight: .semibold, centered: true)
        for row in layout.rows {
            let ready = game.isReady(row.level)
            let line = SudokuText.pickerRow(row.level, stats: game.store.stats(row.level), ready: ready)
            let midY = row.rect.midY
            let attributes = attrs(size: 12, weight: .regular, color: ready ? .labelColor : .secondaryLabelColor)
            let height = (line as NSString).size(withAttributes: attributes).height
            (line as NSString).draw(at: NSPoint(x: layout.blockX, y: midY - height / 2), withAttributes: attributes)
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
