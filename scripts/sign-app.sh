#!/usr/bin/env bash
# Signs "build/Context Window.app" inside-out with the hardened runtime:
# cw-hook, Sparkle's nested helpers (as Sparkle documents for builds outside Xcode), Sparkle.framework, the app.
#
#   scripts/sign-app.sh <identity> [--timestamp]
#
# --timestamp adds a secure timestamp (needed for notarization; scripts/release.sh passes it).
# No --deep: Sparkle's Downloader.xpc keeps its own entitlements (--preserve-metadata=entitlements).
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${1:?usage: scripts/sign-app.sh <identity> [--timestamp]}"
APP="build/Context Window.app"
FLAGS=(--force --options runtime --sign "$IDENTITY")
[ "${2:-}" = --timestamp ] && FLAGS+=(--timestamp)

SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
codesign "${FLAGS[@]}" "$APP/Contents/MacOS/cw-hook"
codesign "${FLAGS[@]}" "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
codesign "${FLAGS[@]}" --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
codesign "${FLAGS[@]}" "$SPARKLE/Versions/B/Autoupdate"
codesign "${FLAGS[@]}" "$SPARKLE/Versions/B/Updater.app"
codesign "${FLAGS[@]}" "$SPARKLE"
codesign "${FLAGS[@]}" "$APP"
