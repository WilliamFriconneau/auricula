#!/bin/bash
# Real screen captures of the running app on demonstration data (--demo): the menu, its submenu,
# the four Settings panes and the About panel, light and dark. It clicks the menu bar item and the
# menu items as a person would, so it also checks that the menu opens, that its items are there and
# that Settings… opens the window. It takes over the screen and changes the system appearance:
# meant for a CI machine, not for the Mac you are working on.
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
  "$BIN" --demo "$1" -AppleLanguages "($2)" &
  PID=$!
  wait_for 'get name of extra'
}

# Runs AppleScript inside the app's process; "item" is the menu bar extra.
ui() {
  osascript - "$PID" <<OSA
on run argv
  tell application "System Events"
    set p to first process whose unix id is ((item 1 of argv) as integer)
    tell p
      set extra to menu bar item 1 of menu bar (count of menu bars)
      $1
    end tell
  end tell
end run
OSA
}

# Waits (10 s at most) until the script step answers.
wait_for() {
  for _ in $(seq 40); do ui "$1" >/dev/null 2>&1 && return 0; sleep 0.25; done
  echo "timed out waiting for: $1" >&2
  ui "$1"
}

# The click only returns once the menu closes: it runs in the background.
open_menu() { (ui 'click extra' >/dev/null 2>&1 &) ; wait_for 'get name of menu item 1 of menu 1 of extra'; sleep 0.5; }
close_menu() { ui 'key code 53' >/dev/null; sleep 0.5; }

settings_label() { [ "$1" = fr ] && echo "Réglages…" || echo "Settings…"; }

menu_shots() { # name language [submenu]
  open_menu
  ui 'get {name, enabled, value of attribute "AXMenuItemMarkChar"} of menu items of menu 1 of extra' | tee "$OUT/$1.txt"
  grep -q "$(settings_label "$2")" "$OUT/$1.txt" || { echo "menu items not found" >&2; exit 1; }
  screencapture -x "$OUT/$1.png"
  if [ "${3:-}" = submenu ]; then
    ui 'click (first menu item of menu 1 of extra whose name starts with "Niveau" or name starts with "Maximum")' >/dev/null
    sleep 1
    screencapture -x "$OUT/$1-niveau.png"
    ui 'get {name, enabled, value of attribute "AXMenuItemMarkChar"} of menu items of menu 1 of (first menu item of menu 1 of extra whose name starts with "Niveau" or name starts with "Maximum")' | tee "$OUT/$1-niveau.txt"
    close_menu
  fi
  close_menu
}

osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $([ $mode = dark ] && echo true || echo false)"
sleep 2
for scenario in speakers newoutput; do
  start "$scenario" fr
  menu_shots "menu-$scenario-$mode" fr
done
start earbuds en
menu_shots "menu-earbuds-en-$mode" en submenu
start earbuds fr
menu_shots "menu-earbuds-$mode" fr submenu

open_menu
ui 'click menu item "Réglages…" of menu 1 of extra' >/dev/null
wait_for 'get name of window 1'
n=1
for pane in casques:Casques limiteur:Limiteur micro:Micro ecouteurs:Écouteurs; do
  title="${pane#*:}"; pane="${pane%%:*}"
  ui "click button $n of toolbar 1 of window 1" >/dev/null
  sleep 1
  # The window takes the name of its pane: proof that the click changed panes.
  shown="$(ui 'get name of window 1')"
  [ "$shown" = "$title" ] || { echo "pane $n: expected $title, got $shown" >&2; exit 1; }
  screencapture -x -R "$(ui 'get {position, size} of window 1' | tr -d ' ')" "$OUT/reglages-$pane-$mode.png"
  n=$((n + 1))
done
ui 'click button 1 of window 1' >/dev/null
open_menu
ui 'click menu item "À propos d’Auricula" of menu 1 of extra' >/dev/null
sleep 1
screencapture -x -R "$(ui 'get {position, size} of window 1' | tr -d ' ')" "$OUT/a-propos-$mode.png"
ls -l "$OUT"
