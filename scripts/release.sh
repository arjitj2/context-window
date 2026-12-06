#!/usr/bin/env bash
# Builds a signed, notarized, stapled release of Context Window and its DMG.
#
#   scripts/release.sh <short-version>                        e.g. scripts/release.sh 1.0.0
#   scripts/release.sh --notes-file <file> <short-version>    release notes from a file
#   scripts/release.sh --dry-run <short-version>              same build; no commit, tag, release or appcast change
#
# A real release runs on a clean `main`: swift test, bump the version in Resources/Info.plist,
# commit "Release <version>", tag v<version>, build, sign (hardened runtime + secure timestamp),
# notarize and staple the app, build build/ContextWindow-<version>.dmg, sign, notarize and staple
# that, verify with spctl and codesign, and print the DMG's path, size and SHA-256. Then it publishes:
# pushes the tag, creates the GitHub release v<version> on arjitj2/context-window with the DMG as
# ContextWindow-<version>.dmg and as ContextWindow.dmg (the stable name behind the site's download links),
# adds an item for it to site/public/appcast.xml (EdDSA-signed by Sparkle's sign_update with the key in the
# login keychain) and commits that. Pushing main, which deploys the site, stays manual. See docs/releasing.md.
#
# Notarization uses the notarytool keychain profile "context-window" (CW_NOTARY_PROFILE overrides).
# A dry run without that profile stops after signing, before notarizing.
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE="${CW_NOTARY_PROFILE:-context-window}"
PLIST="Resources/Info.plist"
APP="build/Context Window.app"
REPO="arjitj2/context-window"
APPCAST="site/public/appcast.xml"
SIGN_UPDATE=".build/artifacts/sparkle/Sparkle/bin/sign_update"

usage() { echo "usage: scripts/release.sh [--dry-run] [--notes-file <file>] <short-version, e.g. 1.0.0>" >&2; exit 2; }
die() { echo "release: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

DRY_RUN=0
VERSION=""
NOTES_FILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --notes-file) [ $# -ge 2 ] || usage; NOTES_FILE="$2"; shift ;;
    -h|--help) usage ;;
    -*) usage ;;
    *) [ -z "$VERSION" ] || usage; VERSION="$1" ;;
  esac
  shift
