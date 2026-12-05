#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/maintainer-test-plan.sh -- require both maintainer test catalogs for released installer, updater and native source changes.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/maintainer-impact.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
git init -q "$r"
git -C "$r" config user.email t@example.invalid
git -C "$r" config user.name t
mkdir -p "$r/updater" "$r/scripts" "$r/tests"
printf 'first\n' > "$r/README.md"
printf 'updater first\n' > "$r/updater/main.m.in"
printf '#!/bin/sh\nexit 1\n' > "$r/tests/mavericks-test.sh"
cp "$r/tests/mavericks-test.sh" "$r/tests/modern-test.sh"
printf '10.9 tests/mavericks-test.sh\ngolden-gate tests/modern-test.sh\n' > "$r/tests/maintainer-tests"
commit() {
 git -C "$r" add -A
 git -C "$r" commit -qm "$1"
 git -C "$r" rev-parse HEAD
}
base=$(commit base)
printf 'docs only\n' >> "$r/README.md"
docs=$(commit docs)
git -C "$r" rm -q updater/main.m.in
updater=$(commit updater)
printf '#!/bin/sh\n' > "$r/scripts/build_component_pkg.sh"
installer=$(commit installer)
printf 'set(X 1)\n' > "$r/MavericksToolchain.cmake"
native=$(commit native)
fail() { printf 'FAIL: policy-maintainer-impact: %s\n' "$*" >&2;exit 1; }
run() {
 wanted=$1;before=$2;release=$3;name=$4
 status=0
 sh "$here/scripts/policy/maintainer-test-plan.sh" --root "$r" --previous "$before" --release "$release" --out "$w/$name.report" > "$w/$name.log" 2>&1 || status=$?
 [ "$status" = "$wanted" ] || { cat "$w/$name.log";fail "$name exits $status, expected $wanted"; }
 if [ "$wanted" = 2 ];then
  [ ! -e "$w/$name.report" ] || fail "$name published an incomplete result"
 else
  sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 fi
}
run 0 "$base" "$docs" docs
awk -F '\t' '$1=="result" && $2=="shipyard-maintainer-host-tests" && $3=="not-applicable" {n++}
END{exit n!=1}' "$w/docs.report" || fail 'docs-only release scheduled a host action'
run 1 none "$base" first
run 1 "$docs" "$updater" updater
run 1 "$updater" "$installer" installer
run 1 "$installer" "$native" native
for name in first updater installer native;do
 awk -F '\t' '$1=="result" && $2=="shipyard-maintainer-host-tests" && $3=="blocked" {found[$4]++}
 END{exit found["10.9:tests/mavericks-test.sh"]!=1 || found["golden-gate:tests/modern-test.sh"]!=1}' "$w/$name.report" ||
  fail "$name did not require the exact suites for both hosts"
done
run 2 "$native" "$base" reversed
run 2 HEAD "$native" mutable
printf '10.9 tests/mavericks-test.sh\n' >> "$r/tests/maintainer-tests"
bad=$(commit bad-catalog)
run 2 "$installer" "$bad" duplicate
git -C "$r" rm -q tests/modern-test.sh
printf '10.9 tests/mavericks-test.sh\ngolden-gate tests/modern-test.sh\n' > "$r/tests/maintainer-tests"
missing=$(commit missing-test)
run 2 "$installer" "$missing" missing
printf 'PASS: policy-maintainer-impact\n'
