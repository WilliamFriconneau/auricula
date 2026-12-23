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

To go back (nothing is removed unless the 0.1.5 archive is there):

```sh
mkdir -p ~/Backups/auricula-0.1.5 && cd ~/Backups/auricula-0.1.5 &&
{ test -f Auricula-0.1.5.zip || gh release download v0.1.5 -R WilliamFriconneau/auricula -O Auricula-0.1.5.zip; } &&
osascript -e 'quit app "Auricula"' &&
rm -rf /Applications/Auricula.app && ditto -x -k Auricula-0.1.5.zip /Applications/ &&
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

This procedure has not been rehearsed on a Mac.
