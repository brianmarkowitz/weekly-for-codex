#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/app.sh
check_app
if [[ -d "$app" ]]; then rm -rf "$app"; fi
rm -f "$HOME/Library/LaunchAgents/$identifier.plist"
echo "Removed Weekly for Codex and its login item."
echo "Saved sign-ins remain in ~/Library/Application Support/Weekly for Codex."
echo "To erase them, remove that folder in Finder. The Codex CLI uses a separate folder."
