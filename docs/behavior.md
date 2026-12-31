# How Context Window behaves

This is the source of truth for what Context Window does. It describes current behavior in the present tense. When behavior changes, this file changes in the same commit.

## What it's for

When you send a prompt to a coding agent and wait, Context Window keeps you in your agentic workflow instead of drifting to another tab. On the thread you're waiting on, it offers a tiny keyboard-only game. Anywhere else, it shows a glance at your threads: what's working, what's done, what needs you, and how long your agents have been waiting on you. One key takes you straight back.

## Two modes

| You're… | Context Window shows |
|---|---|
| on a busy Claude, Codex or Antigravity thread | **Game mode**: a small game, with the status list under it |
| on a *different* Claude, Codex or Antigravity thread, including a new, empty one | nothing, since you're doing useful work there |
| in any other app (a browser, Slack, Messages, your editor…) | **Glance mode**: the status list alone, no game |

"The app you're in" is the one macOS reports in front. When macOS reports none (or only its login window, as it sometimes does for a while after an app launches), the app owning the topmost window counts instead.

The panel appears in a corner and never takes the keyboard on its own. Drag it by any spot that isn't a row, a board cell or a picker row to move it (while a board game is dimmed, a click on the board takes the keyboard instead); it stays where you drop it while it's up, and appears in its corner again the next time. The **×** in its top-right corner hides it, the same as Esc, without needing the keyboard: before you press Space, Esc goes to the app behind it, and in Claude or Codex that stops the agent.

## Game mode

**The rule:** while the thread you're looking at is working, the game is up whenever you're not typing.

**It appears** once the thread has been working for 4 seconds and you haven't typed for 4 seconds. Sending a prompt or a queued follow-up counts as your last keystroke, so it's about 4 seconds after you send, and a reply quicker than that never brings it up. What the agent is doing meanwhile (thinking, running commands, writing its answer to you) makes no difference. **Coming back to a busy thread** from somewhere else offers it after about 1.5 seconds on it, so a passing glance doesn't trigger it.

**Typing** means keys pressed without ⌘ or ⌃ held. Shortcuts such as ⌘⇧4 for a screenshot, or ⌘C and ⌘V, don't count, so they don't hide the panel or hold it back.

**It goes away** when:

- **The thread finishes.** It stays about 2 seconds, long enough to see the ✓ in the list, then slides away.
- **You type while it's showing.** It hides, and comes back once you've been quiet for 4 seconds if the thread is still working.
- **You switch to another thread** in Claude, Codex or Antigravity.
- **You switch to another app.** Glance mode takes over.
- **You press Esc** in the game, or click **×**. That means "not this turn": it stays away until you send that thread its next prompt, even if you leave and come back.
- **You press Enter** to go back to a conversation.

**While you're playing** (the panel has the keyboard), only your own Esc, ×, Enter, ⌃⌥Space, or a click somewhere else ends it: the thread finishing, a pause, or a thread switch elsewhere doesn't take the game away.

**⌃⌥Space** shows the game any time, whatever's running. It's the default global shortcut; **Settings ▸ Keyboard shortcut…** changes it, and wherever this page says ⌃⌥Space it means your shortcut.

## Glance mode

**The rule:** in any other app, while a thread is working, done or needs you, the list is up whenever you're not typing.

**It appears** about 4 seconds after you switch to any app other than Claude, Codex or Antigravity, when at least one thread is working, done, or needs you, and you haven't typed for 4 seconds. With nothing working or ready, nothing shows.

**Settings ▸ Glance in other apps** sets when it may appear:

- **Always** (the default): as above.
- **Only when something's ready**: not while threads are only working. It appears once a thread is done or needs you, at once if you've been in the other app at least 4 seconds, and still not while you're typing.
- **Off**: never on its own.

Whatever the setting, ⌃⌥Space shows it, and it stays until you dismiss it or go back to Claude, Codex or Antigravity.

**It shows** the status list (below), plus a line on top whenever something is ready for you:

> **Waiting on you for 3:20** · 2 ready

That clock counts how long your agents have been idle, waiting on you. It starts when the oldest ready thread finished or started needing you, and restarts whenever you answer any agent: you send a prompt, or approve what a thread needed you for.

**It goes away** when:

- **You type in that app.** It hides, and comes back once you've been quiet for 4 seconds, as the game does. Shortcuts with ⌘ or ⌃ don't count as typing.
- **You press Esc** while it's focused, or click **×**: hidden until you switch to another app, a thread newly finishes or needs you, or you go back to Claude, Codex or Antigravity.
- **You go back to Claude, Codex or Antigravity.** Game mode, or nothing, takes over.
- **Nothing is working or ready anymore.**

## Keys

**In game mode**, while the game is showing, you haven't typed since it appeared, and the agent's message box is empty, Space goes to the game even before you've clicked it. With words already in the message box you paused mid-message, so Space stays yours. Space is the only key taken before the panel has the keyboard: Tab moves focus in the agent's message box, and `[` and `]` are characters you type.

| Key | When | What it does |
|---|---|---|
| **Space** | Game showing, you haven't typed since it appeared, the message box is empty | Takes the keyboard and plays (jump, drop, flap, rise, reverse, stop, flip, dive, hop, shoot). Space is the only key that plays, apart from the arrows on Railway Runners, Spiral Drop, Scribble Hop and Jaywalk Avenue (on Spiral Drop, Space only starts and restarts). On Sudoku, Minesweeper, Chess and Merge it only takes the keyboard. |
| **Tab / ⇧Tab** | The panel has the keyboard | A tap switches to the next / previous game when you let go; holding Tab (or ⇧Tab) for about a third of a second opens the list of games instead, and letting go plays the game highlighted in it (see below). The order is (Runner, Stacker, Cave, Orbit, Meter, Flip, Flap, Railway Runners, Little Feathers, Spiral Drop, Scribble Hop, Jaywalk Avenue, Sudoku, Minesweeper, Chess, Merge). A run in progress pauses where you left it; coming back shows it frozen, and Space continues it. Sudoku, Minesweeper, Chess and Merge are always kept as you left them. |
| **← → ↑ ↓** | The panel has the keyboard, on Railway Runners, Spiral Drop, Scribble Hop or Jaywalk Avenue | Railway Runners: ←/→ move one lane left / right, ↑ jumps (like Space) and ↓ rolls; holding an arrow acts once. Spiral Drop: ←/→ turn the tower for as long as they're held. Scribble Hop: ←/→ steer for as long as they're held, and ↑/↓ do nothing. Jaywalk Avenue: → hops forward (like Space), ← back, ↑/↓ a row up / down; holding an arrow hops once. A paused run waits for Space. Switching games or the panel losing the keyboard lets go of every arrow. |
| **[ / ]** | The panel has the keyboard | Moves the selection to the row above / below in the status list, scrolling it to keep the selection visible |
| **↩ Enter** | The panel has the keyboard | Goes to the conversation marked ↩ in the list |
| **Esc** | The panel has the keyboard | Not this turn: hides the game until you send that thread its next prompt |
| **Click ×** | Any time | The same as Esc, keyboard or not |
| **⌃⌥Space** | Any time | Shows the game, or hands the keyboard back if you're playing |

