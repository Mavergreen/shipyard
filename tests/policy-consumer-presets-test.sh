#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/presets.sh -- consumer target presets inherit the shipped targets without local or inherited build-root overrides.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-consumer-presets.XXXXXX");trap 'rm -rf "$w"' EXIT
r="$w/repo";policy_fixture "$r"
printf '/CMakeUserPresets.json\n' >> "$r/.gitignore"
fail() { printf 'FAIL: policy-consumer-presets: %s\n' "$*" >&2;exit 1; }
run() {
 expected_exit=$1;expected_verdict=$2;subject=$3
 status=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" || status=$?
 [ "$status" = "$expected_exit" ] || { awk '$1=="result" && $3!~/^(pass|not-applicable)$/ {print}' "$w/report";fail "exit $status, expected $expected_exit"; }
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v verdict="$expected_verdict" -v subject="$subject" '
  $1=="result" && $2=="consumer-preset-inheritance" && $3==verdict && $4==subject {n++}
  END{exit n!=1}' "$w/report" || fail "missing $expected_verdict for $subject"
}
run 0 not-applicable .
cat > "$w/valid" <<'JSON'
{
  "version": 6,
  "include": ["/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/mavericks-presets.json"],
  "configurePresets": [
    {"name":"settings","hidden":true,"cacheVariables":{"MY_FEATURE":"ON"}},
    {"name":"x86_64","inherits":["settings","mavericks-x86_64"]},
    {"name":"arm64","inherits":"macos-arm64"}
  ]
}
JSON
cp "$w/valid" "$r/CMakePresets.json"
git -C "$r" add CMakePresets.json
run 0 pass CMakePresets.json:x86_64
sed 's/"name":"settings","hidden"/"name":"settings","binaryDir":"tmp","hidden"/' "$w/valid" > "$r/CMakePresets.json"
run 1 fail CMakePresets.json:x86_64
sed 's/"name":"arm64","inherits"/"name":"arm64","environment":{"MAVERICKS_BUILD_ROOT":"tmp"},"inherits"/' "$w/valid" > "$r/CMakePresets.json"
run 1 fail CMakePresets.json:arm64
sed 's/"inherits":"macos-arm64"/"inherits":"mavericks-x86_64"/' "$w/valid" > "$r/CMakePresets.json"
run 1 fail CMakePresets.json:arm64
sed 's|/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/mavericks-presets.json|local-presets.json|' "$w/valid" > "$r/CMakePresets.json"
run 2 blocked CMakePresets.json:x86_64
printf 'PASS: policy-consumer-presets\n'
