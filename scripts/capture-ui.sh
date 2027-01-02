#!/bin/bash
# Real screen captures of the running app on demonstration data (--demo): the menu bar icon,
# the sound panel (open), its inputs expanded, a DDC screen, a screen without any control, the
# microphone-conflict note, the first-launch help and the About panel, light and dark, French
# and English. It clicks the menu bar item and the panel controls as a person would, so it also
# checks that the panel opens, that its controls are there and that they react. It takes over
# the screen and changes the system appearance: meant for a CI machine, not your Mac.
# One appearance per run.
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

start() { # scenario language [extra arguments]
  stop
  "$BIN" --demo "$1" -AppleLanguages "($2)" ${3+"${@:3}"} & disown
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

# "exists ..." answers false without failing, so the answer is read too.
wait_for() {
  local answer
  for _ in $(seq 40); do
    answer="$(ui "$1" 2>/dev/null)" && [ "$answer" != false ] && return 0
    sleep 0.25
  done
  echo "timed out waiting for: $1" >&2
  return 1
}

# The panel is a window of the app; clicks go to the element with the given identifier.
# A second argument narrows to a role: the device submenu gives all its elements one identifier.
click_id() {
  local role="${2:-}"
  ui "set hit to missing value
set found to entire contents of window 1
repeat with i from 1 to count of found
  try
    set e to item i of found
    if value of attribute \"AXIdentifier\" of e is \"$1\" and (\"$role\" is \"\" or (role of e) as text is \"$role\") then
      set hit to contents of e
      exit repeat
    end if
  end try
end repeat
if hit is missing value then error \"not found: $1\"
click hit" >/dev/null
}

panel_rect() { ui 'get {position, size} of window 1' | tr -d ' '; }

# The panel opens on a real mouse event: System Events' click on the menu bar item of a
# SwiftUI MenuBarExtra answers without opening anything on this macOS.
CLICKER="${TMPDIR:-/tmp}/auricula-click-at"
if [ ! -x "$CLICKER" ]; then
  swiftc -O "$(dirname "$0")/click-at.swift" -o "$CLICKER" ||
    { echo "cannot build the click helper" >&2; exit 1; }
fi

# Clicks the menu bar item, waits for the panel window, returns its frame. The item's frame is
# read again until it answers: the menu bars of the app come and go for a moment after launch.
open_panel() {
  local frame x y w h i tries
  frame=""
  for i in $(seq 20); do
    frame="$(ui 'get {position, size} of menu bar item 1 of menu bar (count of menu bars) of it' 2>/dev/null | tr -d ' ')"
    case "$frame" in
      [0-9]*,[0-9]*,[0-9]*,[0-9]*) break ;;
      *) frame="" ; sleep 0.25 ;;
    esac
  done
  [ -n "$frame" ] || { echo "no frame for the menu bar item" >&2; return 1; }
  x="$(echo "$frame" | cut -d, -f1)"; y="$(echo "$frame" | cut -d, -f2)"
  w="$(echo "$frame" | cut -d, -f3)"; h="$(echo "$frame" | cut -d, -f4)"
  for tries in 1 2 3; do
    "$CLICKER" "$((x + w / 2))" "$((y + h / 2))" >/dev/null || return 1
    sleep 0.8
    if [ "$(ui 'exists window 1' 2>/dev/null)" = "true" ]; then sleep 0.6; return 0; fi
  done
  echo "the panel did not open after three clicks" >&2
  return 1
}

# One line per element: role, identifier, title, description, value. "entire contents" alone
# names buttons by their position only, which would hide their labels from check_text.
dump_panel() { # name
  ui 'set dumpText to ""
set found to entire contents of window 1
repeat with i from 1 to count of found
  set e to item i of found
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
  # The element specifiers name the static texts, as a second source for check_text.
  ui 'get entire contents of window 1' >>"$OUT/$1.txt" 2>&1 || true
}

