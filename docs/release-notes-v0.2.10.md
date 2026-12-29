# Auricula 0.2.10

This version is not built or delivered yet. It announces its build number in advance,
as the rule of 26 December 2026 requires: **build 15**.

- **The level on screen is always a measurement, never an example**: the "Level now" line can no
  longer receive an invented value, neither from the app nor from a render probe. When nothing
  plays, it shows a dash and the sentence "Only while sound plays." A picture of the app can
  therefore no longer announce a level the Mac has not measured.

- **One build number per version, without exception**: 0.2.8 and 0.2.9 both went out as build 12,
  and nothing told their two binaries apart. The build number now lives in a single file of the
  repository, `Resources/build-history.txt`, it rises with every published version and is never
  reused. The build refuses to start if the number in `Info.plist` is not the last line of that
  file, and a test fails if two versions share a number.

## Not in this version

Nothing is settled yet for what comes next: v2 Settings window, iCloud sync, local backup of the
settings, large text, automatic updates. These lines will be settled before the build.
