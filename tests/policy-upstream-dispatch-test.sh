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
 case_name=$1;expected=$2;shift 2
 status=0
 sh "$here/scripts/policy/workflow/model.sh" upstream-dispatch --root "$r" --paths "$w/paths" --out "$w/$case_name.report" "$@" || status=$?
 if [ "$status" != "$expected" ];then
  echo "FAIL: $case_name wanted $expected got $status"
  if [ -f "$w/$case_name.report" ];then cat "$w/$case_name.report";fi
  exit 1
 fi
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
cp "$base--release-on-bump.workflow" "$caller"
cp "$base--release.workflow" "$target"
upstream=$w/upstream
git init -q "$upstream"
git -C "$upstream" remote add origin https://github.com/tailscale/tailscale.git
printf '1.104.5\n' > "$upstream/VERSION.txt"
git -C "$upstream" add VERSION.txt
git -C "$upstream" -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false commit -qm version
git -C "$upstream" -c user.name=Fixture -c user.email=fixture@example.invalid -c tag.gpgSign=false tag -am 'Version 1.104.5' v1.104.5
upstream_sha=$(git -C "$upstream" rev-parse HEAD)
mkdir -p "$r/components/tailscale" "$r/build"
pin=$r/components/tailscale/version
printf 'REPO=https://github.com/tailscale/tailscale.git\nREF=v1.104.5\nDIGEST=%s\n' "$upstream_sha" > "$pin"
cp "$here/tests/fixtures/policy/upstream-dispatch/tailscale-derive-upstream.source" "$r/build/derive-upstream-version.sh"
git -C "$r" remote add origin https://github.com/Mavergreen/tailscale.git
git -C "$r" add -A
git -C "$r" -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false commit -qm pin
run missing-baseline 2 --upstream-checkout "$upstream"
awk -F '\t' '$1=="result" && $3=="blocked" && $5~/no local published-port tag baseline/ {n++} END{exit n!=1}' "$w/missing-baseline.report"
git -C "$r" tag 1.104.4-mavericks.1
run forward 0 --upstream-checkout "$upstream"
awk -F '\t' '$1=="identity" && $2=="forward-publication" && $3=="yes" {n++} END{exit n!=1}' "$w/forward.report"
git -C "$r" tag 1.104.5-mavericks.1
run minted 0 --upstream-checkout "$upstream"
awk -F '\t' '$1=="identity" && $2=="forward-publication" && $3=="no" {n++} END{exit n!=1}' "$w/minted.report"
git -C "$r" tag 1.105.1-mavericks.6
run backward 0 --upstream-checkout "$upstream"
awk -F '\t' '$1=="identity" && $2=="forward-publication" && $3=="no" {n++} END{exit n!=1}' "$w/backward.report"
cp "$pin" "$w/pin"
wrong_sha=$(git -C "$r" rev-parse HEAD)
sed "s/^DIGEST=.*/DIGEST=$wrong_sha/" "$w/pin" > "$pin"
run unresolved-pin 2 --upstream-checkout "$upstream"
awk -F '\t' '$1=="result" && $3=="blocked" && $5~/pinned upstream/ {n++} END{exit n!=1}' "$w/unresolved-pin.report"
cp "$w/pin" "$pin"
printf '\n' >> "$target"
run changed-target-recipe 2 --upstream-checkout "$upstream"
awk -F '\t' '$1=="result" && $3=="blocked" && $5~/forward-only release recipe/ {n++} END{exit n!=1}' "$w/changed-target-recipe.report"

printf 'PASS: policy-upstream-dispatch\n'
