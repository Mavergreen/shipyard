#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/linux-gate-first.md -- classify actual runner values and measure transitive required Linux work before Mac jobs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-linux-gate-first.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
paths=$r/.github/workflows
cat > "$w/entry" <<'YAML'
on: [push, pull_request]
jobs:
  preflight:
    uses: ./.github/workflows/linux.yml
  prepare:
    needs: preflight
    runs-on: windows-latest
    steps: [{run: prepare}]
  build:
    needs: prepare
    uses: ./.github/workflows/mac.yml
YAML
cp "$w/entry" "$paths/release.yml"
cat > "$paths/mac.yml" <<'YAML'
on: workflow_call
jobs:
  work:
    runs-on: [self-hosted, xcode-15]
    steps: [{run: build}]
YAML
cat > "$w/linux" <<'YAML'
on: workflow_call
jobs:
  verify:
    runs-on: ${{ matrix.os }}
    strategy:
      matrix:
        os: [ubuntu-22.04, ubuntu-latest]
        label: [macos-example]
    steps: [{run: verify}]
YAML
cp "$w/linux" "$paths/linux.yml"
git -C "$r" add .github
run() {
 want=$1;verdict=$2;name=$3;rc=0;shift 3
 sh "$here/scripts/policy/workflow/linux-gates.sh" --root "$r" --out "$w/$name.report" "$@" || rc=$?
 [ "$rc" = "$want" ] || { if [ -r "$w/$name.report" ];then cat "$w/$name.report";fi;echo "FAIL: $name returned $rc, expected $want";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="linux-gate-first" && $3==want {found=1} END{exit !found}' "$w/$name.report"
}
run 0 pass linux-matrix
sed 's/ubuntu-22.04/windows-latest/' "$w/linux" > "$paths/linux.yml"
run 1 fail mixed-matrix
cp "$w/linux" "$paths/linux.yml"
awk '/  build:$/ {found=1} found && /    needs:/ {next} {print}' "$w/entry" > "$paths/release.yml"
run 1 fail missing-prerequisite
awk '{print} /  prepare:$/ {print "    if: always()"}' "$w/entry" > "$paths/release.yml"
run 1 fail tolerated-prerequisite
run 0 pass legacy-prerequisite-topology --topology-only
sed 's|./.github/workflows/linux.yml|Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1|' "$w/entry" > "$paths/release.yml"
run 0 pass shared-ubuntu-workflow
sed 's|./.github/workflows/linux.yml|Mavergreen/shipyard/.github/workflows/linux-host.yml@v1.2.3|' "$w/entry" > "$paths/release.yml"
run 0 pass shared-linux-pinned-workflow
# spec: scripts/policy/explain/linux-gate-first.md -- pair installed reusable identities with callable Ubuntu source.
workflow=$here/scripts/policy/workflow
while IFS= read -r reusable;do
 source=$here/.github/workflows/$reusable
 sh "$workflow/model.sh" read "$source" --out "$w/catalog-model"
 sh "$here/scripts/policy/structured/bind-source.sh" "$w/catalog-model" "$source" yaml
 awk -F '\t' '
  $2=="$/on/workflow_call" ||
  ($2=="$/on" && $4=="workflow_call") ||
  ($2~/^[$]\/on\/[0-9]+$/ && $4=="workflow_call") {called=1}
  $1=="map" && $2~/^[$]\/jobs\/[^\/]+$/ {n=split($2,path,"/");print path[n];jobs++}
  $1=="scalar" && $2~/^[$]\/jobs\/[^\/]+\/uses$/ {nested=1}
  END{exit !called || !jobs || nested}
 ' "$w/catalog-model" > "$w/catalog-jobs"
 sh "$workflow/macos-jobs.sh" --platforms "$source" > "$w/catalog-platforms"
 awk -F '\t' '$1=="linux" && NF==2 {print $2;next} {bad=1} END{exit !NR || bad}' "$w/catalog-platforms" > "$w/catalog-linux"
 LC_ALL=C sort "$w/catalog-jobs" > "$w/catalog-jobs.sorted"
 LC_ALL=C sort -u "$w/catalog-linux" > "$w/catalog-linux.sorted"
 cmp "$w/catalog-jobs.sorted" "$w/catalog-linux.sorted"
 rm "$w/catalog-model"
done < "$workflow/shared-linux-workflows"
for unqualified in release.yml missing-gate.yml family-conventions.yaml;do
 sed "s|./.github/workflows/linux.yml|Mavergreen/shipyard/.github/workflows/$unqualified@v1|" "$w/entry" > "$paths/release.yml"
 run 1 fail "nonqualifying-$unqualified"
 run 1 fail "legacy-nonqualifying-$unqualified" --topology-only
done
cp "$w/entry" "$paths/release.yml"
sed 's/matrix.os/vars.unavailable/' "$w/linux" > "$paths/linux.yml"
run 2 blocked opaque-runner
cp "$w/linux" "$paths/linux.yml"
mkdir -p "$r/tests"
printf 'fixture\n' > "$r/tests/unrelated.sh"
git -C "$r" add tests/unrelated.sh
rm "$r/tests/unrelated.sh"
run 0 pass legacy-ignores-deleted-unrelated-source --topology-only
rc=0
sh "$here/scripts/policy/workflow/linux-gates.sh" --root "$r" --out "$w/strict-missing.report" 2> "$w/strict-missing.log" || rc=$?
[ "$rc" = 2 ]
grep -F 'tests/unrelated.sh' "$w/strict-missing.log"
rm "$paths/linux.yml"
rc=0
sh "$here/scripts/policy/workflow/linux-gates.sh" --topology-only --root "$r" --out "$w/legacy-missing.report" 2> "$w/legacy-missing.log" || rc=$?
[ "$rc" = 2 ]
grep -F '.github/workflows/linux.yml' "$w/legacy-missing.log"
printf 'PASS: policy-linux-gate-first\n'
