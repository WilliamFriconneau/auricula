# Rollback from 0.2.8 to 0.2.7

0.2.8 changes no saved setting: it only changes how the panel is drawn and worded. Keep a copy before installing:

```sh
mkdir -p ~/Backups/auricula-0.2.7 && cd ~/Backups/auricula-0.2.7
defaults export dev.loculus.auricula preferences-0.2.7.plist
ditto -c -k --keepParent /Applications/Auricula.app Auricula-0.2.7.zip
```

To go back. The archive is checked aside first, and the replaced app is kept:

```sh
cd ~/Backups/auricula-0.2.7 &&
old=$(mktemp -d ./check.XXXXXX) && ditto -x -k Auricula-0.2.7.zip "$old" &&
codesign --verify --deep --strict "$old/Auricula.app" &&
test "$(plutil -extract CFBundleShortVersionString raw "$old/Auricula.app/Contents/Info.plist")" = 0.2.7 &&
{ pkill -x Auricula || true; } && sleep 1 &&
mv /Applications/Auricula.app "$old/replaced.app" &&
ditto "$old/Auricula.app" /Applications/Auricula.app &&
open /Applications/Auricula.app
```

---

# Rollback from 0.2.7 to 0.2.6

0.2.7 changes no saved setting (it only adds files in `~/Library/Logs/Auricula`). Keep a copy before installing:

```sh
mkdir -p ~/Backups/auricula-0.2.6 && cd ~/Backups/auricula-0.2.6
defaults export dev.loculus.auricula preferences-0.2.6.plist
ditto -c -k --keepParent /Applications/Auricula.app Auricula-0.2.6.zip
```

To go back. The archive is checked aside first, and the replaced app is kept:

```sh
cd ~/Backups/auricula-0.2.6 &&
old=$(mktemp -d ./check.XXXXXX) && ditto -x -k Auricula-0.2.6.zip "$old" &&
codesign --verify --deep --strict "$old/Auricula.app" &&
test "$(plutil -extract CFBundleShortVersionString raw "$old/Auricula.app/Contents/Info.plist")" = 0.2.6 &&
{ pkill -x Auricula || true; } && sleep 1 &&
mv /Applications/Auricula.app "$old/replaced.app" &&
ditto "$old/Auricula.app" /Applications/Auricula.app &&
open /Applications/Auricula.app
```

---

# Rollback from 0.2.6 to 0.2.5

0.2.6 changes no saved setting. Keep a copy before installing:

```sh
mkdir -p ~/Backups/auricula-0.2.5 && cd ~/Backups/auricula-0.2.5
defaults export dev.loculus.auricula preferences-0.2.5.plist
ditto -c -k --keepParent /Applications/Auricula.app Auricula-0.2.5.zip
```

To go back. The archive is checked aside first, and the replaced app is kept:

```sh
cd ~/Backups/auricula-0.2.5 &&
old=$(mktemp -d ./check.XXXXXX) && ditto -x -k Auricula-0.2.5.zip "$old" &&
codesign --verify --deep --strict "$old/Auricula.app" &&
test "$(plutil -extract CFBundleShortVersionString raw "$old/Auricula.app/Contents/Info.plist")" = 0.2.5 &&
{ pkill -x Auricula || true; } && sleep 1 &&
mv /Applications/Auricula.app "$old/replaced.app" &&
ditto "$old/Auricula.app" /Applications/Auricula.app &&
open /Applications/Auricula.app
```

---

# Rollback from 0.2.5 to 0.2.4

0.2.5 gives each headphone its own "Real volume at 100%". 0.2.4 reads a single value: 0.2.5 stores
the highest one there, so going back never raises a limit. Keep a copy before installing:

```sh
mkdir -p ~/Backups/auricula-0.2.4 && cd ~/Backups/auricula-0.2.4
defaults export dev.loculus.auricula preferences-0.2.4.plist
ditto -c -k --keepParent /Applications/Auricula.app Auricula-0.2.4.zip
```

To go back. The archive is checked aside first, and the replaced app is kept:

