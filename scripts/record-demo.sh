#!/usr/bin/env bash
# Makes the demo of the panel: docs/media/demo.gif (README) and site/public/demo.mp4 + demo-poster.png (site).
#
# Builds the app, copies it to a temporary folder and runs the COPY with --demo --demo-frames: the copy
# shows no window; it steps the demo (made-up threads, Runner playing itself; see DemoMode.swift) on a fixed
# clock, draws each frame of the panel itself at 2x and quits. Nothing is captured from the screen, so it
# needs no Screen Recording permission. ffmpeg then puts the frames on a backdrop and encodes them.
# If the copy hangs it's stopped by its own PID: never by name, since the copy you use every day has the
# same process name and must keep running.
#
#   scripts/record-demo.sh [seconds]     # default 10
#   CW_DEMO_FRAMES=<folder> keeps the rendered PNG frames there, for checking them.
set -euo pipefail
cd "$(dirname "$0")/.."

SECONDS_LONG="${1:-10}"
FPS=50
# The color of the site's corner slot (its orange under a light tint), so the panel sits in it seamlessly.
BACKDROP=0xeb8755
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

# Run the copy's executable directly (not `open`), so we have its PID.
"$WORK/Demo.app/Contents/MacOS/ContextWindow" --demo --demo-frames "$WORK/frames" --fps "$FPS" --seconds "$SECONDS_LONG" \
  >"$WORK/demo.out" 2>"$WORK/demo.err" &
DEMO_PID=$!
echo "Rendering ${SECONDS_LONG}s at $FPS fps (pid $DEMO_PID)…"
for _ in $(seq 1 1200); do
  kill -0 "$DEMO_PID" 2>/dev/null || break
  sleep 0.1
done
if kill -0 "$DEMO_PID" 2>/dev/null; then
  echo "The demo app didn't finish in 2 minutes; stopping it." >&2
  exit 1
fi
wait "$DEMO_PID" || true
DEMO_PID=""

EXPECTED=$(perl -e "printf '%d', $SECONDS_LONG * $FPS + 0.5")
COUNT=$(ls "$WORK/frames" 2>/dev/null | wc -l | tr -d ' ')
if [ "$COUNT" -ne "$EXPECTED" ]; then
  echo "Rendered $COUNT of $EXPECTED frames." >&2
  cat "$WORK/demo.err" >&2
  exit 1
fi

# The frames are the panel at 2x with transparent rounded corners. Put them on a 4:3 backdrop, at least
# 16 px around (GIF transparency would stop ffmpeg from storing only what changes between frames).
read -r FW FH < <(sips -g pixelWidth -g pixelHeight "$WORK/frames/00000.png" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w, h}')
W=$((FW + 32)); H=$((FH + 32))
if [ $((W * 3)) -gt $((H * 4)) ]; then H=$(((W * 3 / 4 + 1) / 2 * 2)); else W=$(((H * 4 / 3 + 1) / 2 * 2)); fi
COMPOSE="color=c=$BACKDROP:s=${W}x${H}:r=$FPS[bg];[bg][0:v]overlay=(W-w)/2:(H-h)/2:shortest=1,format=rgb24"
INPUT=(-framerate "$FPS" -i "$WORK/frames/%05d.png")

# README: a 50 fps GIF (2 cs per frame, the shortest delay browsers honor). The panel is a few flat colors.
"$FFMPEG" -v error -y "${INPUT[@]}" -filter_complex \
  "$COMPOSE,split[a][b];[a]palettegen=max_colors=96:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
  -r "$FPS" -loop 0 "$WORK/demo.gif"

# Site: H.264 video (smoother and smaller than the GIF), and its first frame as the poster.
"$FFMPEG" -v error -y "${INPUT[@]}" -filter_complex "$COMPOSE" \
  -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -movflags +faststart -r "$FPS" -an "$WORK/demo.mp4"
"$FFMPEG" -v error -y -i "$WORK/frames/00000.png" -filter_complex "color=c=$BACKDROP:s=${W}x${H}[bg];[bg][0:v]overlay=(W-w)/2:(H-h)/2" \
  -frames:v 1 "$WORK/demo-poster.png"

mkdir -p docs/media site/public
cp "$WORK/demo.gif" docs/media/demo.gif
cp "$WORK/demo.mp4" site/public/demo.mp4
cp "$WORK/demo-poster.png" site/public/demo-poster.png
for f in docs/media/demo.gif site/public/demo.mp4 site/public/demo-poster.png; do
  echo "Wrote $f ($(du -h "$f" | cut -f1 | tr -d ' '))"
done
echo "${COUNT} frames, ${SECONDS_LONG}s at $FPS fps, ${W}x${H}."
