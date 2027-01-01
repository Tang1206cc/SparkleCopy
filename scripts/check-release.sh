#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")/.." && pwd)
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$root/Resources/Info.plist")
tag="v$version"
if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ || "${1:-}" != "$tag" ||
      $# -gt 2 || ( $# -eq 2 && "$2" != --latest ) ]]; then
  echo "Usage: bash scripts/check-release.sh $tag [--latest] (use the matching checkout)" >&2
  exit 2
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
stem="SparkleCopy-$version-universal"
download_asset() {
  curl -q --connect-timeout 15 --speed-time 30 --speed-limit 100 --retry 3 --retry-all-errors \
    --fail --location --silent --show-error --proto '=https' --max-time 120 "$1" -o "$2"
}
for asset in SHA256SUMS appcast.xml "$stem.zip" "$stem.dmg"; do
  download_asset "https://github.com/Tang1206cc/SparkleCopy/releases/download/$tag/$asset" "$asset"
done
swift "$root/scripts/verify-distribution.swift" "$root/Resources/Info.plist" "$tag"
if [[ ${2:-} == --latest ]]; then
  feed=$(/usr/libexec/PlistBuddy -c 'Print SUFeedURL' "$root/Resources/Info.plist")
  if [[ "$feed" != https://github.com/Tang1206cc/SparkleCopy/releases/latest/download/appcast.xml ]]; then
    echo "Unexpected update feed in Resources/Info.plist" >&2
    exit 1
  fi
  download_asset "$feed" latest.xml
  cmp appcast.xml latest.xml
fi
# Preserve normal app permissions inside the private temporary directory.
(umask 022 && ditto -xk "$stem.zip" extracted)
python3 -B - "$root/scripts" <<'PY'
import sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
from build import verify
verify(Path('extracted/SparkleCopy.app').resolve(), True)
PY
codesign --verify --strict "$stem.dmg"
xcrun stapler validate extracted/SparkleCopy.app
xcrun stapler validate "$stem.dmg"