```sh
cd ~/Backups/auricula-0.2.4 &&
old=$(mktemp -d ./check.XXXXXX) && ditto -x -k Auricula-0.2.4.zip "$old" &&
codesign --verify --deep --strict "$old/Auricula.app" &&
test "$(plutil -extract CFBundleShortVersionString raw "$old/Auricula.app/Contents/Info.plist")" = 0.2.4 &&
{ pkill -x Auricula || true; } && sleep 1 &&
mv /Applications/Auricula.app "$old/replaced.app" &&
ditto "$old/Auricula.app" /Applications/Auricula.app &&
open /Applications/Auricula.app
```

---

# Rollback from 0.2.4 to 0.2.3

0.2.3 ignores the speaker maximum added by 0.2.4 and drops it at its next save. Keep a copy before installing:

```sh
mkdir -p ~/Backups/auricula-0.2.3 && cd ~/Backups/auricula-0.2.3
defaults export dev.loculus.auricula preferences-0.2.3.plist
ditto -c -k --keepParent /Applications/Auricula.app Auricula-0.2.3.zip
```

To go back. The archive is checked aside first, and the replaced app is kept:

```sh
cd ~/Backups/auricula-0.2.3 &&
old=$(mktemp -d ./check.XXXXXX) && ditto -x -k Auricula-0.2.3.zip "$old" &&
codesign --verify --deep --strict "$old/Auricula.app" &&
test "$(plutil -extract CFBundleShortVersionString raw "$old/Auricula.app/Contents/Info.plist")" = 0.2.3 &&
{ pkill -x Auricula || true; } && sleep 1 &&
mv /Applications/Auricula.app "$old/replaced.app" &&
ditto "$old/Auricula.app" /Applications/Auricula.app &&
open /Applications/Auricula.app
```

---

# Rollback from 0.2.3 to 0.2.2

Settings need no conversion: 0.2.3 only adds one switch, which 0.2.2 ignores. Keep a copy before installing:

```sh
mkdir -p ~/Backups/auricula-0.2.2 && cd ~/Backups/auricula-0.2.2
defaults export dev.loculus.auricula preferences-0.2.2.plist
ditto -c -k --keepParent /Applications/Auricula.app Auricula-0.2.2.zip
```

To go back. The archive is checked aside first, and the replaced app is kept:

```sh
cd ~/Backups/auricula-0.2.2 &&
old=$(mktemp -d ./check.XXXXXX) && ditto -x -k Auricula-0.2.2.zip "$old" &&
codesign --verify --deep --strict "$old/Auricula.app" &&
test "$(plutil -extract CFBundleShortVersionString raw "$old/Auricula.app/Contents/Info.plist")" = 0.2.2 &&
{ pkill -x Auricula || true; } && sleep 1 &&
mv /Applications/Auricula.app "$old/replaced.app" &&
ditto "$old/Auricula.app" /Applications/Auricula.app &&
open /Applications/Auricula.app
```

---

# Rollback from 0.2.2 to 0.2.1

Settings need no conversion: 0.2.2 stores them like 0.2.1 does. Keep a copy before installing:

```sh
mkdir -p ~/Backups/auricula-0.2.1 && cd ~/Backups/auricula-0.2.1
defaults export dev.loculus.auricula preferences-0.2.1.plist
ditto -c -k --keepParent /Applications/Auricula.app Auricula-0.2.1.zip
```

To go back. The archive is checked aside first, and the replaced app is kept:

```sh
cd ~/Backups/auricula-0.2.1 &&
old=$(mktemp -d ./check.XXXXXX) && ditto -x -k Auricula-0.2.1.zip "$old" &&
codesign --verify --deep --strict "$old/Auricula.app" &&
test "$(plutil -extract CFBundleShortVersionString raw "$old/Auricula.app/Contents/Info.plist")" = 0.2.1 &&
{ pkill -x Auricula || true; } && sleep 1 &&
mv /Applications/Auricula.app "$old/replaced.app" &&
ditto "$old/Auricula.app" /Applications/Auricula.app &&
open /Applications/Auricula.app
```

