#!/usr/bin/env bash
# Renders one still picture per board game (Sudoku, Minesweeper, Chess, Merge) for the site's games catalog:
# site/public/games/<name>.png. The quick games get looping clips instead (scripts/render-game-clips.sh).
#
# Builds the app, copies it to a temporary folder and runs the COPY once per game with
# --demo --demo-still (see GameStills.swift): no window, a fixed clock and fixed seeds, so every run
# gives the same pictures. The board is drawn alone at 2x, without the header, keys line or status list.
# Nothing is captured from the screen. A copy that hangs is stopped by its own PID: never by name,
# since the copy you use every day has the same process name and must keep running.
set -euo pipefail
cd "$(dirname "$0")/.."

FFMPEG="$(command -v ffmpeg || echo /opt/homebrew/bin/ffmpeg)"
[ -x "$FFMPEG" ] || { echo "ffmpeg not found (brew install ffmpeg)." >&2; exit 1; }

scripts/build-app.sh

WORK="$(mktemp -d -t context-window-stills)"
PID=""
cleanup() {
  if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null; then kill "$PID" 2>/dev/null || true; fi
  rm -rf "$WORK"
}
trap cleanup EXIT
cp -R "build/Context Window.app" "$WORK/Demo.app"
mkdir -p site/public/games

STILLS=(
  "sudoku"         # part filled, with pencil marks
  "minesweeper"    # opened from its start, two flags
  "chess"          # the piece to move picked up
  "merge"          # 90 slides in, up to a 64
)

for still in "${STILLS[@]}"; do
  read -r -a args <<<"$still"
  name="${args[0]}"
  "$WORK/Demo.app/Contents/MacOS/ContextWindow" --demo --demo-still "$name" --out "$WORK/$name.png" "${args[@]:1}" \
    >"$WORK/out.txt" 2>"$WORK/err.txt" &
  PID=$!
  for _ in $(seq 1 300); do kill -0 "$PID" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$PID" 2>/dev/null; then echo "$name: the demo app didn't finish in 30 s." >&2; exit 1; fi
  wait "$PID" || true
  PID=""
  if ! grep -q '^wrote' "$WORK/out.txt" || grep -q '(over)' "$WORK/out.txt"; then
    echo "$name: $(cat "$WORK/out.txt" "$WORK/err.txt")" >&2
    exit 1
  fi
  case "$name" in
    # The board games: the same 560×500 frame for all four, the board centered on the panel's color.
    sudoku|minesweeper|chess|merge) FRAME="crop='min(iw,560)':'min(ih,500)',pad=560:500:(ow-iw)/2:(oh-ih)/2:color=0x242424," ;;
    *) FRAME="" ;;
  esac
  # A palette of the board's few flat colors keeps each picture small.
  "$FFMPEG" -v error -y -i "$WORK/$name.png" \
    -vf "${FRAME}format=rgb24,split[a][b];[a]palettegen=max_colors=64:reserve_transparent=0[p];[b][p]paletteuse=dither=none" \
    "site/public/games/$name.png"
  echo "Wrote site/public/games/$name.png ($(sips -g pixelWidth -g pixelHeight "site/public/games/$name.png" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w "x" h}'), $(du -h "site/public/games/$name.png" | cut -f1 | tr -d ' '))"
done
