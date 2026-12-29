#!/bin/sh
# Builds Auricula.app (universal when possible), signs it ad hoc and zips it.
set -eu
cd "$(dirname "$0")/.."

# The build number lives in Resources/build-history.txt, and Resources/Info.plist copies its last
# line. Refusing to build when they disagree is what makes a forgotten number impossible: 0.2.8 and
# 0.2.9 both went out as build 12, and nothing could tell their two binaries apart.
HISTORY=Resources/build-history.txt
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Resources/Info.plist)"
LAST="$(grep -v '^[[:space:]]*#' "$HISTORY" | grep -v '^[[:space:]]*$' | tail -1 \
  | sed 's/[[:space:]]\{1,\}/ /g; s/ $//')"
if [ "$LAST" != "$VERSION $BUILD current" ]; then
  echo "build-history: Resources/Info.plist says $VERSION build $BUILD, the file ends with [$LAST]" >&2
  exit 1
fi
USES="$(grep -v '^[[:space:]]*#' "$HISTORY" | awk -v b="$BUILD" '$2 == b { n++ } END { print n + 0 }')"
if [ "$USES" != "1" ]; then
  echo "build-history: build $BUILD appears $USES times, one version carries it" >&2
  exit 1
fi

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
  # A scratch directory per architecture: a shared one lets the second build overwrite the first.
  for ARCH in arm64 x86_64; do
    swift build -c release --arch "$ARCH" --scratch-path ".build/$ARCH"
  done
  BIN_ARM="$(swift build -c release --arch arm64 --scratch-path .build/arm64 --show-bin-path)"
  BIN_X86="$(swift build -c release --arch x86_64 --scratch-path .build/x86_64 --show-bin-path)"
  mkdir -p "$OUT/universal"
  lipo -create "$BIN_ARM/Auricula" "$BIN_X86/Auricula" -output "$OUT/universal/Auricula"
  cp -R "$BIN_ARM/Auricula_AuriculaApp.bundle" "$OUT/universal/"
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
# Sparkle: keep its symbolic links (cp -R), and let the binary find it.
SPARKLE_DIR="${BIN_ARM:-$BIN_DIR}/Sparkle.framework"
[ -d "$SPARKLE_DIR" ] || { echo "Sparkle.framework not found in $SPARKLE_DIR" >&2; exit 1; }
mkdir -p "$APP/Contents/Frameworks"
cp -R "$SPARKLE_DIR" "$APP/Contents/Frameworks/"
# The recorded SDK must be the one installed, never the deployment target.
SDK="$(xcrun --sdk macosx --show-sdk-version)"
# Some SwiftPM versions record the deployment target as the SDK, even one architecture at a time,
# and macOS then draws the app with the old appearance: write the right value before signing.
BINARY="$APP/Contents/MacOS/Auricula"
if vtool -show-build "$BINARY" | awk -v want="${SDK%%.*}" '$1 == "sdk" { split($2, v, "."); if (v[1] != want) bad = 1 } END { exit !bad }'; then
  vtool -set-build-version macos 13.0 "$SDK" -replace -output "$BINARY.sdk" "$BINARY"
  cat "$BINARY.sdk" >"$BINARY"
  rm "$BINARY.sdk"
fi
vtool -show-build "$APP/Contents/MacOS/Auricula" | awk -v want="${SDK%%.*}" '
  $1 == "sdk" { n++; split($2, v, "."); if (v[1] != want) bad = 1; print "linked SDK " $2 }
  END { exit (n == 0 || bad) }' || { echo "the binary does not record SDK $SDK" >&2; exit 1; }
# And the oldest supported system must stay the one Package.swift declares.
vtool -show-build "$APP/Contents/MacOS/Auricula" | awk '
  $1 == "minos" { n++; print "minimum macOS " $2; if ($2 + 0 > 13) bad = 1 }
  END { exit (n == 0 || bad) }' || { echo "the binary requires a newer macOS than 13" >&2; exit 1; }
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/Auricula"
# Inside out and without --deep, as Sparkle asks: the downloader keeps its entitlements.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
codesign -f -s - "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
codesign -f -s - --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
codesign -f -s - "$SPARKLE/Versions/B/Autoupdate"
codesign -f -s - "$SPARKLE/Versions/B/Updater.app"
codesign -f -s - "$SPARKLE"
codesign --force --sign - "$APP"
codesign --verify --deep --strict --verbose "$APP"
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
