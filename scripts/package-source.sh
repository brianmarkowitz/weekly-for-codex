#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -n "$(git status --porcelain)" ]]; then
    echo "Review and commit changes before packaging." >&2
    exit 1
fi
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' resources/Info.plist)
name="weekly-for-codex-$version"
mkdir -p .build
git archive --format=zip --prefix="$name/" --output=".build/$name-source.zip" HEAD
cd .build
unzip -tq "$name-source.zip"
shasum -a 256 "$name-source.zip" | tee "$name-source.zip.sha256"
