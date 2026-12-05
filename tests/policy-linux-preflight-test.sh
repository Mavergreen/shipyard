#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/version-linux-gate.md -- execute the exact reusable workflow preflight command on an authored product.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-linux-preflight.XXXXXX")
trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
ln -s "$here" "$r/.shipyard"
cat > "$w/release" <<'YAML'
on:
  push:
    branches: [main]
jobs:
  version-check:
    runs-on: ubuntu-latest
    outputs:
      tag: ${{ steps.ver.outputs.tag }}
      publishing: ${{ steps.ver.outputs.publishing }}
    steps:
      - uses: actions/checkout@v7
        with: {fetch-depth: 0, persist-credentials: false}
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - id: ver
        run: |
          set -eu
          mode="$(sh "$SHIPYARD_SCRIPTS/release-mode.sh")"
          t="$(sh "$SHIPYARD_SCRIPTS/release-version.sh" --product widget --mode "$mode")"
          p="$(sh "$SHIPYARD_SCRIPTS/check-release-version.sh" --shipping --product widget --sha "$GITHUB_SHA")"
          sh "$SHIPYARD_SCRIPTS/check-release-version.sh" --product widget --mode "$mode" --version "$t" --sha "$GITHUB_SHA" --publishing "$p"
          echo "tag=$t" >> "$GITHUB_OUTPUT"
          echo "publishing=$p" >> "$GITHUB_OUTPUT"
  early:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with: {fetch-depth: 0, persist-credentials: false}
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - id: ver
        run: |
          set -eu
          tag="$(sh "$SHIPYARD_SCRIPTS/release-version.sh" --product widget)"
          echo "tag=$tag" >> "$GITHUB_OUTPUT"
      - env:
          TAG: ${{ steps.ver.outputs.tag }}
        run: sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "$TAG" --version "$TAG" --out "$RUNNER_TEMP/RELEASE_NOTES.md"
      - run: sh "$SHIPYARD_SCRIPTS/check-ingredient-pins.sh" .github/workflows/pin-updates.yml
      - uses: actions/upload-artifact@v7
        with: {name: widget-dist, path: dist}
      - run: sh "$SHIPYARD_SCRIPTS/fetch_clang22.sh" components/clang22
      - uses: Mavergreen/mavericks-vm@v1
        with:
          run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" --required-guest tests/probe.sh
  worker:
    needs: [version-check, early]
    runs-on: macos-latest
    steps: [{run: build}]
  publish:
    needs: [version-check, worker]
    if: needs.version-check.outputs.publishing == 'yes'
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      version: ${{ needs.version-check.outputs.tag }}
      artifact: widget-dist
YAML
release=$r/.github/workflows/release.yml
cp "$w/release" "$release"
cat > "$r/.github/workflows/pin-updates.yml" <<'YAML'
on:
  push:
    branches: [main]
    paths: [components/widget/version]
jobs:
  dispatch:
    permissions: {actions: write, contents: read}
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
YAML
git -C "$r" add .github
mkdir -p "$r/components/clang22"
printf '22.1.0-mavericks.1\n' > "$r/components/clang22/version"
cat > "$r/.github/renovate.json" <<'JSON'
{"customManagers":[{"customType":"regex","managerFilePatterns":["/^components/clang22/version$/"],"matchStrings":["^(?<currentValue>\\S+)\\s*$"],"depNameTemplate":"Mavergreen/clang-22","datasourceTemplate":"github-releases"}]}
JSON
git -C "$r" add .github/renovate.json components/clang22/version
mkdir -p "$r/tests"
printf '#!/bin/sh\n# platform: macOS-only -- guest fixture\nexit 0\n' > "$r/tests/probe.sh"
git -C "$r" add tests/probe.sh
sh "$here/scripts/policy/workflow/model.sh" read "$here/.github/workflows/family-conventions.yml" --out "$w/model"
awk -F '\t' '
 $2=="$/on/workflow_call/inputs/linux-preflight/type" && $4=="boolean" {type=1}
 $2=="$/on/workflow_call/inputs/linux-preflight/default" && $3=="boolean" && $4=="false" {opt_in=1}
 $2~/^[$]\/jobs\/conventions\/steps\/[0-9]+\/run$/ && $4=="sh .shipyard/scripts/check-linux-preflight.sh" {
   path=$2;sub(/\/run$/,"",path);entry=$4
 }
 $2~/^[$]\/jobs\/conventions\/steps\/[0-9]+\/if$/ && $4=="inputs.linux-preflight" {
   conditional=$2;sub(/\/if$/,"",conditional)
 }
 $2~/^[$]\/jobs\/conventions\/steps\/[0-9]+\/run$/ &&
   $4=="sh .shipyard/scripts/check-family-conventions.sh" {ordinary=1}
 END{if(!type || !opt_in || !ordinary || !entry || path!=conditional)exit 1;print entry}
