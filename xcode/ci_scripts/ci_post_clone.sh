#!/bin/sh
# Xcode Cloud: the Xcode project is not committed, so it is generated after the clone.
# Keep Package.resolved in step with Package.swift: Xcode Cloud does not resolve versions on its own.
set -eu
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null 2>&1 || HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen
xcodegen generate

swiftpm=Auricula.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$swiftpm"
cp ci_scripts/Package.resolved "$swiftpm/Package.resolved"
