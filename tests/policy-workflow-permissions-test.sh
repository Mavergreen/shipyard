#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- model requested permissions per local call instance; partial maps clear omitted scopes and callees cannot elevate resource requests.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-permissions.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
root_workflow() {
 cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: push
permissions:
  contents: read
jobs:
  call-a:
    uses: ./.github/workflows/lib.yml
  call-b:
    permissions:
      contents: write
    uses: ./.github/workflows/lib.yml
  publish:
    permissions:
      contents: write
    runs-on: ubuntu-latest
    steps: [{run: "true"}]
YAML
}
library() {
 cat > "$r/.github/workflows/lib.yml" <<'YAML'
on: workflow_call
permissions:
  contents: read
jobs:
  leaf:
    permissions:
      contents: read
    uses: ./.github/workflows/leaf.yml
YAML
}
leaf() {
 cat > "$r/.github/workflows/leaf.yml" <<'YAML'
on: workflow_call
jobs:
  test:
    permissions:
      contents: read
    runs-on: ubuntu-latest
    steps: [{run: "true"}]
YAML
}
root_workflow;library;leaf;git -C "$r" add .
S=$here/scripts/policy/workflow/model.sh
run() {
 want=$1;name=$2;defaults=${3:-}
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$S" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 set -- permissions --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --out "$w/$name.report"
 [ -z "$defaults" ] || set -- "$@" --defaults "$defaults"
 rc=0;sh "$S" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ] || { echo 'FAIL: unsupported permissions published proof';exit 1; }
 else awk -F '\t' '$1=="end" {complete=1} END{exit !complete}' "$w/$name.report";fi
}
run 0 nested
awk -F '\t' '$1=="permission" && $2=="root/call-a" && $4=="leaf" && $5=="contents" && $6=="read" && $7=="read" {a=1} $1=="permission" && $2=="root/call-b" && $4=="leaf" && $5=="contents" && $6=="read" && $7=="write" {b=1} $1=="permission" && $2=="root" && $4=="publish" && $5=="contents" && $6=="write" && $7=="-" {override=1} END{exit !(a && b && override)}' "$w/nested.report"
awk 'NR==2 {print "permissions: read-all";next} NR==3 {next} {print}' "$r/.github/workflows/ci.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/ci.yml"
run 0 read-all
awk -F '\t' '$1=="permission" && $2=="root" && $4=="call-a" && $5=="vulnerability-alerts" && $6=="read" {read_only=1} $1=="permission" && $2=="root" && $4=="call-a" && $5=="id-token" && $6=="none" {no_oidc=1} END{exit !(read_only && no_oidc)}' "$w/read-all.report"
sed 's/permissions: read-all/permissions: write-all/' "$r/.github/workflows/ci.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/ci.yml"
run 0 write-all
awk -F '\t' '$1=="permission" && $2=="root" && $4=="call-a" && $5=="vulnerability-alerts" && $6=="read" {bounded=1} END{exit !bounded}' "$w/write-all.report"
root_workflow
sed 's/contents: read/contents: write/' "$r/.github/workflows/leaf.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/leaf.yml"
run 1 leaf-escalation
awk -F '\t' '$1=="verdict" && $3=="fail" {bad=1} END{exit !bad}' "$w/leaf-escalation.report"
leaf
sed 's/      contents: read/      contents: write/' "$r/.github/workflows/lib.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/lib.yml"
run 1 call-instance-isolation
awk -F '\t' '$1=="verdict" && $2=="root/call-a/leaf" && $3=="fail" {a=1} $1=="verdict" && $2=="root/call-b/leaf" && $3=="pass" {b=1} END{exit !(a && b)}' "$w/call-instance-isolation.report"
library
sed 's/      contents: read/      packages: read/' "$r/.github/workflows/lib.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/lib.yml"
run 1 omitted-scope-is-none
library
sed '2,3d' "$r/.github/workflows/ci.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/ci.yml"
run 2 missing-default-context
printf '{"contents":"read","packages":"read"}\n' > "$w/defaults.json"
run 0 supplied-default-context "$w/defaults.json"
root_workflow
sed 's/contents: read/future-scope: write/' "$r/.github/workflows/leaf.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/leaf.yml"
run 2 unknown-scope
leaf
sed 's/contents: read/contents: "${{ inputs.level }}"/' "$r/.github/workflows/leaf.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/leaf.yml"
run 2 dynamic-permission
leaf
sed 's/    permissions:/    Permissions:/' "$r/.github/workflows/leaf.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/leaf.yml"
run 2 unsupported-key-case
leaf
printf '{"contents":true}\n' > "$w/bad-defaults.json"
run 2 malformed-default-context "$w/bad-defaults.json"
leaf
sed 's/contents: read/vulnerability-alerts: write/' "$r/.github/workflows/leaf.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/leaf.yml"
run 2 invalid-read-only-scope
leaf
sed 's/contents: read/id-token: write/' "$r/.github/workflows/leaf.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/leaf.yml"
run 2 oidc-origin-contract-required
printf 'PASS: policy-workflow-permissions\n'
