#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/authored-source.sh -- retired discovery reads fail in authored shipping source, with a source-bound scoped exception.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-cmake-registry.XXXXXX");trap 'rm -rf "$w"' EXIT
r="$w/repo";policy_fixture "$r"
fail() { printf 'FAIL: policy-cmake-user-registry: %s\n' "$*" >&2;exit 1; }
run() {
 expected_exit=$1;expected_verdict=$2;subject=$3
 status=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/results" || status=$?
 [ "$status" = "$expected_exit" ] || { awk '$1=="result" && $3!~/^(pass|not-applicable)$/ {print}' "$w/results";fail "exit $status, expected $expected_exit"; }
 sh "$here/scripts/policy/format.sh" validate "$w/results" || fail 'incomplete public report'
 awk -F '\t' -v verdict="$expected_verdict" -v subject="$subject" '
  $1=="result" && $2=="no-cmake-user-registry" && $3==verdict && $4==subject {n++}
  END{exit n!=1}' "$w/results" || fail "missing $expected_verdict for $subject"
}
mkdir -p "$r/build" "$r/tests"
printf '%s\n' '# platform: host-agnostic' '# Former path: ~/.cmake/packages' 'sh build/msc.sh' > "$r/build/old helper.sh"
printf '%s\n' 'test ! -d "$HOME/.cmake/packages"' > "$r/tests/old-discovery.sh"
git -C "$r" add build tests
run 0 pass .
printf '%s\n' 'cat "$HOME/.cmake/packages/MavericksShipyard/"* # resolved prefix' >> "$r/build/old helper.sh"
run 1 fail 'build/old helper.sh'
printf '\n## Conformance deviations\n- registry-read:build/old*: retire the compatibility shim on the next Ubuntu transition\n' >> "$r/INGREDIENTS.md"
run 0 exempt-with-record 'build/old helper.sh'
cp "$r/build/old helper.sh" "$r/build/new.sh"
git -C "$r" add build/new.sh
run 1 fail build/new.sh
git -C "$r" rm -qf build/new.sh
cat > "$r/build/read.sh" <<'SH'
cat "$HOME/.cmake/" 'packages/MavericksShipyard'
cat '$HOME/.cmake/''packages/MavericksShipyard'
printf '%s' "$HOME/.cmake/"'packages/MavericksShipyard'
cat "$selected"/pack'ages'
cat "$selected/.cmake/"'packages/MavericksShipyard'
SH
git -C "$r" add build/read.sh
run 0 exempt-with-record 'build/old helper.sh'
cat >> "$r/build/read.sh" <<'SH'
cat 0< "${HOME}/.cmake/"'packages/MavericksShipyard'
SH
run 1 fail build/read.sh
printf 'PASS: policy-cmake-user-registry\n'
