#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/call-inputs.sh -- complete expressions preserve type; interpolated strings and declaration errors cannot be coerced into booleans.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-input-templates.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
run() {
 want=$1;name=$2;type=$3;argument=$4
 cat > "$r/.github/workflows/lib.yml" <<YAML
on:
  workflow_call:
    inputs:
      item:
        type: $type
jobs:
  test:
    runs-on: ubuntu-latest
    steps: [{run: "true"}]
YAML
 [ "${unknown_field:-no}" != yes ] || awk '{print} /type:/ {print "        Required: true"}' "$r/.github/workflows/lib.yml" > "$w/changed"
 [ "${unknown_field:-no}" != yes ] || cp "$w/changed" "$r/.github/workflows/lib.yml"
 cat > "$r/.github/workflows/ci.yml" <<YAML
on: push
jobs:
  call:
    uses: ./.github/workflows/lib.yml
    with:
      item: $argument
YAML
 git -C "$r" add .
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 rc=0
 sh "$here/scripts/policy/workflow/model.sh" call-inputs --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --out "$w/$name.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else grep '^end' "$w/$name.report" >/dev/null;fi
}
run 0 string-prefix string '"prefix-${{ true }}"'
run 1 trailing-space boolean '"${{ true }} "'
run 0 multiple-string-expressions string '"${{ true }}${{ false }}"'
run 1 multiple-boolean-expressions boolean '"${{ true }}${{ false }}"'
run 0 quoted-closing-delimiter string '"${{ format('\''}}'\'') }}"'
run 0 typed-json boolean '"${{ fromJSON('\''true'\'') }}"'
unknown_field=yes
run 2 declaration-key-case boolean true
printf 'PASS: policy-workflow-input-templates\n'