capture_panel() { # name [identifier-to-click-first]
  open_panel
  # A missed click leaves no picture: it would show the wrong state under this name.
  if [ -n "${2:-}" ] && ! click_id "$2"; then
    # Say what the panel holds, as an annotation: that is readable without the artifacts.
    dump_panel "$1-miss"
    warn "$1: could not click $2 :: $(grep -v '^missing value$' "$OUT/$1-miss.txt" | tr '%\n' ' |' | head -c 3500)"
  else
    sleep 0.6
    screencapture -x -R"$(panel_rect)" "$OUT/$1.png"
    dump_panel "$1"
  fi
  ui 'key code 53' >/dev/null 2>&1 || true
  sleep 0.3
}

# Text checks warn and go on: the pictures are what gets reviewed.
warn() { echo "::warning::$mode: $1"; }

check_text() { # file-name text
  grep -qs "$2" "$OUT/$1" || warn "$2 not found in $1"
}

osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $([ $mode = dark ] && echo true || echo false)" >/dev/null
sleep 2

# The menu bar icon with the panel closed, cropped around Auricula's own item: speakers,
# Bluetooth speaker and headphones.
bar_icon() { # scenario name
  start "$1" fr
  sleep 0.6
  ITEM="$(ui 'get {position, size} of menu bar item 1 of menu bar (count of menu bars) of it' | tr -d ' ')"
  IFS=, read -r IX IY IW IH <<<"$ITEM"
  screencapture -x -R"$((IX - 40)),$IY,$((IW + 80)),$IH" "$OUT/$2.png"
}
bar_icon speakers "icon-$mode"
bar_icon newoutput "icon-bluetooth-speaker-$mode"
bar_icon earbuds "icon-headphones-$mode"
start speakers fr

# The panel for every scenario, French.
capture_panel "panel-speakers-$mode"
check_text "panel-speakers-$mode.txt" "Sortie"
start speakers fr
capture_panel "panel-inputs-$mode" "auricula.more"
check_text "panel-inputs-$mode.txt" "Entrée"
start display-ddc fr
capture_panel "panel-screen-adjustable-$mode"
check_text "panel-screen-adjustable-$mode.txt" "Sortie"
start display-ddc fr
capture_panel "submenu-screen-$mode" "auricula.device.disclosure"
check_text "submenu-screen-$mode.txt" "Touches de volume du clavier"
start earbuds fr
capture_panel "submenu-earbuds-$mode" "auricula.device.disclosure"
start display-plain fr
capture_panel "panel-screen-not-adjustable-$mode"
check_text "panel-screen-not-adjustable-$mode.txt" "Cet écran n’accepte pas"
start micconflict fr
capture_panel "panel-conflict-$mode"
check_text "panel-conflict-$mode.txt" "Bloquer ce micro"
start firstlaunch fr
capture_panel "panel-help-$mode"
check_text "panel-help-$mode.txt" "Remplacer le bouton Son"

start newoutput fr
capture_panel "panel-headphone-question-$mode"
check_text "panel-headphone-question-$mode.txt" "C’est un casque"
start samephones fr
capture_panel "panel-same-headphone-$mode"
check_text "panel-same-headphone-$mode.txt" "le même casque"

# The panel once the first-launch help is dismissed: the window must shrink with it. The whole
# window is pictured, so a height left over shows as blank bands.
start firstlaunch fr
open_panel
before="$(panel_rect)"
if click_id "auricula.hint.ok" AXButton 2>/dev/null; then
  sleep 1
  after="$(panel_rect)"
  echo "$mode: hint dismissed, window before=$before after=$after"
  screencapture -x -R"$after" "$OUT/panel-after-got-it-$mode.png"
  dump_panel "panel-after-got-it-$mode"
else
  warn "after Got It: button not reached"
fi
ui 'key code 53' >/dev/null 2>&1 || true

# "Show More" opened and then closed again: the panel must come back to its first height, with
# no blank band left at the bottom.
start speakers fr
open_panel
base="$(panel_rect)"
if click_id "auricula.more"; then
  sleep 0.8
  opened="$(panel_rect)"
  if click_id "auricula.more"; then
    sleep 0.8
    closed="$(panel_rect)"
    echo "$mode: show more closed, window base=$base opened=$opened closed=$closed"
    screencapture -x -R"$closed" "$OUT/panel-inputs-collapsed-$mode.png"
    dump_panel "panel-inputs-collapsed-$mode"
  else
    warn "show more: second click not reached"
  fi
