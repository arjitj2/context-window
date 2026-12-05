import AppKit
import ContextWindowGames

/// Draws chess (the board or the level picker, and its header) inside the game area, and tells which
/// square or picker row a click hit. All decisions about what happens live in `ChessGame`.
struct ChessRenderer {
    static let squareSize: CGFloat = 28
    static let boardSide: CGFloat = squareSize * 8
    /// Room for the rank numbers left of the board and the file letters under it.
    private static let labelWidth: CGFloat = 12
    private static let labelHeight: CGFloat = 12
    /// The same game area height as Minesweeper's, so Tab doesn't resize the panel between board games.
    static let areaHeight: CGFloat = MinesweeperRenderer.areaHeight
    private static let rowHeight: CGFloat = 22

    let area: NSRect

    /// The 8×8 squares, centred in the area together with their labels.
    var boardRect: NSRect {
        let x = (area.midX - (Self.boardSide + Self.labelWidth) / 2 + Self.labelWidth).rounded()
        let y = (area.midY - (Self.boardSide + Self.labelHeight) / 2 + Self.labelHeight).rounded()
        return NSRect(x: x, y: y, width: Self.boardSide, height: Self.boardSide)
    }

    // MARK: Hit testing

    func square(at point: NSPoint, flipped: Bool) -> Int? {
        let b = boardRect
        guard b.contains(point) else { return nil }
        let col = min(7, Int((point.x - b.minX) / Self.squareSize))
        let row = min(7, Int((b.maxY - point.y) / Self.squareSize))
        return ChessBoard.square(row: row, col: col, flipped: flipped)
    }

    func level(at point: NSPoint) -> ChessLevel? {
        pickerLayout().rows.first { $0.rect.contains(point) }?.level
    }

    // MARK: Header

    func drawHeader(_ game: ChessGame, left: NSPoint, rightX: CGFloat) {
        let session = game.session
        if session.screen == .confirmingAbandon {
            text(ChessText.abandonPrompt, at: left, size: 12, weight: .semibold, color: .systemOrange)
            return
        }
        let titleWidth = text(ChessText.title, at: left, size: 12, weight: .semibold)
        let stats = session.board.map { game.store.stats($0.puzzle.level) } ?? ChessStats()
        let variants = ChessText.headerRight(session, stats: stats, totalPlayed: game.store.totalPlayed)
        let room = rightX - left.x - titleWidth - 16
        let right = variants.first { measure($0, size: 12, weight: .regular).width <= room } ?? variants.last ?? ""
        let color: NSColor
        switch session.screen {
        case .solved: color = .systemGreen
        default: color = session.feedback == .notIt ? .systemOrange : .labelColor
        }
        text(right, at: NSPoint(x: rightX, y: left.y), size: 12, weight: .regular, color: color, alignRight: true)
    }

    // MARK: Board

    func draw(_ game: ChessGame, isKey: Bool) {
        let session = game.session
        if let board = session.board {
            let dim = session.screen == .confirmingAbandon
            let context = NSGraphicsContext.current?.cgContext
            if dim {
                context?.setAlpha(0.35)
                context?.beginTransparencyLayer(auxiliaryInfo: nil)
            }
            drawBoard(board, highlight: session.highlightedSquares, showCursor: isKey && session.screen == .playing)
            if dim {
                context?.endTransparencyLayer()
                context?.setAlpha(1)
            }
        } else {
            drawPicker(game)
        }
    }

    private func squareRect(_ square: Int, flipped: Bool) -> NSRect {
        let b = boardRect
        let (row, col) = ChessBoard.screen(square, flipped: flipped)
        return NSRect(x: b.minX + CGFloat(col) * Self.squareSize, y: b.maxY - CGFloat(row + 1) * Self.squareSize,
                      width: Self.squareSize, height: Self.squareSize)
    }

    /// Muted slate squares that sit quietly on the dark panel.
    private static let lightSquare = NSColor(srgbRed: 0.52, green: 0.56, blue: 0.62, alpha: 1)
    private static let darkSquare = NSColor(srgbRed: 0.33, green: 0.37, blue: 0.43, alpha: 1)
    private static let lastMoveTint = NSColor(srgbRed: 0.85, green: 0.78, blue: 0.35, alpha: 0.32)
    private static let marker = NSColor.black.withAlphaComponent(0.32)

