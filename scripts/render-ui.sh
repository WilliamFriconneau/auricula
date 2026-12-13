#!/bin/sh
# Renders the quick settings and the five Settings tabs, for the two demo scenarios (earbuds,
# speakers), in French, light and dark (24 files), then the "new output" scenario (quick settings
# and Casques tab, 4 files) and English renders of the quick settings and the Earbuds tab
# (light only, 2 files): 30 PNG files named <view>-<scenario>[.dark|.en].png.
# Renders of the real views with demonstration data; no audio or Bluetooth access.
# Usage: scripts/render-ui.sh <output-directory> [path-to-Auricula-binary]
set -eu
cd "$(dirname "$0")/.."
OUT="${1:?usage: scripts/render-ui.sh <output-directory> [binary]}"
BIN="${2:-dist/Auricula.app/Contents/MacOS/Auricula}"
[ -x "$BIN" ] || { echo "binary not found: $BIN (run scripts/build-app.sh first)" >&2; exit 1; }
mkdir -p "$OUT"
for scenario in earbuds speakers; do
  "$BIN" --render-quick "$OUT/rapide-$scenario.png" --scenario "$scenario" -AppleLanguages '(fr)'
  for tab in casques limiteur micro ecouteurs apropos; do
    "$BIN" --render-tab "$tab" "$OUT/$tab-$scenario.png" --scenario "$scenario" -AppleLanguages '(fr)'
  done
done
for view in rapide casques; do
  if [ "$view" = rapide ]; then
    "$BIN" --render-quick "$OUT/rapide-newoutput.png" --scenario newoutput -AppleLanguages '(fr)'
  else
    "$BIN" --render-tab casques "$OUT/casques-newoutput.png" --scenario newoutput -AppleLanguages '(fr)'
  fi
done
"$BIN" --render-quick "$OUT/rapide-earbuds.en.png" --scenario earbuds --light-only -AppleLanguages '(en)'
"$BIN" --render-tab ecouteurs "$OUT/ecouteurs-earbuds.en.png" --scenario earbuds --light-only -AppleLanguages '(en)'
COUNT="$(ls "$OUT"/*.png | wc -l | tr -d ' ')"
[ "$COUNT" = "30" ] || { echo "expected 30 images, found $COUNT" >&2; exit 1; }
echo "rendered 30 images in $OUT"
