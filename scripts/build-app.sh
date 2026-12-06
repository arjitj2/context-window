#!/usr/bin/env bash
# Builds "build/Context Window.app" (release, universal: arm64 and x86_64).
# Signs with a Developer ID Application identity when one is available (or CW_SIGN_IDENTITY), so macOS
# keeps privacy grants like Accessibility across rebuilds. Falls back to an ad-hoc signature.
set -euo pipefail
cd "$(dirname "$0")/.."

# Universal for the app bundle only; plain `swift build` / `swift test` stay native. Sparkle's binary
# xcframework is already universal, so the framework copied below is too.
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)"
APP="build/Context Window.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/ContextWindow" "$APP/Contents/MacOS/ContextWindow"
cp "$BIN/cw-hook" "$APP/Contents/MacOS/cw-hook"
# Sparkle (updates). ditto keeps the framework's symlinks. The app finds it through its
# @executable_path/../Frameworks rpath (Package.swift); drop SwiftPM's absolute build-folder rpaths
# so the app never loads a framework from a .build folder.
mkdir -p "$APP/Contents/Frameworks"
ditto "$BIN/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
otool -l "$APP/Contents/MacOS/ContextWindow" | awk '/LC_RPATH/{r=1} r&&/ path /{print $2; r=0}' | { grep '/\.build/' || true; } \
  | while read -r rpath; do install_name_tool -delete_rpath "$rpath" "$APP/Contents/MacOS/ContextWindow"; done
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Optional version overrides for the built bundle only (scripts/release.sh --dry-run uses them).
if [ -n "${CW_VERSION:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $CW_VERSION" "$APP/Contents/Info.plist"
fi
if [ -n "${CW_BUILD:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $CW_BUILD" "$APP/Contents/Info.plist"
fi
# App icon (Info.plist CFBundleIconFile) and the menu bar template image; scripts/make-icons.sh makes both.
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/MenuBarIcon.pdf "$APP/Contents/Resources/MenuBarIcon.pdf"
# Chess puzzles (Lichess, CC0), read with ChessPuzzleSet(contentsOf: Bundle.main.url(forResource:withExtension:)).
cp Resources/chess-puzzles.txt "$APP/Contents/Resources/chess-puzzles.txt"

IDENTITY="${CW_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)}"
# scripts/sign-app.sh signs inside-out: cw-hook, Sparkle's helpers, Sparkle.framework, then the app.
if [ -n "$IDENTITY" ] && scripts/sign-app.sh "$IDENTITY" 2>/dev/null; then
  echo "Built $APP (signed: $IDENTITY)"
else
  [ -n "$IDENTITY" ] && echo "Couldn't use \"$IDENTITY\" (run this script once in Terminal and choose Always Allow on the keychain prompt)."
  codesign --force --deep --sign - "$APP" >/dev/null
  echo "Built $APP (ad-hoc signed; privacy grants may reset on rebuild)"
fi
