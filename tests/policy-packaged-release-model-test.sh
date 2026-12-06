#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/version-linux-steps.awk -- bind one closed packaged version operation and its publishing outputs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-packaged-release-model.XXXXXX")
trap 'rm -rf "$w"' EXIT
r=$w/source
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
release=$r/.github/workflows/release.yml
cat > "$w/canonical" <<'YAML'
name: Release
on:
  push:
    branches-ignore: ['renovate/**']
  pull_request:
    branches: [main]
  workflow_dispatch:
    inputs:
      local_release:
        type: boolean
        default: false
jobs:
  version-check:
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.ver.outputs.version }}
      publish: ${{ steps.ver.outputs.publish }}
      mode: ${{ steps.ver.outputs.mode }}
    steps:
      - uses: actions/checkout@v7
        with: {fetch-depth: 0, persist-credentials: false}
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - id: ver
        env:
          LOCAL_RELEASE: ${{ inputs.local_release && 'true' || 'false' }}
        run: |
          sh "$SHIPYARD_SCRIPTS/packaged-release-preflight.sh" --root . --product widget \
            --event "$GITHUB_EVENT_NAME" --ref "$GITHUB_REF" --sha "$GITHUB_SHA" \
            --local-release "$LOCAL_RELEASE" --reconcile false >> "$GITHUB_OUTPUT"
  build:
    needs: version-check
    runs-on: ubuntu-latest
    steps:
      - uses: actions/upload-artifact@v7
        with: {name: widget, path: dist}
  publish:
    needs: [version-check, build]
    if: needs.version-check.outputs.publish == 'yes'
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      version: ${{ needs.version-check.outputs.version }}
      release-mode: ${{ needs.version-check.outputs.mode }}
      product: widget
      artifact: widget
YAML
cp "$w/canonical" "$release"
git -C "$r" add "$release"
run() {
 name=$1;expected=$2;contract=$3;pattern=$4
 rc=0
 if [ "$contract" = release-model ];then
  sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
  sh "$here/scripts/policy/workflow/release-model.sh" --root "$r" --snapshot "$w/$name.snapshot" --out "$w/$name" || rc=$?
 else
  sh "$here/scripts/policy/workflow/linux-gates.sh" --root "$r" --contract version-linux-gate --out "$w/$name" || rc=$?
 fi
 [ "$rc" = "$expected" ] && grep -F "$pattern" "$w/$name" >/dev/null || {
  printf 'FAIL: %s exit %s, want %s with %s\n' "$name" "$rc" "$expected" "$pattern"
  cat "$w/$name"
  exit 1
 }
}
mutate() { sed "$1" "$w/canonical" > "$release"; }
run version-source 0 gate 'the publisher requires the same validated tag and an affirmative publish decision'
run model-off-main-manual 0 release-model 'packaged shipping and explicit local dispatch including other branches'
(cd "$r" && sh "$here/scripts/check-linux-preflight.sh") > "$w/public" || { cat "$w/public";exit 1; }
grep -F 'version-linux-gate: pass (.github/workflows/release.yml:publish)' "$w/public" >/dev/null
grep -F 'release-model-declared: pass (.github/workflows/release.yml)' "$w/public" >/dev/null
mutate 's/--sha "$GITHUB_SHA"/--sha "$OTHER_SHA"/'
run overridden-sha-argument 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/--ref "$GITHUB_REF"/--ref refs\/heads\/main/'
run forced-main-ref 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/--reconcile false >>/--reconcile false # suppressed >>/'
run commented-output 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/--event "$GITHUB_EVENT_NAME"/--event workflow_dispatch/'
run forced-event 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate "s/inputs.local_release \&\& 'true' || 'false'/inputs.reconcile \&\& 'true' || 'false'/"
run input-rebound 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate "s/'true'/'tr ue'/"
run changed-input-literal 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/--reconcile false/--reconcile true --release-inventory inventory.tsv/'
run unmeasured-inventory 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/--reconcile false/--reconcile false --release-inventory inventory.tsv/'
run ignored-unmeasured-inventory 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/--reconcile false/--reconcile true/'
run unbound-reconcile 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/--local-release "\$LOCAL_RELEASE"/--local-release true/'
run local-override 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/>\{2\} "\$GITHUB_OUTPUT"/>> "\$OTHER_OUTPUT"/'
run unbound-output 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
awk '/^  build:$/ {print "      - run: echo version=1.2 >> \"$GITHUB_OUTPUT\""} {print}' "$w/canonical" > "$release"
run mixed-producer 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
awk '/^        run: \|$/ {print "          GITHUB_SHA: replacement"} {print}' "$w/canonical" > "$release"
run env-overridden-sha 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/^          sh /          echo sh /'
run opaque-prose 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/steps.ver.outputs.version/steps.other.outputs.version/'
run alternate-producer-output 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/--root \./--root alternate/'
run alternate-root 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/"\$SHIPYARD_SCRIPTS\/packaged-release-preflight.sh"/$SHIPYARD_SCRIPTS\/packaged-release-preflight.sh/'
run unquoted-installed-path 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/persist-credentials: false/persist-credentials: false, token: unrelated/'
run alternate-checkout-token 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/fetch-depth: 0/fetch-depth: 1/'
run shallow-history 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
mutate 's/product: widget/product: other/'
run wrong-publisher-product 1 gate 'the publisher is not bound to the required version and publish-decision outputs'
mutate 's/needs.version-check.outputs.mode/needs.version-check.outputs.version/'
run invalid-publisher-mode 1 gate 'the publisher is not bound to the required version and publish-decision outputs'
mutate 's/needs.version-check.outputs.version/needs.version-check.outputs.tag/'
run invalid-publisher-version 1 gate 'the publisher is not bound to the required version and publish-decision outputs'
mutate "s/'yes'/'y es'/"
run changed-publisher-literal 1 gate 'the publisher is not bound to the required version and publish-decision outputs'
mutate 's/type: boolean/type: string/'
run untyped-dispatch-input 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
awk '/^jobs:$/ {print "      reconcile:\n        type: boolean\n        default: false"} {print}' "$w/canonical" > "$release"
run declared-unmodeled-reconcile 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'

