#!/usr/bin/env bash
# Makes the clip for social posts: docs/media/social/context-window.mp4 (1080×1080, 60 fps, no audio) and a
# smaller GIF of it, context-window.gif.
#
# Builds the app, copies it to a temporary folder and runs the COPY with --demo --demo-social (see
# SocialDemo.swift): no window, a fixed clock and fixed seeds, the games playing themselves, so every run gives
# the same clip. Its frames go straight to ffmpeg through a pipe. Nothing is captured from the screen. A copy that
# hangs is stopped by its own PID: never by name, since the copy you use every day has the same process name.
#
#   scripts/record-social-demo.sh
set -euo pipefail
cd "$(dirname "$0")/.."

FFMPEG="$(command -v ffmpeg || echo /opt/homebrew/bin/ffmpeg)"
[ -x "$FFMPEG" ] || { echo "ffmpeg not found (brew install ffmpeg)." >&2; exit 1; }

scripts/build-app.sh

WORK="$(mktemp -d -t context-window-social)"
DEMO_PID=""; ENCODER_PID=""
cleanup() {
  for pid in "$DEMO_PID" "$ENCODER_PID"; do
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null || true; fi
  done
  rm -rf "$WORK"
}
trap cleanup EXIT
cp -R "build/Context Window.app" "$WORK/Demo.app"
mkfifo "$WORK/frames"

# H.264 High, yuv420p and bt709, with the index first: what X and LinkedIn play inline.
"$FFMPEG" -v error -y -f rawvideo -pixel_format rgba -video_size 1080x1080 -framerate 60 -i "$WORK/frames" \
  -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
  -c:v libx264 -profile:v high -preset slow -crf 18 -movflags +faststart -an "$WORK/clip.mp4" </dev/null &
ENCODER_PID=$!
"$WORK/Demo.app/Contents/MacOS/ContextWindow" --demo --demo-social "$WORK/frames" >"$WORK/out.txt" 2>"$WORK/err.txt" &
DEMO_PID=$!
echo "Rendering (pid $DEMO_PID)…"
for _ in $(seq 1 3000); do kill -0 "$DEMO_PID" 2>/dev/null || break; sleep 0.1; done
if kill -0 "$DEMO_PID" 2>/dev/null; then echo "The demo app didn't finish in 5 minutes; stopping it." >&2; exit 1; fi
wait "$DEMO_PID" || true
DEMO_PID=""
if ! grep -q '^frames' "$WORK/out.txt"; then cat "$WORK/out.txt" "$WORK/err.txt" >&2; exit 1; fi
wait "$ENCODER_PID"
ENCODER_PID=""

"$FFMPEG" -v error -y -i "$WORK/clip.mp4" -filter_complex \
  "fps=20,scale=600:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
  -loop 0 "$WORK/clip.gif"

mkdir -p docs/media/social
cp "$WORK/clip.mp4" docs/media/social/context-window.mp4
cp "$WORK/clip.gif" docs/media/social/context-window.gif
for f in docs/media/social/context-window.mp4 docs/media/social/context-window.gif; do
  echo "Wrote $f ($(du -h "$f" | cut -f1 | tr -d ' '))"
done