---

# Rollback from 0.2.1 to 0.2.0

Settings need no conversion: 0.2.1 stores them like 0.2.0 does. Keep a copy before installing:

```sh
mkdir -p ~/Backups/auricula-0.2.0 && cd ~/Backups/auricula-0.2.0
defaults export dev.loculus.auricula preferences-0.2.0.plist
ditto -c -k --keepParent /Applications/Auricula.app Auricula-0.2.0.zip
```

To go back. The archive is checked aside first, and the replaced app is kept:

```sh
cd ~/Backups/auricula-0.2.0 &&
old=$(mktemp -d ./check.XXXXXX) && ditto -x -k Auricula-0.2.0.zip "$old" &&
codesign --verify --deep --strict "$old/Auricula.app" &&
test "$(plutil -extract CFBundleShortVersionString raw "$old/Auricula.app/Contents/Info.plist")" = 0.2.0 &&
{ pkill -x Auricula || true; } && sleep 1 &&
mv /Applications/Auricula.app "$old/replaced.app" &&
ditto "$old/Auricula.app" /Applications/Auricula.app &&
open /Applications/Auricula.app
```

---

# Rollback from 0.2.0 to 0.1.5

Read this before publishing 0.2.0, so that going back is a single, known action.

## The published release

Pushing the tag `v0.2.0` makes `release.yml` publish a GitHub release with `Auricula.zip`
(universal binary, ad hoc signed). 0.1.5 stays available.

To stop offering 0.2.0 as the latest download (nothing is deleted, the tag stays):

```sh
gh release edit v0.2.0 --prerelease
```

`releases/latest` then points to 0.1.5 again. People who already downloaded 0.2.0 keep it.
If the problem is small, publishing a fixed 0.2.1 is the other way out.

## Going back on a Mac

Settings need no conversion: 0.2.0 stores them under the same key and in the same format as
0.1.5 (`settings.v2`). One thing is lost: 0.1.5 does not know the microphone chosen in the
panel, and drops it the next time it saves. With the headset microphone blocked, it then moves
off a headset microphone you had chosen. A copy before installing 0.2.0 still costs nothing:

```sh
mkdir -p ~/Backups/auricula-0.1.5 && cd ~/Backups/auricula-0.1.5
defaults export dev.loculus.auricula preferences-0.1.5.plist
gh release download v0.1.5 -R WilliamFriconneau/auricula -O Auricula-0.1.5.zip
shasum -a 256 Auricula-0.1.5.zip   # compare with the digest shown on the 0.1.5 release
```

To go back. The archive is extracted aside and checked before the app in place is touched, and
the replaced app is kept, not deleted:

```sh
cd ~/Backups/auricula-0.1.5 &&
old=$(mktemp -d ./check.XXXXXX) && ditto -x -k Auricula-0.1.5.zip "$old" &&
codesign --verify --deep --strict "$old/Auricula.app" &&
test "$(plutil -extract CFBundleShortVersionString raw "$old/Auricula.app/Contents/Info.plist")" = 0.1.5 &&
{ pkill -x Auricula || true; } && sleep 1 &&
mv /Applications/Auricula.app "$old/replaced.app" &&
ditto "$old/Auricula.app" /Applications/Auricula.app &&
open /Applications/Auricula.app
```

The app is not notarised: macOS may block the first launch again (see "Install" in the README).

Only if the settings look wrong, import the preferences copy, with Auricula closed (an open
app overwrites the import at its next save):

```sh
osascript -e 'quit app "Auricula"' &&
defaults import dev.loculus.auricula ~/Backups/auricula-0.1.5/preferences-0.1.5.plist &&
open /Applications/Auricula.app
```

## What to undo by hand

- If Apple's Sound button was hidden, show it again in System Settings, under Control Center.
- If the keyboard keys option was on, the Accessibility permission can be removed in
  System Settings, under Privacy & Security, Accessibility.

Quitting Auricula is the quick safe state at any time.

These commands were rehearsed in a macOS virtual machine, not on a physical Mac.
