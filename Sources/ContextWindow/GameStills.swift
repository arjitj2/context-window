import AppKit
import ContextWindowGames

/// `ContextWindow --demo --demo-still <game> --at <seconds> --out <file.png>`: one game's board alone, as
/// the panel draws it, at 2x, for the site's games catalog (`scripts/render-game-stills.sh`).
///
/// Shows no window. The arcade games run on a fixed clock (1/fps s steps, 60 by default) from their usual
/// fixed seeds, with Space tapped at `--taps 0.2,0.9` and held over `--holds 0.2-0.5`, or pressed by the
/// game's autopilot with `--autopilot 1`, so the same arguments always give the same picture; it prints
/// "over" if the run ended before `--at`. With `--frames <dir>` (and `--from <seconds>`) instead of `--out`,
/// an arcade game is written as a clip: one numbered PNG (`00000.png`, …) per step from `--from` to `--at`
/// (`scripts/render-game-clips.sh`). The board games are set up
/// in a scripted position from fixed seeds: Sudoku part filled with a few pencil marks, Minesweeper part
/// opened with two flags, Chess with the piece to move picked up, Merge 90 slides in. `--game-list 1` draws the
/// list of games (what a held Tab opens) over the game, with `--highlight <game>` highlighting another game in it.
/// Their files live in a temporary folder.
/// For Merge, `--slide-at <seconds>` slides once more and draws that slide's animation that far in.
enum GameStills {
    /// Renders the still and returns what to print, or nil if it couldn't.
    static func render(arguments: [String: String], tempDir: URL) -> String? {
        guard let name = arguments["--demo-still"] else { return nil }
        let out = arguments["--out"], frames = arguments["--frames"].map { URL(fileURLWithPath: $0) }
        guard out != nil || frames != nil else { return nil }
        let at = arguments["--at"].flatMap(Double.init) ?? 0
        let from = arguments["--from"].flatMap(Double.init) ?? 0
        let fps = arguments["--fps"].flatMap(Double.init) ?? 60

        let sudoku = SudokuGame(store: SudokuStore(file: tempDir.appendingPathComponent("sudoku.json"))) { _ in }
        let minesweeper = MinesweeperGame(store: MinesweeperStore(file: tempDir.appendingPathComponent("minesweeper.json"))) { _ in }
        let chess = ChessGame(store: ChessStore(file: tempDir.appendingPathComponent("chess.json"))) { $0.first }
        let merge = MergeGame(store: MergeStore(file: tempDir.appendingPathComponent("merge.json")), seed: 1)
        let gameView = GameView(frame: .zero, boards: [SudokuPanelBoard(sudoku), MinesweeperPanelBoard(minesweeper), ChessPanelBoard(chess),
                                                       MergePanelBoard(merge)])
        gameView.forcePlaying = true
        guard let title = ["Runner", "Stacker", "Flap", "Cave", "Orbit", "Meter", "Flip", RailwayRunners.title, LittleFeathers.title, SpiralDrop.title, ScribbleHop.title, JaywalkAvenue.title,
                           SudokuGame.title, MinesweeperGame.title, ChessGame.title, MergeGame.title].first(where: { Self.key($0) == Self.key(name) }),
              gameView.show(title) else { return nil }

        // The panel at the current game's height with no status list under it; only the game is kept. It's made
        // at the first picture, once a board game is set up (its height depends on what's on it).
        var content: DemoPanelView?
        func picture() -> Data? {
            if content == nil {
                let panel = DemoPanelView(frame: NSRect(x: 0, y: 0, width: GamePanel.width, height: gameView.gameAreaHeight))
                panel.appearance = NSAppearance(named: .darkAqua)
                gameView.stripHeight = 0
                gameView.frame = panel.bounds
                panel.addSubview(gameView)
                content = panel
            }
            // The list of games can be wider than the game's own drawing: show the whole game area for it.
            let rect = arguments.keys.contains("--game-list") ? gameView.gameRect : gameView.gameDrawingRect
            return content.flatMap { DemoPanelView.png(of: $0, rect: rect) }
        }

        var note = ""
        var written = 0
        let now = Date()
        switch title {
        case SudokuGame.title: setUpSudoku(sudoku, now: now)
        case MergeGame.title: setUpMerge(merge, slideAt: arguments["--slide-at"].flatMap(Double.init))
        case MinesweeperGame.title: setUpMinesweeper(minesweeper, now: now)
        case ChessGame.title:
            guard let url = Bundle.main.url(forResource: "chess-puzzles", withExtension: "txt"),
                  let set = try? ChessPuzzleSet(contentsOf: url) else { return nil }
            setUpChess(chess, puzzles: set, now: now)
        default:
            let taps = numbers(arguments["--taps"]).map { ($0, $0) }
            let holds = strings(arguments["--holds"]).compactMap(range)
            if arguments.keys.contains("--autopilot") { gameView.autopilot = Autopilot.drive }
            if let frames {
                try? FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
                let first = Int((from * fps).rounded())
                play(gameView, presses: taps + holds, until: at, fps: fps) { frame in
                    guard frame >= first, let png = picture() else { return }
                    try? png.write(to: frames.appendingPathComponent(String(format: "%05d.png", frame - first)))
                    written += 1
                }
            } else {
                play(gameView, presses: taps + holds, until: at, fps: fps)
            }
            if gameView.currentIsOver { note = "over" }
        }

        if arguments.keys.contains("--game-list") {
            let highlight = arguments["--highlight"].flatMap { h in gameView.titles.first { Self.key($0) == Self.key(h) } }
            gameView.showGameList(highlighting: highlight)
        }

        if let frames {
            guard written > 0 else { return nil }
            return "wrote \(written) frames to \(frames.path)" + (note.isEmpty ? "" : " (\(note))")
        }
        guard let out, let png = picture() else { return nil }
        do {
            try png.write(to: URL(fileURLWithPath: out))
        } catch {
            return nil
        }
        return "wrote \(out)" + (note.isEmpty ? "" : " (\(note))")
    }

