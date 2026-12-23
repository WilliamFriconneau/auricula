#!/bin/sh
# Renders the four Settings panes with demonstration data, in French, light and dark, for the
# earbuds and speakers scenarios (16 files), the Headphones pane of the "new output" scenario
# (2 files), an English Earbuds pane (1 file) and the sound panel for five scenarios
# (11 files): 30 PNG files. No audio or Bluetooth access.
# These are renders; scripts/capture-ui.sh takes real screen captures, panel included.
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
for scenario in speakers display-ddc display-plain micconflict firstlaunch; do
  "$BIN" --render-panel "$OUT/panneau-$scenario.png" --scenario "$scenario" -AppleLanguages '(fr)'
  echo "diag $scenario rc=$? $(ls "$OUT" | grep -c panneau)"
done
"$BIN" --render-panel "$OUT/panneau-speakers.en.png" --scenario speakers --light-only -AppleLanguages '(en)'
COUNT="$(ls "$OUT"/*.png | wc -l | tr -d ' ')"
[ "$COUNT" = "30" ] || { echo "expected 30 images, found $COUNT" >&2; exit 1; }
echo "rendered 30 images in $OUT"
