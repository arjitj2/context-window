# Releasing Context Window

Releases are built on this Mac by `scripts/release.sh`. There is no hosted CI.

## One-time setup

1. **Developer ID Application certificate** in the login keychain (`security find-identity -v -p codesigning` lists it). `scripts/build-app.sh` and `scripts/release.sh` find it on their own; `CW_SIGN_IDENTITY` overrides it. Run `scripts/build-app.sh` once in Terminal and choose **Always Allow** on the keychain prompt, or the build falls back to an ad-hoc signature and `release.sh` stops.
2. **App-specific password**: at [appleid.apple.com](https://appleid.apple.com) → Sign-In and Security → App-Specific Passwords, create one named "notarytool".
3. **Notarization keychain profile** named `context-window`:

   ```bash
   xcrun notarytool store-credentials context-window --apple-id <your Apple ID email> --team-id 3C8YQRW3SR
   ```

   It prompts for the app-specific password and stores it in the login keychain. Nothing goes in the repo. Check it with:

   ```bash
   xcrun notarytool history --keychain-profile context-window
   ```

4. **Sparkle EdDSA key** (signs updates). Done once already; the private key lives in the login keychain and its public key is `SUPublicEDKey` in `Resources/Info.plist`. Sparkle's tools come with the package: after `swift build`, they're in `.build/artifacts/sparkle/Sparkle/bin/`. To see the public key:

   ```bash
   .build/artifacts/sparkle/Sparkle/bin/generate_keys -p
   ```

   Back the private key up somewhere safe (a password manager), never into a repo. Losing it means existing installs can't verify new updates:

   ```bash
   .build/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle-private-key.txt
   ```

   On another Mac, import it with `generate_keys -f <file>`, then delete the file.
5. **Python 3** (the one that comes with the Xcode command line tools is enough). `release.sh` installs a pinned [dmgbuild](https://github.com/dmgbuild/dmgbuild) into a virtual environment at `.build/dmgbuild-venv` the first time it runs, and reuses it after that.
6. **GitHub CLI** signed in with push access to `arjitj2/context-window` (`gh auth status`). `release.sh` pushes the tag and creates the release with it.

## Cutting a release

1. Be on `main`, up to date, with a clean working tree.
2. Run:

   ```bash
   scripts/release.sh 1.0.0
   ```

   Add `--notes-file <file>` to use your own release notes (Markdown) instead of GitHub's generated ones.

   It:
   1. refuses a dirty tree, a branch other than `main`, an existing `v1.0.0` tag or GitHub release, an appcast that already lists `1.0.0`, `gh` not signed in, or a missing notarization profile;
   2. runs `swift test`;
   3. sets `CFBundleShortVersionString` to `1.0.0` and `CFBundleVersion` to the previous value plus one in `Resources/Info.plist`, commits "Release 1.0.0" and tags `v1.0.0`;
   4. builds `build/Context Window.app` with `scripts/build-app.sh` (universal, see [Universal build](#universal-build)) and stops if it is ad-hoc signed;
   5. re-signs `cw-hook`, then the app, with the hardened runtime and a secure timestamp;
   6. zips the app, notarizes it with `xcrun notarytool submit --keychain-profile context-window --wait` and staples the ticket;
   7. builds `build/ContextWindow-1.0.0.dmg` with dmgbuild (UDZO, volume "Context Window", the app plus an `Applications` link, laid out as in [The DMG window](#the-dmg-window)), signs it, notarizes it and staples it;
   8. verifies with `codesign --verify --deep --strict`, `spctl -a -vv` on the app, `spctl -a -vv -t install` on the DMG and `stapler validate` on both;
   9. signs the DMG for Sparkle with `sign_update` (EdDSA key from the login keychain; allow the keychain prompt);
   10. pushes the `v1.0.0` tag (not `main`) and runs `gh release create v1.0.0 --repo arjitj2/context-window` with two assets: `ContextWindow-1.0.0.dmg` and the same file as `ContextWindow.dmg`. The stable name is what `https://github.com/arjitj2/context-window/releases/latest/download/ContextWindow.dmg`, the site's Download button and `/download` resolve to, so it always serves the newest release;
   11. adds an item for `1.0.0` to the top of `site/public/appcast.xml`, keeping earlier items, with the enclosure `https://github.com/arjitj2/context-window/releases/download/v1.0.0/ContextWindow-1.0.0.dmg`, its EdDSA signature and length, the minimum macOS version and a link to the GitHub release; then commits it as "Appcast: Context Window 1.0.0";
   12. prints the DMG's path, size and SHA-256 and the next steps.

   Notarization usually takes a few minutes per submission. If Apple rejects one, the script prints the notary log and stops.
3. Push `main` (the "Release" and "Appcast" commits):

   ```bash
   git push origin main
   ```

   Vercel deploys the site with the new appcast. The site reads its version note ("Version 1.0.0 · macOS 14 or later") from `Resources/Info.plist` when it builds, so it shows the new version too. Until then, installed copies don't see the update, while the Download button already serves the new DMG.
4. Check `https://contextwindow.arjit.me/appcast.xml` lists the new version and build, and `https://contextwindow.arjit.me/download` downloads the new DMG. Installs of the previous version see the update within a day, or at once with Settings ▸ Check for Updates….

### If a release fails after tagging

The version commit and tag are made before the build, so a failed build or notarization leaves them behind (not pushed). Fix the problem, then drop them and run again. If the tag was already pushed (the failure came while creating the GitHub release or the appcast item), also delete the release if it exists and the remote tag:

```bash
gh release delete v1.0.0 --repo arjitj2/context-window --cleanup-tag --yes
```

If no release was created, delete just the remote tag:

```bash
git push origin --delete refs/tags/v1.0.0
```

Then locally:

```bash
git tag -d v1.0.0
```

```bash
git reset --hard HEAD~1
```

## Dry run

```bash
scripts/release.sh --dry-run 0.9.0
```

The same build, signing, notarization and DMG, with the version applied only to the built bundle: `Resources/Info.plist` is left alone and nothing is committed or tagged. A dry run also works off `main` or with uncommitted changes (it warns), and without the notarization profile it stops after signing. It never pushes, creates a GitHub release or changes the appcast.

## The DMG window

Opening the DMG shows a 640×400 window with no toolbar or sidebar. The app is on the left, an orange arrow points right, and an `Applications` link is on the right, under the heading "Drag it into *Applications.*" with `contextwindow.arjit.me` at the bottom, on the site's dotted paper. Icons are 112 points and their names are shown without extensions.

- `Resources/dmg/settings.py` is dmgbuild's settings: window size, icon size and positions, and which panes are hidden. `release.sh` passes it the app's and background's paths.
- `Resources/dmg/background.tiff` is the background, with 1x and 2x images in one file so Finder uses the sharp one on Retina displays. `scripts/render-dmg-background.swift` draws it with AppKit, in Iowan Old Style and Menlo, which come with macOS. To change it, edit the script and run:

  ```bash
  swift scripts/render-dmg-background.swift
  ```

  The arrow and icon positions in the script match `icon_locations` in `settings.py`, so move both together.

## Universal build

`scripts/build-app.sh` builds one app for Apple silicon and Intel: `swift build -c release --arch arm64 --arch x86_64`, which puts universal `ContextWindow` and `cw-hook` binaries in `.build/out/Products/Release`. `Sparkle.framework` comes from Sparkle's binary xcframework, which is already universal, so it's copied as is. Both executables keep a deployment target of macOS 14. The build prints a warning that x86_64 is deprecated "for your deployment target (macOS 27.2)": it names the host's macOS, not the app's, and is harmless. Plain `swift build` and `swift test` stay native (arm64) and fast; they share `.build/out/Products/<config>` with the universal build, so switching between a plain release build and `build-app.sh` relinks.

To check a build:

```bash
lipo -archs "build/Context Window.app/Contents/MacOS/ContextWindow"
```

```bash
echo -n | arch -x86_64 "build/Context Window.app/Contents/MacOS/cw-hook"
```

The first prints `x86_64 arm64`; the second runs the Intel slice under Rosetta and exits 0 without writing anything.

## Signing

`scripts/sign-app.sh` signs the app inside-out with the hardened runtime, as Sparkle documents for builds outside Xcode: `cw-hook`, Sparkle's `Installer.xpc`, `Downloader.xpc` (keeping its entitlements), `Autoupdate` and `Updater.app`, then `Sparkle.framework`, then the app. No `--deep`. `build-app.sh` calls it; `release.sh` calls it again with `--timestamp`.

## Testing an update locally

To try the update path without the site, build two versions whose copies use a test bundle id (so they don't share preferences with your installed app) and a localhost feed:

1. For each of an old (say `0.9.0`, build `90`) and a new version (`0.9.1`, build `91`): `CW_VERSION=… CW_BUILD=… scripts/build-app.sh`, then in the built `Info.plist` set `CFBundleIdentifier` to `com.arjitj2.contextwindow.updatetest` and `SUFeedURL` to `http://127.0.0.1:8765/appcast.xml`, re-sign with `scripts/sign-app.sh "<identity>"`, and copy the app to a temp folder.
2. Put the new version in a DMG in a `feed/` folder (`hdiutil create -volname "Context Window" -srcfolder <folder with the app> -format UDZO feed/ContextWindow-0.9.1.dmg`) and run `generate_appcast --download-url-prefix http://127.0.0.1:8765/ -o feed/appcast.xml feed`.
3. `python3 -m http.server 8765 --bind 127.0.0.1` in `feed/`, then open the old copy. It checks at once, shows the Software Update window, and Install Update replaces and relaunches it as the new version.
4. Quit the copy, stop the server and `defaults delete com.arjitj2.contextwindow.updatetest`. While connected to Claude Code, the copy refreshed `~/Library/Application Support/ContextWindow/bin/cw-hook` with its own; your installed app puts its own back the next time it launches.

## Recording the demo

`docs/media/demo.gif` (README), `site/public/demo.mp4` and `site/public/demo-poster.png` (site) come from:

```bash
scripts/record-demo.sh
```

It builds the app, copies it to a temporary folder and runs the copy as `ContextWindow --demo --demo-frames <folder> --fps 50 --seconds 10`. Demo mode shows the panel in game mode with made-up threads ("Refactor auth middleware" working and waited on, "Write migration for invoices" done, "Fix flaky checkout test" needing you), plays Runner by itself (`RunnerAutopilot`) and, 7 seconds in, marks the waited-on thread done. It keeps its files in a temporary folder and installs no hooks, reads no Claude, Codex or Antigravity logs or windows, registers no hotkey, shows no menu bar item and never checks for updates. With `--demo-frames` it shows no window: it steps the demo exactly 1/fps per frame on a simulated clock, draws the panel itself at 2x into numbered PNGs and quits, so the frames are perfectly even and nothing is captured from the screen (no Screen Recording permission needed). `--demo` alone shows the panel in its corner, playing in real time. Its live panel has a solid background so nothing behind it is blurred into a recording; `--demo --glass` keeps the real see-through background instead, to check how the panel reads over other windows. Neither is in any menu.

The script then puts the frames on a 4:3 backdrop in the site's corner orange and makes a looping 50 fps GIF (2 cs per frame, the shortest delay browsers honor) and an H.264 MP4 (`yuv420p`, CRF 20, `+faststart`) with its first frame as the poster. Pass another length in seconds as its argument. Your running copy of Context Window is left alone; the demo copy quits by itself, and is stopped by its PID if it hangs.

## Making the clip for social posts

`docs/media/social/context-window.mp4` (1080×1080, 60 fps, about 23 seconds, no audio) and the smaller `context-window.gif` come from:

```bash
scripts/record-social-demo.sh
```

It builds the app, copies it to a temporary folder and runs the copy as `ContextWindow --demo --demo-social <pipe>` (`SocialDemo.swift`), which writes raw frames straight into `ffmpeg`. A made-up Antigravity thread works in a drawn window, and the real panel slides into its corner and plays the games by itself (`Autopilot`): Railway Runners, Tab to Little Feathers, Tab held to open the list of games, then Jaywalk Avenue. The thread finishes, and Enter leads back to it. The caption and the key being pressed are above the window. The times and captions are at the top of `SocialDemo.swift`. Like the other demos it shows no window, captures nothing from the screen, runs on a fixed clock from fixed seeds, and leaves your running copy alone. It fails if a game ends while it's on screen.

The MP4 is H.264 High, `yuv420p`, bt709 and `+faststart`, which X and LinkedIn play inline. The GIF is 600×600 at 20 fps.

## Checking the setup windows

The Welcome and Connect windows can be drawn to a PNG without showing them or touching your settings:

```bash
.build/debug/ContextWindow --demo --demo-window welcome --out welcome.png --appearance dark
```

`--demo-window` takes `welcome` (Claude found, not connected), `welcome-codex` (only Codex found), `welcome-antigravity` (Claude, Codex and Antigravity found, none connected), `welcome-done` (everything on), `connect` (a made-up `settings.json` in a temporary folder), `connect-antigravity` (its `hooks.json` entry, in a temporary folder) or `shortcut` / `shortcut-recording` (the shortcut window, idle or recording), and `--appearance` takes `light` or `dark`. Run it from the repo so the preview can use the logo for the app icon.

## Rendering the games' pictures

The site's games catalog shows a short looping clip of each quick game and a still of each longer game, all in `site/public/games/`. Both scripts build the app, copy it to a temporary folder and run the copy as `ContextWindow --demo --demo-still <game> …`. That draws one game's board alone (no header, keys line or status list) at 2x, with no window and nothing captured from the screen. The quick games run from their usual fixed seeds on a fixed clock (1/60 s steps, or `--fps`), with Space tapped at `--taps` times and held over `--holds` spans, or pressed by the game's own autopilot with `--autopilot 1`; it prints "over" if the run ended. The same arguments always give the same pictures. Your running copy of Context Window is left alone; a copy that hangs is stopped by its PID.

The quick games' clips, `<game>.mp4` with `<game>.png` as the poster, come from:

```bash
scripts/render-game-clips.sh [game …]
```

It runs each quick game with `--autopilot 1 --from <seconds> --at <seconds> --frames <folder>`, which writes one numbered PNG per step from `--from` to `--at`. The autopilots (`Autopilot` in `ContextWindowGames`, one per game, tested to outlast the clip on every seed they're tested with) press the keys the way a steady player would; Railway Runners' plans a second and a half ahead on copies of the player, and its clip runs through a roof run with a fork. Spiral Drop's plans its landings ahead, and its clip starts deep in the tower, a few seconds before the ball smashes a ring. Scribble Hop's holds the arrows to steer toward the platform it can land on, and its clip runs over burning platforms to a fork past a hole. Jaywalk Avenue's tries every few-hop plan on copies of the game, which predict each car, log and train exactly, and takes the first move of the best. Each clip is 5 s of play from a moment the script picks per game; the half second played after it is cross-faded over its start, so the loop has no cut. The clip is H.264 at 60 fps (`yuv420p`, CRF 26, `+faststart`, no audio), tens of KB each, and the poster is its first frame, reduced to a 64-color palette.

The longer games' stills, `sudoku.png`, `minesweeper.png`, `chess.png` and `merge.png`, come from:

```bash
scripts/render-game-stills.sh
```

It runs each board game as `--demo-still <game> --out <file>`. The board games are set up from fixed seeds: Sudoku part filled with pencil marks, Minesweeper opened from its start with two flags, Chess with the piece to move picked up, Merge 90 slides in. The four share one 560×500 frame, and each is reduced to a 64-color palette with `ffmpeg`.

On the site, a quick game's card shows the poster and plays the muted clip while the pointer is over the card on a wide screen with a mouse, and while the card is in view on touch or narrow screens. With reduced motion it stays on the poster.
