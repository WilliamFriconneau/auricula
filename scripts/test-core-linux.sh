#!/bin/sh
# Runs AuriculaCoreTests on Linux, without Xcode, Sparkle or any Apple framework.
# The core target only imports Foundation, and its tests also read the app sources and
# translation tables directly: every logic, text, translation and source-rule check runs here.
# No test is skipped: the whole AuriculaCoreTests target is the same target the Mac runs.
#
# Usage: scripts/test-core-linux.sh [swift test arguments...]
# Needs a working Swift 5.9+ toolchain on Linux. Set SWIFT to the swift binary to use.
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
SWIFT="${SWIFT:-swift}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

mkdir -p "$TMP/Sources" "$TMP/Tests"
cp -R "$ROOT/Sources/." "$TMP/Sources/"
cp -R "$ROOT/Tests/AuriculaCoreTests" "$TMP/Tests/AuriculaCoreTests"
# Tests scan these repository files: app sources for text rules, Resources for Info.plist and
# the localisation tables. Copy them so #filePath still resolves to a complete tree.
cp -R "$ROOT/Resources" "$TMP/Resources"

cat > "$TMP/Package.swift" <<'PACKAGE'
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AuriculaCoreLinux",
    targets: [
        .target(name: "AuriculaCore"),
        .testTarget(name: "AuriculaCoreTests", dependencies: ["AuriculaCore"]),
    ]
)
PACKAGE

cd "$TMP"
"$SWIFT" test "$@"
