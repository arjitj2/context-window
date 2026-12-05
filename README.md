# Context Window

A tiny keyboard-only game that slides into the corner of your Mac while your coding agent works, so you stay put instead of drifting to another tab. When a conversation is ready for you, one key takes you straight back to it.

Works with **Claude Desktop** (local and cloud Code threads) and **Codex Desktop** (local threads and cloud tasks).

**How it behaves:** [`docs/behavior.md`](docs/behavior.md) covers when the game appears and hides, the keys, which conversations it sees, and what it stores.

## Build and run

Needs Xcode command line tools (Swift 6).

```bash
scripts/build-app.sh
open "build/Context Window.app"
```

On first launch it offers to **Connect to Claude Code**, which adds hooks to `~/.claude/settings.json` after showing you the exact change. For cloud threads, open the menu bar icon (a window with its corner filled in) and choose **Settings ▸ Turn on cloud threads…** and grant Accessibility.

> Context Window relies on undocumented internals of Claude Desktop and Codex: their logs, session files, window structure and `claude://` / `codex://` links. An app update can break any of these.

## Where things live

`~/Library/Application Support/ContextWindow/`:
- `config.json`: settings (menu bar icon → Settings ▸ Edit config file…)
- `games.json`: last game, best scores, recent runs
- `debug.log`: what Context Window saw and decided. Start here when the game didn't show up when you expected.

## In this repo

- `Sources/`, `Tests/`: the app (Swift package).
- `site/`: the landing site at [contextwindow.arjit.me](https://contextwindow.arjit.me) and the update feed (`site/public/appcast.xml`). See [`site/README.md`](site/README.md).
- `docs/releasing.md`: how releases are built and published. DMGs are attached to [GitHub Releases](https://github.com/arjitj2/context-window/releases).

## Tests

```bash
swift test
```
