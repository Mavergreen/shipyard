#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/hook-fixture-tested.md -- run the exact known product hook and test against local captured changelog markup.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts="${SHIPYARD_TEST_SCRIPTS:-$here/scripts}"
w=$(mktemp -d "${TMPDIR:-/tmp}/upstream-hook-fixture-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=$w/product
fixture=$here/tests/fixtures/policy/upstream-hook
mkdir -p "$repo/build" "$repo/tests/fixtures"
git -C "$repo" init -q
git -C "$repo" remote add origin https://github.com/Mavergreen/tailscale.git
cp "$fixture/msc.source" "$repo/build/msc.sh"
cp "$fixture/hook.source" "$repo/build/upstream-release-notes-url.sh"
cp "$fixture/test.source" "$repo/tests/upstream-release-notes-url-test.sh"
cp "$fixture/changelog.html" "$repo/tests/fixtures/changelog.html"
git -C "$repo" add .
run() {
 name=$1;want=$2;status=0
 sh "$scripts/upstream-notes.sh" --verify-fixture --root "$repo" --out "$w/$name.report" || status=$?
 if [ "$status" != "$want" ];then
  echo "FAIL: $name returned $status, expected $want"
  if [ -f "$w/$name.report" ];then cat "$w/$name.report";fi
  exit 1
 fi
 sh "$scripts/policy/format.sh" validate "$w/$name.report"
}
run committed-fixture 0
awk -F '\t' '
 $1=="result" && $2=="hook-fixture-tested" && $3=="pass" && $5~/exact date anchor and diagnostic fallback/ {n++}
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 END{exit !(n==1 && authority==1)}
' "$w/committed-fixture.report"
printf '\necho unsafe-unreviewed-hook >&2\n' >> "$repo/build/upstream-release-notes-url.sh"
run changed-hook 2
awk -F '\t' '$1=="result" && $3=="blocked" && $5~/supported frozen fixture inputs/ {n++} END{exit n!=1}' "$w/changed-hook.report"
cp "$fixture/hook.source" "$repo/build/upstream-release-notes-url.sh"
git -C "$repo" rm -q --cached -f tests/fixtures/changelog.html
rm "$repo/tests/fixtures/changelog.html"
run missing-fixture 2
sh "$scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="hook-fixture-tested" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry"
printf 'PASS: policy-upstream-hook-fixture\n'
