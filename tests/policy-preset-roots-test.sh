#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/presets.sh -- shared hidden presets derive distinct build directories from the caller root and checkout.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-preset-roots.XXXXXX");trap 'rm -rf "$w"' EXIT
r="$w/repo";policy_fixture "$r"
fail() { printf 'FAIL: policy-preset-roots: %s\n' "$*" >&2;exit 1; }
run() {
 expected_exit=$1;expected_verdict=$2;subject=$3
 status=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" || status=$?
 [ "$status" = "$expected_exit" ] || { awk '$1=="result" && $3!~/^(pass|not-applicable)$/ {print}' "$w/report";fail "exit $status, expected $expected_exit"; }
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v verdict="$expected_verdict" -v subject="$subject" '
  $1=="result" && $2=="preset-root-derived" && $3==verdict && $4==subject {n++}
  END{exit n!=1}' "$w/report" || fail "missing $expected_verdict for $subject"
}
run 0 not-applicable .
cp "$here/mavericks-presets.json" "$r/mavericks-presets.json"
git -C "$r" add mavericks-presets.json
run 0 pass 'mavericks-presets.json:mavericks-x86_64'
sed 's|${sourceDirName}-arm64|fixed-arm64|' "$here/mavericks-presets.json" > "$r/mavericks-presets.json"
run 1 fail 'mavericks-presets.json:macos-arm64'
sed 's|$env{MAVERICKS_BUILD_ROOT}/${sourceDirName}-x86_64|${sourceDir}/build-x86_64|' \
 "$here/mavericks-presets.json" > "$r/mavericks-presets.json"
run 1 fail 'mavericks-presets.json:mavericks-x86_64'
sed 's|"macos-arm64"|"other-preset"|' "$here/mavericks-presets.json" > "$r/mavericks-presets.json"
run 1 fail 'mavericks-presets.json:macos-arm64'
printf '{' > "$r/mavericks-presets.json"
run 2 blocked mavericks-presets.json
printf 'PASS: policy-preset-roots\n'
