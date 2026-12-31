#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Match the binary target pinned by Package.resolved and upstream Package.swift.
version=2.11.2
digest=0510ce38ba0f7404ea1898c90eb6126990f995fca74e6d0e6145651e5896fa68
mkdir -p output
tmp=$(mktemp -d output/sparkle.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
zip=output/Sparkle-$version.zip
if [[ ! -f "$zip" ]]; then
  curl --fail --location --retry 4 --retry-all-errors --proto '=https' \
    "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-for-Swift-Package-Manager.zip" -o "$tmp/archive"
  echo "$digest  $tmp/archive" | shasum -a 256 -c -
  mv "$tmp/archive" "$zip"
fi
echo "$digest  $zip" | shasum -a 256 -c -
ditto -xk "$zip" "$tmp/framework"
cmp "$tmp/framework/LICENSE" Sources/SparkleCopy/DistributionResources/Sparkle-LICENSE
if [[ -e output/SparkleSDK ]]; then mv output/SparkleSDK "$tmp/old"; fi
mv "$tmp/framework" output/SparkleSDK
