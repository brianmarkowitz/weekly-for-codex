#!/bin/bash
# Run from the repository root. Only release builds require a download.
set -euo pipefail
export LC_ALL=C
version=2.10.1
digest=1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
mkdir -p .build
dest="$PWD/.build/sparkle-$version"
tmp="$(mktemp -d "$PWD/.build/sparkle.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
if [[ -f "$dest/release.tar.xz" ]]; then
    cp "$dest/release.tar.xz" "$tmp/release.tar.xz"
else
    curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" \
        -o "$tmp/release.tar.xz"
fi
(cd "$tmp" && printf '%s  release.tar.xz\n' "$digest" | shasum -a 256 -c - >&2 && tar -xf release.tar.xz)
test -x "$tmp/bin/sign_update"
test -d "$tmp/Sparkle.framework"
if [[ -e "$dest" ]]; then mv "$dest" "$tmp/previous"; fi
mv "$tmp" "$dest"
trap - EXIT
rm -rf "$dest/previous"
printf '%s\n' "$dest"
