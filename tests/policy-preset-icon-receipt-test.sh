#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/preset-icon-receipt.sh -- verify evidence and asset identity without a package manager, network access or preset execution.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-preset-icon-receipt.XXXXXX")
trap 'rm -rf "$w"' EXIT
root=$w/repo
mkdir "$root" "$w/receipt"
g() { git -C "$root" -c user.name=Fixture -c user.email=fixture@example.invalid "$@"; }
g init -q
hash() { shasum -a 256 < "$1" | awk '{print $1}'; }
printf '\211PNG\r\n\032\nfixture\n' > "$w/receipt/icon.png"
printf '\211PNG\r\n\032\nanother fixture\n' > "$w/alternate.png"
icon_sha=$(hash "$w/receipt/icon.png")
alternate_sha=$(hash "$w/alternate.png")
cat > "$root/demo.conf" <<CONFIG
ICON_URL_FINGERPRINT='sha256:$icon_sha dhash:a'
ICON_URL_SOURCE='none different original design'
ICON_URL_ARCHIVE='https://example.invalid/icon'
touch "$w/unexpected-execution"
CONFIG
g add demo.conf;g commit -qm 'commit the preset'
commit=$(g rev-parse HEAD)
preset_sha=$(hash "$root/demo.conf")
report=$w/receipt/evidence.tsv
write_report() {
  printf '%s\n' 'schema	shipyard-policy/v1' 'identity	scope	preset-icon-measurements' 'identity	execution-authority	none'
  printf 'identity\tsource-commit\t%s\nidentity\tpreset-path\tdemo.conf\nidentity\tpreset-sha256\t%s\n' "$commit" "$preset_sha"
  printf 'identity\tcurrent-icon-sha256\t%s\nidentity\tcurrent-package-member-sha256\t-\nidentity\taccepted-icon-sha256\t%s\n' "$icon_sha" "$icon_sha"
  printf 'identity\taccepted-source\tdifferent-design\nidentity\taccepted-source-sha256\t-\n'
  printf 'identity\taccepted-archive\t%s\nidentity\taccepted-archive-sha256\t%s\nidentity\tstatus\t%s\nend\t13\n' "$1" "$2" "$3"
}
check() {
  expected=$1;verdict=$2;rc=0
  sh "$SELF/scripts/policy/preset-icon-receipt.sh" "$root" HEAD demo.conf "$w/receipt" > "$w/out" 2> "$w/error" || rc=$?
  [ "$rc" = "$expected" ] || { cat "$w/out" "$w/error";exit 1; }
  if [ "$verdict" = none ];then
    [ ! -s "$w/out" ]
  else
    sh "$SELF/scripts/policy/format.sh" validate "$w/out"
    awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="preset-icon-evidence" && $3==verdict{n++}END{exit n!=1}' "$w/out"
  fi
  [ ! -e "$w/unexpected-execution" ]
}
write_report verified "$icon_sha" 0 > "$report"
check 0 pass
write_report verified "$icon_sha" 0 | awk -F '\t' '
  BEGIN {OFS=FS}
  $1=="identity" && $2=="accepted-source" {$3="unrecorded"}
  {print}
' > "$report"
check 2 none
write_report mismatch "$alternate_sha" 1 > "$report"
check 1 fail
write_report unavailable - 0 > "$report"
check 2 blocked
write_report verified "$icon_sha" 0 > "$report"
cp "$w/alternate.png" "$w/receipt/icon.png"
check 2 none
printf 'PASS: policy-preset-icon-receipt\n'
