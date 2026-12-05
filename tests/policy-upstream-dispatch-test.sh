#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/publish-predicted.md -- distinguish the indirect checked dispatch path from the target workflow trigger.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/upstream-dispatch-test.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
caller=$r/.github/workflows/release-on-bump.yml
target=$r/.github/workflows/release.yml
base=$here/tests/fixtures/policy/workflows/tailscale
mkdir -p "$r/.github/workflows"
git -C "$r" init -q
cp "$base--release-on-bump.workflow" "$caller"
cp "$base--release.workflow" "$target"
git -C "$r" add .
run() {
 case_name=$1;expected=$2
 status=0
 sh "$here/scripts/policy/workflow/model.sh" upstream-dispatch --root "$r" --paths "$w/paths" --out "$w/$case_name.report" || status=$?
 [ "$status" = "$expected" ] || { echo "FAIL: $case_name wanted $expected got $status";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$case_name.report"
}
printf 'components/tailscale/version\n' > "$w/paths"
run upstream-pin 0
awk -F '\t' '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="result" && $2=="publish-predicted" && $3=="pass" && $4==".github/workflows/release-on-bump.yml" && $5~/upstream_release=true/ {caller++}
 $1=="result" && $2=="publish-predicted" && $3=="not-applicable" && $4==".github/workflows/release.yml" && $5~/direct main-push trigger/ {target++}
 END{exit !(authority==1 && caller==1 && target==1)}
' "$w/upstream-pin.report"
printf 'components/unrelated/version\n' > "$w/paths"
run unrelated-pin 0
awk -F '\t' '$1=="result" && $4==".github/workflows/release-on-bump.yml" && $3=="not-applicable" {n++} END{exit n!=1}' "$w/unrelated-pin.report"
printf 'components/tailscale/version\n' > "$w/paths"
sed 's/--ref main/--ref topic/' "$base--release-on-bump.workflow" > "$caller"
run wrong-ref 1
sed 's/--repo "\$GITHUB_REPOSITORY"/--repo other\/repo/' "$base--release-on-bump.workflow" > "$caller"
run wrong-repo 1
cp "$base--release-on-bump.workflow" "$caller"
sed 's/^      upstream_release:/      other_release:/' "$base--release.workflow" > "$target"
run ignored-input 1
git -C "$r" rm -q --cached -f .github/workflows/release.yml
rm "$target"
run unavailable-target 2
awk -F '\t' '$1=="result" && $3=="blocked" && $5~/workflow sources are unavailable/ {n++} END{exit n!=1}' "$w/unavailable-target.report"
printf 'PASS: policy-upstream-dispatch\n'
