<p align="center">
  <img src="Resources/brand/logo-512.png" alt="Context Window logo" width="128" height="128">
</p>

<h1 align="center">Context Window</h1>

<p align="center">A free macOS menu bar app that gives you a tiny keyboard game while your coding agent works, and one key back when it's done.</p>

Your agent takes two minutes. Your "quick check" of X and Slack takes twenty. Context Window keeps you in context while your agent does its work.

<p align="center"><img src="docs/media/demo.gif" alt="The Context Window panel: Runner playing above a list of agent threads, one of which finishes" width="480"></p>

## Download

Get it from [contextwindow.arjit.me](https://contextwindow.arjit.me), or download the latest DMG directly:
[ContextWindow.dmg](https://github.com/arjitj2/context-window/releases/latest/download/ContextWindow.dmg)

Requires macOS 14 or later, on Apple silicon or Intel. Context Window checks for updates once a day and asks before installing one.

If Context Window helps you stay in context, starring the repo helps other people find it.

## How it works

- Works with **Claude Desktop**, **Codex Desktop** and the **Antigravity** desktop app, for local and cloud (remote) conversations.
- **Game mode:** while an agent works on the thread you're looking at, a small game slides into a screen corner. Space to play.
- **Glance mode:** switch to another app (your browser, Slack, your editor) while agents work, and the panel shows only your threads: what's working, what's done, what needs you, and how long your agents have been waiting on you. Click a row to jump back. It never takes a key you're using. Settings can limit it to when something's ready, or turn it off.
- When the agent is ready, press Enter and you're back in that conversation.

[`docs/behavior.md`](docs/behavior.md) has the details: when the panel appears and hides, every key, and which conversations it sees.

## Games

Quick games, over within one wait:

- **Runner:** jump the obstacles as they speed up. Hold Space for a longer, floatier hang.
- **Stacker:** drop sliding blocks onto a tower. Whatever hangs over gets trimmed off.
- **Cave:** hold Space to rise, let go to sink, through a tunnel that slowly narrows.
- **Orbit:** a dot circles a ring and Space reverses it. Dodge the obstacles that appear on it.
- **Meter:** stop the sweeping needle inside the zone. Each hit makes the zone narrower.
- **Flip:** run along the floor or the ceiling. Space flips gravity.

Pocket classics, the kind you'd play on your phone:

- **Flap:** flap through the gaps.
- **Railway Runners:** run down three train tracks. ←/→ change lane to dodge trains, Space or ↑ jumps hurdles, ↓ rolls under gates, and ramps lead up onto train roofs that zigzag and fork across the lanes. Watch for oncoming trains.
- **Little Feathers:** a bird slides over rolling hills ahead of nightfall. Hold Space to dive down the slopes, let go on the way up to be thrown into the air, and land along a downslope for speed.
- **Spiral Drop:** hold ←/→ to turn a tower of rings so the bouncing ball drops through the gaps. Orange ends the run; three falls in a row smash the next ring.
- **Scribble Hop:** bounce up from platform to platform, holding ←/→ to steer and picking a side at each fork; the edges wrap around. Some platforms slide, crumble, vanish or burn away; shoot the bugs with Space (or land on them), dodge the holes, and springs throw you higher.
- **Jaywalk Avenue:** hop across an endless street, one cell at a time. → or Space hops forward, ←/↑/↓ hop back, up and down, past cars, onto drifting logs and over rails before the train comes, while the view keeps pushing you along.

Puzzles, a few moves per wait, kept as you left them:

- **Sudoku** (easy, medium, hard): every puzzle has one solution and is made on your Mac, with hints when you're stuck.
- **Minesweeper** (easy, medium, hard): no guessing needed; every board can be cleared by logic alone.
- **Chess puzzles** (easy, medium, hard): find the winning line in a position from a real game.
- **Merge**: slide numbered tiles with the arrows; equal tiles merge into their sum. Play until no move is left.

Tab switches games.

## Setup

Everything below is in the menu bar icon's menu (a small window outline with its bottom-right corner filled in).

- **First launch:** a Welcome window walks through the setup below and offers to open Context Window at login.
- **Claude Code threads:** from the Welcome window, or **Settings ▸ Connect to Claude Code…**, Context Window shows you the exact change it will make to `~/.claude/settings.json` before making it. It adds five hooks, backs up the old file, and never touches your other hooks.
- **Cloud threads** (Claude cloud threads, Codex cloud tasks and Antigravity remote conversations, optional): **Settings ▸ Turn on cloud threads…**, then grant the macOS Accessibility permission.
- **Codex:** nothing to set up. Context Window reads Codex's session logs. If you only use Codex, skip the Claude Code step.
- **Antigravity:** from the Welcome window, or **Settings ▸ Connect to Antigravity…**, Context Window shows you the one entry it adds to `~/.gemini/config/hooks.json` before adding it, and backs up the old file. Its hooks only report; they never allow, block or change what the agent does.

## Privacy

- Reads Claude's, Codex's and Antigravity's logs and local files on your Mac, to know when an agent is working, done or needs you.
- With cloud threads on, reads the window structure of Claude, Codex and Antigravity (through Accessibility) to see which conversation you're on. It never takes screenshots or recordings.
- Never sends your prompts, code or conversations anywhere.
- The only network requests are a daily update check to `contextwindow.arjit.me` and, when you choose to install an update, its download from `github.com`.
- Everything it stores stays in `~/Library/Application Support/ContextWindow`.

Details: [What it stores](docs/behavior.md#what-it-stores) and [Updates](docs/behavior.md#updates).

## Heads-up

Context Window relies on undocumented internals of Claude Desktop, Codex and Antigravity: their logs, session files and databases, window structure and `claude://` / `codex://` links. An update to any of them can break it. If something stops working, please [report it](#report-a-problem).

## Uninstall

1. Menu bar icon ▸ **Settings ▸ Disconnect from Claude Code**, and **Disconnect from Antigravity** if you connected it (each removes only Context Window's hooks).
2. Quit Context Window.
3. Delete `Context Window.app` from Applications.
4. Optionally, delete `~/Library/Application Support/ContextWindow` to remove your settings, scores and logs.

## Build from source

Needs the Xcode command line tools (Swift 6).

```bash
swift build
```

```bash
swift test
```

```bash
scripts/build-app.sh
```

That last one builds `build/Context Window.app`. Maintainers: releases are covered in [`docs/releasing.md`](docs/releasing.md). The landing site lives in [`site/`](site/README.md).

## Report a problem

Open an issue on [GitHub](https://github.com/arjitj2/context-window/issues), or use **Report a problem…** in the menu bar icon's menu, which fills in your Context Window and macOS versions. `~/Library/Application Support/ContextWindow/debug.log` records what Context Window saw and decided, and helps when the panel didn't show up when you expected.

## License

[MIT](LICENSE).
