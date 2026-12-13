#!/bin/bash
# Given a final stapled ZIP and an extracted copy, emit a signed feed in the same directory.
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."
tools="${SPARKLE_BIN:-$PWD/.build/sparkle-2.10.1/bin}"
folder="${1:?Pass the directory containing the final universal ZIP}"
read_key() { /usr/libexec/PlistBuddy -c "Print :$2" "$1"; }
version=$(read_key resources/Info.plist CFBundleShortVersionString)
build=$(read_key resources/Info.plist CFBundleVersion)
minimum=$(read_key resources/Info.plist LSMinimumSystemVersion)
account=$(read_key resources/Info.plist CFBundleIdentifier)
key=$(read_key resources/Updates.plist SUPublicEDKey)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[0-9]+$ ]]
name="Weekly-for-Codex-$version-universal.zip"
zip="$folder/$name"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
ditto -x -k "$zip" "$tmp"
app="$tmp/Weekly for Codex.app"
plist="$app/Contents/Info.plist"
for field in CFBundleIdentifier CFBundleVersion CFBundleShortVersionString LSMinimumSystemVersion; do
    test "$(read_key "$plist" "$field")" = "$(read_key resources/Info.plist "$field")"
done
test "$(read_key "$plist" SUPublicEDKey)" = "$key"
test "$(read_key "$plist" SUFeedURL)" = "$(read_key resources/Updates.plist SUFeedURL)"
codesign --verify --strict --deep --all-architectures "$app"
xcrun stapler validate "$app"
spctl --assess --type execute "$app"
test "$("$tools/generate_keys" --account "$account" -p)" = "$key"
sig=$("$tools/sign_update" --account "$account" -p "$zip")
"$tools/sign_update" --account "$account" --verify "$zip" "$sig"
url="https://github.com/brianmarkowitz/weekly-for-codex/releases/download/v$version/$name"
cat > "$tmp/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Weekly for Codex</title>
    <item>
      <title>Weekly for Codex $version</title>
      <pubDate>$(date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
      <enclosure url="$url" type="application/octet-stream" length="$(stat -f %z "$zip")" sparkle:edSignature="$sig"/>
    </item>
  </channel>
</rss>
XML
"$tools/sign_update" --account "$account" "$tmp/appcast.xml"
"$tools/sign_update" --account "$account" --verify "$tmp/appcast.xml"
cp "$tmp/appcast.xml" "$folder/appcast.xml"
(cd "$folder" && shasum -a 256 "$name" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
