# Context Window: working agreements

## Behavior documentation

- `docs/behavior.md` is the single source of truth for product behavior.
- Any change to behavior updates `docs/behavior.md` **in the same commit**.
- Write it in the **present tense**, describing how things work now. No changelog language ("now", "no longer", "changed to", "superseded", "previously", "v2"). History belongs in git, not in docs.
- `README.md` stays short (what it is, how to build and run, where things live) and links to `docs/behavior.md` instead of restating behavior.
- Design specs and implementation plans are kept out of this repo, in a private notes repo checked out beside it (`../context-window-notes`, with `superpowers/specs/` and `superpowers/plans/`). They're dated records of how decisions were made, not current behavior. Never commit them here: `docs/superpowers/` is gitignored.

## How work flows

- `main` is always releasable. Every change lands through a pull request into `main`.
- There is no hosted CI (macOS runners cost too much for this). Tests run locally: a pull request merges only after `swift test` passes on its branch, rebased on `origin/main`, on this Mac.
- Work is split into tasks, usually from a plan in the notes repo. Each task is done by one agent in **its own git worktree**, on its own branch cut from `main`, and ends in one pull request.
- Task agents run `swift test` (and `swift build`) before opening their pull request, put the test count in its description, and stop. They don't merge it. The coordinating session reviews it, re-runs `swift test` on the branch itself, merges, and starts the next task.
- If `main` moved while you worked, rebase on `origin/main` and re-run the tests before opening or updating the pull request.
- Keep a pull request to its task. Note anything else you spot in the pull request description instead of fixing it there.

## Building and testing in a worktree

- `swift build` and `swift test` work in any worktree; build products stay in that worktree's `.build/`.
- `swift test` must pass before every commit.
- Keep the core logic in `ContextWindowCore` (or `ContextWindowGames`) and test it there with Swift Testing. The `ContextWindow` app target has no tests, so put decisions in Core and keep the app a thin layer over them.
- `scripts/build-app.sh` builds `build/Context Window.app` in the current worktree, signed with the Developer ID identity when available so macOS keeps the Accessibility grant across rebuilds. Building it is a fine check that the app target links.

## Running the app

- The user runs one copy of Context Window, built from `main`. **Task agents never launch, quit or replace it** (no `open`, `pkill`, or `killall` on it), since that interrupts the user and a build from an unmerged branch would show unreviewed behavior.
- If a task needs a look at the running app, say so in the pull request; the coordinating session runs it after merging.
- The coordinating session restarts the app after merging into `main`: `scripts/build-app.sh`, then `pkill -x ContextWindow` (the process is named `ContextWindow`, not `Context Window`), then `open "build/Context Window.app"`. It tells the user first ("Restarting Context Window now with …"), then checks the app is still running about 10 seconds later (`pgrep -x ContextWindow`). The app target has no tests, so a launch crash shows up only here: if it isn't running, run `.build/debug/ContextWindow` under `lldb` for the backtrace, and fix it before anything else.