    private func drawBoard(_ board: ChessBoard, highlight: Set<Int>, showCursor: Bool) {
        let flipped = board.flipped
        let b = boardRect
        for square in 0..<64 {
            let light = (ChessSquare.file(square) + ChessSquare.rank(square)) % 2 == 1
            (light ? Self.lightSquare : Self.darkSquare).setFill()
            squareRect(square, flipped: flipped).fill()
        }

        if let last = board.lastMove {
            Self.lastMoveTint.setFill()
            for square in [last.from, last.to] { squareRect(square, flipped: flipped).fill(using: .sourceOver) }
        }
        if let king = board.checkedKing {
            NSColor.systemRed.withAlphaComponent(0.6).setFill()
            let r = squareRect(king, flipped: flipped)
            NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1)).fill()
        }
        // Where the hint says to look: the same warm wash as Sudoku's.
        NSColor.systemYellow.withAlphaComponent(0.3).setFill()
        for square in highlight { squareRect(square, flipped: flipped).fill(using: .sourceOver) }

        if showCursor {
            // The cursor's rank and file, lightly shaded, as on Sudoku.
            let (row, col) = ChessBoard.screen(board.cursor, flipped: flipped)
            NSColor.white.withAlphaComponent(0.07).setFill()
            NSRect(x: b.minX, y: b.maxY - CGFloat(row + 1) * Self.squareSize, width: b.width, height: Self.squareSize)
                .fill(using: .sourceOver)
            NSRect(x: b.minX + CGFloat(col) * Self.squareSize, y: b.minY, width: Self.squareSize, height: b.height)
                .fill(using: .sourceOver)
        }

        for square in 0..<64 {
            if let piece = board.position[square] { drawPiece(piece, in: squareRect(square, flipped: flipped)) }
        }

        // The picked-up piece's legal targets: dots on empty squares, rings on captures.
        Self.marker.setFill()
        Self.marker.setStroke()
        for target in board.targets {
            let r = squareRect(target, flipped: flipped)
            if board.position[target] != nil {
                let ring = NSBezierPath(ovalIn: r.insetBy(dx: 2, dy: 2))
                ring.lineWidth = 2.5
                ring.stroke()
            } else {
                NSBezierPath(ovalIn: NSRect(x: r.midX - 4, y: r.midY - 4, width: 8, height: 8)).fill()
            }
        }
        if let selected = board.selected {
            NSColor.white.withAlphaComponent(0.9).setStroke()
            let outline = NSBezierPath(rect: squareRect(selected, flipped: flipped).insetBy(dx: 1.5, dy: 1.5))
            outline.lineWidth = 2
            outline.stroke()
        }
        if showCursor {
            NSColor.controlAccentColor.setStroke()
            let outline = NSBezierPath(rect: squareRect(board.cursor, flipped: flipped).insetBy(dx: 1, dy: 1))
            outline.lineWidth = 2
            outline.stroke()
        }

        // Rank numbers down the left, file letters along the bottom, in screen order.
        let files = Array("abcdefgh")
        for i in 0..<8 {
            let rank = flipped ? i + 1 : 8 - i
            text("\(rank)", at: NSPoint(x: b.minX - Self.labelWidth / 2 - 1, y: b.maxY - (CGFloat(i) + 0.5) * Self.squareSize),
                 size: 9, weight: .regular, color: .tertiaryLabelColor, centered: true)
            let file = files[flipped ? 7 - i : i]
            text(String(file), at: NSPoint(x: b.minX + (CGFloat(i) + 0.5) * Self.squareSize, y: b.minY - Self.labelHeight / 2 - 1),
                 size: 9, weight: .regular, color: .tertiaryLabelColor, centered: true)
        }
    }

    /// Pieces are drawn from the outline chess glyphs of Apple Symbols (♔♕♖♗♘♙), turned into paths:
    /// the glyph's outermost contours filled solid in the body colour, then the whole glyph on top as
    /// its lines. White pieces are light with dark lines, black pieces dark with light lines, so either
    /// reads on either square. (Drawn as text, the filled glyphs' cut-outs make pieces look hollow.)
    private struct PieceShape {
        let silhouette: NSBezierPath
        let lines: NSBezierPath
    }

    private static let shapes: [ChessPieceKind: PieceShape] = {
        let font = (NSFont(name: "Apple Symbols", size: 29) ?? NSFont.systemFont(ofSize: 22)) as CTFont
        let scalars: [ChessPieceKind: UniChar] = [.king: 0x2654, .queen: 0x2655, .rook: 0x2656, .bishop: 0x2657, .knight: 0x2658, .pawn: 0x2659]
        var shapes: [ChessPieceKind: PieceShape] = [:]
        for (kind, scalar) in scalars {
            var char = scalar
            var glyph: CGGlyph = 0
            guard CTFontGetGlyphsForCharacters(font, &char, &glyph, 1), let path = CTFontCreatePathForGlyph(font, glyph, nil) else { continue }
            let contours = Self.contours(of: path)
            let silhouette = NSBezierPath(), lines = NSBezierPath()
            for (i, contour) in contours.enumerated() {
                lines.append(contour)
                let box = contour.bounds
                let enclosed = contours.enumerated().contains { j, other in j != i && other.bounds.contains(box) && other.bounds != box }
                if !enclosed { silhouette.append(contour) }
            }
            // Centre the piece on the origin.
            let box = lines.bounds
            let centre = AffineTransform(translationByX: -box.midX, byY: -box.midY)
            silhouette.transform(using: centre)
            lines.transform(using: centre)
            shapes[kind] = PieceShape(silhouette: silhouette, lines: lines)
        }
        return shapes
    }()

    /// The closed subpaths of `path`, each as its own bezier path.
    private static func contours(of path: CGPath) -> [NSBezierPath] {
        var result: [NSBezierPath] = []
        var current = NSBezierPath()
        path.applyWithBlock { element in
            let e = element.pointee
            switch e.type {
            case .moveToPoint:
                if !current.isEmpty { result.append(current) }
                current = NSBezierPath()
                current.move(to: e.points[0])
            case .addLineToPoint: current.line(to: e.points[0])
            case .addQuadCurveToPoint:
                let start = current.currentPoint, control = e.points[0], end = e.points[1]
                current.curve(to: end, controlPoint1: NSPoint(x: start.x + 2 / 3 * (control.x - start.x), y: start.y + 2 / 3 * (control.y - start.y)),
                              controlPoint2: NSPoint(x: end.x + 2 / 3 * (control.x - end.x), y: end.y + 2 / 3 * (control.y - end.y)))
            case .addCurveToPoint: current.curve(to: e.points[2], controlPoint1: e.points[0], controlPoint2: e.points[1])
            case .closeSubpath: current.close()
            @unknown default: break
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    private static let lightBody = NSColor(white: 0.96, alpha: 1)
    private static let darkBody = NSColor(white: 0.12, alpha: 1)
    private static let darkLine = NSColor(white: 0.08, alpha: 1)
    private static let lightLine = NSColor(white: 0.82, alpha: 1)

    private func drawPiece(_ piece: ChessPiece, in r: NSRect) {
        guard let shape = Self.shapes[piece.kind] else { return }
        let white = piece.color == .white
        let move = AffineTransform(translationByX: r.midX, byY: r.midY)
        let silhouette = shape.silhouette.copy() as! NSBezierPath, lines = shape.lines.copy() as! NSBezierPath
        silhouette.transform(using: move)
        lines.transform(using: move)
        (white ? Self.lightBody : Self.darkBody).setFill()
        silhouette.fill()
        (white ? Self.darkLine : Self.lightLine).setFill()
        lines.fill()
    }

    // MARK: Picker

    private struct PickerLayout {
        var questionY: CGFloat
        var rows: [(level: ChessLevel, rect: NSRect)]
        var blockX: CGFloat
    }

    private static let blockWidth: CGFloat = 280

    private func pickerLayout() -> PickerLayout {
        let lines = 2 + ChessLevel.allCases.count   // one blank line before the rows
        var y = area.midY + CGFloat(lines) * Self.rowHeight / 2 - Self.rowHeight
        let questionY = y
        y -= Self.rowHeight * 2
        let blockX = (area.midX - Self.blockWidth / 2).rounded()
        var rows: [(ChessLevel, NSRect)] = []
        for level in ChessLevel.allCases {
            rows.append((level, NSRect(x: blockX - 6, y: y, width: Self.blockWidth + 12, height: Self.rowHeight)))
            y -= Self.rowHeight
        }
        return PickerLayout(questionY: questionY, rows: rows, blockX: blockX)
    }

    private func drawPicker(_ game: ChessGame) {
        let layout = pickerLayout()
        text(ChessText.nextPuzzle, at: NSPoint(x: area.midX, y: layout.questionY + Self.rowHeight / 2), size: 13,
             weight: .semibold, centered: true)
        for row in layout.rows {
            let ready = game.isReady(row.level)
            let line = ChessText.pickerRow(row.level, stats: game.store.stats(row.level), ready: ready)
            let attributes = attrs(size: 12, weight: .regular, color: ready ? .labelColor : .secondaryLabelColor)
            let height = (line as NSString).size(withAttributes: attributes).height
            (line as NSString).draw(at: NSPoint(x: layout.blockX, y: row.rect.midY - height / 2), withAttributes: attributes)
        }
    }

    // MARK: Text

    private func attrs(size: CGFloat, weight: NSFont.Weight, color: NSColor) -> [NSAttributedString.Key: Any] {
        [.font: Fonts.mono(size, weight), .foregroundColor: color]
    }

    private func measure(_ string: String, size: CGFloat, weight: NSFont.Weight) -> NSSize {
        (string as NSString).size(withAttributes: attrs(size: size, weight: weight, color: .labelColor))
    }

    /// Draws `string` and returns its width.
    @discardableResult
    private func text(_ string: String, at point: NSPoint, size: CGFloat, weight: NSFont.Weight, color: NSColor = .labelColor,
                      centered: Bool = false, alignRight: Bool = false) -> CGFloat {
        let attributes = attrs(size: size, weight: weight, color: color)
        let measured = (string as NSString).size(withAttributes: attributes)
        var p = point
        if centered { p = NSPoint(x: point.x - measured.width / 2, y: point.y - measured.height / 2) }
        if alignRight { p.x -= measured.width }
        (string as NSString).draw(at: p, withAttributes: attributes)
        return measured.width
    }
}
