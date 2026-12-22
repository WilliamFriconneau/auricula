#!/bin/bash
mkdir -p "$1"; cd "$1"
date -u > launched.txt
{ sw_vers; swift --version; uname -m; system_profiler SPAudioDataType SPDisplaysDataType; ls /Applications | grep -i xcode; } > info.txt 2>&1
defaults -currentHost read com.apple.controlcenter > cc-before.txt 2>&1
defaults read com.apple.controlcenter > cc2-before.txt 2>&1
for m in false true; do
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $m"
  defaults -currentHost write com.apple.controlcenter Sound -int 18
  defaults write com.apple.controlcenter "NSStatusItem Visible Sound" -bool true
  killall ControlCenter; sleep 4
  osascript -e 'tell application "System Events" to tell process "ControlCenter" to get {name, description, value of attribute "AXIdentifier"} of menu bar items of menu bar 1' > items-$m.txt 2>&1
  osascript <<'O' > click-$m.txt 2>&1
tell application "System Events" to tell process "ControlCenter"
  repeat with i in menu bar items of menu bar 1
    try
      if (value of attribute "AXIdentifier" of i) contains "sound" then
        click i
        exit repeat
      end if
    end try
  end repeat
  delay 2
  get entire contents of window 1
end tell
O
  screencapture -x "sound-$m.png"
  osascript -e 'tell application "System Events" to key code 53'
done
i=0
for u in "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension" "x-apple.systempreferences:com.apple.Sound-Settings.extension" "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension?Sound"; do
  i=$((i+1)); open "$u"; sleep 6; screencapture -x "settings-$i.png"
  osascript -e 'tell application "System Events" to get name of windows of process "System Settings"' >> settings.txt 2>&1
  osascript -e 'tell application "System Settings" to quit'; sleep 2
done
cat > p.swift <<'S'
import Foundation
for n in ["IOAVServiceCreateWithService","IOAVServiceReadI2C","IOAVServiceWriteI2C","CoreDisplay_DisplayCreateInfoDictionary","CGSServiceForDisplayNumber","IOFBCopyI2CInterfaceForBus"] {
  print(n, dlsym(dlopen(nil, RTLD_NOW), n) != nil,
   dlsym(dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW), n) != nil,
   dlsym(dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_NOW), n) != nil,
   dlsym(dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW), n) != nil)
}
S
swift p.swift > symbols.txt 2>&1
true