done
[ -n "$VERSION" ] || usage
[ -z "$NOTES_FILE" ] || [ -f "$NOTES_FILE" ] || die "notes file \"$NOTES_FILE\" doesn't exist"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version must look like 1.0.0 (got \"$VERSION\")"

TAG="v$VERSION"
DMG="build/ContextWindow-$VERSION.dmg"

# --- 1. Preconditions -------------------------------------------------------------------------

step "Checking the working tree"
BRANCH="$(git rev-parse --abbrev-ref HEAD)"
DIRTY="$(git status --porcelain)"
if [ "$DRY_RUN" = 1 ]; then
  [ "$BRANCH" = main ] || echo "warning: on \"$BRANCH\", not main (allowed in a dry run)"
  [ -z "$DIRTY" ] || echo "warning: the working tree has uncommitted changes (allowed in a dry run)"
else
  [ "$BRANCH" = main ] || die "releases run on main (on \"$BRANCH\")"
  [ -z "$DIRTY" ] || die "the working tree has uncommitted changes; commit or discard them first"
  ! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || die "tag $TAG already exists"
  # Publishing needs these; check now rather than after a long notarization.
  command -v gh >/dev/null || die "the GitHub CLI (gh) isn't installed"
  gh auth status >/dev/null 2>&1 || die "gh isn't signed in (gh auth login)"
  ! gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1 || die "GitHub release $TAG already exists on $REPO"
  [ -f "$APPCAST" ] || die "$APPCAST is missing"
  ! grep -q "<sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>" "$APPCAST" \
    || die "$APPCAST already has an item for $VERSION"
fi

HAVE_PROFILE=1
if ! xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  HAVE_PROFILE=0
  MSG="notarytool keychain profile \"$PROFILE\" is missing or doesn't work. Create it once (see docs/releasing.md):
  xcrun notarytool store-credentials $PROFILE --apple-id <your Apple ID email> --team-id 3C8YQRW3SR"
  if [ "$DRY_RUN" = 1 ]; then
    echo "warning: $MSG"
    echo "warning: this dry run stops after signing, before notarizing."
  else
    die "$MSG"
  fi
fi

# dmgbuild (pinned) in a venv under .build, made once; it writes the DMG window's layout without Finder.
DMGBUILD_VERSION="1.6.5"
DMGBUILD_VENV=".build/dmgbuild-venv"
DMGBUILD="$DMGBUILD_VENV/bin/dmgbuild"
if ! "$DMGBUILD_VENV/bin/pip" show dmgbuild 2>/dev/null | grep -qx "Version: $DMGBUILD_VERSION"; then
  step "Setting up dmgbuild $DMGBUILD_VERSION in $DMGBUILD_VENV"
  rm -rf "$DMGBUILD_VENV"
  python3 -m venv "$DMGBUILD_VENV" || die "couldn't make a Python venv for dmgbuild"
  "$DMGBUILD_VENV/bin/pip" install -q "dmgbuild==$DMGBUILD_VERSION" || die "couldn't install dmgbuild $DMGBUILD_VERSION"
fi

IDENTITY="${CW_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)}"
[ -n "$IDENTITY" ] || die "no Developer ID Application identity in the keychain"
echo "Signing identity: $IDENTITY"

# --- 2. Tests ---------------------------------------------------------------------------------

step "Running swift test"
swift test

# --- 3. Version bump, commit, tag ---------------------------------------------------------------

OLD_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST")"
[[ "$OLD_BUILD" =~ ^[0-9]+$ ]] || die "CFBundleVersion in $PLIST is \"$OLD_BUILD\", not an integer"
BUILD=$((OLD_BUILD + 1))

if [ "$DRY_RUN" = 1 ]; then
  step "Dry run: building $VERSION ($BUILD) without changing $PLIST, committing or tagging"
else
  step "Setting version $VERSION ($BUILD), committing and tagging $TAG"
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$PLIST"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$PLIST"
  git add "$PLIST"
  git commit -q -m "Release $VERSION"
  git tag -a "$TAG" -m "Context Window $VERSION"
  echo "Committed $(git rev-parse --short HEAD) and tagged $TAG (not pushed)"
fi

# --- 4. Build ---------------------------------------------------------------------------------

step "Building the app"
CW_VERSION="$VERSION" CW_BUILD="$BUILD" CW_SIGN_IDENTITY="$IDENTITY" scripts/build-app.sh
# Capture first: `codesign | grep -q` under pipefail fails when grep exits early (SIGPIPE).
SIGNATURE="$(codesign -dvv "$APP" 2>&1 || true)"
grep -q "^Authority=Developer ID Application" <<<"$SIGNATURE" \
  || die "build-app.sh fell back to ad-hoc signing (run it once in Terminal and choose Always Allow on the keychain prompt)"

# --- 5. Sign: hardened runtime + secure timestamp, inner binary first ---------------------------

step "Signing with hardened runtime and a secure timestamp"
scripts/sign-app.sh "$IDENTITY" --timestamp
codesign --verify --deep --strict --verbose=2 "$APP"

if [ "$HAVE_PROFILE" = 0 ]; then
  step "Stopping before notarization (no \"$PROFILE\" keychain profile)"
  echo "Signed app: $APP"
  exit 0
fi

# --- 6/7. Notarize and staple -----------------------------------------------------------------

# notarize <file>: submits, waits, and fails with the notary log unless the status is Accepted.
notarize() {
  local file="$1" out id status
  out="$(xcrun notarytool submit "$file" --keychain-profile "$PROFILE" --wait --output-format json)" \
    || die "notarytool submit failed for $file"
  echo "$out"
  id="$(plutil -extract id raw -o - - <<<"$out" 2>/dev/null || true)"
  status="$(plutil -extract status raw -o - - <<<"$out" 2>/dev/null || true)"
  if [ "$status" != Accepted ]; then
    [ -z "$id" ] || xcrun notarytool log "$id" --keychain-profile "$PROFILE" >&2 || true
    die "notarization of $file ended with status \"${status:-unknown}\""
  fi
}

step "Notarizing the app"
ZIP="build/ContextWindow-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
notarize "$ZIP"
rm -f "$ZIP"
xcrun stapler staple "$APP"

step "Building $DMG"
# dmgbuild lays out the window (background, icon positions, size) from Resources/dmg/settings.py.
rm -f "$DMG"
"$DMGBUILD" -s Resources/dmg/settings.py -D app="$PWD/$APP" -D background="$PWD/Resources/dmg/background.tiff" \
  "Context Window" "$DMG" 2>&1 | grep -v "is deprecated" || true
[ -f "$DMG" ] || die "dmgbuild didn't make $DMG"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"

step "Notarizing the DMG"
notarize "$DMG"
xcrun stapler staple "$DMG"

# --- 8. Verify --------------------------------------------------------------------------------

step "Verifying"
codesign --verify --deep --strict --verbose=2 "$APP"
spctl -a -vv "$APP"
spctl -a -vv -t install "$DMG"
xcrun stapler validate "$APP"
xcrun stapler validate "$DMG"

# --- 9. Publish: GitHub release and appcast ----------------------------------------------------

ASSET_URL="https://github.com/$REPO/releases/download/$TAG/ContextWindow-$VERSION.dmg"
if [ "$DRY_RUN" = 1 ]; then
  step "Dry run: no GitHub release, no appcast change"
else
  # Sign first: if the keychain prompt is refused, nothing has been published yet.
  step "Signing the DMG for Sparkle"
  # SwiftPM unpacks Sparkle's release, tools included, into .build/artifacts.
  [ -x "$SIGN_UPDATE" ] || die "Sparkle's sign_update isn't in .build/artifacts (run swift package resolve)"
  # Prints: sparkle:edSignature="..." length="..." (allow the keychain prompt for the private EdDSA key).
  ED_ATTRS="$("$SIGN_UPDATE" "$DMG")" || die "sign_update failed"
  [[ "$ED_ATTRS" =~ ^sparkle:edSignature=\"[^\"]+\"\ length=\"[0-9]+\"$ ]] \
    || die "unexpected sign_update output: $ED_ATTRS"

  # The release points at the tag, so the tag goes up first (main is pushed by hand afterwards).
  step "Pushing $TAG and creating the GitHub release"
  git push origin "refs/tags/$TAG"
  STABLE_DIR="build/release-assets"
  rm -rf "$STABLE_DIR" && mkdir -p "$STABLE_DIR"
  cp "$DMG" "$STABLE_DIR/ContextWindow.dmg"
  if [ -n "$NOTES_FILE" ]; then NOTES_ARGS=(--notes-file "$NOTES_FILE"); else NOTES_ARGS=(--generate-notes); fi
  gh release create "$TAG" --repo "$REPO" --verify-tag --title "Context Window $VERSION" "${NOTES_ARGS[@]}" \
    "$DMG" "$STABLE_DIR/ContextWindow.dmg"
  rm -rf "$STABLE_DIR"

  step "Adding $VERSION ($BUILD) to $APPCAST"
  MIN_SYSTEM="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$APP/Contents/Info.plist")"
  ITEM="$(cat <<ITEM
    <item>
      <title>$VERSION</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MIN_SYSTEM</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/$REPO/releases/tag/$TAG</sparkle:fullReleaseNotesLink>
      <enclosure url="$ASSET_URL" $ED_ATTRS type="application/octet-stream"/>
    </item>
ITEM
)"
  # Newest first: the new item goes before the first existing <item>, or before </channel> in an empty feed.
  ITEM="$ITEM" awk '!done && (/^[[:space:]]*<item>/ || /^[[:space:]]*<\/channel>/) { print ENVIRON["ITEM"]; done=1 } { print }
    END { if (!done) exit 1 }' "$APPCAST" > "$APPCAST.new" || die "couldn't find <item> or </channel> in $APPCAST"
  mv "$APPCAST.new" "$APPCAST"
  xmllint --noout "$APPCAST" || die "$APPCAST is not well-formed XML"
  git add "$APPCAST"
  git commit -q -m "Appcast: Context Window $VERSION"
  echo "Committed $(git rev-parse --short HEAD) (not pushed)"
fi

# --- 10. Report --------------------------------------------------------------------------------

step "Done"
SIZE_BYTES="$(stat -f %z "$DMG")"
echo "DMG:     $(pwd)/$DMG"
echo "Size:    $(du -h "$DMG" | cut -f1 | tr -d ' ') ($SIZE_BYTES bytes)"
echo "SHA-256: $(shasum -a 256 "$DMG" | cut -d' ' -f1)"
echo "Version: $VERSION ($BUILD)"
if [ "$DRY_RUN" = 1 ]; then
  echo "Dry run: nothing was committed, tagged or published."
else
  echo "Release: https://github.com/$REPO/releases/tag/$TAG"
  echo "Next:"
  echo "  1. git push origin main    # the Release and Appcast commits; Vercel deploys the new appcast"
  echo "  2. Check https://contextwindow.arjit.me/appcast.xml lists $VERSION ($BUILD), and"
  echo "     https://contextwindow.arjit.me/download downloads ContextWindow.dmg from this release."
fi
