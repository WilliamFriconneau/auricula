#!/bin/sh
# Renders the four Settings panes with demonstration data, in French, light and dark, for the
# earbuds and speakers scenarios (16 files), the Headphones pane of the "new output" scenario
# (2 files) and an English Earbuds pane (1 file): 19 PNG files. No audio or Bluetooth access.
# These are renders; scripts/capture-ui.sh takes real screen captures, menu included.
# Usage: scripts/render-ui.sh <output-directory> [path-to-Auricula-binary]
set -eu
cd "$(dirname "$0")/.."
OUT="${1:?usage: scripts/render-ui.sh <output-directory> [binary]}"
BIN="${2:-dist/Auricula.app/Contents/MacOS/Auricula}"
[ -x "$BIN" ] || { echo "binary not found: $BIN (run scripts/build-app.sh first)" >&2; exit 1; }
mkdir -p "$OUT"
for scenario in earbuds speakers; do
  for tab in casques limiteur micro ecouteurs; do
    "$BIN" --render-tab "$tab" "$OUT/$tab-$scenario.png" --scenario "$scenario" -AppleLanguages '(fr)'
  done
done
"$BIN" --render-tab casques "$OUT/casques-newoutput.png" --scenario newoutput -AppleLanguages '(fr)'
"$BIN" --render-tab ecouteurs "$OUT/ecouteurs-earbuds.en.png" --scenario earbuds --light-only -AppleLanguages '(en)'
COUNT="$(ls "$OUT"/*.png | wc -l | tr -d ' ')"
[ "$COUNT" = "19" ] || { echo "expected 19 images, found $COUNT" >&2; exit 1; }
echo "rendered 19 images in $OUT"
