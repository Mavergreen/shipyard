#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- prepared-source checks independently verify actual published bytes and derived provenance.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/source_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/prepared-policy.XXXXXX")"; trap 'rm -rf "$w"' EXIT
source_fixture "$w"
sh "$here/scripts/prepare-product-sources.sh" --root "$w/repo" --inputs inputs.tsv --out "$w/prepared" --manifest "$w/manifest" > "$w/prepare-log" 2>&1
run() {
  want=$1; rc=0
  sh "$here/scripts/policy-check.sh" --root "$w/repo" --sources "$w/prepared" --format records > "$w/report" 2> "$w/error" || rc=$?
  [ "$rc" = "$want" ] || { echo "FAIL: prepared policy exit $rc, want $want: $(cat "$w/error")"; exit 1; }
  sh "$here/scripts/policy/format.sh" validate "$w/report"
}
run 0
awk -F '\t' '$1=="result" {n++; if($3!="pass")bad=1} END {exit bad || n!=2}' "$w/report"
printf 'changed bytes\n' > "$w/prepared/alpha/value.txt"
run 1
cp "$w/prepared/.shipyard-sources.tsv" "$w/whole-manifest"
sed '$d' "$w/whole-manifest" > "$w/prepared/.shipyard-sources.tsv"
run 2
cp "$w/whole-manifest" "$w/prepared/.shipyard-sources.tsv"
printf 'alpha patched\n' > "$w/prepared/alpha/value.txt"
printf 'handwritten omission of beta\n' > "$w/prepared/.shipyard-provenance.txt"
run 1
printf 'new source input\n' > "$w/repo/new-input.pin"
run 1
printf 'PASS: policy-prepared-sources\n'