    // MARK: Arcade games

    /// Runs the current game from the start to `end` in steps of 1/fps, holding Space over each press's span
    /// (a tap's span is empty: pressed and let go in the same step). `drawn(n)` is called after step n,
    /// with the game n + 1 steps in.
    private static func play(_ gameView: GameView, presses: [(Double, Double)], until end: Double, fps: Double,
                             drawn: (Int) -> Void = { _ in }) {
        let dt = 1 / fps
        var held = false
        for frame in 0..<Int((end * fps).rounded()) {
            let t = Double(frame) * dt
            let window = t..<(t + dt)
            for (start, stop) in presses where window.contains(start) {
                gameView.pressCurrentGame()
                held = true
                if stop <= start { gameView.releaseCurrentGame(); held = false }
            }
            if held, presses.contains(where: { $0.1 > $0.0 && window.contains($0.1) }) {
                gameView.releaseCurrentGame()
                held = false
            }
            gameView.advance(by: dt)
            drawn(frame)
        }
    }

    /// A game's name as the command line gives it: any case, spaces and dashes left out ("railwayrunners").
    private static func key(_ name: String) -> String {
        name.lowercased().filter { $0 != " " && $0 != "-" }
    }

    private static func strings(_ value: String?) -> [String] {
        value?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } ?? []
    }

    private static func numbers(_ value: String?) -> [Double] { strings(value).compactMap(Double.init) }

    private static func range(_ text: String) -> (Double, Double)? {
        let parts = text.split(separator: "-").compactMap { Double($0) }
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }

    // MARK: Board games

    /// An easy puzzle with about a third of its empty cells filled and pencil marks in three more.
    private static func setUpSudoku(_ game: SudokuGame, now: Date) {
        guard let puzzle = (UInt64(1)...20).lazy.compactMap({ SudokuGenerator.make(level: .easy, seed: $0) }).first else { return }
        game.puzzleMade(puzzle, for: .easy, now: now)
        game.click(level: .easy, now: now)
        let empty = (0..<81).filter { puzzle.clues[$0] == 0 }
        for (n, cell) in empty.enumerated() where n % 3 == 1 {
            game.handle(.click(cell: cell), now: now)
            game.handle(.digit(puzzle.solution[cell]), now: now)
        }
        let unfilled = empty.enumerated().filter { $0.offset % 3 != 1 }.map(\.element)
        for cell in unfilled.prefix(9).enumerated().filter({ $0.offset % 3 == 0 }).map(\.element) {
            game.handle(.click(cell: cell), now: now)
            let answer = puzzle.solution[cell]
            for digit in [answer, answer % 9 + 1, (answer + 3) % 9 + 1] { game.handle(.mark(digit), now: now) }
        }
        if let cursor = unfilled.dropFirst(10).first { game.handle(.click(cell: cursor), now: now) }
    }

    /// An easy board opened at its marked start, with flags on two of the mines next to what's open.
    private static func setUpMinesweeper(_ game: MinesweeperGame, now: Date) {
        guard let puzzle = (UInt64(1)...50).lazy.compactMap({ MinesweeperGenerator.make(level: .easy, seed: $0) }).first else { return }
        game.boardMade(puzzle, for: .easy, now: now)
        game.click(level: .easy, now: now)
        game.click(cell: puzzle.start, flag: false, now: now)
        guard let board = game.session.board else { return }
        let field = board.field
        func neighbors(_ i: Int) -> [Int] {
            let r = i / field.cols, c = i % field.cols
            var cells: [Int] = []
            for row in max(0, r - 1)...min(field.rows - 1, r + 1) {
                for col in max(0, c - 1)...min(field.cols - 1, c + 1) where row != r || col != c {
                    cells.append(row * field.cols + col)
                }
            }
            return cells
        }
        let bordering = field.mines.filter { neighbors($0).contains(where: board.isOpen) }.sorted()
        for mine in bordering.prefix(2) { game.click(cell: mine, flag: true, now: now) }
    }

    /// A game some way in: 90 slides, mostly down and left as a steady player keeps the big tiles in a corner.
    /// With `slideAt`, one more slide (the first of down, left, right, up that moves) shown `slideAt` seconds in.
    private static func setUpMerge(_ game: MergeGame, slideAt: Double?) {
        let order: [MergeDirection] = [.down, .left, .down, .left, .right, .down, .left, .up]
        for n in 0..<90 where !game.isOver {
            game.handle(.slide(order[n % order.count]))
        }
        game.advanceAnimation(by: MergeAnimation.duration)
        guard let slideAt,
              let direction = [MergeDirection.down, .left, .right, .up].first(where: { game.board.slid($0) != nil }) else { return }
        game.handle(.slide(direction))
        game.advanceAnimation(by: slideAt)
    }

    /// The first easy puzzle, after the opponent's opening move, with the piece to move picked up.
    private static func setUpChess(_ game: ChessGame, puzzles: ChessPuzzleSet, now: Date) {
        game.puzzlesLoaded(puzzles)
        game.click(level: .easy, now: now)
        game.tick(1, now: now.addingTimeInterval(1))   // the opponent's move
        if let move = game.session.board?.expected { game.click(square: move.from, now: now.addingTimeInterval(1)) }
    }
}