else
  warn "show more: first click not reached"
fi
ui 'key code 53' >/dev/null 2>&1 || true

# The same two states in English.
start firstlaunch en
open_panel
if click_id "auricula.hint.ok" AXButton 2>/dev/null; then
  sleep 1
  rect="$(panel_rect)"
  echo "$mode: hint dismissed (en), window=$rect"
  screencapture -x -R"$rect" "$OUT/panel-after-got-it-en-$mode.png"
else
  warn "after Got It (en): button not reached"
fi
ui 'key code 53' >/dev/null 2>&1 || true
start speakers en
open_panel
if click_id "auricula.more" && { sleep 0.8; click_id "auricula.more"; } 2>/dev/null; then
  sleep 0.8
  rect="$(panel_rect)"
  echo "$mode: show more closed (en), window=$rect"
  screencapture -x -R"$rect" "$OUT/panel-inputs-collapsed-en-$mode.png"
else
  warn "show more closed (en): not reached"
fi
ui 'key code 53' >/dev/null 2>&1 || true

# The panel once the first-launch help is dismissed: the window must shrink with it. The whole
# window is pictured, so a height left over shows as blank bands.
start firstlaunch fr
open_panel
if click_id "auricula.hint.ok"; then
  sleep 1
  screencapture -x -R"$(panel_rect)" "$OUT/panneau-apres-compris-$mode.png"
  dump_panel "panneau-apres-compris-$mode"
else
  warn "after Got It: button not reached"
fi
ui 'key code 53' >/dev/null 2>&1 || true

# English panel.
start newoutput en
capture_panel "panel-headphone-question-en-$mode"
start samephones en
capture_panel "panel-same-headphone-en-$mode"
check_text "panel-same-headphone-en-$mode.txt" "same headphone"
start speakers en
capture_panel "panel-speakers-en-$mode"
check_text "panel-speakers-en-$mode.txt" "Output"
start speakers en
capture_panel "panel-inputs-en-$mode" "auricula.more"
check_text "panel-inputs-en-$mode.txt" "Input"
start display-plain en
capture_panel "panel-screen-not-adjustable-en-$mode"
check_text "panel-screen-not-adjustable-en-$mode.txt" "does not accept"
start display-ddc en
capture_panel "submenu-screen-en-$mode" "auricula.device.disclosure"
check_text "submenu-screen-en-$mode.txt" "Keyboard volume keys"
start earbuds en
capture_panel "submenu-earbuds-en-$mode" "auricula.device.disclosure"
start micconflict en
capture_panel "panel-conflict-en-$mode"
check_text "panel-conflict-en-$mode.txt" "Use another microphone"
start firstlaunch en
capture_panel "panel-help-en-$mode"
check_text "panel-help-en-$mode.txt" "Replace Apple’s Sound button"

# The Settings window: the two entries of the panel, then the Limiter pane.
capture_window() { # name window-title
  if wait_for "exists window \"$2\""; then
    sleep 0.8
    local rect
    rect="$(ui "get {position, size} of window \"$2\"" 2>&1 | tr -d ' ')"
    screencapture -x -R"$rect" "$OUT/$1.png" ||
      warn "$1: no picture, window rect '$rect'; windows: $(ui 'get {name, position, size} of every window' 2>&1)"
  else
    warn "$1: settings window $2 not reached; windows: $(ui 'get name of every window' 2>&1)"
  fi
}

