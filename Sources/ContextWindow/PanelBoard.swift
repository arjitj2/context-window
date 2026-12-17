import AppKit
import ContextWindowGames

/// Which mouse button a click on a board used.
enum BoardClick {
    case left
    /// A left click with ⌃ held.
    case controlLeft
    case right
}

/// A board game as the panel shows it: the game's logic (`BoardGame`) plus how to draw it
/// and what a click on it does. `GameView` drives every board game through this, after the
/// arcade games in the rotation.
protocol PanelBoard: AnyObject {
    var game: any BoardGame { get }
    /// Height of the game area (between the header and the keys line) while this board is up.
    var areaHeight: CGFloat { get }
    func drawHeader(left: NSPoint, rightX: CGFloat)
    /// Draws the board or picker in the game area. `isKey`: the panel has the keyboard.
    func draw(in area: NSRect, isKey: Bool)
    /// What a click at `point` does, or nil if it hits nothing of the board's (the panel drags instead).
    /// The panel takes the keyboard before running it.
    func clickAction(at point: NSPoint, in area: NSRect, button: BoardClick) -> ((Date) -> Void)?
}

final class SudokuPanelBoard: PanelBoard {
    let sudoku: SudokuGame
    init(_ sudoku: SudokuGame) { self.sudoku = sudoku }

    var game: any BoardGame { sudoku }
    var areaHeight: CGFloat { SudokuRenderer.areaHeight }

    func drawHeader(left: NSPoint, rightX: CGFloat) {
        SudokuRenderer(area: .zero).drawHeader(sudoku, left: left, rightX: rightX)
    }

    func draw(in area: NSRect, isKey: Bool) {
        SudokuRenderer(area: area).draw(sudoku, isKey: isKey)
    }

    func clickAction(at point: NSPoint, in area: NSRect, button: BoardClick) -> ((Date) -> Void)? {
        guard button != .right else { return nil }
        let renderer = SudokuRenderer(area: area)
        if sudoku.session.board != nil, let cell = renderer.cell(at: point) {
            return { [sudoku] now in sudoku.click(cell: cell, now: now) }
        }
        if case .picker(let justSolved) = sudoku.session.screen, let level = renderer.level(at: point, justSolved: justSolved) {
            return { [sudoku] now in sudoku.click(level: level, now: now) }
        }
        return nil
    }
}

final class MinesweeperPanelBoard: PanelBoard {
    let minesweeper: MinesweeperGame
    init(_ minesweeper: MinesweeperGame) { self.minesweeper = minesweeper }

    var game: any BoardGame { minesweeper }
    var areaHeight: CGFloat { MinesweeperRenderer.areaHeight }

    func drawHeader(left: NSPoint, rightX: CGFloat) {
        MinesweeperRenderer(area: .zero).drawHeader(minesweeper, left: left, rightX: rightX)
    }

    func draw(in area: NSRect, isKey: Bool) {
        MinesweeperRenderer(area: area).draw(minesweeper, isKey: isKey)
    }

    func clickAction(at point: NSPoint, in area: NSRect, button: BoardClick) -> ((Date) -> Void)? {
        let renderer = MinesweeperRenderer(area: area)
        let session = minesweeper.session
        // A picker row starts its level, on the picker or on the picker card laid over the board after a mine.
        if button != .right, let level = renderer.level(at: point, session: session) {
            return { [minesweeper] now in minesweeper.click(level: level, now: now) }
        }
        if session.screen == .lost {
            // After a mine, a click elsewhere on the board takes it away, leaving the picker, like any key.
            guard renderer.boardRect(for: session.board).contains(point) else { return nil }
            return { [minesweeper] now in minesweeper.dismissLoss(now: now) }
        }
        if let board = session.board, let cell = renderer.cell(at: point, board: board) {
            return { [minesweeper] now in minesweeper.click(cell: cell, flag: button != .left, now: now) }
        }
        return nil
    }
}

final class ChessPanelBoard: PanelBoard {
    let chess: ChessGame
    init(_ chess: ChessGame) { self.chess = chess }

    var game: any BoardGame { chess }
    var areaHeight: CGFloat { ChessRenderer.areaHeight }

    func drawHeader(left: NSPoint, rightX: CGFloat) {
        ChessRenderer(area: .zero).drawHeader(chess, left: left, rightX: rightX)
    }

    func draw(in area: NSRect, isKey: Bool) {
        ChessRenderer(area: area).draw(chess, isKey: isKey)
    }

    /// Click a piece, then its target. On the solved board, a click goes on to the next puzzle.
    func clickAction(at point: NSPoint, in area: NSRect, button: BoardClick) -> ((Date) -> Void)? {
        guard button != .right else { return nil }
        let renderer = ChessRenderer(area: area)
        if let board = chess.session.board, let square = renderer.square(at: point, flipped: board.flipped) {
            return { [chess] now in chess.click(square: square, now: now) }
        }
        if chess.session.screen == .picker, let level = renderer.level(at: point) {
            return { [chess] now in chess.click(level: level, now: now) }
        }
        return nil
    }
}

final class MergePanelBoard: PanelBoard {
    let merge: MergeGame
    init(_ merge: MergeGame) { self.merge = merge }

    var game: any BoardGame { merge }
    var areaHeight: CGFloat { MergeRenderer.areaHeight }

    func drawHeader(left: NSPoint, rightX: CGFloat) {
        MergeRenderer(area: .zero).drawHeader(merge, left: left, rightX: rightX)
    }

    func draw(in area: NSRect, isKey: Bool) {
        MergeRenderer(area: area).draw(merge, isKey: isKey)
    }

    /// Merge is played with the arrows only: a click never plays a move.
    func clickAction(at point: NSPoint, in area: NSRect, button: BoardClick) -> ((Date) -> Void)? { nil }
}