# spec: scripts/policy/workflow/version-linux-steps.awk -- binding the read-only workflow credential is separate from observing releases.
awk '
 /^jobs:$/ {print "      reconcile:\n        type: boolean\n        default: false"}
 /^          LOCAL_RELEASE:/ {
  quote=sprintf("%c",39)
  print "          GH_TOKEN: ${{ github.token }}"
  print "          RECONCILE: ${{ inputs.reconcile && " quote "true" quote " || " quote "false" quote " }}"
 }
 /--local-release/ {sub(/--reconcile false/,"--reconcile \"$RECONCILE\" --github-repository \"$GITHUB_REPOSITORY\"")}
 {print}
 /^  version-check:$/ {print "    permissions: {contents: read}"}
' "$w/canonical" > "$w/reconcile"
cp "$w/reconcile" "$release"
run provider-source 0 gate 'the publisher requires the same validated tag and an affirmative publish decision'
grep -Fx "$(printf 'identity\tversion-publish-policy\tpackaged-reconcile')" "$w/provider-source" >/dev/null
run provider-release-model 0 release-model 'packaged shipping and explicit local dispatch including other branches'
awk '/^jobs:$/ {print "permissions: {contents: read}"} /^    permissions:/ {next} {print}' "$w/reconcile" > "$w/root-permissions"
cp "$w/root-permissions" "$release"
run inherited-read-scope 0 gate 'the publisher requires the same validated tag and an affirmative publish decision'
awk '{print} /^  version-check:$/ {print "    permissions: {contents: write}"}' "$w/root-permissions" > "$release"
run job-overrides-root-read 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
reject_ingress() {
 sed "$2" "$w/reconcile" > "$release"
 run "$1" 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
}
reject_ingress write-permission 's/contents: read/contents: write/'
reject_ingress additional-permission 's/contents: read/contents: read, packages: read/'
reject_ingress missing-permission '/permissions: {contents: read}/d'
reject_ingress alternate-token 's/github.token/secrets.OTHER_TOKEN/'
reject_ingress rebound-reconcile 's/inputs.reconcile/inputs.local_release/'
reject_ingress repository-literal 's/"$GITHUB_REPOSITORY"/Mavergreen\/other/'
reject_ingress inventory-file 's/--github-repository "$GITHUB_REPOSITORY"/--release-inventory fixture.tsv/'
awk '/^          GH_TOKEN:/ {print "          GITHUB_REPOSITORY: Mavergreen/other"} {print}' "$w/reconcile" > "$release"
run overridden-repository 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
# spec: scripts/policy/workflow/version-linux-steps.awk -- independent replay opt-in has no ingress to the packaged decision.
awk '/^jobs:$/ {print "      final_byte_replay:\n        type: boolean\n        default: false"} {print}' "$w/reconcile" > "$w/replay"
cp "$w/replay" "$release"
run replay-input 0 gate 'the publisher requires the same validated tag and an affirmative publish decision'
run replay-release-model 0 release-model 'packaged shipping and explicit local dispatch including other branches'
sed '/^      final_byte_replay:$/,$s/default: false/default: true/' "$w/replay" > "$release"
run replay-default-on 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
sed '/^      final_byte_replay:$/,$s/default: false/default: "false"/' "$w/replay" > "$release"
run replay-string-default 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
sed '/^      final_byte_replay:$/,$s/type: boolean/type: string/' "$w/replay" > "$release"
run replay-string-input 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
sed 's/^      final_byte_replay:/      unrelated_input:/' "$w/replay" > "$release"
run unknown-dispatch-input 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
sed 's/inputs.local_release/inputs.final_byte_replay/' "$w/replay" > "$release"
run replay-local-flag-override 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
sed 's/inputs.reconcile/inputs.final_byte_replay/' "$w/replay" > "$release"
run replay-reconcile-flag-override 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
sed 's/--local-release "$LOCAL_RELEASE"/--local-release "$FINAL_BYTE_REPLAY"/' "$w/replay" > "$release"
run replay-argv-override 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
awk '/^          GH_TOKEN:/ {print "          FINAL_BYTE_REPLAY: ${{ inputs.final_byte_replay }}"} {print}' "$w/replay" > "$release"
run replay-environment-ingress 2 gate 'required Ubuntu version derivation and publishing validation cannot be verified'
printf 'PASS: policy-packaged-release-model\n'
