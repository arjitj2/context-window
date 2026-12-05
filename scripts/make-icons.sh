#!/usr/bin/env bash
# Regenerates the icons from the SVGs in Resources/brand. The outputs are committed, so building the app
# doesn't need these tools. Needs rsvg-convert (brew install librsvg), plus iconutil and python3 (macOS).
#   Resources/AppIcon.icns          app icon (logo.svg; logo-small.svg for the 16 and 32 px images)
#   Resources/MenuBarIcon.pdf       menu bar template image (menubar.svg)
#   Resources/brand/logo-512.png, logo-1024.png, favicon.svg, favicon.ico   for the website
set -euo pipefail
cd "$(dirname "$0")/.."
command -v rsvg-convert >/dev/null || { echo "rsvg-convert not found: brew install librsvg" >&2; exit 1; }

BRAND=Resources/brand
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

png() { # png <svg> <pixels> <out>
  rsvg-convert -w "$2" -h "$2" "$1" -o "$3"
}

# App icon. Small sizes use the redrawn small artwork so the outline stays crisp.
SET="$TMP/AppIcon.iconset"
mkdir -p "$SET"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    px=$((size * scale))
    name="icon_${size}x${size}"; [ "$scale" = 2 ] && name="${name}@2x"
    src="$BRAND/logo.svg"; [ "$px" -le 32 ] && src="$BRAND/logo-small.svg"
    png "$src" "$px" "$SET/$name.png"
  done
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns

# Menu bar: vector PDF, loaded as an 18 pt template image.
rsvg-convert -f pdf "$BRAND/menubar.svg" -o Resources/MenuBarIcon.pdf

# Website.
png "$BRAND/logo.svg" 512 "$BRAND/logo-512.png"
png "$BRAND/logo.svg" 1024 "$BRAND/logo-1024.png"
cp "$BRAND/logo-small.svg" "$BRAND/favicon.svg"
for px in 16 32 48; do png "$BRAND/logo-small.svg" "$px" "$TMP/fav-$px.png"; done
python3 - "$BRAND/favicon.ico" "$TMP"/fav-16.png "$TMP"/fav-32.png "$TMP"/fav-48.png <<'PY'
# An .ico holding PNG images (supported by every current browser).
import struct, sys
out, pngs = sys.argv[1], sys.argv[2:]
datas = [open(p, "rb").read() for p in pngs]
sizes = [struct.unpack(">II", d[16:24]) for d in datas]
header = struct.pack("<HHH", 0, 1, len(datas))
offset = 6 + 16 * len(datas)
entries = b""
for (w, h), d in zip(sizes, datas):
    entries += struct.pack("<BBBBHHII", w % 256, h % 256, 0, 0, 1, 32, len(d), offset)
    offset += len(d)
open(out, "wb").write(header + entries + b"".join(datas))
PY

echo "Wrote Resources/AppIcon.icns, Resources/MenuBarIcon.pdf and the website files in $BRAND"
