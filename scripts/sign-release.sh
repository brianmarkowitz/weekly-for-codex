#!/bin/bash
# Sign from the innermost helpers out. Don't strip or re-sign after notarizing.
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/Weekly for Codex.app"
framework="$app/Contents/Frameworks/Sparkle.framework"
version="$framework/Versions/B"
test -d "$version"
/usr/libexec/PlistBuddy -c "Print :SUPublicEDKey" "$app/Contents/Info.plist" | grep -Eq '^[a-zA-Z0-9+/]{43}=$'
: "${SIGN_IDENTITY:?Set SIGN_IDENTITY to the Developer ID Application identity}"
for part in "$version"/XPCServices/{Downloader,Installer}.xpc "$version/Autoupdate" "$version/Updater.app" "$framework" "$app"; do
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$part"
    codesign --verify --strict --all-architectures "$part"
    codesign -dvv "$part" 2>&1 | grep '^Authority=Developer ID Application:'
done
codesign --verify --all-architectures --deep --strict "$app"
