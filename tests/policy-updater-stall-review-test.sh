#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/updater-stall-review.sh -- distinguish a current receipt and persistent write block from other updater outcomes.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
policy=$here/scripts/policy
w=$(mktemp -d "${TMPDIR:-/tmp}/updater-stall-fixture.XXXXXX")
trap 'rm -rf "$w"' EXIT
actual=1.0.1234
product=shipyard
id=dev.mavergreen.mavericks-shipyard
app='/Library/Application Support/Mavergreen/shipyard-updater.app'
installer_start=1111222233334444555566667777888899990000111122223333444455556666
updater_start=9999000011112222333344445555666677778888999900001111222233334444
write_receipt() {
  cat > "$w/receipt" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>pkgid</key><string>$1</string>
<key>pkg-version</key><string>$2</string>
<key>volume</key><string>/</string>
</dict></plist>
XML
}
samples() {
  printf 'schema\tshipyard-updater-stall-samples/v1\n'
  hash=$(shasum -a 256 < "$w/receipt")
  printf 'sample\t100\t445\t%s\t648\t%s\t%s\t%s\t%s\n' "$installer_start" "$updater_start" "$app" "$1" "${hash%% *}"
  printf 'sample\t200\t445\t%s\t648\t%s\t%s\t%s\t%s\nend\t2\n' "$2" "$updater_start" "$app" "$1" "${hash%% *}"
}
run() {
  status=0
  sh "$policy/updater-stall-review.sh" "$product" "$actual" "$w/receipt" "$w/samples" > "$w/report" 2> "$w/err" || status=$?
  [ "$status" = "$1" ] || { cat "$w/report" "$w/err" >&2; printf 'FAIL: stall review returned %s wanted %s\n' "$status" "$1"; exit 1; }
  if [ -s "$w/report" ]; then sh "$policy/format.sh" validate "$w/report"; fi
}
result() { grep -Fq "$(printf 'result\tupdater-deadlock-observable\t%s\t' "$1")" "$w/report"; }
write_receipt "$id" "$actual"
samples verbose-installer-socket-write-blocked "$installer_start" > "$w/samples"
run 0
result pass
grep -Fq 'consider quitting the identified Autoupdate' "$w/report"
samples verbose-installer-progressing "$installer_start" > "$w/samples"
run 0
result not-applicable
samples verbose-installer-socket-write-blocked "$updater_start" > "$w/samples"
run 2
result blocked
write_receipt "$id" 1.0.1233
samples verbose-installer-socket-write-blocked "$installer_start" > "$w/samples"
run 0
result not-applicable
write_receipt "$id" "$actual"
run 2
result blocked
write_receipt dev.mavergreen.unrelated "$actual"
samples verbose-installer-socket-write-blocked "$installer_start" > "$w/samples"
run 2
result blocked
printf 'PASS: policy-updater-stall-review\n'
