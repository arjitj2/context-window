# Context Window: working agreements

## Behavior documentation

- `docs/behavior.md` is the single source of truth for product behavior.
- Any change to behavior updates `docs/behavior.md` **in the same commit**.
- Write it in the **present tense**, describing how things work now. No changelog language ("now", "no longer", "changed to", "superseded", "previously", "v2"). History belongs in git, not in docs.
- `README.md` stays short (what it is, how to build and run, where things live) and links to `docs/behavior.md` instead of restating behavior.
- Design specs and implementation plans stay out of this repo. Never commit them: `docs/superpowers/` is gitignored.

## How work flows

- `main` is always releasable. Every change lands through a pull request into `main`.
- There is no hosted CI (macOS runners cost too much for this). Tests run locally: a pull request merges only after `swift test` passes on its branch, rebased on `origin/main`, on this Mac.
- Work is split into tasks, usually from a plan. Each task is done by one agent in **its own git worktree**, on its own branch cut from `main`, and ends in one pull request.
- Task agents run `swift test` (and `swift build`) before opening their pull request, put the test count in its description, and stop. They don't merge it. The coordinating session reviews it, re-runs `swift test` on the branch itself, merges, and starts the next task.
- If `main` moved while you worked, rebase on `origin/main` and re-run the tests before opening or updating the pull request.
- Keep a pull request to its task. Note anything else you spot in the pull request description instead of fixing it there.
- Releases follow `docs/releasing.md` (`scripts/release.sh`). The version number lives only in `Resources/Info.plist`: `release.sh` sets it, and the site reads it when it builds. Never write a version number into the site or the docs by hand; after a release, check the site shows the new one.

## Building and testing in a worktree

- `swift build` and `swift test` work in any worktree; build products stay in that worktree's `.build/`.
- `swift test` must pass before every commit.
- Keep the core logic in `ContextWindowCore` (or `ContextWindowGames`) and test it there with Swift Testing. The `ContextWindow` app target has no tests, so put decisions in Core and keep the app a thin layer over them.
- `scripts/build-app.sh` builds `build/Context Window.app` in the current worktree, signed with the Developer ID identity when available so macOS keeps the Accessibility grant across rebuilds. Building it is a fine check that the app target links.

## Running the app

The user runs a **daily copy** of Context Window from the main checkout: `~/repos/context-window/build/Context Window.app`. Only one full copy of Context Window can run at a time. Every copy shares the same `~/Library/Application Support/ContextWindow` (events, debug log, `bin/cw-hook`), the same hooks and the same ⌃⌥Space hotkey, and setting `HOME` doesn't separate them, because the app and `cw-hook` find the home folder from the user account.

- **Without stopping anything:** `swift test`, `--demo` (an isolated panel) and `--demo-window` (setup windows drawn to a PNG) never touch the daily copy. Use them when they can show the change.
- **To try a change for real** (hooks, Accessibility, focus, Enter), the daily copy has to make way for a **test copy**:
  1. Ask the user first. Quitting their daily copy needs their OK in this conversation, every time.
  2. Run `pgrep -fl "MacOS/ContextWindow"`. The path shows which copy is running: `~/repos/context-window/build/…` is the daily copy, and a path inside another worktree is **another agent's test copy**. Leave that one alone: tell the user, and wait or ask.
  3. Build the test copy in your worktree with `scripts/build-app.sh`. It's signed with the Developer ID, so the Accessibility grant carries over. An ad-hoc signed copy can't read other apps' windows.
  4. Stop the daily copy with `kill <pid>` (not `pkill` or `killall`, which would also stop other worktrees' test copies).
  5. Start `<worktree>/build/Context Window.app/Contents/MacOS/ContextWindow` in the background and note its PID. Watch `~/Library/Application Support/ContextWindow/debug.log`.
  6. To try a new build, stop the test copy by its PID, run `scripts/build-app.sh` again, and start it again.
- **Handing back:** the daily copy runs again whenever no test needs the machine.
  - If the change isn't merged yet, or won't be: stop your test copy by its PID and start the daily copy as it is, with `open ~/repos/context-window/build/Context\ Window.app`. Don't rebuild it.
  - After a merge: stop your test copy, then in the main checkout pull `main`, build it (`scripts/build-app.sh`, or `scripts/release.sh` when releasing, which builds the same folder) and `open` it. Never rebuild `~/repos/context-window/build` while the daily copy is running: replacing it under a running copy breaks Sparkle updates.
  - Before ending your turn or your task, check `pgrep -fl "MacOS/ContextWindow"` and leave the daily copy running, unless the user said to keep the test copy up.
- **Several worktrees at once:** only one of them runs a test copy at a time. The others test with `swift test` and `--demo`, or wait. When your test is done, hand back to the daily copy rather than starting another worktree's build: that worktree's agent starts its own. Rebuilding the daily copy after merges is the coordinating session's job, not a task agent's.
- The app target has no tests, so a launch crash shows up only when it runs: run it under `lldb` for the backtrace.