settings_shots() { # language suffix headphones-title earbuds-title limiter-title
  start earbuds "$1" -settings.pane outputs
  open_panel
  if click_id "auricula.more" && sleep 0.6 && click_id "auricula.settings"; then
    capture_window "settings-auricula$2-$mode" "$3"
  else
    warn "settings not reached ($1)"
  fi
  start earbuds "$1" -settings.pane limiter
  open_panel
  if click_id "auricula.more" && sleep 0.6 && click_id "auricula.settings"; then
    capture_window "settings-limiter$2-$mode" "$5"
  else
    warn "limiter settings not reached ($1)"
  fi
  start earbuds "$1"
  open_panel
  if click_id "auricula.device.disclosure" && sleep 0.6 && click_id "auricula.device.settings" AXButton; then
    capture_window "settings-earbuds$2-$mode" "$4"
  else
    warn "earbud settings not reached ($1)"
  fi
}
# The bottom of a long pane, and the General pane.
scroll_bottom() { # window-title
  ui "set found to entire contents of window \"$1\"
repeat with i from 1 to count of found
  try
    set e to item i of found
    if (role of e) as text is \"AXScrollBar\" then set value of e to 1.0
  end try
end repeat" >/dev/null
  sleep 0.8
}

has_role() { # role: whether window 1 holds such an element
  [ "$(ui "set found to entire contents of window 1
repeat with i from 1 to count of found
  try
    if (role of (item i of found)) as text is \"$1\" then return true
  end try
end repeat
return false")" = true ]
}

open_settings() { # language pane window-title
  start earbuds "$1" -settings.pane "$2"
  open_panel
  click_id "auricula.more" && sleep 0.6 && click_id "auricula.settings" && wait_for "exists window \"$3\""
}

# The name field must hold the focus and the current name.
click_rename() { # language
  click_id "auricula.earbuds.rename" AXButton
  sleep 0.8
  local field
  field="$(ui 'set found to entire contents of window 1
repeat with i from 1 to count of found
  try
    set e to item i of found
    if (role of e) as text is "AXTextField" then return ((value of attribute "AXFocused" of e) as text) & "|" & ((value of e) as text)
  end try
end repeat
return "none"')"
  case "$field" in
    "true|AirReps"*) ;;
    *) echo "::error::$mode: after Rename…, expected a focused field with the current name, got '$field' ($1)"; exit 1 ;;
  esac
}

# Clicking "Rename…" must reveal the name field: this one fails the run, it is a test.
more_shots() { # language suffix headphones-title earbuds-title microphone-title
  open_settings "$1" general "$5"
  capture_window "settings-general$2-$mode" "$5"
  open_settings "$1" outputs "$3"
  scroll_bottom "$3"
  capture_window "settings-outputs-bottom$2-$mode" "$3"
  open_settings "$1" outputs "$4"
  scroll_bottom "$4"
  capture_window "settings-earbuds-bottom$2-$mode" "$4"
  if has_role AXTextField; then echo "::error::$mode: name field shown before the click ($1)"; exit 1; fi
  click_rename "$1"
  # Escape closes the field; "Rename…" opens it again for the picture.
  ui 'set frontmost to true
key code 53' >/dev/null
  sleep 0.8
  if has_role AXTextField; then echo "::error::$mode: Escape did not close the name field ($1)"; exit 1; fi
  # So does "Cancel".
  click_rename "$1"
  click_id "auricula.earbuds.cancel" AXButton
  sleep 0.8
  if has_role AXTextField; then echo "::error::$mode: Cancel did not close the name field ($1)"; exit 1; fi
  click_rename "$1"
  capture_window "settings-earbuds-rename$2-$mode" "$4"
}

settings_shots fr "" "Sorties" "Sorties" "Limiteur"
settings_shots en "-en" "Outputs" "Outputs" "Limiter"
more_shots fr "" "Sorties" "Sorties" "Général"
more_shots en "-en" "Outputs" "Outputs" "General"

# The iCloud section, with a change waiting and without iCloud Drive.
for lang in fr en; do
  suffix=""; general="Général"; [ $lang = fr ] || { suffix="-en"; general="General"; }
  for scenario in sync sync-noicloud; do
    start "$scenario" $lang -settings.pane general
    open_panel
    if click_id "auricula.more" && sleep 0.6 && click_id "auricula.settings"; then
      capture_window "settings-$scenario$suffix-$mode" "$general"
    else
      warn "$scenario settings not reached ($lang)"
    fi
  done
