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
# One build per architecture, joined with lipo: asked for both at once, SwiftPM records the
# deployment target as the SDK, and macOS then draws the app with the old appearance.
if [ -n "${BUILD_FLAGS:-}" ]; then
  swift build $BUILD_FLAGS
  BIN="$(swift build $BUILD_FLAGS --show-bin-path)/Auricula"
else
  swift build -c release --arch arm64
  BIN="$(swift build -c release --arch arm64 --show-bin-path)/Auricula"
  swift build -c release --arch x86_64
  X86="$(swift build -c release --arch x86_64 --show-bin-path)/Auricula"
  mkdir -p "$OUT/universal"
  lipo -create "$BIN" "$X86" -output "$OUT/universal/Auricula"
  cp -R "$(dirname "$BIN")/Auricula_AuriculaApp.bundle" "$OUT/universal/"
  BIN="$OUT/universal/Auricula"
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
# The recorded SDK must be the one installed, never the deployment target.
SDK="$(xcrun --sdk macosx --show-sdk-version)"
vtool -show-build "$APP/Contents/MacOS/Auricula" | awk -v want="${SDK%%.*}" '
  $1 == "sdk" { n++; split($2, v, "."); if (v[1] != want) bad = 1; print "linked SDK " $2 }
  END { exit (n == 0 || bad) }' || { echo "the binary does not record SDK $SDK" >&2; exit 1; }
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
