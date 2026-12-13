#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
flags=()
release=false
case "${1:-}" in
    --release) archs=(x86_64 arm64); release=true ;;
    --universal) archs=(x86_64 arm64) ;;
    "") archs=("$(uname -m)") ;;
    *) echo "Usage: $0 [--universal|--release]" >&2; exit 2 ;;
esac
out="$PWD/.build/Weekly for Codex.app"
mkdir -p .build
stage="$(mktemp -d "$PWD/.build/build.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
contents="$stage/Weekly for Codex.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" "$stage/WeeklyForCodex.iconset"
cp resources/Info.plist "$contents/"
if $release; then
    sparkle="$(bash scripts/sparkle.sh)"
    flags=(-D RELEASE_UPDATES -F "$sparkle" -framework Sparkle -Xlinker -rpath -Xlinker '@executable_path/../Frameworks')
    mkdir -p "$contents/Frameworks"
    ditto "$sparkle/Sparkle.framework" "$contents/Frameworks/Sparkle.framework"
    cp "$sparkle/LICENSE" "$contents/Resources/Sparkle-LICENSE"
    /usr/libexec/PlistBuddy -c 'Merge resources/Updates.plist' "$contents/Info.plist"
    /usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$contents/Info.plist" | grep -Eq '^[a-zA-Z0-9+/]{43}=$'
fi
plutil -lint "$contents/Info.plist"
cp LICENSE PRIVACY.md resources/chatgptTemplate{,@2x}.png "$contents/Resources/"
swiftc src/Gauge.swift scripts/Icon.swift -o "$stage/icon"
"$stage/icon" "$stage/WeeklyForCodex.iconset"
iconutil -c icns "$stage/WeeklyForCodex.iconset" -o "$contents/Resources/WeeklyForCodex.icns"
bins=()
for arch in "${archs[@]}"; do
    echo "Building for $arch (macOS 13.0+)"
    swiftc ${flags[@]+"${flags[@]}"} -O -whole-module-optimization -module-name WeeklyForCodex -target "$arch-apple-macos13.0" src/*.swift -o "$stage/$arch"
    bins+=("$stage/$arch")
done
binary="$contents/MacOS/WeeklyForCodex"
lipo -create "${bins[@]}" -output "$binary"
for arch in "${archs[@]}"; do
    [[ " $(lipo -archs "$binary") " == *" $arch "* ]] || exit 1
done
codesign --force --sign - "$stage/Weekly for Codex.app"
codesign --verify --strict "$stage/Weekly for Codex.app"
rm -rf "$out"
mv "$stage/Weekly for Codex.app" "$out"
echo "Built $out"