**The list of games.** Hold Tab and a card opens over the game listing every game, one category to a column: Quick games (Runner to Flip), Pocket classics (Flap to Jaywalk Avenue) and Puzzles (Sudoku to Merge). Read down each column in turn, they're in rotation order. The categories' names are small capitals in a lighter band across the top, with a line under it and between the columns, so they don't look like games; they can't be highlighted or clicked. A dot marks the one you're on, which starts highlighted. The highlighted game's name is bold, in a pill fitted around it (and around the dot, on the game you're on). The card fits the game area: it takes the roomiest look that fits both ways, from 12 pt names on 22 pt rows down to 10 pt names on 16 pt rows (with all sixteen games, 11 pt names on 16 pt rows over an arcade game and on 20 pt rows over a board). It works like ⌘Tab: keep Tab held, move with the arrows, and let go of Tab to play the highlighted game (letting go without moving stays on the current game). Keeping Tab held doesn't move through the list by itself. The game underneath stands still while the list is open (a run doesn't move, a board's timer doesn't run). ↑/↓ move up / down within a category, wrapping to its other end; ←/→ move to the category beside it, wrapping around, on the same row or on its last game if it has fewer. Playing a game from the list is the same as switching to it with Tab: a run in progress there waits, paused, for Space. ↩ or Space also plays the highlighted game, and clicking a game plays it. A click elsewhere on the card does nothing. Esc, or a click outside the card, closes the list and stays on the current game, even with Tab still held. Any other key does nothing while it's up. While it's open the game's keys line reads "↑↓←→ pick   let go of tab play   esc close". It closes by itself when the panel loses the keyboard or leaves game mode.

The arrow keys do nothing in the other arcade games; the arrows move the cursor on Sudoku, Minesweeper and Chess, and slide the tiles on Merge. Tab, ⇧Tab, `[`, `]`, ↩ and Esc are panel keys on every game, the board games included. `[` and `]` match the typed character, so they work on any keyboard layout.

Game mode has two key lines:

- **The game's keys line**, centered right under the game, belongs to the current game: "space jump · hold to float" (Runner), "space drop" (Stacker), "space flap" (Flap), "space hold to rise" (Cave), "space reverse" (Orbit), "space stop" (Meter), "space flip" (Flip), "←→ lane   ↑ space jump   ↓ roll" (Railway Runners), "space hold to dive" (Little Feathers), "←→ turn" (Spiral Drop), "←→ steer   space shoot" (Scribble Hop), "→ space hop   ↑↓← move" (Jaywalk Avenue), "↑↓←→ move  1-9 fill  ⇧1-9 note  ⌘Z undo  ? hint" (Sudoku, playing, with two spaces between keys so it fits; a hint replaces it, see Sudoku), "1-3 start a puzzle" (Sudoku's level picker), "↑↓←→ move   x open   z flag" (Minesweeper, playing), "1-3 start a board" (Minesweeper's level picker, also after a mine), "↑↓←→ move  x pick/place  ? hint  1-3 level" (Chess, playing, with two spaces between keys so it fits; a hint replaces it, see Chess), "1-3 start a puzzle" (Chess's level picker), "x next puzzle  1-3 level" (Chess, solved), "↑↓←→ slide   ⌘Z undo   ⌘N new game" (Merge, playing) or "x new game   ⌘Z undo" (Merge, no moves left).
- **The panel keys line**, at the bottom under the status list, is the same for every game and changes only with focus: "space play/focus" before the panel has the keyboard, and "tab game   [ ] scroll   ↩ go   esc hide" once it does.

**In glance mode** no bare key is ever taken, because in a browser Space and the arrows scroll the page.

| Key or action | What it does |
|---|---|
| **⌃⌥Space** | Focuses the list; press it again to hand the keyboard back |
| **[ / ]** or **↑ / ↓** (once focused) | Pick a row |
| **↩ Enter** (once focused) | Goes to the conversation marked ↩ |
| **Esc** (once focused) | Hides glance until a thread newly becomes ready |
| **Click a row** | Goes straight to that conversation |
| **Click ×** | The same as Esc, keyboard or not |

Once focused, the panel keys line reads "[ ] scroll   ↩ go   esc back". Before that it shows how to get in: "⌃⌥Space focus · or click a row".

## The status list

The same list appears under the game and on its own in glance mode, with at most three rows plus "… +N more". The panel grows and shrinks with it, so a short list leaves no empty space.

1. **The thread you're waiting on**, the busy thread you were last on, is pinned first. It looks like any other working row (gray **●**, "working 6:10").
2. Then conversations that **need you** (amber **!**, "needs you 0:45"), then ones that are **done** (green **✓**, "done 3:20", oldest first), then other **working** ones (gray **●**, newest first).

The time on each row is how long it has been in that state: working for, done for, or waiting on you for.

**▸ … ↩** marks the selected row, where Enter goes. Unless you pick another row with **↑/↓**, that's:
- one that needs you first;
- then the thread you were waiting on, once it's done;
- then the oldest done one;
- otherwise the thread you're waiting on.

The list scrolls to keep the selected row visible. Your pick resets to the default whenever the panel hides.

A ready conversation leaves the list when you open it from Context Window (Enter or a click), or when you're on it yourself in its agent's app once the panel is gone (after Esc, or once it slides away). A conversation that has shown no activity for 10 minutes is dropped from "working"; one waiting on a background agent gets an hour from the agent's launch, since the agent works out of the thread's sight.

The menu bar icon is a small window outline with its bottom-right corner filled in: the panel in its screen corner. It follows the menu bar's light or dark appearance. When conversations are ready, their count appears beside it; with none ready it's the icon alone. Its menu:

- the count of working and ready conversations
- what the panel is doing and why, for example "Game: appears once you stop typing", "Game: hidden for this turn (Esc)", "Glance: hidden until you switch apps or a thread finishes", "Glance: off in Settings" or "Nothing working or ready". It's left out while paused, since the pause line says why.
- **Pause**, **Pause for 1 hour**, **Pause until tomorrow** (until 8 AM the next morning; from midnight to 4 AM, until 8 AM that same morning): while paused, neither the game nor the glance list appears on its own (**Show a game now** and ⌃⌥Space still work), and the menu bar icon is dimmed. The menu then shows how long the pause lasts ("Paused until 3:45 PM", "Paused until 8:00 AM tomorrow" or just "Paused") and **Resume**. A pause is kept if you quit and reopen Context Window, and one with an end lifts itself when that time comes.
- **Show a game now**
- **Settings** ▸ (see [Settings](#settings))
- **Report a problem…**: opens a new GitHub issue in your browser, filled in with the Context Window and macOS versions. Nothing from your Mac is attached; the issue says where `debug.log` is if you choose to add from it.
- **Star on GitHub**: opens [the Context Window repository](https://github.com/arjitj2/context-window) in your browser. Context Window never asks for a star anywhere else.
- **Share Context Window**: opens the macOS share sheet under the menu bar icon, with a link to `https://contextwindow.arjit.me`.
- **Quit Context Window**

Holding ⌥ while opening the menu adds **Probe Claude** and **Probe Codex** (90-second debug recordings of what Context Window reads from each app's window).

## The games

The panel is a dark, see-through card: what's behind it shows through blurred, under a dark tint that keeps the card dark and its text readable over light windows as well as dark ones.

In game mode the panel reads, top to bottom: the game's title on the left with its status on the right (score · best for the arcade games), the game, the game's keys line, a thin divider, the status list, and the panel keys line. The panel is taller while a board game (Sudoku, Minesweeper, Chess or Merge) or Scribble Hop is up, to fit its board or its climb, and grows from the edge nearest its corner (also when you've dragged it somewhere else).

The rotation is Runner → Stacker → Cave → Orbit → Meter → Flip → Flap → Railway Runners → Little Feathers → Spiral Drop → Scribble Hop → Jaywalk Avenue → Sudoku → Minesweeper → Chess → Merge, wrapping around. The first twelve are arcade games, over within one wait. Sudoku, Minesweeper, Chess and Merge are board games, played a few moves per wait: the next wait opens on the same board. All four take the keyboard the same way, dim under "Space to play" until the panel has it (a click on the dimmed board takes the keyboard and never plays a move), and confirm ⌘N before abandoning a board. Sudoku, Minesweeper and Chess also take mouse clicks once the panel has the keyboard; Sudoku and Minesweeper keep their time only while you play.

Each arcade game waits for your first key, and a key after game over restarts at once (on Scribble Hop, after half a second). Switching games keeps each run paused where you left it; the first Space after coming back only continues it. A paused run is kept until you quit Context Window.

- **Runner:** jump over obstacles that speed up gradually. Hold Space for a longer, floatier hang at the same height.
- **Stacker:** drop sliding blocks onto a tower. Overhang is trimmed off, and a drop within 2 px counts as perfect. It speeds up gently and stops getting faster after about 17 blocks.
- **Flap:** fly through gaps. Each gap is about two flaps tall and sits in the middle of the screen, never hugging the ground or the top. Hitting the ground or a pipe ends the run; the top just stops you.
- **Cave:** hold Space to rise, let go to sink, through a scrolling tunnel. The walls wind in smooth bends that are always steep enough to follow, and the tunnel narrows from 96 px to 48 px over about 40 s while it speeds up gently. Touching a wall ends the run; the score is distance.
- **Orbit:** a dot circles a ring; Space reverses it. Obstacles appear on the ring, about half of them close to the dot so staying in one spot isn't safe, and always well apart from each other. Each shows as a small warning for 0.6 s, then are deadly until they vanish about 3 s after appearing. The score is the number of obstacles dodged: each one that vanishes without catching the dot. The dot speeds up and obstacles come more often over about 40 s.
- **Meter:** a needle sweeps back and forth across a gauge; Space stops it. Stopping inside the highlighted zone scores a point and moves the zone somewhere else, a little narrower, with the needle a little faster; stopping outside it ends the run.
- **Flip:** run along the floor or the ceiling; Space flips gravity, only from a surface. Obstacles come on both surfaces, always far enough apart to flip between them. Over about 45 s the run speeds up and tightens: obstacles come closer together, switch surfaces more often and get longer. Hitting one ends the run; the score is distance.
- **Railway Runners:** run down three train tracks, seen from behind, toward a vanishing point. ←/→ change lane (about 0.1 s per lane, also mid-jump and on a roof), Space or ↑ jumps, and ↓ rolls low for about half a second (↓ in the air drops straight down into a roll); the first Space only starts the run. Trains fill a track and can't be jumped; hurdles can. Gates are an overhead sign you have to roll under (too low to run under, too high to jump). A train's front is shaded darker than its body and roof, with a lit edge along its top, and each roof has a dark edge where it ends, so from on top you can see where one roof stops and the next train starts.
  - **Warm-up:** for the first 8 s there are only rows of one or two trains or hurdles, about 1.5 s apart.
  - **Set pieces:** from then on the track comes in set pieces, about two to seven seconds each, shuffled so every kind keeps coming and none comes twice in a row. A *slalom* is three to five walls of trains across two lanes, whose open lane is a different one every time. A *squeeze* is one open lane between long trains, with hurdles and gates down it; half of them switch to the lane beside it halfway. *Mixed* rows have one or two trains and a hurdle or a gate in every lane the trains leave open. *Oncoming trains*, from about 20 s in, drive at you in three to five waves, each down every lane the last wave left open; they come at you about 1.7 times as fast as a parked train, with two big gold headlights and a glow on the track ahead of them that spreads and fades. The last kind is the *roof run*. After every three or four pieces (five or six from a minute in) comes a breather, with nothing but coins.
  - **Roof runs:** a green ramp leads up onto a chain of trains you can stay on top of. Most of the hops go sideways, at least two in every run: the next train is in the lane beside yours, and either starts while yours is still under you, so you step across, or just past its end, so you jump across. The lane you leave stays empty for too long to jump. Outside a fork, at most one hop per run is straight on, over a short gap. About half of the roof runs fork, from about 12 s in: on one side is a long train with a few coins, on the other two shorter ones with a gap to jump and a full line of coins. Nothing ever stands on a roof. Meanwhile the ground beside the trains has a hurdle or a gate every half second or so. Falling into a gap meets the next train's front; running off the end of the last roof drops you back to the track.
  - **Always a way through:** trains leave about half a second to change lanes between one wall and the next, and three quarters of a second when the open lane can be two lanes away (left to right, or back). A train that would shut you in on the ground during a roof run has a ramp of its own, which is also a way back up.
  - **Pace:** full speed (about twice the starting speed) comes after about 23 s; between 60 s and 150 s it creeps up by another 20 %. The pieces get tighter until 25 s in, then a little tighter still until 60 s.
  - **Getting harder:** past the first half minute the time to change lanes stays the same, and the run asks for more at once instead. From 25 s on, more and more of the open lanes have a hurdle or a gate just past where you change to them. *Rushes* come from about 40 s and then about every 30 s: three pieces on the ground with hardly a pause between them, more of those hurdles and gates, and a breather at the end; the second rush is four pieces, and later ones five. From 45 s, a parked train in a slalom or a mixed row may flash its headlights and then pull out toward you, about 0.65 s before you meet it; from 90 s, oncoming trains turn up in those pieces too. From 60 s, coins mark the way through a piece on the ground less often, and from 90 s, where a mixed row has two open lanes, they may line the harder one, with both a hurdle and a gate. It stops getting harder after 150 s.
  - **Coins and score:** gold coins run up the ramp and along every roof, swing from lane to lane in the breathers, and often mark the way through a piece on the ground, arcing over its hurdles and dipping under its gates. Over a gap between two roofs they arc the way a jump goes, starting where it's time to take off. Each coin adds 5 to the score. Running into a train's front or side, a hurdle or a gate's sign ends the run; the score is distance plus coins.
- **Little Feathers:** a small bird slides along endless rolling hills, seen from the side, while nightfall chases it from the left. Hold Space to dive: held, the bird is heavy, so it presses into the hill (it never leaves the ground) and picks up speed going down, but brakes on the way up, and in the air it drops much faster. Let go and it's light: it slows less going up, and where a hill curves away under it faster than it can fall, the hill throws it into the air, where it glides on a slow, floaty fall. A fast bird leaving a steep hill is thrown high, often several hills' height up for two or three seconds. The camera pulls back as the bird climbs, so the hills shrink below it and it stays in view, up to more than three times the game area's height; above that, a small mark at the top edge shows where it is. Once the bird comes down, the camera eases back in. So the way to go fast is to dive down every slope, let go before each upslope, and dive in the air to come down on the far side. A flight that lands on a downslope moving close to along it (within about 25°) is a smooth landing: about 20 % faster, with a short gold trail behind the bird. Landing on an upslope, or more than about 57° into the hill, is a hard landing: the bird keeps about 70 % of its speed, with a small orange puff. Short hops land quietly either way, and however badly it goes the bird never slows below a crawl. The hills are steep, smooth humps of random height and length, and they get a little longer as the run goes on (until the score reaches about 1,200), to suit a faster bird. The night starts at a steady pace, speeds up the whole time and is never far behind. It's always in view: an indigo sky with a few stars and dark hills under it, on the left, with a bright violet edge. Where the edge stands shows how much of the lead is left, whatever the camera does: near the left side of the game area when the bird is as far ahead as it gets, and at the bird's tail when it's caught, so it falls back when the bird speeds up and closes in when it slows. With about a third of the lead left, the edge turns orange and thicker. When it reaches the bird the run ends. Holding Space all the time, or never, is caught within about 10 s. Diving only on the hills lasts about 15 s; diving in the air as well, to come down on the far side of each hill, lasts about 50 s, and a good run about a minute, by when the night is about as fast as the bird can go. The first Space only starts the run. The score is distance.
- **Spiral Drop:** a ball bounces down a tall tower of rings around a central column, seen from the side and a little above, so each ring reads as an ellipse: its front half solid, its back half a thin grey line behind the column. Hold ← or → to turn the tower; the ball stays at the front, so turning sweeps each ring under it (→ moves the front to the right). Turning starts gently and reaches 230°/s within 0.2 s, so a quick tap turns it about 10° and always by the same amount; letting go stops it at once. The first Space starts the ball bouncing, and Space only starts and restarts. The ball bounces by itself, always to the same height, when it comes down on a plain (teal) part of a ring. Each ring has one or more gaps, and when the ball comes down over one it falls through to the next ring; each ring passed scores a point. Coming down on an orange part ends the run; turning over orange while the ball is in the air is fine. Falling through three rings in a row without a bounce charges the ball (a short gold trail follows it): the next ring it comes down on flashes gold and breaks apart, orange included, and the ball bounces off it once more and falls on. The camera follows the ball down, showing about three rings. The first six rings have no orange and wide gaps (about 70°, sometimes two of them); over about 40 rings the gaps narrow to 30–40° and orange grows to two or three pieces a ring, the first one often right beside a gap, so turning past the gap is risky. Orange never sits within 30° of the cells under a gap in the ring above, so a ball dropping through lands clear of orange unless it keeps turning well past the gap. The score is rings passed.
- **Scribble Hop:** bounce up from platform to platform, picking a way up. The player bounces by itself, about 60 high and a second long, off any platform it comes down on (a landing counts a hair past a platform's end too); going up, it passes through them from below. Holding ← or → steers: it speeds up sideways to a top speed of 90 px/s in about a tenth of a second and, let go, stops in less. Leaving one side brings it in at the other. The run starts on a floor as wide as the game, and the first Space starts the bouncing; the arrows do nothing until then. From there on Space shoots straight up, at most about five times a second: a shot goes through platforms and holes, and squashes the first bug it meets. After a run ends, Space does nothing for half a second, so shooting to the last doesn't skip the score. The view is 220 tall, against 140 for the other arcade games, to show what's coming: usually about a dozen platforms, on two paths, and a bug about two seconds before the player gets up to it. The platforms are only about twice as wide as the player, and the next one is to one side of the last wherever that fits, so the climb zigzags and nearly every bounce needs steering. For most of the climb there are two ways up: the path forks to the left and right, and the two run side by side, mostly 75 to 150 apart, for four to seven platforms or so before they meet again in one platform, where it usually forks anew. The two are seldom alike: one is the harder, with a trick on it, and it sometimes ends in a spring; the other is ordinary platforms, or has a trick of its own, more and more often higher up. Either can be on either side, neither is a dead end, their platforms never overlap, and it's fine to cross from one to the other where they're close enough. Platforms are thin bars: plain ones teal, moving ones green, sliding back and forth, and breaking ones brown, cracked in two, that crumble and fall away when landed on, with no bounce. A steel coil spring on top of a plain platform throws the player up about 237, several times higher; landing on the platform beside the spring is an ordinary bounce. The view follows the highest point reached, keeping it 100 above the bottom of the view, and never moves down. Past about 250 high it also creeps up by itself, from 4 px/s to 14 px/s after about 3000 high, so bouncing in place buys a few seconds, not a rest. Falling below the bottom of the view ends the run. Faint ruled lines scroll behind the platforms. Every bounceable platform can be reached from the one before it on its path, sideways included, wherever on it the player bounced and however fast it was going the other way, allowing for the wrap; after a spring, there's always one in view to come down on, and there's no other spring until past the top of its throw. The tricks come a path at a time. Each kind is met by itself first, on both sides of a fork: sliding platforms from about 180 high; vanishing ones (solid white) from 340, good for one bounce; bugs from 600; burning platforms from 900; holes from 1200; and from 1600 paths that mix them, more and more often. A burning platform is gold until the player first gets as high as it, which sets it on fire: red flames eat in from both ends and grow, sparks fly up, the gold left shrinks to the middle, and for the last half second it flashes white. About 1.7 s after it's lit where they first come (1.35 s from about 3000 high) it's gone in a burst. An orange bug goes back and forth just above a platform, from over the platform before to a little past its own, across the way up: touching it from below or the side ends the run, while a shot squashes it, and so does coming down on it (with the feet above its middle), which also bounces the player. A hole, dark with a violet rim, sits just past a platform on the far side from the one before, so overshooting costs, or in the middle of a fork, with a way around it on either side; falling in ends the run. It's always possible to go on: the platform before a bug lasts and one end of it is out of the bug's way, so there's somewhere to shoot it from or wait for it to move off; no hole is on the way from one platform to the next or over a platform's bounce; and there are no bugs or holes in a spring's throw. The higher the climb, the narrower and farther apart the platforms (30 wide and 24–32 apart at first, 20 wide and 40–50 apart after about 3000 high) and the more breaking ones among them. Springs come from about 600 high. A first-timer lasts around 15 s, a skilled player around 45 s. The score is the height climbed, a point per 5.
- **Jaywalk Avenue:** hop across an endless street seen from above, the way forward being to the right. The street is a run of columns, each a strip from the top of the game to the bottom, crossed one 20 px cell at a time (seven rows). → or Space hops forward, ← back and ↑/↓ a row up or down (not off the top or bottom); a hop takes about 0.1 s and is drawn moving between the cells, the player stretching a little mid-hop. Holding a key hops once, and a key pressed mid-hop is taken when it lands (one at most). The first Space or arrow only starts the run; after the run ends, Space starts a new one and the arrows do nothing. Grass columns are grey, with green trees you can't hop into. Roads are dark, with orange cars one to three cells long driving up or down, a windshield toward the way they're going and dashes between neighboring lanes; a car touching you ends the run. Mid-hop only the cell you're hopping into counts, so a hop that starts in time gets away from a car coming in the lane you leave. Rivers are a dark, muted blue, with brown logs: landing in the water ends the run, while a log carries you along, and being carried off the top or bottom ends it too. Each log leaves a short wake behind it, showing which way it drifts. Rails have a light at each end; before a train, they blink gold for 1 s, with two more lit along the tracks, then a teal train blasts through the whole column in about half a second; each track has a train every 3–7 s. Roads and rivers alternate direction. The street is always passable: grass never leaves a dead end (every stretch of rows you can reach has an open cell ahead), the bank before a river has no trees, roads keep at least 50 px (two and a half cells) between cars, rivers have a log every 15–65 px, rails are always followed by grass, and rivers come at most two in a row. It gets harder over the first 120 columns or so: more roads and rivers, faster cars (about 24–42 px/s at first, up to about 60–90), fewer and shorter logs, more trees. The view creeps right on its own, from 6 px/s up to 15 px/s after about 75 s, and catches up quickly once you're more than about half the game ahead of its left edge; when the edge passes the middle of the player, the run ends. The score is the farthest column reached.

Context Window remembers your last game (it reopens on it, the board games included), your best score per arcade game, and your last 50 runs.

### Sudoku

A 9×9 board of 23 px cells, with heavier lines around each 3×3 box. Until the panel has the keyboard, the board (or level picker) is dimmed under the same "Space to play" prompt the arcade games show; Space or a click anywhere on it takes the keyboard, and that click does nothing else. Every puzzle has exactly one solution and is made on your Mac in the background, graded by the solving techniques it needs:

- **easy:** naked and hidden singles only;
- **medium:** also needs locked candidates (pointing or claiming) or naked or hidden pairs;
- **hard:** also needs at least one of naked or hidden triples, X-wing, XY-wing or swordfish, and these always finish it: a hard puzzle never needs chains or trial and error.

A puzzle that needs more than the hard techniques is never handed out. A ready puzzle saved in `sudoku.json` that no longer grades as its level is discarded when Context Window starts, and a fresh one is made; a puzzle in progress is kept.

One puzzle per level is made ahead of time and kept, so starting one is instant. Making a puzzle never holds up the panel; a level whose puzzle isn't ready yet reads "making…" on the picker, and picking it starts it as soon as it's made.

**The board.** Clues are bold and bright and can't be changed. Your entries are blue. An entry that repeats a digit in its row, column or box is red; a wrong digit that breaks no rule isn't marked, since the solution is never shown. Pencil marks are small grey digits inside the cell, digit *n* in position *n*. The cursor is an outlined cell with its row, column and box lightly shaded, shown while the panel has the keyboard. The header reads the time and the cells left, e.g. "12:41 · 38 left".

**Keys** (once the panel has the keyboard):

| Key | What it does |
|---|---|
| **↑ ↓ ← →** | Move the cursor; it stops at the edges |
| **1–9** | Place that digit, replacing the cell's pencil marks. The same digit again clears it. Placing a digit also removes it from the pencil marks in its row, column and box |
| **⇧1–9** | Toggle that pencil mark (empty cells only) |
| **Delete, 0** | Clear the cell: its entry, or else all its pencil marks |
| **⌘Z / ⇧⌘Z** | Undo / redo, up to 200 moves back, across waits and restarts. Undoing a placement brings back the pencil marks it cleared |
| **?** (⇧/) | A nudge toward the next logical step, in place of the keys line. **?** again also lights up where to look. See *Hints* below |
| **⌘N** | The header turns amber: "Abandon this puzzle? ⌘N again to confirm", and the board dims. ⌘N again discards the puzzle (it isn't counted) and shows the level picker. Any board key cancels and does nothing else; a panel key, hiding the panel or switching games cancels it too |
| **1 / 2 / 3** (picker) | Start an easy / medium / hard puzzle |

Digits are matched by key, top row and keypad alike, so ⇧ never turns them into symbols. **?** is matched by the typed character, like `[` and `]`, so it works on any keyboard layout. Digits on clues, and pencil marks on filled cells, do nothing.

**Hints.** **?** replaces the keys line under the board with a short nudge toward the next logical step, e.g. "Look for a 3 in row 9". The nudge stays until the board changes (a fill, an erase, a pencil mark, undo or redo); moving the cursor keeps it. **?** again, while the nudge shows, gives the cells where to look a faint yellow wash. Rows are numbered 1–9 top to bottom, columns 1–9 left to right, and boxes 1–9 left to right, then top to bottom (box 1 top-left, box 5 the middle, box 9 bottom-right).

The nudge is the simplest step available, trying the techniques in the grader's order: naked singles, hidden singles, locked candidates, naked and hidden pairs, naked and hidden triples, X-wing, XY-wing, swordfish. It works from the clues and your entries, with candidates worked out from scratch; your pencil marks are ignored. What it says, and what the second **?** lights up:

| Step | Nudge | Lit up |
|---|---|---|
| Naked single | "One cell in box 6 has only one option" | that cell |
| Hidden single | "Look for a 3 in row 9" (or a column or box) | that cell |
| Locked candidates | "Look for locked 4s in box 1" (the box for pointing, the row or column for claiming) | that box, row or column |
| Naked / hidden pair | "Look for a pair in column 4" / "Look for a hidden pair in box 5" | that row, column or box |
| Naked / hidden triple | "Look for a triple in row 1" / "Look for a hidden triple in row 1" | that row, column or box |
| X-wing | "Look for an X-wing on 7s" | its four cells |
| XY-wing | "Look for an XY-wing around box 5" (the middle cell's box) | its three cells |
| Swordfish | "Look for a swordfish on 7s" | its cells |

If any of your entries differs from the solution, the nudge is "One of your numbers is wrong", without saying which, and nothing lights up. When none of these techniques finds a step, it reads "No simple step from here". Hints are never saved or counted, and change no times or stats.

**Mouse.** Once the panel has the keyboard, clicking a cell moves the cursor there, and clicking a level row on the picker starts that level.

**The timer** counts only while the board is on screen and the panel has the keyboard, and stops after 60 seconds with no key or click in the panel, so walking away doesn't spoil a time. Taking the keyboard counts as activity, so it runs from the moment you're in.

**The level picker** shows the first time, after a solve, and after abandoning: "✓ Solved in 23:15 · medium" (right after a solve), "Next puzzle?", then one row per level with its solved count and best time, e.g. "1  easy     12 solved · best  6:42". The header reads the total solved. A puzzle is solved when all 81 cells are filled with no clashes.

When the thread you're waiting on finishes mid-puzzle, nothing changes in Sudoku: its row turns green (or amber when it needs you) and ↩ goes there. The puzzle waits for the next time.

### Minesweeper

Open every cell that isn't a mine. Each open cell shows how many of its eight neighbours are mines. Until the panel has the keyboard, the board (or level picker) is dimmed under the same "Space to play" prompt as Sudoku; Space or a click anywhere on it takes the keyboard, and that click does nothing else.

| Level | Board | Mines |
|---|---|---|
| easy | 9×9 | 10 |
| medium | 12×12 | 22 |
| hard | 16 wide × 12 tall | 36 |

Cells are 20 pt, so the hard board is 320 pt wide. The game area is the same height for every level (room for 12 rows), so the panel doesn't change size between boards.

**No guessing.** Every board has one cell softly marked with an accent ring: open it first. It is always a zero, so it opens an area, and from there the whole board can be cleared by logic alone, never a guess:

- a number whose flags already match it means its other neighbours are safe; a number with exactly as many closed neighbours as mines left means they're all mines;
- two numbers that share closed cells can settle the cells only one of them touches (for example a 1 beside a 1 against a wall, or a 1-2-1);
- near the end, the count of mines left: no mines left means every closed cell is safe, as many mines as closed cells means they're all mines, and numbers that between them need every mine left clear everything else.

Each board is made in the background: a random board with no mine on or around the marked cell, checked by a solver that plays from that cell with only those rules and sees only what you see; a board it can't finish is thrown away and another made. One board per level is made ahead of time and kept, so starting one is instant; a level whose board isn't ready yet reads "making…" on the picker, and picking it starts it as soon as it's made. A ready board saved in `minesweeper.json` that isn't a valid no-guess board for its level is discarded when Context Window starts, and a fresh one is made. Opening any other cell first is allowed, but it's a guess.

**The board.** Closed cells are slightly raised and lighter; open cells are flat and darker, with their number in a calm colour (1 blue, 2 green, 3 coral, 4 lavender, 5 amber, 6 teal, 7 and 8 grey); open zeros are blank. A flag is a small orange pennant. The cursor is an outlined cell with its row and column lightly shaded, shown while the panel has the keyboard; it starts on the marked cell. The header reads the mines left (mines minus flags, below zero with too many flags) and the time, e.g. "28 mines · 1:23".

**Keys** (once the panel has the keyboard):

| Key | What it does |
|---|---|
| **↑ ↓ ← →** | Move the cursor; it stops at the edges |
| **x** | Open the cell. Opening a zero opens every cell around it, spreading across connected zeros. On an open number whose flags around it match it, opens all its other closed neighbours (a chord). Does nothing on a flag |
| **z** | Flag or unflag a closed cell |
| **⌘N** | The header turns amber: "Abandon this board? ⌘N again to confirm", and the board dims. ⌘N again discards the board (it isn't counted) and shows the level picker. Any board key cancels and does nothing else; a panel key, hiding the panel or switching games cancels it too |
| **1 / 2 / 3** (picker) | Start an easy / medium / hard board |

`x` and `z` are matched by key position (side by side on the bottom row), digits by key, top row and keypad alike.

**Mouse.** Once the panel has the keyboard, clicking a cell opens it, or chords on an open number; right-clicking or ⌃-clicking a cell flags or unflags it. Either moves the cursor there. Clicking a level row on the picker starts that level. All of these work once the panel has the keyboard.

**A mine.** Opening a mine (only possible by guessing, or by chording with a wrong flag) ends the board: every mine shows, the one opened is marked red, and a flag on a safe cell is crossed out. The board dims and the level picker is laid over it on a see-through card headed "Boom." in red, so the board still shows behind it; the keys line reads "1-3 start a board". The board counts as played, not won. 1, 2 or 3, or a click on a level row, start that level straight away; any other key or a click elsewhere on the board takes the board away, leaving the picker on its own.

**Clearing the board** (every safe cell open; flags aren't needed) shows the level picker with "✓ Cleared in 1:23 · medium · best 1:10".

**The timer** counts only while the board is being played, on screen with the panel keyboard, and stops after 60 seconds with no key or click in the panel, as on Sudoku. It doesn't count on the picker, during an abandon confirmation, or after a mine.

**The level picker** shows the first time, after a clear, after a mine and after abandoning: "Next board?", then one row per level with boards won out of played and the best time, e.g. "1  easy       3/5 won · best  0:42". The header reads the total cleared.

### Chess

Chess puzzles: find the winning line. Each puzzle is a position from a real game where the side to move has a tactic. Until the panel has the keyboard, the board (or level picker) is dimmed under the same "Space to play" prompt as Sudoku; Space or a click anywhere on it takes the keyboard, and that click does nothing else.

**The puzzles** are 3,000 from the [Lichess puzzle database](https://database.lichess.org/#puzzles) (public domain, CC0), 1,000 per level, all well liked and much played, with solutions of one to four of your moves:

| Level | Lichess rating |
|---|---|
| easy | below 1200 |
| medium | 1200–1699 |
| hard | 1700–2199 |

They ship inside the app and load in the background when Context Window starts; until then the picker's rows read "loading…", and a level picked meanwhile starts as soon as they're in. Each puzzle is drawn at random from its level, skipping ones you've already played, until the level's 1,000 run out; then they start over.

**Playing.** A puzzle opens with the opponent's move just played (its two squares tinted). You play the side to move, from the bottom of the board: the board is flipped when you play black. Find each of your moves in the solution:

- the solution's move is right; so is any other move that gives checkmate, which also ends the puzzle;
- after a right move, the opponent's reply plays about 0.3 s later, so you see your move land first (acting on the board sooner plays it at once);
- a legal move that isn't right is "not it, try again" (the header turns orange): the board stays as it was, and you keep trying, but the puzzle no longer counts as solved first try;
- a move that isn't legal isn't made;
- a pawn reaching the last rank becomes the solution's piece when it's the solution's move, otherwise a queen.

After your last move the header reads "solved" (in green) and the final position stays up; `x` or a click on the board goes on to the next puzzle of the same level, 1–3 to that level, and ⌘N to the level picker.

**The board** has muted slate squares, with rank numbers down the left and file letters along the bottom. Pieces are solid shapes: white pieces light with dark lines, black pieces dark with light lines. The last move is tinted, a king in check sits on a red disc, a picked-up piece is outlined in white with dots on the squares it can go to (rings on captures), and the cursor is an accent outline with its rank and file lightly shaded, shown while the panel has the keyboard. It starts on your king. The header reads the level, whose move it is and your current streak, e.g. "medium · your move: white · streak 3", shortened to fit.

**Keys** (once the panel has the keyboard):

| Key | What it does |
|---|---|
| **↑ ↓ ← →** | Move the cursor, in screen directions; it stops at the edges |
| **x** | Pick up your piece under the cursor; with one picked up, put it down on the cursor's square (the move), pick up another of yours instead, or put it back (on its own square, or on a square it can't reach) |
| **?** | Names the piece to move: "Move your knight" replaces the keys line. A second `?` washes its square and its target in yellow. The hint stays until your next right move; a hinted puzzle doesn't count as solved first try |
| **⌘N** | The header turns amber: "Abandon this puzzle? ⌘N again to confirm", and the board dims. ⌘N again gives the puzzle up (it ends your streak) and shows the level picker. Any board key cancels and does nothing else; a panel key, hiding the panel or switching games cancels it too |
| **1 / 2 / 3** | Start an easy / medium / hard puzzle: on the picker, on a solved board, or in the middle of a puzzle, which switches straight to the new one. A puzzle you've touched (a move, a wrong move or a hint) counts as given up and ends that level's streak; one you haven't touched is just left |

`?` matches the typed character, so it works on any keyboard layout.

**Mouse.** Once the panel has the keyboard, click one of your pieces, then the square to move it to. Clicking another of your pieces picks that one up instead; clicking an empty square it can't reach, or the piece itself, puts it back. A click also moves the cursor there. Clicking a level row on the picker starts that level. All of these work once the panel has the keyboard.

**Stats.** Per level: puzzles played (each one started), solved first try (no wrong move, no hint), and the current streak of first-try solves; a wrong move or hint ends the streak when that puzzle is solved, giving up ends it at once. The best streak is kept too.

**The level picker** shows the first time and after giving up: "Next puzzle?", then one row per level, e.g. "2  medium  12 · 8 first try · streak 3", or "1  easy     0 played". The header reads the total played.

### Merge

A 4×4 board of numbered tiles. The arrows slide every tile as far as it goes that way; two equal tiles that meet merge into one tile of their sum (2 + 2 → 4, 4 + 4 → 8, …), each tile at most once per slide, the pair nearest the wall first. Every slide that moves something adds a new tile, a 2 (9 times in 10) or a 4, on a random empty cell; a slide that moves nothing does nothing. The score is the sum of every tile made by a merge. There's no winning tile: the game ends only when no slide moves anything. Tiles are grey up to 4, then each doubling gets the next colour, ending in gold at 2048. Until the panel has the keyboard, the board is dimmed under "Space to play"; a click on it takes the keyboard, and Merge never acts on a click. There's no timer.

The header reads "Merge" on the left and "1,240 · best 5,312" on the right: this game's score and the best score of any game, this one included.

| Key | What it does |
|---|---|
| **↑ ↓ ← →** | Slide the tiles |
| **⌘Z** | Undo the last slide (one step), also once no moves are left |
| **⌘N** | A new game at once if no slide has been made yet or no moves are left. Otherwise the header turns amber: "Abandon this game? ⌘N again to confirm", and the board dims. ⌘N again starts a new game; any other key cancels and does nothing else, and a panel key, hiding the panel or switching games cancels it too |
| **x** | Once no moves are left: a new game |

**No moves left.** The board dims under "No moves left · x new game", and the game counts as finished.

**Animation.** A slide plays out in about a quarter of a second: every tile glides to its new cell (0.1 s, easing out); then each merged tile pops on its cell (it swells by about a sixth and settles back, 0.12 s) while the new tile grows in from small (0.1 s). An arrow pressed mid-animation ends it at once and starts the next slide, so no key waits on an animation. The board and its saved file change the moment the key is pressed; the animation only draws. Undo and a new game show the board at once, and a slide still playing out ends at once when the panel loses the keyboard or another game comes up.

## Which conversations it sees

| | Supported | How it knows what's happening |
|---|---|---|
| **Claude Desktop, local Code threads** | Yes | Claude Code hooks on your Mac (prompt sent, command started/finished, needs permission, done), plus the thread's transcript and Claude's screen for "writing to you" vs "working quietly". Side sessions that another thread started (shown under that thread in Claude's sidebar) don't get rows of their own. |
| **Claude Desktop, cloud threads** | Yes, with cloud threads turned on | Claude's sidebar status ("Running", "Unread response", "Awaiting input"), read through macOS Accessibility, plus the open thread's screen. "Running" must hold for 3 seconds before it counts. The open thread's screen counts only once Context Window knows which thread it is, so every cloud thread has exactly one row. While the open thread has no row in the sidebar (the sidebar is hidden, say), its own screen decides: it's working once its Stop button or a "… running" step has shown for 3 seconds, and done once both have been gone for 3 seconds. Side sessions that another thread started don't get rows of their own. |
| **Codex Desktop, local threads** | Yes | Codex's session logs on your Mac. Subagents a thread spawns are part of that thread's turn and don't get rows of their own. |
| **Codex cloud tasks** | Yes, with cloud threads turned on | Codex's sidebar "Working" status, read through macOS Accessibility. "Working" must hold for 3 seconds before it counts, and a task is done when its row stays but "Working" is gone. |
| **Antigravity desktop app, local conversations** | Yes, once connected | Antigravity hooks on your Mac (a turn starts, a model call, a tool step finishes, the turn stops), plus the conversation's own database in `~/.gemini/antigravity/conversations/` for a step waiting on your approval, checked once a second while a turn runs. Titles come from Antigravity's `conversation_summaries.db`. Subagents another conversation started don't get rows of their own. Before Antigravity is connected, local conversations are seen the way remote ones are. |
| **Antigravity remote conversations** | Yes, with cloud threads turned on | Antigravity's sidebar, read through macOS Accessibility. A row normally shows how long ago it last ran; a row showing neither that nor the unread dot is busy, and must stay busy for 3 seconds before it counts as working. It's done once it shows a time or the unread dot again. The open conversation needs you while it shows "Waiting for user input" or a question to answer. Antigravity sometimes leaves a project's rows out of its sidebar for a while; a working conversation stays working through that, until its row shows a time again. |
| Claude Code / Codex in a terminal, Antigravity's CLI and IDE | No | Ignored on purpose |

**Background agents.** A thread that's waiting on a background agent it started is still working, even after its own turn has ended: waiting on the agent is waiting on the thread. It counts as done only once every background agent it started has finished and the thread has ended the turn that picks up their results. Needs you still comes first: a thread asking for your approval or input needs you whether or not a background agent is running.

- **Claude local threads:** the thread's transcript records each background agent it launches, and the notice Claude Code queues when one finishes.
- **Claude cloud threads:** Claude's sidebar stops saying "Running" when the main turn ends, so the background agent shows only in the thread itself, as a "… running" step. While you have that thread open, the step keeps it working; elsewhere, it reads as done until the main agent picks up again.
- **Codex:** a thread's turn stays open while the subagents it spawns work, so the turn itself covers the wait.
- **Antigravity:** when a turn stops while Antigravity reports background tasks still running, the conversation stays working until a later stop with nothing left running. Like any working conversation, it's dropped after 10 minutes with no activity in its transcript.

Both modes behave the same for every supported kind of conversation; only the way Context Window learns about them differs. Which Claude thread you're looking at comes from Claude Desktop's own log, for local and cloud threads alike. Which Codex thread you're looking at comes from the Codex window's title. Which Antigravity conversation you're looking at comes from Antigravity's page, read through macOS Accessibility: the highlighted row in its sidebar, or the conversation in the page's address. When neither shows one, it comes from the window's title, which shows the open conversation's title (and its project's), cut to about 25 characters; a title that matches no known conversation, or more than one, counts as unknown, and then Antigravity in front is enough to count as being on its busy conversation. Without the Accessibility permission it's always unknown.

Enter opens Claude threads and local Codex threads by link. Codex cloud tasks, and any Claude thread whose id isn't known, are opened by clicking their row in the app's sidebar. Antigravity has no link to a conversation, so Enter clicks its row in Antigravity's sidebar; without the Accessibility permission, or with the sidebar hidden, it brings Antigravity to the front and leaves you to pick the conversation there.

**Known gaps:**
- For Codex cloud tasks, the sidebar's "needs you" label hasn't been seen yet, so a cloud approval prompt may show as working. The same goes for approval prompts in Claude cloud threads, whose sidebar is only known to say "Awaiting input".
- Codex shows no "writing to you" signal, so on a Codex cloud task the game may appear while Codex is writing its answer.
- Codex cloud tasks are known by their title. When Codex renames a task mid-run, it briefly appears under both names, and the old name is dropped without counting as done.
- Cloud threads and tasks are only seen while their app is running, and only those listed in its sidebar, apart from the Claude cloud thread you have open. With Claude's sidebar hidden, a cloud thread you leave mid-turn stays working until you come back to it, or until it's dropped after 10 minutes.
- A Claude cloud thread waiting on a background agent counts as working only while it's the open thread (see **Background agents** above).
- Antigravity's approval wait is read from its conversation database, whose layout Antigravity doesn't document. If a version changes it, a step waiting on your approval shows as working.
- Antigravity shows no "writing to you" signal, so the game may appear while Antigravity is writing its answer.
- A remote Antigravity conversation asking you something shows a bell in Antigravity's sidebar, which Accessibility can't read, so it counts as working until you open it.
- Antigravity's sidebar lists only some conversations (its recent ones in each project), and remote conversations are seen only while Antigravity is running and showing its sidebar.
- A new Antigravity conversation has no title for its first few seconds, until Antigravity summarizes it; its row shows its working folder's name meanwhile, and its window title can't be matched yet.

## Setup and permissions

- **Welcome** (first launch only): a window with the app's icon, a line on what it does, and one row per part of the setup, each with a status mark and a button:
  - **Claude Code**, with **Connect…** until it's connected. When neither `~/.claude` nor Claude's own Application Support folder exists, the row says Claude doesn't seem to be set up and that a Codex-only user can skip it.
  - **Codex**, always ready: nothing to set up. When `~/.codex` exists, the row adds that a Codex-only user can skip Claude Code.
  - **Antigravity**, only when `~/.gemini/antigravity` exists, with **Connect…** until it's connected.
  - **Cloud threads (optional)**, with **Turn On…** (the same as the Settings item) until Accessibility is granted.

  Under the rows, **Open Context Window at login** is checked; **Done** registers the login item when it's checked (as Settings ▸ Open at login does) and closes the window. Closing it any other way changes nothing. The rows refresh after Connect and whenever the window comes back to the front. It appears only on a launch where Claude Code isn't connected and Connect was never declined, and only once; it stands in for the one-time cloud threads prompt.
- **Connect to Claude Code** (the Welcome window, or menu bar icon → Settings ▸ Connect to Claude Code…): adds five hooks to `~/.claude/settings.json`. It shows the exact change first: the lines it adds in green with `+` (and any it removes in red with `-`), against the file as Context Window saves it, with a few unchanged lines around each change and longer unchanged runs folded into "⋯ n unchanged lines". Lines don't wrap; the box scrolls sideways. When the file's own layout differs from how Context Window saves it, a note says the file is saved with its keys sorted and two-space indents and nothing else in it changes; with no file yet, a note says Context Window creates it. From the Welcome window it opens as a sheet. **Connect** (Return) backs up the old file and writes the change; **Cancel** (Esc) writes nothing. It never touches other hooks. Disconnect removes only its own entries. The hooks run a copy of `cw-hook` in `~/Library/Application Support/ContextWindow/bin/`; at launch, while connected, Context Window replaces that copy whenever it differs from the one inside the app, so a replaced or updated app keeps its hook current.
- **Connect to Antigravity** (the Welcome window, or menu bar icon → Settings ▸ Connect to Antigravity…): adds one entry, `context-window`, to Antigravity's global hooks file `~/.gemini/config/hooks.json`, with a handler for `PreInvocation`, `PostToolUse` (every tool) and `Stop`. It shows the change first and backs up the old file the same way as Connect to Claude Code. Its hooks only report: each prints `{}`, which leaves Antigravity's behavior unchanged, and there is no `PreToolUse` handler, since that hook decides whether a tool call needs your approval. Other entries in the file stay as they are; Disconnect removes only the `context-window` entry. The same `cw-hook` copy runs these hooks. Knowing which Antigravity conversation is open, and clicking its row on Enter, also need the Accessibility permission (see Cloud threads below); without it, everything else works.
- **Cloud threads** (menu bar icon → Settings ▸ Turn on cloud threads…): covers Claude cloud threads, Codex cloud tasks and Antigravity remote conversations. Needs the macOS **Accessibility** permission. Context Window uses it to read the window structure of Claude Desktop, Codex and Antigravity, and to click a thread in their sidebars only when you press Enter to go back to it. Claude Desktop and Codex build that structure only when asked, so Context Window asks them to; Antigravity provides it on its own, and Context Window never asks it, since asking breaks Antigravity's window list.
- **Codex:** no setup needed; Context Window reads Codex's session logs.

## What it stores

Everything stays on your Mac (the only thing it fetches from the internet is the update check; see [Updates](#updates)), in `~/Library/Application Support/ContextWindow/`:

- `events.jsonl`: hook events, holding only the event name, session or conversation ID, transcript path and notification type, and for Antigravity also the working folder, the model call's number in its turn, and why and how fully a turn stopped. No prompts or tool output.
- `games.json`: your last game, best scores and last 50 runs.
- `sudoku.json`: the Sudoku puzzle in progress (clues, solution, entries, pencil marks, level, time and the last 200 moves; not hints), the ready-made next puzzle for each level, and solved counts and best times per level. Every move is saved at once; the running time is saved every 10 seconds and when the panel hides, the game switches or Context Window quits. A file that can't be read is moved aside to `sudoku.json.bad` and Sudoku starts fresh. Deleting the file resets Sudoku.
- `minesweeper.json`: the Minesweeper board in progress (its mines, the marked start cell, open cells, flags, cursor and time), the ready-made next board for each level, and boards played, won and the best time per level. Every move is saved at once; the running time every 10 seconds and when the panel hides, the game switches or Context Window quits. A file that can't be read is moved aside to `minesweeper.json.bad` and Minesweeper starts fresh. Deleting the file resets Minesweeper.
- `chess.json`: the chess puzzle in progress (the puzzle, the moves made, whether it was missed or hinted, and the cursor; not the hint itself), the puzzles played per level since its pool last started over, and played, solved-first-try, streak and best-streak counts per level. Every move is saved at once, and again when Context Window quits. A file that can't be read, or whose moves don't replay on its puzzle, is moved aside to `chess.json.bad` and Chess starts fresh. Deleting the file resets Chess.
- `merge.json`: the Merge game in progress, the board before its last slide (for undo), the best score, games finished and the highest tile ever made. Every slide is saved at once. A file that can't be read, or holds a tile that isn't a power of two, is moved aside to `merge.json.bad` and Merge starts fresh. Deleting the file resets Merge.
- `debug.log`: one line per change in what Context Window sees and decides, with thread titles shortened. It resets past 512 KB.
- `config.json`: your settings, if you've edited them.

It never takes screenshots or recordings. The window structure of Claude Desktop, Codex and Antigravity is read about once a second, reduced in memory to thread titles, statuses and a few flags, then discarded. It reads Antigravity's own files (conversation titles and step statuses) without changing them, and copies none of their contents to disk.

## Updates

Context Window updates itself with [Sparkle](https://sparkle-project.org).

- **Automatic check:** once a day it fetches `https://contextwindow.arjit.me/appcast.xml`, the list of released versions. A launch more than a day after the last check (or the first launch) checks right away. When a newer version is listed, Sparkle shows its Software Update window (release notes, **Install Update**, **Remind Me Later**, **Skip This Version**) without taking focus from the app you're in. Nothing is downloaded or installed until you choose Install Update.
- **Check for Updates…** (menu bar icon → Settings) checks right away and says when you're up to date. It's greyed out while a check or an install is running.
- **Automatically check for updates** (menu bar icon → Settings) is checked by default; turning it off stops the daily check. Sparkle keeps the choice in Context Window's preferences.
- **Installing:** Sparkle downloads the DMG from the version's GitHub release (`https://github.com/arjitj2/context-window/releases/`), checks its EdDSA signature against the public key built into the app and that it's signed by the same developer, replaces the app where it is, and relaunches it. A download that fails either check isn't installed.
- **What's sent:** an ordinary HTTPS request to `contextwindow.arjit.me` for the appcast and, when you install, one to `github.com` for the DMG. Its User-Agent names Context Window, its version and Sparkle's version (Sparkle's default). Sparkle's system profiling is off, so no Mac model, macOS version, CPU or language details are sent, and nothing else about you or your conversations is.

## Settings

The menu bar icon's **Settings** submenu holds, re-read each time the menu opens:

- **Corner** ▸ Top left, Top right, Bottom left or Bottom right, with a checkmark on the current one. It's saved to `config.json` and used the next time the panel appears.
- **Keyboard shortcut: ⌃⌥Space…** (showing your current one) opens a small window. Click the box and press a new shortcut: it needs ⌃, ⌥ or ⌘, and Esc cancels. It takes effect at once and is saved to `config.json`. **Reset to ⌃⌥Space** puts the default back. If macOS won't register it because another app already has it, the old shortcut stays and the window says so. The panel's keys line and "… to play" hint show your shortcut.
- **Glance in other apps** ▸ Always, Only when something's ready, or Off, with a checkmark on the current one (see [Glance mode](#glance-mode)). Saved to `config.json`; it applies at once.
- **Open at login**, checked while Context Window is a login item. Choosing it registers or unregisters the login item. When macOS needs your approval first, the item reads "Open at login (needs approval in Login Items)", and choosing it opens Login Items in System Settings.
- **Connect to Claude Code…**, or **Disconnect from Claude Code** while connected; the same for **Antigravity**.
- **Turn on cloud threads…**, or a checked, greyed-out **Cloud threads** once Accessibility is granted.
- **Check for Updates…** and **Automatically check for updates** (checked while the daily check is on); see [Updates](#updates).
- **Edit config file…** and **Show debug log in Finder**.
- the Context Window version and build, greyed out.

Menu bar icon → Settings ▸ Edit config file… opens `config.json`:

| Key | Default | |
|---|---|---|
| `popupDelaySeconds` | `4` | how long a thread works before the game may appear |
| `hotKeyCode` / `hotKeyModifiers` | Space / ⌃⌥ | the global shortcut (easier to set from Settings ▸ Keyboard shortcut…) |
| `corner` | `bottomRight` | where the game sits: `topLeft`, `topRight`, `bottomLeft` or `bottomRight` (anything else reads as `bottomRight`) |
| `spaceToPlay` | `true` | whether Space goes to the game while it's showing (game mode only) |
| `glance` | `always` | when glance mode may show: `always`, `whenReady` or `off` (anything else reads as `always`) |

Restart Context Window after editing the file by hand.
