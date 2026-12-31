# Build, test and release with Xcode Cloud

Status: the project files are in place, but **no build has run on Apple's side yet**.

## Generate the project

```sh
brew install xcodegen
cd xcode && xcodegen generate && open Auricula.xcodeproj
```

Xcode Cloud does the same after each clone (`xcode/ci_scripts/ci_post_clone.sh`).

## First setup, once, on a Mac

1. Open the generated project and create the first workflow in Xcode
   ([Apple documentation](https://developer.apple.com/documentation/xcode/configuring-your-first-xcode-cloud-workflow)).
   This also creates the app record in App Store Connect.
2. Start condition: manual, or tags `v*` only. The monthly compute quota is shared with other apps.
3. Environment: clean builds, editing restricted. Actions: test (scheme `Auricula`), then archive
   for macOS. Post-action: notarize
   ([Apple documentation](https://developer.apple.com/documentation/xcode/creating-a-workflow-that-builds-your-app-for-distribution)).
4. In App Store Connect, set the next build number to 22 or higher: the last published build is 21
   ([Apple documentation](https://developer.apple.com/documentation/xcode/setting-the-next-build-number-for-xcode-cloud-builds)).

## Release and rollback

Download the notarized app from the artifacts of the build, zip it and attach it to a GitHub
release. Earlier releases stay available: going back is installing the previous one
(`docs/rollback.md`).

The first notarized version carries a new signature, unlike the ad hoc releases so far: expect
macOS to ask for the app's permissions again.

## Not covered yet

`scripts/e2e.sh` and its renders do not run on Xcode Cloud.
