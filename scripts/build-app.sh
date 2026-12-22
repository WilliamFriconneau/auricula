#!/bin/sh
# Builds Auricula.app (universal when possible), signs it ad hoc and zips it.
set -eu
cd "$(dirname "$0")/.."
OUT=dist
APP="$OUT/Auricula.app"
rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# BUILD_FLAGS="-c debug" gives a quick build for this Mac only (screen captures).
UNIVERSAL="${BUILD_FLAGS:--c release --arch arm64 --arch x86_64}"
if swift build $UNIVERSAL; then
  BIN="$(swift build $UNIVERSAL --show-bin-path)/Auricula"
else
  swift build -c release
  BIN="$(swift build -c release --show-bin-path)/Auricula"
fi

BIN_DIR="$(dirname "$BIN")"
cp "$BIN" "$APP/Contents/MacOS/Auricula"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/Auricula.icns "$APP/Contents/Resources/"
# Localized Info.plist strings (permission texts) belong to the app bundle itself.
for lproj in Resources/*.lproj; do cp -R "$lproj" "$APP/Contents/Resources/"; done
# SwiftPM resource bundle (interface translations). Bundle.module looks in Contents/Resources.
cp -R "$BIN_DIR/Auricula_AuriculaApp.bundle" "$APP/Contents/Resources/"
cp LICENSE "$APP/Contents/Resources/LICENSE"
codesign --force --deep --sign - "$APP"
codesign --verify --verbose "$APP"
# Packaging check: the translations must load from inside the app.
FR="$("$APP/Contents/MacOS/Auricula" --l10n-probe 'Quit Auricula' -AppleLanguages '(fr)')"
EN="$("$APP/Contents/MacOS/Auricula" --l10n-probe 'Quit Auricula' -AppleLanguages '(en)')"
echo "l10n probe: fr=[$FR] en=[$EN]"
if [ "$FR" != "$(printf 'fr\tQuitter Auricula')" ] || [ "$EN" != "$(printf 'en\tQuit Auricula')" ]; then
  echo "localization check failed" >&2
  exit 1
fi
ditto -c -k --keepParent "$APP" "$OUT/Auricula.zip"
echo "built $OUT/Auricula.zip"
