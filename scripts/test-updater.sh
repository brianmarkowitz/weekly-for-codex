#!/bin/bash
# Test Sparkle with a unique bundle ID so the installed app's settings stay untouched.
set -euo pipefail
cd "$(dirname "$0")/.."
test -d ".build/Weekly for Codex.app/Contents/Frameworks/Sparkle.framework" || ./scripts/build.sh --release
stage="$(mktemp -d "$PWD/.build/update-test.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/UpdateTest.app"
ditto ".build/Weekly for Codex.app" "$app"
plutil -replace CFBundleIdentifier -string "io.github.brianmarkowitz.WeeklyForCodex.test.$(uuidgen)" "$app/Contents/Info.plist"
swiftc -D RELEASE_UPDATES -F "$app/Contents/Frameworks" -framework Sparkle \
    -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' \
    src/Updates.swift tests/Updater.swift -o "$app/Contents/MacOS/WeeklyForCodex"
codesign --force --sign - "$app"
"$app/Contents/MacOS/WeeklyForCodex"
