#!/usr/bin/env bash
# Renders a short looping clip of each quick game for the site's games catalog:
# site/public/games/<name>.mp4, and its first frame as site/public/games/<name>.png (the poster).
#
# Builds the app, copies it to a temporary folder and runs the COPY once per game with
# --demo --demo-still <game> --autopilot 1 --frames <dir> (see GameStills.swift): no window, a fixed clock and
# fixed seeds, the game playing itself, so every run gives the same clips. The board is drawn alone at 2x,
# one PNG per 1/60 s step. Nothing is captured from the screen. A copy that hangs is stopped by its own PID:
# never by name, since the copy you use every day has the same process name and must keep running.
#
# Each clip is LENGTH seconds of play starting at the game's own moment. The FADE seconds played after it
# are cross-faded over its start, so the last frame leads straight into the first and the loop has no cut.
# Every clip is WIDTHxHEIGHT: a game with a taller view (Scribble Hop) is cropped to it, a little above its middle.
#
#   scripts/render-game-clips.sh [game …]     # default: all eight quick games
set -euo pipefail
cd "$(dirname "$0")/.."

FPS=60
LENGTH=5
FADE=0.5
WIDTH=576
HEIGHT=252
CROP="crop=$WIDTH:$HEIGHT:0:(ih-$HEIGHT)*0.3"
FFMPEG="$(command -v ffmpeg || echo /opt/homebrew/bin/ffmpeg)"
[ -x "$FFMPEG" ] || { echo "ffmpeg not found (brew install ffmpeg)." >&2; exit 1; }

# Where each clip starts (seconds into the run): past the empty first moments, with something on screen.
from_of() {
  case "$1" in
    runner)  echo 1.5 ;;   # the first hazards are on their way
    stacker) echo 0.4 ;;   # the tower grows from its base
    flap)    echo 3.0 ;;   # the first pipe is close
    cave)    echo 2.5 ;;   # past the straight opening stretch
    orbit)   echo 1.0 ;;   # the first obstacles are landing
    meter)   echo 0.3 ;;   # the needle heads for the first zone
    flip)    echo 1.0 ;;   # the first obstacles are close
    railwayrunners) echo 12.8 ;;   # up a ramp, across the roofs and through a fork
    littlefeathers) echo 10.2 ;;   # thrown high off a hill, then diving onto the next downslope
    spiraldrop) echo 46.5 ;;   # deep in the tower, falling through and smashing a level
    scribblehop) echo 24.0 ;;   # burning platforms, then a fork past a hole
    jaywalkavenue) echo 3.0 ;;   # roads, a river and rails in view
  esac
}
GAMES=("$@")
[ ${#GAMES[@]} -gt 0 ] || GAMES=(runner stacker flap cave orbit meter flip railwayrunners littlefeathers spiraldrop scribblehop jaywalkavenue)

scripts/build-app.sh

WORK="$(mktemp -d -t context-window-clips)"
PID=""
cleanup() {
  if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null; then kill "$PID" 2>/dev/null || true; fi
  rm -rf "$WORK"
}
trap cleanup EXIT
cp -R "build/Context Window.app" "$WORK/Demo.app"
mkdir -p site/public/games

for name in "${GAMES[@]}"; do
  from="$(from_of "$name")"
  [ -n "$from" ] || { echo "$name: not a quick game." >&2; exit 1; }
  at=$(perl -e "print $from + $LENGTH + $FADE")
  frames="$WORK/$name"
  "$WORK/Demo.app/Contents/MacOS/ContextWindow" --demo --demo-still "$name" --autopilot 1 \
    --from "$from" --at "$at" --fps "$FPS" --frames "$frames" >"$WORK/out.txt" 2>"$WORK/err.txt" &
  PID=$!
  for _ in $(seq 1 1200); do kill -0 "$PID" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$PID" 2>/dev/null; then echo "$name: the demo app didn't finish in 2 minutes." >&2; exit 1; fi
  wait "$PID" || true
  PID=""
  if ! grep -q '^wrote' "$WORK/out.txt" || grep -q '(over)' "$WORK/out.txt"; then
    echo "$name: $(cat "$WORK/out.txt" "$WORK/err.txt")" >&2
    exit 1
  fi

  # Frames FADE…LENGTH+FADE play through; over their last FADE seconds the first FADE seconds fade in.
  n_fade=$(perl -e "printf '%d', $FADE * $FPS + 0.5")
  n_all=$(perl -e "printf '%d', ($LENGTH + $FADE) * $FPS + 0.5")
  offset=$(perl -e "print $LENGTH - $FADE")
  "$FFMPEG" -v error -y -framerate "$FPS" -i "$frames/%05d.png" -filter_complex \
    "[0:v]$CROP,format=rgb24,split[x][y];[x]trim=start_frame=$n_fade:end_frame=$n_all,setpts=PTS-STARTPTS[a];[y]trim=end_frame=$n_fade,setpts=PTS-STARTPTS[b];[a][b]xfade=transition=fade:duration=$FADE:offset=$offset,format=yuv420p[v]" \
    -map "[v]" -c:v libx264 -preset veryslow -crf 26 -tune animation -pix_fmt yuv420p -movflags +faststart -an \
    "site/public/games/$name.mp4"
  # The poster is the clip's first frame, so nothing jumps when it starts to play. A palette of the board's
  # few flat colors keeps it small.
  "$FFMPEG" -v error -y -i "$frames/$(printf '%05d' "$n_fade").png" \
    -vf "$CROP,format=rgb24,split[a][b];[a]palettegen=max_colors=64:reserve_transparent=0[p];[b][p]paletteuse=dither=none" \
    "site/public/games/$name.png"
  for f in "site/public/games/$name.mp4" "site/public/games/$name.png"; do
    echo "Wrote $f ($(du -h "$f" | cut -f1 | tr -d ' '))"
  done
done
