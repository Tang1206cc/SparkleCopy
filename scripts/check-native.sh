#!/bin/bash
set -euo pipefail
app=$1
output=$2
mkdir -p "$output"
"$app" --self-test
"$app" --audit-checks
"$app" --drag-snapshot-checks "$output"
for layout in horizontal vertical; do
  test -s "$output/lifted-$layout.png"
  test -s "$output/insertion-$layout.png"
done
"$app" --ui-snapshot-checks "$output"
test -s "$output/layout-report.json"
