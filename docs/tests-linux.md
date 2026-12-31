# Core tests on Linux

The `AuriculaCoreTests` tests only depend on `Foundation`: logic, texts, translations, source
rules (text sizes, accessible switch, file names). They run on Linux, without Xcode, without
Sparkle and without a Mac virtual machine. No test is removed: the whole `AuriculaCoreTests`
target runs.

## Command

On a Linux with a Swift 5.9 or later toolchain:

```sh
scripts/test-core-linux.sh
```

The script copies `Sources/`, `Tests/AuriculaCoreTests` and `Resources/` into a temporary
folder, writes a minimal manifest (`AuriculaCore` and `AuriculaCoreTests` targets only), then
runs `swift test`. The tests read the app sources and the `Localizable.strings` tables next to
them: the full copy keeps these checks without touching a Mac. `SWIFT=/path/to/swift` picks the
toolchain; the remaining arguments are passed to `swift test`.

## What CI runs

`.github/workflows/ci.yml` runs the script above on Linux, on pushes to `main` and on pull
requests. There is no macOS job any more: the app build, the `AuriculaAppTests` target,
`scripts/e2e.sh` with its renders and the publication of a release are not automated at the
moment. They need macOS.

## Measurements of 26 December 2026 (base `0bf8a50`)

| Test | Mac (virtual machine, CI run 51968217666) | Linux |
|---|---|---|
| `AuriculaCoreTests` | 250 tests, 0 failures, 5.89 s | 250 tests, 0 failures, 7.54 s |
| `AuriculaAppTests` | 18 tests, 0 failures, 2.97 s | stays on the Mac (SwiftUI/AppKit target) |
| Full `swift test` step | 13 s | — |
| `scripts/test-core-linux.sh` from cold | — | 20 to 32 s (copy, build, tests) |

Active time of the virtual machine per version (run 51968217666): 2 min 25 s (checkout 2 s,
build 10 s, tests 13 s, e2e 115 s, uploads 5 s), not counting the runner queue. With the core
tests moved to Linux, the same run would take about 2 min 17 s (test step down from 13 s to
about 5 s for the 18 app tests); to be confirmed on the next CI run.

What needs macOS does not depend on this repository: universal build of the app, tests of
the `AuriculaApp` target, image renders, localisation probe of the binary, ad hoc signature and
`ditto`. Signing and notarization are driven from Linux by `scripts/sign-macos-linux.sh` (see
`docs/signing-notarization-linux.md`) and wait for the Developer ID certificate.
