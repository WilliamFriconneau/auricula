#!/bin/bash
# Temporary: our panel and the system Sound menu over the same colored desktop, light and dark,
# with each panel background. For a CI machine only.
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="${1:?usage: compare-glass.sh <output-directory>}"
mkdir -p "$OUT"
APP=dist/Auricula.app/Contents/MacOS/Auricula
vtool -show-build "$APP" | tee "$OUT/sdk-single.txt"
# What the 0.2.1 release command recorded, for the cause.
swift build -c release --arch arm64 --arch x86_64 >/dev/null &&
  vtool -show-build "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Auricula" | tee "$OUT/sdk-both-at-once.txt"

python3 - "$PWD/$OUT/wallpaper.png" <<'PY'
import struct, sys, zlib
w, h = 1920, 1200
colors = [(230, 40, 60), (250, 160, 20), (240, 230, 50), (40, 180, 90), (30, 120, 230), (150, 60, 200)]
row = lambda y: b"\0" + b"".join(bytes(colors[((x + y) // 90) % 6]) for x in range(w))
data = b"".join(row(y) for y in range(h))
chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    + chunk(b"IDAT", zlib.compress(data)) + chunk(b"IEND", b""))
PY
se() { osascript -e "tell application \"System Events\" to $1"; }
se "tell every desktop to set picture to \"$PWD/$OUT/wallpaper.png\""
defaults -currentHost write com.apple.controlcenter Sound -int 18
killall ControlCenter; sleep 5

shot() { screencapture -x "$OUT/$1.png"; }
for mode in light dark; do
  se "tell appearance preferences to set dark mode to $([ $mode = dark ] && echo true || echo false)"
  sleep 3
  # The system menu.
  se 'tell process "ControlCenter" to get description of every menu bar item of menu bar 1'
  se 'tell process "ControlCenter" to click (first menu bar item of menu bar 1 whose description contains "Sound")' && sleep 2
  shot "apple-$mode"
  se 'key code 53'; sleep 1
  for bg in none effect glass; do
    AURICULA_BG=$bg "$APP" --demo speakers -AppleLanguages '(en)' & PID=$!
    sleep 3
    (se "tell (first process whose unix id is $PID) to click menu bar item 1 of menu bar (count of menu bars)" >/dev/null &)
    sleep 2
    shot "auricula-$bg-$mode"
    kill $PID; wait $PID 2>/dev/null; sleep 1
  done
done
ls -l "$OUT"
