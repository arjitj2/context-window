#!/usr/bin/env bash
# Records the demo GIF of the panel: docs/media/demo.gif and site/public/demo.gif.
#
# Builds the app, copies it to a temporary folder and launches the COPY with --demo (made-up threads,
# Runner playing itself; see DemoMode.swift). Captures only the panel's window, frame by frame, then
# makes a looping GIF with ffmpeg. The demo copy is quit by its own PID: never by name, since the copy
# you use every day has the same process name and must keep running.
#
# CW_DEMO_FRAMES=<folder> keeps the captured PNG frames there, for checking them.
# Needs Screen Recording permission for the app running this script (Terminal, iTerm, …), and ffmpeg.
#
#   scripts/record-demo.sh [seconds]     # default 10
set -euo pipefail
cd "$(dirname "$0")/.."

SECONDS_TO_RECORD="${1:-10}"
FPS=15
FFMPEG="$(command -v ffmpeg || echo /opt/homebrew/bin/ffmpeg)"
[ -x "$FFMPEG" ] || { echo "ffmpeg not found (brew install ffmpeg)." >&2; exit 1; }

scripts/build-app.sh

WORK="$(mktemp -d -t context-window-demo)"
DEMO_PID=""
cleanup() {
  if [ -n "$DEMO_PID" ] && kill -0 "$DEMO_PID" 2>/dev/null; then kill "$DEMO_PID" 2>/dev/null || true; fi
  if [ -n "${CW_DEMO_FRAMES:-}" ] && [ -d "$WORK/frames" ]; then rm -rf "$CW_DEMO_FRAMES"; cp -R "$WORK/frames" "$CW_DEMO_FRAMES"; fi
  rm -rf "$WORK"
}
trap cleanup EXIT

cp -R "build/Context Window.app" "$WORK/Demo.app"
mkdir -p "$WORK/frames"

# Run the copy's executable directly (not `open`), so we have its PID and its stdout.
"$WORK/Demo.app/Contents/MacOS/ContextWindow" --demo >"$WORK/demo.out" 2>"$WORK/demo.err" &
DEMO_PID=$!

WINDOW=""
for _ in $(seq 1 100); do
  WINDOW="$(sed -n 's/^window \([0-9][0-9]*\)$/\1/p' "$WORK/demo.out" | head -1)"
  [ -n "$WINDOW" ] && break
  kill -0 "$DEMO_PID" 2>/dev/null || { echo "The demo app quit early:" >&2; cat "$WORK/demo.err" >&2; exit 1; }
  sleep 0.1
done
[ -n "$WINDOW" ] || { echo "The demo app never reported its window." >&2; exit 1; }
echo "Demo running (pid $DEMO_PID), panel window $WINDOW. Recording ${SECONDS_TO_RECORD}s…"
sleep 0.4   # let the slide-in finish

# A capture takes longer than a frame, so captures overlap: one starts every 1/FPS s, in the background.
# Each file is named by its start time, so the GIF keeps real timing even if some run late.
END=$(perl -MTime::HiRes=time -e "printf '%.3f', time + $SECONDS_TO_RECORD")
while :; do
  NOW=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
  perl -e "exit($NOW < $END ? 0 : 1)" || break
  screencapture -x -o -l"$WINDOW" "$WORK/frames/$NOW.png" &
  perl -MTime::HiRes=sleep -e "sleep(1 / $FPS - 0.012)"
done
CAPTURES="$(jobs -p | grep -vx "$DEMO_PID" || true)"
[ -z "$CAPTURES" ] || wait $CAPTURES 2>/dev/null || true

kill "$DEMO_PID" 2>/dev/null || true
wait "$DEMO_PID" 2>/dev/null || true
DEMO_PID=""

COUNT=$(ls "$WORK/frames" | wc -l | tr -d ' ')
if [ "$COUNT" -lt 10 ]; then
  echo "Only $COUNT frames captured." >&2
  echo "Allow the app running this script in System Settings ▸ Privacy & Security ▸ Screen & System Audio Recording, then run it again." >&2
  exit 1
fi
# Without Screen Recording permission, window captures come back blank (or show only the wallpaper):
# a real frame of the panel has text and shapes, so it doesn't compress to almost nothing.
FIRST="$(ls "$WORK/frames" | sort -n | head -1)"
if [ "$(stat -f%z "$WORK/frames/$FIRST")" -lt 15000 ]; then
  echo "The captured frames look blank." >&2
  echo "Allow the app running this script in System Settings ▸ Privacy & Security ▸ Screen & System Audio Recording, then run it again." >&2
  exit 1
fi

# A concat list with each frame's real duration (from its capture time), so uneven capture keeps real speed.
LIST="$WORK/frames.txt"
: >"$LIST"
PREV=""
for f in $(ls "$WORK/frames" | sort -n); do
  T="${f%.png}"
  if [ -n "$PREV" ]; then
    echo "duration $(perl -e "printf '%.3f', $T - ${PREV%.png}")" >>"$LIST"
  fi
  echo "file '$WORK/frames/$f'" >>"$LIST"
  PREV="$f"
done
echo "duration 0.067" >>"$LIST"
echo "file '$WORK/frames/$PREV'" >>"$LIST"   # concat ignores the last duration without a repeat

# Captures are at the screen's pixel density (2x on Retina), without the window shadow. They go onto a
# 4:3 backdrop in the color of the site's corner slot (orange under its light tint), at least 16 px
# around: GIF transparency would stop ffmpeg from storing only what changes between frames.
BACKDROP=0xeb8755
read -r FW FH < <(sips -g pixelWidth -g pixelHeight "$WORK/frames/$FIRST" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w, h}')
W=$((FW + 32)); H=$((FH + 32))
if [ $((W * 3)) -gt $((H * 4)) ]; then H=$(((W * 3 / 4 + 1) / 2 * 2)); else W=$(((H * 4 / 3 + 1) / 2 * 2)); fi
"$FFMPEG" -v error -y -f concat -safe 0 -i "$LIST" -filter_complex \
  "color=c=$BACKDROP:s=${W}x${H}:r=$FPS[bg];[0:v]fps=$FPS[fg];[bg][fg]overlay=(W-w)/2:(H-h)/2:shortest=1,format=rgb24,split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
  -loop 0 "$WORK/demo.gif"

mkdir -p docs/media site/public
cp "$WORK/demo.gif" docs/media/demo.gif
cp "$WORK/demo.gif" site/public/demo.gif
SIZE=$(du -h docs/media/demo.gif | cut -f1)
LENGTH=$({ "$FFMPEG" -i docs/media/demo.gif 2>&1 || true; } | sed -n 's/.*Duration: \([0-9:.]*\).*/\1/p')
echo "Wrote docs/media/demo.gif and site/public/demo.gif ($COUNT frames captured, $SIZE, $LENGTH)."
