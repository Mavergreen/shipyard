#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/retry-release.sh -- only an exact failed publication can authorize the reusable main reconcile dispatch.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-publish-retry-scoped.XXXXXX");trap 'rm -rf "$w"' EXIT
original=$here/.github/workflows/retry-release.yml
cat > "$w/caller.yml" <<'YAML'
on:
  workflow_dispatch:
    inputs:
      reconcile:
        type: boolean
        default: false
jobs:
  validate:
    runs-on: ubuntu-latest
    outputs:
      tag: ${{ steps.version.outputs.tag }}
    steps:
      - id: version
        run: stage-version
  ship:
    needs: validate
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      version: ${{ needs.validate.outputs.tag }}
  reconcile:
    needs: [ship, validate]
    if: always() && needs.ship.result == 'failure'
    permissions: {contents: read, actions: write}
    uses: Mavergreen/shipyard/.github/workflows/retry-release.yml@v1
    with:
      version: ${{ needs.validate.outputs.tag }}
YAML
run() {
 want=$1;caller=$2;workflow=$3;name=$4;status=0
 sh "$here/scripts/policy/workflow/retry-release.sh" --caller "$caller" --workflow "$workflow" --out "$w/$name.report" || status=$?
 [ "$status" = "$want" ] || { [ ! -e "$w/$name.report" ] || cat "$w/$name.report";echo "FAIL: $name returned $status expected $want";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
run 0 "$w/caller.yml" "$original" actual-reusable
sed "s/needs.ship.result == 'failure'/needs.ship.result != 'success'/" "$w/caller.yml" > "$w/skip.yml"
run 1 "$w/skip.yml" "$original" skipped-publisher
sed "s/always() \&\& //" "$w/caller.yml" > "$w/implicit.yml"
run 1 "$w/implicit.yml" "$original" no-failure-override
sed '/^  reconcile:$/,$s/needs.validate.outputs.tag/needs.validate.outputs.other/' "$w/caller.yml" > "$w/wrong-version.yml"
run 1 "$w/wrong-version.yml" "$original" wrong-version
sed 's/--ref main/--ref branch/' "$original" > "$w/wrong-ref.yml"
run 1 "$w/caller.yml" "$w/wrong-ref.yml" wrong-ref
sed 's/-f reconcile=true/-f reconcile=false/' "$original" > "$w/loop.yml"
run 1 "$w/caller.yml" "$w/loop.yml" permits-loop
sed "s/ == 'RETRY'/ != 'SKIP=not-main'/" "$original" > "$w/overbroad.yml"
run 1 "$w/caller.yml" "$w/overbroad.yml" dispatches-on-skip
git init -q "$w/remote"
git -C "$w/remote" -c user.name=fixture -c user.email=fixture@example.invalid commit --allow-empty -qm fixture
[ "$(sh "$here/scripts/retry-decision.sh" v1.2.3 "$w/remote" refs/heads/main false)" = SKIP=tag-free ]
git -C "$w/remote" -c user.name=fixture -c user.email=fixture@example.invalid tag -am fixture v1.2.3
[ "$(sh "$here/scripts/retry-decision.sh" v1.2.3 "$w/remote" refs/heads/main false)" = RETRY ]
printf 'PASS: policy-publish-retry-scoped\n'