' "$w/model" > "$w/ci-entry"
run() {
 name=$1;expected=$2;entry=$3;rc=0
 (cd "$r" && sh "$entry") > "$w/$name" 2>&1 || rc=$?
 [ "$rc" = "$expected" ] || { cat "$w/$name"; echo "FAIL: $name returned $rc, expected $expected"; exit 1; }
}
run local 0 "$here/scripts/check-linux-preflight.sh"
run ci 0 "$w/ci-entry"
cmp "$w/local" "$w/ci"
grep -F 'notes-early: pass' "$w/ci"
grep -F 'pins-early: pass' "$w/ci"
grep -F 'version-linux-gate: pass (.github/workflows/release.yml:worker)' "$w/ci"
grep -F 'version-linux-gate: pass (.github/workflows/release.yml:publish)' "$w/ci"
grep -F 'release-model-declared: pass (.github/workflows/release.yml) auto-cut on main' "$w/ci"
grep -F 'linux-build: pass (.github/workflows/release.yml:early)' "$w/ci"
grep -F 'toolchain-pinned: pass (.github/workflows/release.yml:early/' "$w/ci"
grep -F 'darwin-guest: pass (.github/workflows/release.yml:early/' "$w/ci"
awk '/uses: Mavergreen\/mavericks-vm@v1/ {skip_with=1;next} skip_with && /with:/ {next} skip_with {sub(/^          run:/,"      - run:");skip_with=0} {print}' "$w/release" > "$release"
run host-guest-suite 1 "$w/ci-entry"
grep -F 'darwin-guest: fail' "$w/host-guest-suite"
sed 's|fetch_clang22.sh" components/clang22|fetch_clang22.sh" components/other|' "$w/release" > "$release"
run unrelated-toolchain-directory 1 "$w/ci-entry"
grep -F 'toolchain-pinned: fail' "$w/unrelated-toolchain-directory"
sed 's/branches: \[main\]/branches: [main, feature]/' "$w/release" > "$release"
run unguarded-shipping 1 "$w/ci-entry"
grep -F 'release-model-declared: fail' "$w/unguarded-shipping"
sed 's/--version "$t"/--version v1.0.0/' "$w/release" > "$release"
run stale-tag 2 "$w/ci-entry"
grep -F 'version-linux-gate: blocked (.github/workflows/release.yml:version-check)' "$w/stale-tag"
sed 's/--version "$t"/--version "$t" || true/' "$w/release" > "$release"
run ignored-check 2 "$w/ci-entry"
sed 's/--mode "$mode" --version/--mode auto --version/' "$w/release" > "$release"
run diverging-mode 2 "$w/ci-entry"
sed 's/needs: \[version-check, early\]/needs: early/' "$w/release" > "$release"
run ungated-mac 1 "$w/ci-entry"
sed 's/version: ${{ needs.version-check.outputs.tag }}/version: v1.0.0/' "$w/release" > "$release"
run stale-publisher 1 "$w/ci-entry"
sed 's/needs: \[version-check, worker\]/needs: worker/' "$w/release" > "$release"
run transitive-publisher-output 1 "$w/ci-entry"
sed 's/--version "$TAG"/--version v1.0.0/' "$w/release" > "$release"
run stale-notes 1 "$w/ci-entry"
grep -F 'notes-early: fail' "$w/stale-notes"
sed 's/check-ingredient-pins.sh" .github\/workflows\/pin-updates.yml/check-ingredient-pins.sh" .github\/workflows\/absent.yml/' "$w/release" > "$release"
run wrong-pin-caller 1 "$w/ci-entry"
grep -F 'pins-early: fail' "$w/wrong-pin-caller"
# spec: scripts/policy/explain/publish-predicted.md -- the frozen direct port caller exposes the exact unminted upstream decision.
real="$here/tests/fixtures/policy/workflows/1password--release.workflow"
cp "$real" "$release"
sh "$here/scripts/policy/workflow/linux-gates.sh" --contract version-linux-gate --root "$r" --out "$w/port-auto-cut" ||
 { echo 'FAIL: the frozen 1Password release route could not be verified';cat "$w/port-auto-cut";exit 1; }
awk -F '\t' '
 $1=="identity" && $2=="version-publish-policy" && $3=="untagged-port" {policy++}
 $1=="identity" && $2=="version-publish-product" && $3=="1password" {product++}
 $1=="result" && $2=="version-linux-gate" && $3=="pass" && $4==".github/workflows/release.yml:publish" {publisher++}
 END{exit !(policy==1 && product==1 && publisher==1)}
' "$w/port-auto-cut"
sed 's/needs.version-check.outputs.publish ==/needs.version-check.outputs.publishing ==/' "$real" > "$release"
rc=0
sh "$here/scripts/policy/workflow/linux-gates.sh" --contract version-linux-gate --root "$r" --out "$w/port-stale-publish-key" || rc=$?
[ "$rc" = 1 ] && grep -q 'the publisher is not bound' "$w/port-stale-publish-key" ||
 { echo 'FAIL: the exact port decision output could be substituted';cat "$w/port-stale-publish-key";exit 1; }
sed 's/release-mode: .*/release-mode: auto/' "$real" > "$release"
rc=0
sh "$here/scripts/policy/workflow/linux-gates.sh" --contract version-linux-gate --root "$r" --out "$w/port-stale-mode" || rc=$?
[ "$rc" = 1 ] && grep -q 'the publisher is not bound' "$w/port-stale-mode" ||
 { echo 'FAIL: the exact port mode could be substituted';cat "$w/port-stale-mode";exit 1; }
awk '{print} /LOCAL_RELEASE: \$/ {print "          GITHUB_REF_NAME: main"}' "$real" > "$release"
rc=0
sh "$here/scripts/policy/workflow/linux-gates.sh" --contract version-linux-gate --root "$r" --out "$w/port-shadowed-ref" || rc=$?
[ "$rc" = 2 ] && grep -q 'required Ubuntu version derivation' "$w/port-shadowed-ref" ||
 { echo 'FAIL: the port recipe trusted a shadowed main ref';cat "$w/port-shadowed-ref";exit 1; }
printf 'PASS: policy-linux-preflight\n'
