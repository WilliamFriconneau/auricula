#!/bin/sh
# End-to-end smoke test for the packaged app. Runs on a Mac with Xcode command-line
# tools. It builds the bundle, checks the signature and the localisation, renders the
# Settings panes to PNG and verifies the bundle structure. No hardware is needed.
set -eu
cd "$(dirname "$0")/.."

BIN="dist/Auricula.app/Contents/MacOS/Auricula"
APP="dist/Auricula.app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "== 1. Build the app bundle =="
sh scripts/build-app.sh

echo ""
echo "== 2. Verify the signature =="
codesign --verify --verbose "$APP"

echo ""
echo "== 3. Check the bundle structure =="
for f in "Contents/MacOS/Auricula" "Contents/Info.plist" \
         "Contents/Resources/Auricula_AuriculaApp.bundle" \
         "Contents/Resources/LICENSE" "Contents/Resources/fr.lproj" "Contents/Resources/en.lproj"; do
  if [ ! -e "$APP/$f" ]; then echo "missing: $f" >&2; exit 1; fi
done
ICON="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIconFile' "$APP/Contents/Info.plist")"
iconutil -c iconset "$APP/Contents/Resources/$ICON.icns" -o "$TMP/icon.iconset" || { echo "unreadable app icon: $ICON" >&2; exit 1; }
[ -s "$TMP/icon.iconset/icon_512x512@2x.png" ] || { echo "the app icon has no 1024 px image" >&2; exit 1; }
echo "bundle structure OK"

echo ""
echo "== 3b. Check the bundle version matches the app version =="
CODE_VERSION="$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/AuriculaApp/AppModel.swift)"
PLIST_VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
echo "code=$CODE_VERSION bundle=$PLIST_VERSION"
[ -n "$CODE_VERSION" ] && [ "$CODE_VERSION" = "$PLIST_VERSION" ] || { echo "version mismatch" >&2; exit 1; }

echo ""
echo "== 4. Check the binary is universal (or at least runnable) =="
file "$BIN" | grep -q "Mach-O" || { echo "binary is not Mach-O" >&2; exit 1; }
file "$BIN"

echo ""
echo "== 5. Render the Settings panes and the sound panel (108 images), check they are valid PNGs =="
check_png() {
  path="$1"
  [ -s "$path" ] || { echo "render missing or empty: $path" >&2; exit 1; }
  # PNG signature: 89 50 4E 47 0D 0A 1A 0A
  sig="$(od -An -tx1 -N8 "$path" | tr -d ' \n')"
  [ "$sig" = "89504e470d0a1a0a" ] || { echo "not a PNG: $path" >&2; exit 1; }
  echo "  OK $path ($(wc -c < "$path" | tr -d ' ') bytes)"
}
# RENDER_DIR keeps the images (CI uploads them); by default they go away with the temporary folder.
UI="${RENDER_DIR:-$TMP/ui}"
sh scripts/render-ui.sh "$UI" "$BIN"
for path in "$UI"/*/*.png; do check_png "$path"; done

echo ""
echo "== 6. Localisation probe (fr + en) =="
FR="$("$BIN" --l10n-probe 'Quit Auricula' -AppleLanguages '(fr)')"
EN="$("$BIN" --l10n-probe 'Quit Auricula' -AppleLanguages '(en)')"
echo "fr=[$FR] en=[$EN]"
[ "$FR" = "$(printf 'fr\tQuitter Auricula')" ] || { echo "fr probe failed" >&2; exit 1; }
[ "$EN" = "$(printf 'en\tQuit Auricula')" ] || { echo "en probe failed" >&2; exit 1; }

echo ""
echo "E2E smoke test passed."
