#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/release-model-declared.md -- only the exact version outcome consumed by the publisher determines the release model.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-release-model.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/port
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
release=$r/.github/workflows/release.yml
sed -e 's/@port@/widget/g' -e 's/@display@/Widget/g' "$here/scripts/templates/scaffold-port-release.yml.in" > "$w/deliberate"
direct=$here/tests/fixtures/policy/workflows/1password--release.workflow

run() {
 status=0
 expected=$1;verdict=$2;finding=$3;case_name=$4
 git -C "$r" add -A
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
 sh "$here/scripts/policy/workflow/release-model.sh" --root "$r" --snapshot "$w/snapshot" --out "$w/proof" || status=$?
 [ "$status" = "$expected" ] || { echo "FAIL: $case_name exit $status wanted $expected";cat "$w/proof";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/proof"
 awk -F '\t' -v verdict="$verdict" -v finding="$finding" '
  $1=="result" && $2=="release-model-declared" && $3==verdict && index($5,finding){count++}
  END{exit count!=1}
 ' "$w/proof" || { echo "FAIL: $case_name needs $verdict and $finding";cat "$w/proof";exit 1; }
 rm "$w/snapshot" "$w/proof"
}
run 0 not-applicable 'release workflow' no-release
cp "$w/deliberate" "$release"
run 0 pass 'deliberate publish' rendered-scaffold
{ printf '# spec: fixture -- misleading auto-cut label\n';cat "$w/deliberate"; } > "$release"
run 0 pass 'deliberate publish' header-is-not-authority
cp "$direct" "$release"
run 0 pass 'auto-cut' frozen-direct-port
sed 's/needs.version-check.outputs.publish ==/needs.version-check.outputs.publishing ==/' "$direct" > "$release"
run 1 fail 'consumed by publication' wrong-decision-consumer
awk '/^  pull_request:$/ {skip=1;next} skip {skip=0;next} {print}' "$w/deliberate" > "$release"
run 1 fail 'push, pull_request, and workflow_dispatch' no-pr-build
sed 's/^    branches: \[main\]/    tags: [main]/' "$w/deliberate" > "$release"
run 1 fail 'tag filters' tags-are-not-a-release-model
printf 'PASS: policy-release-model\n'
