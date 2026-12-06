#!/usr/bin/env bash
# Renders one still picture per game for the site's games catalog: site/public/games/<name>.png.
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

# The moments, as Space presses on the fixed clock (seconds from the first press). The Flap taps, Stacker
# drops and Cave holds were worked out once by simulating each game with a "stay in the gap" rule.
FLAP_TAPS=0.0083,0.6083,1.1583,1.7250,2.2917,2.8417,3.4083
STACKER_TAPS=0.0083,0.8917,1.6917,2.5250,3.2750,4.0583
CAVE_HOLDS="0.0083-0.0250,0.1250-0.2917,0.4583-0.6250,0.7917-0.9583,1.1250-1.2917,1.4583-1.6250"
CAVE_HOLDS+=",1.7917-1.9583,2.1250-2.3417,2.5750-2.7250,2.8417-3.0417,3.2750-3.2917,3.3083-3.3250"
CAVE_HOLDS+=",3.3417-3.3583,3.3750-3.3917,3.4083-3.5917,3.6083-3.6583,3.8750-3.9083,3.9417-3.9583"
CAVE_HOLDS+=",3.9750-3.9917,4.0083-4.2750,4.5917-4.6583,4.6750-4.6917,4.7083-4.9583,5.2083-5.2250"
CAVE_HOLDS+=",5.2417-5.4750,5.7083-5.7250,5.7417-5.7583,5.7750-5.7917,5.8083-5.8250,5.8417-5.8583"
CAVE_HOLDS+=",5.8750-5.8917,5.9083-5.9250,5.9417-6.1417,6.3417-6.3583,6.3750-6.3917,6.4083-6.4250"
CAVE_HOLDS+=",6.4417-6.6583,6.8583-7.0750,7.3083-7.3250,7.3417-7.5417,7.7417-7.9583,7.9750-8.0083"
CAVE_HOLDS+=",8.0417-8.0583,8.2750-8.4917,8.7250-8.7417,8.7583-8.7917,8.8083-8.8250,8.8417-9.0417"
CAVE_HOLDS+=",9.2083-9.3750,9.4083-9.4250,9.4750-9.5083,9.6417-9.6750,9.7417-9.7583,9.7750-9.9417"
STILLS=(
  "runner    --at 3.64 --autopilot 1"                   # mid-jump over an obstacle
  "stacker   --at 4.35 --taps $STACKER_TAPS"            # six blocks, the next one sliding in
  "flap      --at 3.45 --taps $FLAP_TAPS"               # between the pipes
  "cave      --at 10   --holds $CAVE_HOLDS"             # in a winding stretch of tunnel
  "orbit     --at 3.6  --taps 0"                         # the dot and three obstacles on the ring
  "meter     --at 0.8  --taps 0"                         # the needle at the edge of the zone
  "flip      --at 2.5  --taps 0.1"                       # running on the ceiling
  "sudoku"                                              # part filled, with pencil marks
  "minesweeper"                                         # opened from its start, two flags
  "chess"                                               # the piece to move picked up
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
    # The board games: the same 560×500 frame for all three, the board centered on the panel's color.
    sudoku|minesweeper|chess) FRAME="crop='min(iw,560)':'min(ih,500)',pad=560:500:(ow-iw)/2:(oh-ih)/2:color=0x242424," ;;
    *) FRAME="" ;;
  esac
  # A palette of the board's few flat colors keeps each picture small.
  "$FFMPEG" -v error -y -i "$WORK/$name.png" \
    -vf "${FRAME}format=rgb24,split[a][b];[a]palettegen=max_colors=64:reserve_transparent=0[p];[b][p]paletteuse=dither=none" \
    "site/public/games/$name.png"
  echo "Wrote site/public/games/$name.png ($(sips -g pixelWidth -g pixelHeight "site/public/games/$name.png" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w "x" h}'), $(du -h "site/public/games/$name.png" | cut -f1 | tr -d ' '))"
done
