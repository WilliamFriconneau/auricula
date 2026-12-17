# Rollback plan for 0.1.2

This note describes how to roll back if the 0.1.2 release has a problem. It is read
before the release is published, so the rollback is a single, known action.

## What is published

- A GitHub release `v0.1.2` with `Auricula.zip` (universal binary, ad hoc signed).
- The release is created by the `release.yml` workflow when the tag `v0.1.2` is pushed.

## Rollback options (in order of preference)

### 1. Mark 0.1.2 as a draft / prerelease (fastest, no data loss)

If the release was just published and few people downloaded it:

```sh
gh release edit v0.1.2 --draft
# or, to keep it visible but not "latest":
gh release edit v0.1.2 --prerelease
```

This makes the previous release (0.1.1) the "latest" again for the
`releases/latest` download link.

### 2. Delete the 0.1.2 release

If the release must disappear entirely:

```sh
gh release delete v0.1.2 --yes
```

The 0.1.1 release remains available. The tag `v0.1.2` can be kept (it does not serve a
download) or deleted with `git tag -d v0.1.2 && git push origin :refs/tags/v0.1.2`
(avoid deleting a tag that was already published).

### 3. Publish a 0.1.3 fix

If the problem is small and a quick fix is possible, publish 0.1.3 on top of 0.1.2
instead of rolling back. The 0.1.1 release stays available as the last known-good
version before the 0.1.x series.

## Going back to 0.1.1 on a Mac

0.1.2 reads the 0.1.1 preferences (`settings.v1`) and saves its own in a new key
(`settings.v2`); it never changes or deletes `settings.v1`. So 0.1.1 finds its settings again.

Before installing 0.1.2, keep a copy of the preferences and of the 0.1.1 app, outside the
repository:

```sh
mkdir -p ~/Backups/auricula-0.1.1 && cd ~/Backups/auricula-0.1.1
defaults export dev.loculus.auricula preferences-0.1.1.plist
gh release download v0.1.1 -R WilliamFriconneau/auricula -O Auricula-0.1.1.zip
shasum -a 256 Auricula-0.1.1.zip   # compare with the digest shown on the 0.1.1 release
```

To go back:

```sh
osascript -e 'quit app "Auricula"'
cd ~/Backups/auricula-0.1.1
rm -rf /Applications/Auricula.app && ditto -x -k Auricula-0.1.1.zip /Applications/
defaults import dev.loculus.auricula preferences-0.1.1.plist
open /Applications/Auricula.app
```

## What is NOT affected by a rollback

- The `main` branch history: the 0.1.2 commits stay in the history. A rollback only
  changes which release is "latest" or visible; it does not rewrite the branch.
- Users who already downloaded 0.1.2: they keep the file. A rollback does not remove it
  from their disk.

## Before publishing (checklist)

- [ ] The app was launched on a Mac: 0.1.1 preferences migrated, speakers not limited.
- [ ] Preferences and the 0.1.1 app are saved (see above).
- [ ] Real write test on 0xAF earbuds (read, write, re-read): not required for 0.1.2,
      and the release notes do not claim it.
- [ ] CI green on `main` (build, unit tests, E2E smoke test).
- [ ] The 0.1.1 release is still available on GitHub (the rollback target).
- [ ] `docs/release-notes-v0.1.2.md` is reviewed.
- [ ] The tag `v0.1.2` is created on the commit that passed CI.


## Rolling back from 0.1.3

- Keep the previous app next to its preferences export before installing (a copy of the app bundle is enough).
- 0.1.1 and 0.1.2 share the volume-cap defect fixed in 0.1.3 (a stubborn output could make the cap rewrite the volume in a loop). Going back to them is only safe with the limiter switched off, so prefer fixing forward.
- Quick safe state at any time: quit Auricula. Nothing it does persists in the audio system.
