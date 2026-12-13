#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
    --universal) archs=(x86_64 arm64) ;;
    "") archs=("$(uname -m)") ;;
    *) echo "Usage: $0 [--universal]" >&2; exit 2 ;;
esac
out="$PWD/.build/Weekly for Codex.app"
mkdir -p .build
stage="$(mktemp -d "$PWD/.build/build.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
contents="$stage/Weekly for Codex.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" "$stage/WeeklyForCodex.iconset"
cp resources/Info.plist "$contents/"
plutil -lint "$contents/Info.plist"
cp LICENSE PRIVACY.md "$contents/Resources/"
swiftc src/Gauge.swift scripts/Icon.swift -o "$stage/icon"
"$stage/icon" "$stage/WeeklyForCodex.iconset"
iconutil -c icns "$stage/WeeklyForCodex.iconset" -o "$contents/Resources/WeeklyForCodex.icns"
bins=()
for arch in "${archs[@]}"; do
    echo "Building for $arch (macOS 13.0+)"
    swiftc -O -whole-module-optimization -module-name WeeklyForCodex -target "$arch-apple-macos13.0" src/*.swift -o "$stage/$arch"
    bins+=("$stage/$arch")
done
binary="$contents/MacOS/WeeklyForCodex"
lipo -create "${bins[@]}" -output "$binary"
lipo "$binary" -verify_arch "${archs[@]}"
codesign --force --sign - "$stage/Weekly for Codex.app"
codesign --verify --strict "$stage/Weekly for Codex.app"
rm -rf "$out"
mv "$stage/Weekly for Codex.app" "$out"
echo "Built $out"
