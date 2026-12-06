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

## Building and testing in a worktree

- `swift build` and `swift test` work in any worktree; build products stay in that worktree's `.build/`.
- `swift test` must pass before every commit.
- Keep the core logic in `ContextWindowCore` (or `ContextWindowGames`) and test it there with Swift Testing. The `ContextWindow` app target has no tests, so put decisions in Core and keep the app a thin layer over them.
- `scripts/build-app.sh` builds `build/Context Window.app` in the current worktree, signed with the Developer ID identity when available so macOS keeps the Accessibility grant across rebuilds. Building it is a fine check that the app target links.

## Running the app

- Don't launch, quit or replace the copy of Context Window you use day to day (no `open`, `pkill` or `killall` on it). To see a change running, start a temporary copy from your worktree (`.build/debug/ContextWindow`, or `--demo` for an isolated panel) and stop it by its PID. The app target has no tests, so a launch crash shows up only here: run it under `lldb` for the backtrace.
