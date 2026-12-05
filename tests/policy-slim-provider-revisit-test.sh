#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/slim-revisit.sh -- review changes in provider runner terms and measure the selected package against its release asset limit.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts/policy
w=$(mktemp -d "${TMPDIR:-/tmp}/slim-provider-revisit.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/baseline" "$w/current"
digest() { sum=$(shasum -a 256 < "$1"); printf '%s\n' "${sum%% *}"; }
state() {
  printf 'retained provider terms for %s\n' "$2" > "$w/$1/provider-source"
  printf 'schema\tshipyard-policy/v1\nidentity\tprovider\tgithub\nidentity\tobserved-date\t%s\n' "$2"
  printf 'identity\trunner-label\tmacos-26\nidentity\trunner-availability\t%s\nidentity\trunner-usd-micros-per-minute\t%s\n' "$3" "$4"
  printf 'identity\tasset-max-exclusive-bytes\t%s\nidentity\tprovider-source-sha256\t%s\nend\t7\n' "$5" "$(digest "$w/$1/provider-source")"
}
state baseline 2026-11-01 available 0 2147483648 > "$w/baseline/terms.tsv"
state current 2026-12-05 available 0 9 > "$w/current/terms.tsv"
printf 'xar!1234' > "$w/candidate.pkg"
identity() { grep -Fxq "$(printf 'identity\t%s\t%s' "$1" "$2")" "$w/report"; }
review() {
  rc=0
  sh "$scripts/slim-revisit.sh" --provider "$w/baseline" "$w/current" "$@" > "$w/report" 2> "$w/err" || rc=$?
}
check() {
  review "$@"
  [ "$rc" = 0 ] || { cat "$w/report" "$w/err"; echo 'FAIL: complete provider evidence did not produce a report'; exit 1; }
  sh "$scripts/format.sh" validate "$w/report"
}
check "$w/candidate.pkg"
identity macos-runner-economics not-observed
identity release-package-storage not-observed
printf '5' >> "$w/candidate.pkg"
state current 2026-12-05 available 62000 9 > "$w/current/terms.tsv"
check "$w/candidate.pkg"
identity macos-runner-economics triggered
identity release-package-storage triggered
state current 2026-12-05 unavailable - 9 > "$w/current/terms.tsv"
check
identity macos-runner-economics triggered
grep -Fq "$(printf 'deferred\trelease-package-storage\t')" "$w/report"
cp "$w/candidate.pkg" "$w/not-a-package"
printf 'different content\n' > "$w/not-a-package"
review "$w/not-a-package"
[ "$rc" = 2 ] && [ ! -s "$w/report" ]
printf 'changed provider terms\n' > "$w/current/provider-source"
review
[ "$rc" = 2 ] && [ ! -s "$w/report" ]
state current 2026-10-01 available 0 9 > "$w/current/terms.tsv"
review
[ "$rc" = 2 ] && [ ! -s "$w/report" ]
printf 'PASS: policy-slim-provider-revisit\n'
