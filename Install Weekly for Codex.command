#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/app.sh
check_app
if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Install the Apple Command Line Tools with xcode-select --install and try again." >&2
    exit 1
fi
/bin/bash scripts/build.sh
mkdir -p "$HOME/Applications"
stage="$(mktemp -d "$HOME/Applications/.weekly.XXXXXXXX")"
cleanup() {
    if [[ -d "$stage/previous.app" && ! -e "$app" ]]; then
        mv "$stage/previous.app" "$app" || return 1
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
ditto ".build/Weekly for Codex.app" "$stage/new.app"
codesign --verify --strict "$stage/new.app"
check_app
if [[ -d "$app" ]]; then mv "$app" "$stage/previous.app"; fi
mv "$stage/new.app" "$app"
echo "Installed $app"
if [[ "${WEEKLY_NO_OPEN:-0}" != 1 ]]; then open "$app"; fi
