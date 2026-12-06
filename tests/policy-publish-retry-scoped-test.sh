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
# spec: .github/workflows/retry-release.yml -- preserve the existing dispatch arguments when replay is disabled.
sh "$here/scripts/policy/workflow/model.sh" read "$original" --out "$w/dispatch-model"
awk -F '\t' '$2=="$/jobs/retry/steps/2/run"{print $4}' "$w/dispatch-model" > "$w/dispatch.encoded"
sh "$here/scripts/policy/format.sh" decode < "$w/dispatch.encoded" > "$w/dispatch.sh"
mkdir "$w/recording-bin"
cat > "$w/recording-bin/gh" <<'GH'
#!/bin/sh
set -eu
printf '%s\n' "$@" > "$RECORD"
exit "$RECORDER_STATUS"
GH
chmod 755 "$w/recording-bin/gh"
printf '%s\n' workflow run release.yml --repo Mavergreen/widget --ref main -f reconcile=true > "$w/ordinary-argv"
cp "$w/ordinary-argv" "$w/selected-argv"
printf '%s\n' -f final_byte_replay=true >> "$w/selected-argv"
dispatch() {
 status=0
 PATH="$w/recording-bin:$PATH" FINAL_BYTE_REPLAY="$1" RECORD="$w/$1.argv" RECORDER_STATUS="$2" \
 GITHUB_REPOSITORY=Mavergreen/widget RELEASE_WORKFLOW=release.yml VERSION=v1.2.3 \
 sh "$w/dispatch.sh" > "$w/$1.log" 2>&1 || status=$?
 [ "$status" = "$3" ] || { cat "$w/$1.log"; echo "FAIL: $1 dispatch returned $status, expected $3"; exit 1; }
}
dispatch false 0 0
cmp "$w/ordinary-argv" "$w/false.argv"
dispatch true 0 0
cmp "$w/selected-argv" "$w/true.argv"
dispatch invalid 0 2
[ ! -e "$w/invalid.argv" ]
dispatch true 37 37
# spec: scripts/policy/workflow/retry-release.awk -- caller and reusable bind the same optional replay.
awk '
 /^      reconcile:$/ {
  print "      final_byte_replay:"
  print "        type: boolean"
  print "        default: false"
 }
 /^  ship:$/ {shipping=1}
 /^  reconcile:$/ {shipping=0}
 {print}
 /^      version:/ && shipping {
  printf "      final-byte-replay-artifact: ${{ inputs.final_byte_replay && %cproved-bytes%c || %c%c }}\n",39,39,39,39
 }
 ' "$w/caller.yml" > "$w/replay-dropped.yml"
awk '
 /^  reconcile:$/ {retry=1}
 {print}
 /^      version:/ && retry {print "      final-byte-replay: ${{ inputs.final_byte_replay == true }}"}
 ' "$w/replay-dropped.yml" > "$w/replay.yml"
run 0 "$w/replay.yml" "$original" replay-route
run 1 "$w/replay-dropped.yml" "$original" drops-opt-in
sed 's/inputs.final_byte_replay == true/true/' "$w/replay.yml" > "$w/replay-promoted.yml"
run 1 "$w/replay-promoted.yml" "$original" broadens-opt-in
sed 's/final_byte_replay=true/other_feature=true/' "$original" > "$w/replay-wrong-arg.yml"
run 1 "$w/replay.yml" "$w/replay-wrong-arg.yml" wrong-replay-argument
git init -q "$w/remote"
git -C "$w/remote" -c user.name=fixture -c user.email=fixture@example.invalid commit --allow-empty -qm fixture
[ "$(sh "$here/scripts/retry-decision.sh" v1.2.3 "$w/remote" refs/heads/main false)" = SKIP=tag-free ]
git -C "$w/remote" -c user.name=fixture -c user.email=fixture@example.invalid tag -am fixture v1.2.3
[ "$(sh "$here/scripts/retry-decision.sh" v1.2.3 "$w/remote" refs/heads/main false)" = RETRY ]
printf 'PASS: policy-publish-retry-scoped\n'
