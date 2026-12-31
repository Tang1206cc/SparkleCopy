#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")/.." && pwd)
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$root/Resources/Info.plist")
tag="v$version"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && "$1" == "$tag" ]]
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
stem="SparkleCopy-$version-universal"
for asset in SHA256SUMS appcast.xml "$stem.zip" "$stem.dmg"; do
  curl --retry 3 --fail --location --silent --show-error --proto '=https' --max-time 120 \
    "https://github.com/Tang1206cc/SparkleCopy/releases/download/$tag/$asset" -o "$asset"
done
swift "$root/scripts/verify-distribution.swift" "$root/Resources/Info.plist" "$tag"
ditto -xk "$stem.zip" extracted
plist=extracted/SparkleCopy.app/Contents/Info.plist
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$plist")" == com.sparklecopy.mac ]]
for field in CFBundleShortVersionString CFBundleVersion SUPublicEDKey; do
  [[ "$(/usr/libexec/PlistBuddy -c "Print $field" "$plist")" == "$(/usr/libexec/PlistBuddy -c "Print $field" "$root/Resources/Info.plist")" ]]
done
for obj in extracted/SparkleCopy.app "$stem.dmg"; do
  codesign --verify --deep --strict "$obj"
  xcrun stapler validate "$obj"
done
