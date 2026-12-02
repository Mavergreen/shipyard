#!/bin/sh
# platform: host-agnostic
# spec: scripts/source-provenance.sh -- generated provenance requires a complete manifest and names all inputs.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/source_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/source-provenance.XXXXXX")"; trap 'rm -rf "$w"' EXIT
source_fixture "$w"
sh "$here/scripts/prepare-product-sources.sh" --root "$w/repo" --inputs inputs.tsv --out "$w/prepared" --manifest "$w/manifest" > "$w/log" 2>&1
S="$here/scripts/source-provenance.sh"
sh "$S" --manifest "$w/manifest" --out "$w/notes"
for term in alpha beta patches-alpha/001.patch patches-beta/001.patch https://github.com/acme/alpha 0123456789abcdef0123456789abcdef01234567 pins/beta.pin; do grep -q "$term" "$w/notes" || { echo "FAIL: provenance omits $term"; exit 1; }; done
rc=0; sh "$S" --manifest "$w/manifest" --out "$w/notes" > /dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || exit 1
sed '$d' "$w/manifest" > "$w/incomplete"
rc=0; sh "$S" --manifest "$w/incomplete" --out "$w/no-notes" > /dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] && [ ! -e "$w/no-notes" ] || exit 1
awk -F '\t' '$1=="end" {print "patch-set\talpha\tmissing-set\t0000000000000000000000000000000000000000000000000000000000000000"; print "end\t" ($2+1); next} {print}' "$w/manifest" > "$w/orphan-set"
rc=0; sh "$S" --manifest "$w/orphan-set" --out "$w/orphan-notes" > /dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] && [ ! -e "$w/orphan-notes" ] || { echo 'FAIL: provenance accepted a patch set with no patches'; exit 1; }
printf 'PASS: source-provenance\n'
