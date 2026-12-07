#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/test-discovery.sh -- require a reachable whole-suite discovery command for a shipping checkout.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-tests-discovered.XXXXXX");trap 'rm -rf "$w"' EXIT
repo=$w/repo
policy_fixture "$repo"
mkdir -p "$repo/.github/workflows" "$repo/tests"
release=$repo/.github/workflows/release.yml
shared=$repo/.github/workflows/linux.yml
cat > "$w/call" <<'YAML'
on: pull_request
jobs:
  suite:
    uses: ./.github/workflows/linux.yml
YAML
cat > "$w/direct" <<'YAML'
on: push
jobs:
  suite:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"
YAML
cat > "$shared" <<'YAML'
on: workflow_call
jobs:
  suite:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" --strict-host
YAML
cp "$w/direct" "$release"
printf '%s\n' '#!/bin/sh' ':' > "$repo/tests/smoke.sh"
check() {
 want=$1
 git -C "$repo" add -A
 rm -f "$w/snapshot"
 sh "$here/scripts/policy/snapshot.sh" --root "$repo" --out "$w/snapshot"
 sh "$here/scripts/policy/rules/test-discovery.sh" tests-discovered --kind product --root "$repo" --snapshot "$w/snapshot" > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v want="$want" '$1=="result" && $2=="tests-discovered" && $3==want {found++} END{exit found!=1}' "$w/report" ||
  { cat "$w/report";exit 1; }
}
check pass
# spec: scripts/policy/rules/test-discovery.sh -- the verdict does not depend on the caller's locale or awk.
utf8=$(locale -a 2>/dev/null | grep -i -m 1 -E '^(C|en_US)\.utf-?8$' || true)
for impl in awk gawk;do
 command -v "$impl" > /dev/null 2>&1 && [ -n "$utf8" ] || continue
 mkdir -p "$w/bin-$impl";ln -sf "$(command -v "$impl")" "$w/bin-$impl/awk"
 PATH="$w/bin-$impl:$PATH" LC_ALL=$utf8 sh "$here/scripts/policy/rules/test-discovery.sh" tests-discovered --kind product --root "$repo" --snapshot "$w/snapshot" > "$w/report" ||
  { echo "FAIL: $impl in $utf8 cannot discover tests";exit 1; }
 grep -q '^result	tests-discovered	pass' "$w/report" || { echo "FAIL: $impl in $utf8 changed the verdict";cat "$w/report";exit 1; }
done
cp "$w/call" "$release"
check pass
grep -qF '.github/workflows/linux.yml:suite/2' "$w/report"
cat > "$release" <<'YAML'
on: pull_request
jobs:
  suite:
    if: false
    uses: ./.github/workflows/linux.yml
YAML
check fail
cat >> "$release" <<'YAML'
  inactive:
    if: false
    runs-on: ubuntu-latest
    steps:
      - run: echo disabled
YAML
awk '/^  suite:$/ {print;print "    needs: inactive";next} {print}' "$w/direct" > "$w/dependency"
sed -n '/^  inactive:$/,$p' "$release" >> "$w/dependency"
cp "$w/dependency" "$release"
check blocked
sed '/Mavergreen\/shipyard/d' "$w/direct" > "$release"
check blocked
sed 's@run: .*@run: echo run-repo-tests.sh@' "$w/direct" > "$release"
check fail
sed 's@run: .*@run: ctest --preset test@' "$w/direct" > "$release"
check fail
rm "$repo/tests/smoke.sh"
printf '%s\n' 'include(CTest)' > "$repo/CMakeLists.txt"
printf '%s\n' '{"version":3,"testPresets":[{"name":"test","configurePreset":"native"}]}' > "$repo/CMakePresets.json"
check pass
printf '%s\n' '{"version":3,"testPresets":[{"name":"test","configurePreset":"native","filter":{"include":{"name":"single"}}}]}' > "$repo/CMakePresets.json"
check blocked
sed 's@run: .*@run: ctest --preset test -R single@' "$w/direct" > "$release"
check fail
rm "$repo/CMakeLists.txt" "$repo/CMakePresets.json"
mkdir -p "$repo/tests/fixtures"
printf '%s\n' '#!/bin/sh' ':' > "$repo/tests/fixtures/smoke.sh"
check not-applicable
printf 'PASS: policy-tests-discovered\n'
