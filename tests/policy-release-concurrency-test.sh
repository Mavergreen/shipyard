#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/workflow.sh -- the default source checker enforces actual release queue identity/cancellation and independently verifies complete expected event results.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/release-concurrency.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
checker=$here/scripts/policy-check.sh
mkdir -p "$r/.github/workflows"
cat > "$w/original" <<'WORKFLOW'
on:
  push: {branches: [main]}
  pull_request:
  workflow_dispatch:
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  build:
    runs-on: ubuntu-latest
    steps: [{run: ':'}]
WORKFLOW
sed 's/^  group:.*/  group: shared-release/' "$w/original" > "$r/.github/workflows/release.yml"
git -C "$r" add .github/workflows/release.yml
run() {
 want=$1;shift;rc=0
 sh "$checker" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: release concurrency exit $rc, want $want";cat "$w/report" "$w/error";exit 1; }
}
run 1
grep -q 'release-concurrency.fail' "$w/report" || { echo 'FAIL: missing release concurrency verdict';exit 1; }
cp "$w/original" "$r/.github/workflows/release.yml"
run 0
awk -F '\t' '$1=="result" && $2=="release-concurrency" {n++;if($3!="pass" || $4!~/^\.github\/workflows\/release[.]yml:/)bad=1} END{exit bad || n!=3}' "$w/report" || { echo 'FAIL: source gate omitted expected event cases';exit 1; }
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 0 --export-manifest "$w/export"
sed 's/^  group:.*/  group: release-${{ inputs.group }}/' "$w/original" > "$r/.github/workflows/release.yml"
run 2
grep -q 'release-concurrency.blocked' "$w/report" || { echo 'FAIL: unproven queue inputs became a pass';exit 1; }
cp "$w/original" "$r/.github/workflows/release.yml"
cp -R "$here/scripts" "$w/fault-scripts"
mv "$w/fault-scripts/policy/workflow/concurrency.sh" "$w/fault-scripts/policy/workflow/concurrency-native.sh"
cat > "$w/fault-scripts/policy/workflow/concurrency.sh" <<'QUERY'
#!/bin/sh
set -eu
self=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
sh "$self/concurrency-native.sh" "$@"
mode=check;want_out=no;query_out=
for arg in "$@";do
 if [ "$want_out" = yes ];then query_out=$arg;want_out=no;continue;fi
 case "$arg" in --catalog)mode=catalog;;--out)want_out=yes;;esac
done
[ "$mode" != catalog ] || exit 0
awk -F '\t' 'BEGIN{OFS="\t"} $1=="result" && $4=="push" {next} $1=="end" {$2=n} {print;if(NR>1 && $1!="end")n++}' "$query_out" > "$query_out.cut"
mv "$query_out.cut" "$query_out"
QUERY
checker=$w/fault-scripts/policy-check.sh
run 2
grep -q 'release-concurrency.blocked' "$w/report" || { echo 'FAIL: incomplete native queue proof became green';exit 1; }
mv "$w/fault-scripts/policy/workflow/concurrency-native.sh" "$w/fault-scripts/policy/workflow/concurrency.sh"
mv "$w/fault-scripts/policy/workflow/model.sh" "$w/fault-scripts/policy/workflow/model-native.sh"
cp "$w/original" "$w/fault-scripts/policy/workflow/substitute.yml"
cat > "$w/fault-scripts/policy/workflow/model.sh" <<'MODEL'
#!/bin/sh
set -eu
self=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if [ "${1-}" = read ];then
 shift 2
 exec sh "$self/model-native.sh" read "$self/substitute.yml" "$@"
fi
exec sh "$self/model-native.sh" "$@"
MODEL
sed 's/^  group:.*/  group: shared-release/' "$w/original" > "$r/.github/workflows/release.yml"
run 2
grep -q 'release-concurrency.blocked' "$w/report" || { echo 'FAIL: model for a different workflow was accepted';exit 1; }
printf 'PASS: policy-release-concurrency\n'
