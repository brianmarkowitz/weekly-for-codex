#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT
mkdir -p "$workspace/Source Tree" "$workspace/Test Home"
cp -R src scripts resources *.command PRIVACY.md LICENSE "$workspace/Source Tree/"
cd "$workspace/Source Tree"
export HOME="$workspace/Test Home" WEEKLY_NO_OPEN=1
app="$HOME/Applications/Weekly for Codex.app"
saved="$HOME/Library/Application Support/Weekly for Codex/Profiles"
original="$HOME/Applications/Codex Usage.app"
mkdir -p "$saved" "$original" "$app"
touch "$saved/keep" "$original/keep" "$app/keep"
if /bin/bash "Uninstall Weekly for Codex.command" 2>/dev/null; then exit 1; fi
test -f "$app/keep"
rm "$app/keep"
rmdir "$app"
/bin/bash "Install Weekly for Codex.command"
test -x "$app/Contents/MacOS/WeeklyForCodex"
codesign --verify --strict "$app"
for icon in chatgptTemplate.png chatgptTemplate@2x.png; do
    cmp "resources/$icon" "$app/Contents/Resources/$icon"
done
test "$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist")" = "13.0"
mkdir -p "$HOME/Library/LaunchAgents"
agent="$HOME/Library/LaunchAgents/io.github.brianmarkowitz.WeeklyForCodex.plist"
touch "$agent"
/bin/bash "Uninstall Weekly for Codex.command"
test ! -e "$app" && test ! -e "$agent" || exit 1
test -f "$saved/keep" && test -f "$original/keep" || exit 1
echo "✓ Installation, signature, removal, profile preservation and unrelated app protection"
