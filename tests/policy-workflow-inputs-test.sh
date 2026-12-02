#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- local reusable input signatures are checked against actual caller nodes, never inferred from a workflow URL.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-inputs.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/lib.yml" <<'YAML'
on:
  workflow_call:
    inputs:
      product:
        type: string
        required: true
      publish:
        type: boolean
        default: false
      count:
        type: number
jobs:
  test:
    runs-on: ubuntu-latest
    steps: [{run: "true"}]
YAML
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: push
jobs:
  call:
    uses: ./.github/workflows/lib.yml
    with:
      product: widget
      publish: true
YAML
git -C "$r" add .
S=$here/scripts/policy/workflow/model.sh
run() {
 want=$1;name=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$S" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 rc=0;sh "$S" call-inputs --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --out "$w/$name.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";[ ! -f "$w/$name.report" ] || cat "$w/$name.report";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ] || exit 1;else grep '^end' "$w/$name.report" >/dev/null;fi
}
run 0 valid
awk -F '\t' '$1=="input" && $5=="count" && $6=="number" && $7=="implicit-default" {implicit=1} END{exit !implicit}' "$w/valid.report"
cp "$r/.github/workflows/ci.yml" "$w/caller"
cp "$r/.github/workflows/lib.yml" "$w/callee"
sed '/product: widget/d' "$w/caller" > "$r/.github/workflows/ci.yml"
run 1 missing-required
cp "$w/caller" "$r/.github/workflows/ci.yml"
sed 's/publish: true/publish: "true"/' "$w/caller" > "$r/.github/workflows/ci.yml"
run 1 wrong-literal-type
cp "$w/caller" "$r/.github/workflows/ci.yml"
printf '      extra: value\n' >> "$r/.github/workflows/ci.yml"
run 1 unknown-input
sed '/publish: true/d' "$w/caller" > "$r/.github/workflows/ci.yml"
run 0 explicit-default
awk -F '\t' '$1=="input" && $5=="publish" && $6=="boolean" && $7=="declared-default" {ok=1} END{exit !ok}' "$w/explicit-default.report"
cp "$w/caller" "$r/.github/workflows/ci.yml"
sed 's/default: false/default: "false"/' "$w/callee" > "$r/.github/workflows/lib.yml"
run 2 malformed-default
cp "$w/callee" "$r/.github/workflows/lib.yml"
sed 's/product: widget/product: ${{ needs.build.outputs.product }}/' "$w/caller" > "$r/.github/workflows/ci.yml"
run 2 expression-producer-required
cp "$w/caller" "$r/.github/workflows/ci.yml"
cp "$w/callee" "$r/.github/workflows/lib.yml"
cat > "$r/.github/workflows/nested.yml" <<'YAML'
on:
  workflow_call:
    inputs:
      enabled: {type: boolean, required: true}
jobs:
  test:
    runs-on: ubuntu-latest
    steps: [{run: "true"}]
YAML
cat >> "$r/.github/workflows/lib.yml" <<'YAML'
  nested:
    uses: ./.github/workflows/nested.yml
    with:
      enabled: ${{ inputs.publish }}
YAML
git -C "$r" add .
run 0 recursive-typed-binding
awk -F '\t' '$1=="input" && $5=="enabled" && $6=="boolean" && $7=="expression" {ok=1} END{exit !ok}' "$w/recursive-typed-binding.report"
sed 's/inputs.publish/inputs.product/' "$r/.github/workflows/lib.yml" > "$w/wrong-nested"
cp "$w/wrong-nested" "$r/.github/workflows/lib.yml"
run 1 recursive-wrong-type
sed "s/inputs.product/inputs.publish \&\& true || 'no'/" "$r/.github/workflows/lib.yml" > "$w/isolation-lib"
cp "$w/isolation-lib" "$r/.github/workflows/lib.yml"
cat >> "$r/.github/workflows/ci.yml" <<'YAML'
  second:
    uses: ./.github/workflows/lib.yml
    with:
      product: other
      publish: false
YAML
run 1 recursive-instance-isolation
awk -F '\t' '$1=="verdict" && $4=="enabled" && $5=="pass" && $7=="root/call" {a=1} $1=="verdict" && $4=="enabled" && $5=="fail" && $7=="root/second" {b=1} END{exit !(a && b)}' "$w/recursive-instance-isolation.report"
printf 'PASS: policy-workflow-inputs\n'
