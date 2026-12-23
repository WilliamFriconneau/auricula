#!/bin/bash
# Real screen captures of the running app on demonstration data (--demo): the menu bar icon,
# the sound panel (open), its inputs expanded, a DDC screen, a screen without any control, the
# microphone-conflict note, the first-launch help and the About panel, light and dark, French
# and English. It clicks the menu bar item and the panel controls as a person would, so it also
# checks that the panel opens, that its controls are there and that they react. It takes over
# the screen and changes the system appearance: meant for a CI machine, not your Mac.
# One appearance per run, so that CI takes light and dark at the same time on two machines.
# Usage: scripts/capture-ui.sh light|dark <output-directory> [path-to-Auricula-binary]
set -euo pipefail
cd "$(dirname "$0")/.."
USAGE="usage: scripts/capture-ui.sh light|dark <output-directory> [binary]"
mode="${1:?$USAGE}"
case "$mode" in light|dark) ;; *) echo "$USAGE" >&2; exit 2 ;; esac
OUT="${2:?$USAGE}"
BIN="${3:-dist/Auricula.app/Contents/MacOS/Auricula}"
mkdir -p "$OUT"
PID=""
stop() { [ -z "$PID" ] || kill "$PID" 2>/dev/null || true; [ -z "$PID" ] || wait "$PID" 2>/dev/null || true; PID=""; }
trap stop EXIT

start() { # scenario language
  stop
  "$BIN" --demo "$1" -AppleLanguages "($2)" & disown
  PID=$!
  wait_for 'exists menu bar item 1 of menu bar (count of menu bars) of it'
}

# Runs AppleScript against the app process; "it" is the process.
ui() {
  osascript - "$PID" <<OSA
on run argv
  tell application "System Events"
    set p to first process whose unix id is ((item 1 of argv) as integer)
    tell p
      $1
    end tell
  end tell
end run
OSA
}

wait_for() {
  for _ in $(seq 40); do ui "$1" >/dev/null 2>&1 && return 0; sleep 0.25; done
  echo "timed out waiting for: $1" >&2
  ui "$1"
}

# The panel is a window of the app; clicks go to the element with the given identifier.
click_id() {
  ui "set hit to missing value
repeat with e in (entire contents of window 1)
  try
    if value of attribute \"AXIdentifier\" of e is \"$1\" then
      set hit to contents of e
      exit repeat
    end if
  end try
end repeat
if hit is missing value then error \"not found: $1\"
click hit" >/dev/null
}

panel_rect() { ui 'get {position, size} of window 1' | tr -d ' '; }

# Clicks the menu bar item, waits for the panel window, returns its frame.
open_panel() {
  (ui 'click menu bar item 1 of menu bar (count of menu bars) of it' >/dev/null 2>&1 &)
  wait_for 'exists window 1 of it'
  sleep 0.6
}

# One line per element: role, identifier, title, description, value. "entire contents" alone
# names buttons by their position only, which would hide their labels from check_text.
dump_panel() { # name
  ui 'set dumpText to ""
repeat with e in (entire contents of window 1)
  set elementLine to ""
  try
    set elementLine to (role of e) as text
  end try
  repeat with a in {"AXIdentifier", "AXTitle", "AXDescription", "AXValue"}
    try
      set v to value of attribute (contents of a) of e
      if v is not missing value then set elementLine to elementLine & " | " & (v as text)
    end try
  end repeat
  set dumpText to dumpText & elementLine & linefeed
end repeat
return dumpText' >"$OUT/$1.txt" 2>&1 || true
}

capture_panel() { # name [identifier-to-click-first]
  open_panel
  if [ -n "${2:-}" ]; then click_id "$2"; sleep 0.6; fi
  screencapture -x -R"$(panel_rect)" "$OUT/$1.png"
  dump_panel "$1"
  ui 'key code 53' >/dev/null 2>&1 || true
  sleep 0.3
}

check_text() { # file-name text
  grep -q "$2" "$OUT/$1" || { echo "$2 not found in $1:" >&2; head -40 "$OUT/$1" >&2; exit 1; }
}

osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $([ $mode = dark ] && echo true || echo false)" >/dev/null
sleep 2

# The menu bar icon with the panel closed, cropped to the right end of the bar.
start speakers fr
BAR="$(ui 'get {position, size} of menu bar 1 of it' | tr -d ' ')"
X="$(echo "$BAR" | cut -d, -f1)"; W="$(echo "$BAR" | cut -d, -f3)"
screencapture -x -R"$((X + W - 260)),0,260,24" "$OUT/icone-$mode.png"

# The panel for every scenario, French.
capture_panel "panneau-speakers-$mode"
check_text "panneau-speakers-$mode.txt" "Sortie"
capture_panel "panneau-entrees-$mode" "auricula.more"
check_text "panneau-entrees-$mode.txt" "Entrée"
start display-ddc fr
capture_panel "panneau-ecran-reglable-$mode"
check_text "panneau-ecran-reglable-$mode.txt" "Sortie"
capture_panel "sousmenu-ecran-$mode" "auricula.device.disclosure"
check_text "sousmenu-ecran-$mode.txt" "Touches de volume du clavier"
start earbuds fr
capture_panel "sousmenu-ecouteurs-$mode" "auricula.device.disclosure"
start display-plain fr
capture_panel "panneau-ecran-non-reglable-$mode"
check_text "panneau-ecran-non-reglable-$mode.txt" "Cet écran n’accepte pas"
start micconflict fr
capture_panel "panneau-conflit-$mode"
check_text "panneau-conflit-$mode.txt" "Laisser le bloqueur agir"
start firstlaunch fr
capture_panel "panneau-aide-$mode"
check_text "panneau-aide-$mode.txt" "Remplacer le bouton Son"

# English panel.
start speakers en
capture_panel "panneau-speakers-en-$mode"
check_text "panneau-speakers-en-$mode.txt" "Output"

# The About panel, still French.
open_panel
click_id "auricula.more"; sleep 0.6
click_id "auricula.about"
wait_for 'exists window 1 of it'
sleep 0.6
screencapture -x -R"$(ui 'get {position, size} of window 1' | tr -d ' ')" "$OUT/a-propos-$mode.png"
ls -l "$OUT"