done

# The optional speaker maximum: submenu off then on, and the Outputs pane with it on.
speaker_shots() { # language suffix outputs-title
  start speakers "$1" -settings.pane outputs
  open_panel
  if click_id "auricula.device.disclosure" && sleep 0.6; then
    screencapture -x -R"$(panel_rect)" "$OUT/submenu-speakers$2-$mode.png"
    if click_id "auricula.speaker.limit" && sleep 0.6; then
      screencapture -x -R"$(panel_rect)" "$OUT/submenu-speakers-limit$2-$mode.png"
      if click_id "auricula.more" && sleep 0.6 && click_id "auricula.settings"; then
        capture_window "settings-outputs-speakers$2-$mode" "$3"
      else
        warn "speaker settings not reached ($1)"
      fi
    else
      warn "speaker limit switch not reached ($1)"
    fi
  else
    warn "speaker submenu not reached ($1)"
  fi
}
speaker_shots fr "" "Sorties"
speaker_shots en "-en" "Outputs"

# Opened menus and confirmations. The whole screen: a menu reaches outside its window.
whole_screen() { screencapture -x "$OUT/$1.png"; ui 'key code 53' >/dev/null 2>&1 || true; sleep 0.3; }

for lang in fr en; do
  suffix=""; outputs="Sorties"; general="Général"
  [ $lang = fr ] || { suffix="-en"; outputs="Outputs"; general="General"; }

  start earbuds $lang
  open_panel
  if click_id "auricula.device.disclosure" && sleep 0.6 && click_id "auricula.level.menu" && sleep 0.8; then
    whole_screen "menu-level$suffix-$mode"
  else
    warn "level menu not reached ($lang)"
  fi

  start speakers $lang
  open_panel
  if click_id "auricula.device.disclosure" && sleep 0.6 && click_id "auricula.speaker.limit" && sleep 0.6 &&
    click_id "auricula.speaker.menu" && sleep 0.8; then
    whole_screen "menu-volume$suffix-$mode"
  else
    warn "speaker maximum menu not reached ($lang)"
  fi

  start samephones $lang -settings.pane outputs
  open_panel
  if click_id "auricula.more" && sleep 0.6 && click_id "auricula.settings" && wait_for "exists window \"$outputs\"" &&
    click_id "auricula.output.other" AXButton && sleep 0.6 && click_id "auricula.output.forget" AXButton && sleep 0.8; then
    whole_screen "confirmation-forget$suffix-$mode"
  else
    warn "forget confirmation not reached ($lang)"
  fi

  start sync $lang -settings.pane general
  open_panel
  if click_id "auricula.more" && sleep 0.6 && click_id "auricula.settings" && wait_for "exists window \"$general\"" &&
    click_id "auricula.sync.restore" AXButton && sleep 0.8; then
    whole_screen "confirmation-restore$suffix-$mode"
  else
    warn "restore confirmation not reached ($lang)"
  fi

  start hdmi-screen $lang
  capture_panel "submenu-hdmi-screen$suffix-$mode" "auricula.device.disclosure"

  permissions="Autorisations"; [ $lang = fr ] || permissions="Permissions"
  start welcome $lang
  capture_window "welcome$suffix-$mode" "$permissions"
  start welcome-update $lang
  capture_window "welcome-update$suffix-$mode" "iCloud"

  stop
  "$BIN" --hang-stopped -AppleLanguages "($lang)" & disown
  PID=$!
  wait_for 'exists window 1 of it' && sleep 0.8 && whole_screen "stopped$suffix-$mode" ||
    warn "stopped window not reached ($lang)"
done

# The About panel, still French.
start speakers fr
open_panel
if click_id "auricula.more" && sleep 0.6 && click_id "auricula.about"; then
  wait_for 'exists window 1 of it'
  sleep 0.6
  screencapture -x -R"$(ui 'get {position, size} of window 1' | tr -d ' ')" "$OUT/about-$mode.png"
else
  warn "about panel not reached"
fi
ls -l "$OUT"
