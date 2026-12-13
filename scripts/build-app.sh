#!/bin/sh
# Builds Auricula.app (universal when possible), signs it ad hoc and zips it.
set -eu
cd "$(dirname "$0")/.."
OUT=dist
APP="$OUT/Auricula.app"
rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

UNIVERSAL="-c release --arch arm64 --arch x86_64"
if swift build $UNIVERSAL; then
  BIN="$(swift build $UNIVERSAL --show-bin-path)/Auricula"
else
  swift build -c release
  BIN="$(swift build -c release --show-bin-path)/Auricula"
fi

cp "$BIN" "$APP/Contents/MacOS/Auricula"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp LICENSE "$APP/Contents/Resources/LICENSE"
codesign --force --deep --sign - "$APP"
codesign --verify --verbose "$APP"
ditto -c -k --keepParent "$APP" "$OUT/Auricula.zip"
echo "built $OUT/Auricula.zip"
