#!/bin/sh
# Renders the Settings panes and the sound panel with demonstration data, in French and English,
# light and dark, into <output-directory>/fr and /en: the three panes for the earbuds and speakers
# scenarios, the Outputs pane with the equalizer on and with a curve suggested from a level test, for a new output, while renaming and after a
# failed rename, the iCloud states and the same-headphone question, and the panel for nine scenarios. 54 PNG files per language. No audio or
# Bluetooth access, no open session and no permission needed.
# These are renders, not screen captures: they show neither the menu bar nor a real window
# (title bar, translucency, focus). scripts/capture-ui.sh takes those.
# Known differences from the real window: in the Settings renders, the footer notes are aligned to
# the right, and the long WHO sentence of the Limiter pane is cut after "9…". Do not judge text
# alignment or truncation on these images; use the screen captures.
# Usage: scripts/render-ui.sh <output-directory> [path-to-Auricula-binary]
set -eu
cd "$(dirname "$0")/.."
OUT="${1:?usage: scripts/render-ui.sh <output-directory> [binary]}"
BIN="${2:-dist/Auricula.app/Contents/MacOS/Auricula}"
[ -x "$BIN" ] || { echo "binary not found: $BIN (run scripts/build-app.sh first)" >&2; exit 1; }
for lang in fr en; do
  mkdir -p "$OUT/$lang"
  for scenario in earbuds speakers; do
    for tab in casques limiteur general permissions; do
      # The limiter pane does not depend on the output: one image is enough.
      [ "$tab" = limiteur ] && [ "$scenario" = earbuds ] && continue
      "$BIN" --render-tab "$tab" "$OUT/$lang/$tab-$scenario.png" --scenario "$scenario" -AppleLanguages "($lang)"
    done
  done
  "$BIN" --render-tab casques "$OUT/$lang/casques-equalizer.png" --scenario equalizer -AppleLanguages "($lang)"
  "$BIN" --render-tab casques "$OUT/$lang/casques-equalizer-suggestion.png" --scenario equalizer-suggestion -AppleLanguages "($lang)"
  "$BIN" --render-tab casques "$OUT/$lang/casques-equalizer-both.png" --scenario equalizer-both -AppleLanguages "($lang)"
  "$BIN" --render-tab casques "$OUT/$lang/casques-equalizer-nothing.png" --scenario equalizer-nothing -AppleLanguages "($lang)"
  "$BIN" --render-tab casques "$OUT/$lang/casques-newoutput.png" --scenario newoutput -AppleLanguages "($lang)"
  for scenario in renaming renamefailed; do
    "$BIN" --render-tab casques "$OUT/$lang/ecouteurs-$scenario.png" --scenario "$scenario" -AppleLanguages "($lang)"
  done
  "$BIN" --render-tab casques "$OUT/$lang/casques-samephones.png" --scenario samephones -AppleLanguages "($lang)"
  "$BIN" --render-tab casques "$OUT/$lang/casques-screen-headphone.png" --scenario screen-headphone -AppleLanguages "($lang)"
  for scenario in sync sync-noicloud; do
    "$BIN" --render-tab general "$OUT/$lang/general-$scenario.png" --scenario "$scenario" -AppleLanguages "($lang)"
  done
  for scenario in speakers display-ddc display-plain micconflict firstlaunch newoutput samephones nokeyboard screen-headphone; do
    "$BIN" --render-panel "$OUT/$lang/panneau-$scenario.png" --scenario "$scenario" -AppleLanguages "($lang)"
  done
  COUNT="$(ls "$OUT/$lang"/*.png | wc -l | tr -d ' ')"
  [ "$COUNT" = "54" ] || { echo "expected 54 images in $lang, found $COUNT" >&2; exit 1; }
done
echo "rendered 108 images in $OUT"
