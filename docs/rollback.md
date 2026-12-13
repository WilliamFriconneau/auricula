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

## What is NOT affected by a rollback

- The `main` branch history: the 0.1.2 commits stay in the history. A rollback only
  changes which release is "latest" or visible; it does not rewrite the branch.
- Users who already downloaded 0.1.2: they keep the file. A rollback does not remove it
  from their disk.

## Before publishing (checklist)

- [ ] Real write test on 0xAF earbuds done (read, write, re-read).
- [ ] CI green on `main` (build, unit tests, E2E smoke test).
- [ ] The 0.1.1 release is still available on GitHub (the rollback target).
- [ ] `docs/release-notes-v0.1.2.md` is reviewed.
- [ ] The tag `v0.1.2` is created on the commit that passed CI.

