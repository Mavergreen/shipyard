#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/target-gap-scoped.md -- scoped gaps cannot replace a release-local 10.9 gate.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/target-gap.XXXXXX")
trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows"
release=$r/.github/workflows/release.yml
callee=$r/.github/workflows/guest.yml
cat > "$w/direct" <<'YAML'
on: workflow_dispatch
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  verify:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
  publish:
    needs: [verify]
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
YAML
cp "$w/direct" "$release"
git -C "$r" add .github/workflows/release.yml
run() {
 name=$1;want_status=$2;want_verdict=$3
 status=0
 if [ "${4-}" = public ];then
  sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" 2> "$w/error" || status=$?
 else
  rm -f "$w/snapshot"
  sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
  sh "$here/scripts/policy/rules/target-gap.sh" target-gap-scoped --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report" 2> "$w/error"
  status=$(awk -F '\t' '$1=="result" {if($3=="fail")s=1;if($3=="blocked")s=2} END{print s+0}' "$w/report")
 fi
 [ "$status" = "$want_status" ] || { echo "FAIL: $name exit $status, expected $want_status";cat "$w/report" "$w/error";exit 1; }
 awk -F '\t' -v want="$want_verdict" '$1=="result" && $2=="target-gap-scoped" && $3==want {n++} END{exit !n}' "$w/report" ||
  { echo "FAIL: $name did not report target-gap-scoped $want_verdict";cat "$w/report";exit 1; }
}
declare_gap() { printf '## Conformance deviations\n- %s\n' "$1" > "$r/INGREDIENTS.md"; }
run absent 0 not-applicable
declare_gap 'on-target:desktop-app: the guest cannot start Aqua'
run direct 0 pass public
sed 's/needs: \[verify\]/needs: []/' "$w/direct" > "$release"
run missing-needs 1 fail public
sed 's/      - uses: Mavergreen/      # - uses: Mavergreen/' "$w/direct" > "$release"
run comment 1 fail
declare_gap 'on-target: no 10.9 acceptance job yet; exit: add a release-local VM gate'
run temporary-bare 0 exempt-with-record
declare_gap 'on-target: no 10.9 acceptance job yet'
run missing-exit 1 fail
declare_gap 'on-target:*: this cannot exempt the job'
run wildcard 1 fail
declare_gap 'on-target:part name: scope must be a word'
run split-word 1 fail
declare_gap 'on-target : misplaced whitespace'
run malformed-bare 1 fail
declare_gap 'on-target:desktop-app: the guest cannot start Aqua'
cat > "$release" <<'YAML'
on: workflow_dispatch
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  verify:
    uses: ./.github/workflows/guest.yml
  publish:
    needs: verify
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
YAML
cat > "$callee" <<'YAML'
on: workflow_call
jobs:
  smoke:
    runs-on: ubuntu-latest
    steps:
      - uses: mAvErGrEeN/mAvErIcKs-vM@v1
YAML
git -C "$r" add .github/workflows/guest.yml
run local-caller 0 pass
sed 's|./.github/workflows/guest.yml|other/repo/.github/workflows/guest.yml@v1|' "$release" > "$w/remote"
cp "$w/remote" "$release"
run remote-caller 1 fail
printf 'PASS: policy-target-gap\n'
