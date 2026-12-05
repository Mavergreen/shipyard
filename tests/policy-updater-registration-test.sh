#!/bin/sh
# platform: host-agnostic -- unsupported and unregistered subjects must stop before any LaunchServices lookup.
# spec: scripts/policy/inspect-updater-registration.sh -- withhold evidence for an unsupported host or unknown product.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/updater-registration-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
expected='requires native Mavericks'
case "$(uname -s)" in
  Darwin)
    # platform: guarded macOS-only call -- the actual host version selects the expected refusal.
    case "$(/usr/bin/sw_vers -productVersion)" in
      10.9|10.9.*)expected='unknown registered product';;
    esac;;
esac
status=0
sh "$here/scripts/policy/inspect-updater-registration.sh" unknown-updater-product "$w/report" > "$w/out" 2> "$w/error" || status=$?
if [ "$status" != 2 ] || [ -e "$w/report" ] || ! grep -Fq "$expected" "$w/error";then
  cat "$w/error" >&2
  printf 'FAIL: expected exit 2 and no report when the observer %s\n' "$expected" >&2
  exit 1
fi
receipt=$here/tests/fixtures/policy/updater-registration/shipyard-mavericks.tsv
sha=23abd4e56fdf61ca0c92ba7a3effad56c71d4c70639dc911f220d274b6f6286a
observer=$here/scripts/policy/inspect-updater-registration.sh
sh "$observer" --verify shipyard "$receipt" "$sha" > "$w/readback" ||
  { echo 'FAIL: could not verify the captured physical Mavericks lookup'; exit 1; }
sh "$here/scripts/policy/format.sh" validate "$w/readback"
grep -Fq "$(printf 'identity\truntime-evidence-trust\tcaller-trusted')" "$w/readback"
status=0
sh "$observer" --verify tailscale "$receipt" "$sha" > "$w/readback" 2> "$w/error" || status=$?
[ "$status" = 2 ] && [ ! -s "$w/readback" ] || { echo 'FAIL: wrong selected updater product'; exit 1; }
awk -F '\t' 'BEGIN{OFS="\t"} $2=="lookup-osstatus" {$3=-10814} {print}' "$receipt" > "$w/bad"
status=0
sh "$observer" --verify shipyard "$w/bad" "$sha" > "$w/readback" 2> "$w/error" || status=$?
[ "$status" = 2 ] && [ ! -s "$w/readback" ] || { echo 'FAIL: changed lookup receipt digest'; exit 1; }
tampered=$(shasum -a 256 < "$w/bad")
status=0
sh "$observer" --verify shipyard "$w/bad" "${tampered%% *}" > "$w/readback" 2> "$w/error" || status=$?
[ "$status" = 2 ] && [ ! -s "$w/readback" ] || { echo 'FAIL: inconsistent lookup status'; exit 1; }
printf 'PASS: policy-updater-registration\n'
