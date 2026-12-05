#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-compatibility-observations-test.sh -- accept only a complete strict verdict for the measured artifact and reference set.
set -eu
[ "$#" = 3 ] || exit 2
artifact=$1; references=$2; report=$3
[ -f "$references/manifest.json" ] && [ -f "$report" ] || exit 4
reference_hash=$(shasum -a 256 < "$references/manifest.json") || exit 4
LC_ALL=C awk -v artifact="$artifact" -v references="${reference_hash%% *}" '
  index($0, "\"mode\": \"strict\", \"complete_within_boundary\": true,") {
    start = index($0, "\"inputs\": {\"artifact\": {")
    if (!start) next
    inputs = substr($0, start)
    if (index(inputs, "\"sha256\": \"" artifact "\"}, \"references\": {\"manifest_sha256\": \"" references "\"")) matched++
  }
  END {exit matched!=1 ? 4 : 0}
' "$report"
