#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- callable secret interfaces reject absent and undeclared bindings without reading secret values.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-secrets.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
cat > "$w/callee" <<'YAML'
on:
  workflow_call:
    secrets:
      ACCESS_TOKEN: {required: true, description: "required binding"}
      OPTIONAL_TOKEN: {required: false}
jobs:
  test:
    runs-on: ubuntu-latest
    steps: [{run: "true"}]
YAML
cat > "$w/caller" <<'YAML'
on: push
jobs:
  call:
    uses: ./.github/workflows/lib.yml
    secrets:
      ACCESS_TOKEN: ${{ secrets.CALLER_TOKEN }}
YAML
cp "$w/caller" "$r/.github/workflows/ci.yml"
cp "$w/callee" "$r/.github/workflows/lib.yml"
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
graph_run() {
 want=$1;name=$2
 printf '%s\n' '{"cases":[{"name":"main","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/call":"success","root/call/test":"success"}}]}' > "$w/contexts"
 rc=0;sh "$S" graph --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --contexts "$w/contexts" --out "$w/$name.graph" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: graph $name returned $rc expected $want";cat "$w/error";exit 1; }
 grep '^end' "$w/$name.graph" >/dev/null
}
run 0 declared-binding
graph_run 0 declared-binding
sed '/    secrets:/,$d' "$w/caller" > "$r/.github/workflows/ci.yml"
run 1 missing-required-secret
graph_run 1 missing-required-secret
cp "$w/caller" "$r/.github/workflows/ci.yml"
printf '      EXTRA: ${{ secrets.OTHER }}\n' >> "$r/.github/workflows/ci.yml"
run 1 undeclared-secret
sed 's/ACCESS_TOKEN:/access_token:/' "$w/caller" > "$r/.github/workflows/ci.yml"
run 2 ambiguous-case
sed 's/${{ secrets.CALLER_TOKEN }}/false/' "$w/caller" > "$r/.github/workflows/ci.yml"
run 2 non-string-binding
cp "$w/caller" "$r/.github/workflows/ci.yml"
sed 's/required: true/required: "true"/' "$w/callee" > "$r/.github/workflows/lib.yml"
run 2 malformed-required
sed 's/required: true/default: secret/' "$w/callee" > "$r/.github/workflows/lib.yml"
run 2 unsupported-declaration-field
cp "$w/callee" "$r/.github/workflows/lib.yml"
sed '/    secrets:/,$d' "$w/caller" > "$r/.github/workflows/ci.yml"
printf '    secrets: inherit\n' >> "$r/.github/workflows/ci.yml"
run 0 inherit-shape-only
awk -F '\t' '$1=="secret-binding" && $5=="inherit" && $6=="availability-unproven" {ok=1} END{exit !ok}' "$w/inherit-shape-only.report"
cp "$w/caller" "$r/.github/workflows/ci.yml"
cat > "$r/.github/workflows/nested.yml" <<'YAML'
on:
  workflow_call:
    secrets:
      NESTED_TOKEN: {required: true}
jobs:
  test:
    runs-on: ubuntu-latest
    steps: [{run: "true"}]
YAML
cat >> "$r/.github/workflows/lib.yml" <<'YAML'
  nested:
    uses: ./.github/workflows/nested.yml
YAML
git -C "$r" add .
run 1 recursive-missing-binding
cat >> "$r/.github/workflows/lib.yml" <<'YAML'
    secrets:
      NESTED_TOKEN: ${{ secrets.ACCESS_TOKEN }}
YAML
run 0 recursive-explicit-binding
printf 'PASS: policy-workflow-secret-bindings\n'
