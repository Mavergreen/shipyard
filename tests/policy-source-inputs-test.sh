#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/source-inputs.sh -- pin data is never shell-evaluated and malformed bytes block before a fetch.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/source-inputs.XXXXXX")"; trap 'rm -rf "$w"' EXIT
S="$here/scripts/policy/source-inputs.sh"
printf 'REPO=https://github.com/acme/example\nDIGEST=0123456789abcdef0123456789abcdef01234567\nSHA256=0000000000000000000000000000000000000000000000000000000000000000\n' > "$w/pin"
sh "$S" pin "$w/pin" github-tarball > "$w/fields"
[ "$(awk -F '\t' '{print NF}' "$w/fields")" = 4 ] || exit 1
printf '\000' >> "$w/pin"
rc=0; sh "$S" pin "$w/pin" github-tarball > "$w/no-fields" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/no-fields" ] || { echo 'FAIL: NUL pin bytes accepted'; exit 1; }
printf 'REPO=$(touch %s/executed)\nDIGEST=0123456789abcdef0123456789abcdef01234567\nSHA256=0000000000000000000000000000000000000000000000000000000000000000\n' "$w" > "$w/injection"
rc=0; sh "$S" pin "$w/injection" github-tarball > /dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/executed" ] || exit 1
printf 'schema\tshipyard-policy/v1\nsubject\tpins/source.pin\tfile\t644\t0000000000000000000000000000000000000000000000000000000000000000\t-\ttracked\n' > "$w/incomplete-snapshot"
printf 'source\texample\tgithub-tarball\tpins/source.pin\n' > "$w/inputs"
: > "$w/decisions"
rc=0; sh "$S" plan "$w/incomplete-snapshot" "$w/inputs" "$w/decisions" > "$w/no-plan" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/no-plan" ] || { echo 'FAIL: source plan accepted an incomplete snapshot'; exit 1; }
printf 'REPO=ext::sh -c echo-untrusted\nREF=main\nDIGEST=0123456789abcdef0123456789abcdef01234567\n' > "$w/helper-protocol"
rc=0; sh "$S" pin "$w/helper-protocol" git > "$w/no-fields" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/no-fields" ] || { echo 'FAIL: custom executable Git transport accepted as source data'; exit 1; }
printf 'PASS: policy-source-inputs\n'
