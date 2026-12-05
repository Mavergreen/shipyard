#!/bin/sh
# platform: host-agnostic
# spec: CMakeLists.txt policy install component and scripts/shipyard-check-launcher.sh -- installed policy is self-contained.
set -eu
root="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$root/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-installed.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { printf 'FAIL: policy-installed: %s\n' "$*" >&2; exit 1; }
ln -s "$root" "$w/source"
cmake -S "$w/source" -B "$w/build" -DSHIPYARD_FULL_VERSION=1.2.3 > "$w/configure.log" 2>&1 || { cat "$w/configure.log"; fail configure; }
prefix="$w/custom prefix"
cmake --install "$w/build" --prefix "$prefix" --component policy > "$w/install.log" 2>&1 || { cat "$w/install.log"; fail install; }
rm "$w/source"
[ -x "$prefix/bin/shipyard-check" ] || fail 'the command must actually be installed'
# spec: tests/policy-installed-test.sh -- data installs first; the following assertions require PROGRAMS executable modes.
mode() { ls -ld "$1" | cut -c1-10; }
for path in policy-check.sh repo-topics.sh required-checks.sh required-gate.sh source-provenance.sh deviations.sh lib/vendored.sh;do
 [ "$(mode "$prefix/share/cmake/MavericksShipyard/scripts/$path")" = -rwxr-xr-x ] || fail "overlapping PROGRAMS install lost 0755: $path"
done
for path in product-name.sh lib/product-registry.awk policy/registry-observation.awk policy/rules/product-registry.sh shipyard-scaffold.sh policy/scaffold-facts.awk policy/rules/layout.sh check-readme-reviewed.sh policy/lifecycle-plan.sh lifecycle-preflight.sh policy/lifecycle-frame.awk policy/committed-source.sh policy/committed-source.awk policy/structured/bind-source.sh release-plan.sh release-version.sh lib/vercmp.sh lib/tree-entries.sh lib/pkg-volume.sh lib/pkg-volume-members.awk lib/pkg-volume-namespace.awk pkg_read.sh lib/compatibility-batch.sh lib/compatibility-measurement.awk lib/compatibility-inputs.awk lib/compatibility-ambient.sh assert_binary_compatible.sh build-equivalence.sh check-standalone-archive.sh policy/release-plan-format.sh policy/version-git.sh policy/release-inventory.sh policy/release-phase-inventory.sh policy/release-phase-inventory.awk policy/release-phase-read.awk policy/artifact-inventory.sh policy/equivalence-result.sh policy/compatibility-result.sh policy/compatibility-observation.sh policy/compatibility-members.sh policy/regular-output-tree.sh;do
 [ "$(mode "$prefix/share/cmake/MavericksShipyard/scripts/$path")" = "$(mode "$root/scripts/$path")" ] || fail "script data permissions changed: $path"
done
# spec: tests/packaged-release-preflight-test.sh -- the real packaged helper runs with its installed decision dependencies.
installed_scripts=$prefix/share/cmake/MavericksShipyard/scripts
[ "$(mode "$installed_scripts/packaged-release-preflight.sh")" = -rwxr-xr-x ] || fail 'packaged release preflight executable mode'
cmp -s "$root/scripts/packaged-release-preflight.sh" "$installed_scripts/packaged-release-preflight.sh" ||
 fail 'packaged release preflight installed bytes'
SHIPYARD_TEST_SCRIPTS="$installed_scripts" sh "$root/tests/packaged-release-preflight-test.sh" > "$w/packaged-preflight.log" 2>&1 ||
 { cat "$w/packaged-preflight.log";fail 'packaged release decision install closure'; }
# spec: scripts/policy/workflow/linux-gates.sh -- the installed checker reaches typed runner and matrix readers without source helpers.
policy_fixture "$w/runner-closure"
mkdir -p "$w/runner-closure/.github/workflows"
cat > "$w/runner-closure/.github/workflows/ci.yml" <<'YAML'
on: pull_request
jobs:
  preflight:
    strategy:
      matrix:
        os: [ubuntu-latest, ubuntu-24.04-arm]
    runs-on: ${{ matrix.os }}
    steps: [{run: true}]
  mac:
    needs: preflight
    runs-on: macos-latest
    steps: [{run: true}]
YAML
git -C "$w/runner-closure" add .github
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/workflow/linux-gates.sh" --root "$w/runner-closure" --out "$w/runner-report" || fail 'installed Linux gate dependency closure'
awk -F '\t' '$1=="result" && $2=="linux-gate-first" && $3=="pass" && $4==".github/workflows/ci.yml:mac" {n++} END{exit n!=1}' "$w/runner-report" || fail 'installed Linux gate verdict'
# spec: scripts/product-name.sh -- installed observations use the one row validator and completed-frame consumer, without requiring product code.
printf 'installed dev.mavergreen.installed installed\n' > "$w/registry-names"
printf '# none\n' > "$w/registry-retiring"
MAVERGREEN_PRODUCT_NAMES="$w/registry-names" MAVERGREEN_RETIRING_CROSS_NAMES="$w/registry-retiring" sh "$prefix/share/cmake/MavericksShipyard/scripts/product-name.sh" observe > "$w/registry-observations" 2> "$w/registry-error" || { cat "$w/registry-error";fail 'installed registry observer dependency closure'; }
awk -F '\t' -v producer_status=0 -v selected=registry-name-safe -f "$prefix/share/cmake/MavericksShipyard/scripts/policy/registry-observation.awk" "$w/registry-observations" > "$w/registry-verdict" || fail 'installed registry frame consumer'
[ "$(cat "$w/registry-verdict")" = pass ] || fail 'installed registry observation verdict'
mv "$prefix/share/cmake/MavericksShipyard/scripts/lib/product-registry.awk" "$w/registry-validator"
rc=0
MAVERGREEN_PRODUCT_NAMES="$w/registry-names" MAVERGREEN_RETIRING_CROSS_NAMES="$w/registry-retiring" sh "$prefix/share/cmake/MavericksShipyard/scripts/product-name.sh" observe > "$w/registry-missing" 2> "$w/registry-error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/registry-missing" ] || fail 'missing installed registry validator supplied observations'
mv "$w/registry-validator" "$prefix/share/cmake/MavericksShipyard/scripts/lib/product-registry.awk"
# spec: scripts/policy/rules/product-registry.sh -- installed checkout enforcement reaches the real shared registry validator and completed-frame adapter.
policy_fixture "$w/registry-product"
mkdir "$w/registry-product/scripts"
printf 'widget dev.mavergreen.widget widget\nwidget dev.mavergreen.other widget\n' > "$w/registry-product/scripts/product-names"
git -C "$w/registry-product" add scripts/product-names
rc=0
"$prefix/bin/shipyard-check" --root "$w/registry-product" --format records > "$w/registry-checkout" 2> "$w/registry-error" || rc=$?
[ "$rc" = 1 ] || { cat "$w/registry-error";fail 'installed source registry validation'; }
awk -F '\t' '$1=="result" && $2=="registry-unique" && $3=="fail" {n++} END{exit n!=1}' "$w/registry-checkout" || fail 'installed registry duplicate was not measured'
[ "$(mode "$prefix/share/cmake/MavericksShipyard/components/drydock/version")" = -rw-r--r-- ] || fail 'installed analyzer pin data mode'
cmp -s "$root/components/drydock/version" "$prefix/share/cmake/MavericksShipyard/components/drydock/version" || fail 'installed analyzer pin bytes'
[ "$(mode "$prefix/share/cmake/MavericksShipyard/components/clang22/version")" = -rw-r--r-- ] || fail 'installed native reader pin data mode'
cmp -s "$root/components/clang22/version" "$prefix/share/cmake/MavericksShipyard/components/clang22/version" || fail 'installed native reader pin bytes'
for template in updatecheck.plist.in agent-load.in;do
 [ "$(mode "$prefix/share/cmake/MavericksShipyard/updater/$template")" = -rw-r--r-- ] || fail "installed updater template data mode: $template"
 cmp -s "$root/updater/$template" "$prefix/share/cmake/MavericksShipyard/updater/$template" || fail "installed updater template bytes: $template"
done
# spec: tests/policy-fleet-bridge-test.sh tests/policy-fleet-boundary-test.sh tests/policy-git-repository-test.sh -- installed remote audit uses this selected installation and its full native data/runtime closure.
for suite in policy-fleet-bridge policy-fleet-boundary policy-git-repository policy-tier-composition policy-remote-app policy-remote-contract;do
 SHIPYARD_TEST_SCRIPTS="$prefix/share/cmake/MavericksShipyard/scripts" sh "$root/tests/$suite-test.sh" > "$w/installed-$suite-output" 2> "$w/installed-$suite-error" || { cat "$w/installed-$suite-error" "$w/installed-$suite-output";fail "installed remote dependency closure: $suite"; }
done
"$prefix/bin/shipyard-check" --list > "$w/list" || fail 'installed policy cannot list coverage without a source alias'
grep -q 'version-untracked.*implemented' "$w/list" || fail 'implemented rule not shipped'
policy_fixture "$w/product"
git -C "$w/product" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
installed_head=$(git -C "$w/product" rev-parse HEAD)
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/git-read.sh" "$w/product" ancestor "$installed_head" "$installed_head" > "$w/installed-ancestry" 2> "$w/installed-ancestry-error" || fail 'installed offline ancestry reader'
[ ! -s "$w/installed-ancestry" ] || fail 'installed ancestry reader changed stdout contract'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/snapshot.sh" --root "$w/product" --out "$w/lifecycle-source" || fail 'installed lifecycle snapshot reader'
shasum -a 256 < "$w/lifecycle-source" > "$w/lifecycle-hash";read -r lifecycle_sha rest < "$w/lifecycle-hash"
{
 printf 'schema\tshipyard-lifecycle-proposal/v1\nidentity\toperation\tpush\nidentity\trepository\tMavergreen/installed-fixture\nidentity\trepository-id\t1\nidentity\tref\trefs/heads/main\n'
 printf 'identity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tmutation-scope\tgit-push\nend\t8\n' "$installed_head" "$installed_head" "$lifecycle_sha"
} > "$w/lifecycle-proposal"
{
 printf 'schema\tshipyard-lifecycle-observation/v1\nidentity\trepository\tMavergreen/installed-fixture\nidentity\trepository-id\t1\nidentity\tref\trefs/heads/main\nidentity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$installed_head" "$(date +%s)"
 printf 'coverage\tpulls\tcomplete\ncoverage\tissues\tcomplete\ncoverage\truns\tcomplete\nend\t8\n'
} > "$w/lifecycle-observed"
sh "$prefix/share/cmake/MavericksShipyard/scripts/lifecycle-preflight.sh" --operation push --root "$w/product" --proposal "$w/lifecycle-proposal" --observed "$w/lifecycle-observed" --out "$w/lifecycle-report" > "$w/lifecycle-out" 2> "$w/lifecycle-error" || { cat "$w/lifecycle-error";fail 'installed lifecycle dependency closure'; }
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/format.sh" validate "$w/lifecycle-report" || fail 'installed lifecycle report completion'
awk -F '\t' '$1=="identity" && $2=="execution-authority" && $3=="none" {n++} END{exit n!=1}' "$w/lifecycle-report" || fail 'installed lifecycle planner claimed authority'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/remote.sh" lifecycle-plan --root "$w/product" --operation push --repo Mavergreen/installed-fixture --repository-id 1 --ref refs/heads/main < "$w/lifecycle-observed" > "$w/installed-lifecycle-plan" || fail 'installed remote lifecycle bridge closure'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/format.sh" validate "$w/installed-lifecycle-plan" || fail 'installed remote lifecycle completion'
# spec: scripts/check-readme-reviewed.sh -- an installed release preflight must actually run its shared first-README dependency.
policy_fixture "$w/first-release-product"
printf '# Widget\n\nReviewed fixture description.\n' > "$w/first-release-product/README.md"
git -C "$w/first-release-product" add README.md
git -C "$w/first-release-product" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
first_head=$(git -C "$w/first-release-product" rev-parse HEAD)
{
 printf 'schema\tshipyard-lifecycle-observation/v1\nidentity\trepository\tMavergreen/installed-fixture\nidentity\trepository-id\t1\nidentity\tref\trefs/heads/main\nidentity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$first_head" "$(date +%s)"
 printf 'coverage\tpulls\tcomplete\ncoverage\tissues\tcomplete\ncoverage\truns\tcomplete\ncoverage\treleases\tcomplete\nend\t9\n'
} > "$w/first-release-observed"
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/remote.sh" lifecycle-plan --root "$w/first-release-product" --operation release --repo Mavergreen/installed-fixture --repository-id 1 --ref refs/heads/main < "$w/first-release-observed" > "$w/first-release-report" || fail 'installed first-release README dependency closure'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/format.sh" validate "$w/first-release-report" || fail 'installed first-release completion'
grep -q 'result.*first-readme-reviewed.*pass' "$w/first-release-report" || fail 'installed first-release check was not invoked'
mv "$prefix/share/cmake/MavericksShipyard/scripts/check-readme-reviewed.sh" "$w/installed-readme-check"
rc=0;sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/remote.sh" lifecycle-plan --root "$w/first-release-product" --operation release --repo Mavergreen/installed-fixture --repository-id 1 --ref refs/heads/main < "$w/first-release-observed" > "$w/missing-readme-check" 2> "$w/missing-readme-error" || rc=$?
[ "$rc" = 2 ] && grep -q 'result.*first-readme-reviewed.*blocked' "$w/missing-readme-check" || fail 'missing installed README checker was accepted'
mv "$w/installed-readme-check" "$prefix/share/cmake/MavericksShipyard/scripts/check-readme-reviewed.sh"
mv "$prefix/share/cmake/MavericksShipyard/scripts/policy/lifecycle-frame.awk" "$w/installed-lifecycle-parser"
rc=0;sh "$prefix/share/cmake/MavericksShipyard/scripts/lifecycle-preflight.sh" --operation push --root "$w/product" --proposal "$w/lifecycle-proposal" --observed "$w/lifecycle-observed" --out "$w/missing-lifecycle-parser" > "$w/lifecycle-out" 2> "$w/lifecycle-error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/missing-lifecycle-parser" ] || fail 'missing lifecycle parser was accepted'
mv "$w/installed-lifecycle-parser" "$prefix/share/cmake/MavericksShipyard/scripts/policy/lifecycle-frame.awk"
printf '{}\n' > "$w/product/CMakePresets.json";git -C "$w/product" add CMakePresets.json
rc=0;"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-user-presets-fail" || rc=$?
[ "$rc" = 1 ] || fail 'installed checker accepted unprotected local presets'
printf '/CMakeUserPresets.json\n' >> "$w/product/.gitignore"
"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-user-presets" || fail 'installed local preset ignore evaluator'
awk -F '\t' '$1=="result" && $2=="user-presets-private" && $3=="pass" {n++} END{exit n!=1}' "$w/installed-user-presets" || fail 'installed local preset verdict'
git -C "$w/product" rm -q --cached CMakePresets.json;rm "$w/product/CMakePresets.json"
mkdir -p "$w/product/.github/workflows"
cat > "$w/product/.github/workflows/release.yml" <<'WORKFLOW'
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
cp "$w/product/.github/workflows/release.yml" "$w/good-release"
git -C "$w/product" add .github/workflows/release.yml
"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-concurrency" || fail 'installed queue-property dependency closure'
awk -F '\t' '$1=="result" && $2=="release-concurrency" {n++;if($3!="pass")bad=1} END{exit bad || n!=3}' "$w/installed-concurrency" || fail 'installed checker omitted queue cases'
sed 's/^  cancel-in-progress:.*/  cancel-in-progress: true/' "$w/product/.github/workflows/release.yml" > "$w/bad-release"
cp "$w/bad-release" "$w/product/.github/workflows/release.yml"
rc=0;"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-concurrency-fail" || rc=$?
[ "$rc" = 1 ] || fail 'installed checker accepted cancellable publication'
cp "$w/good-release" "$w/product/.github/workflows/release.yml"
printf 'on: {push: {tags: [v*]}}\njobs: {}\n' > "$w/product/.github/workflows/tag-test.yaml"
rc=0;"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-tag-fail" || rc=$?
[ "$rc" = 1 ] || fail 'installed checker accepted candidate tag trigger'
awk -F '\t' '$1=="result" && $2=="no-tag-trigger" && $3=="fail" {n++} END{exit n!=1}' "$w/installed-tag-fail" || fail 'installed tag predicate dependency closure'
rm "$w/product/.github/workflows/tag-test.yaml"
git -C "$w/product" rm -q --cached .github/workflows/release.yml;rm "$w/product/.github/workflows/release.yml"
printf '{}\n' > "$w/product/renovate.json";git -C "$w/product" add renovate.json
rc=0;"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-renovate-path" || rc=$?
[ "$rc" = 1 ] || fail 'installed checker accepted a misplaced Renovate config'
awk -F '\t' '$1=="result" && $2=="renovate-path" && $3=="fail" && $4=="renovate.json" {n++} END{exit n!=1}' "$w/installed-renovate-path" || fail 'installed config-location runner missing'
git -C "$w/product" rm -q --cached renovate.json;rm "$w/product/renovate.json"
mkdir -p "$w/product/.github"
preset_config='{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}'
printf '%s\n' "$preset_config" > "$w/product/.github/renovate.json";git -C "$w/product" add .github/renovate.json
"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-preset" || fail 'installed native preset-reader closure'
awk -F '\t' '$1=="result" && $2=="renovate-shared-preset" && $3=="pass" {n++} END{exit n!=1}' "$w/installed-preset" || fail 'installed checker did not inspect preset metadata'
printf '{}\n' > "$w/product/.github/renovate.json"
rc=0;"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-preset-drift" || rc=$?
[ "$rc" = 1 ] || fail 'installed checker accepted missing preset metadata'
printf '%s\n' "$preset_config" > "$w/product/.github/renovate.json"
cp "$root/scripts/templates/msc.sh" "$w/product/msc.sh"
git -C "$w/product" add msc.sh
"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-template" || fail 'installed canonical discovery template closure'
awk -F '\t' '$1=="result" && $2=="msc-template" && $3=="pass" && $4=="msc.sh" {n++} END{exit n!=1}' "$w/installed-template" || fail 'installed checker did not compare the discovery copy'
printf '\n' >> "$w/product/msc.sh"
rc=0;"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed-template-drift" || rc=$?
[ "$rc" = 1 ] || fail 'installed checker accepted discovery drift'
awk -F '\t' '$1=="result" && $2=="msc-template" && $3=="fail" && $4=="msc.sh" {n++} END{exit n!=1}' "$w/installed-template-drift" || fail 'installed checker lost its template failure'
cp "$root/scripts/templates/msc.sh" "$w/product/msc.sh"
"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed" || fail 'installed entry point failed'
sh "$root/scripts/policy-check.sh" --root "$w/product" --format records > "$w/source-report" || fail 'source entry point failed'
for mode in installed source-report; do
 awk -F '\t' '$1=="result" {print $2 "\t" $3 "\t" $4} $1=="summary" {for(i=3;i<=NF;i++)printf "%s%s",$i,(i==NF?"\n":"\t")}' "$w/$mode" > "$w/$mode.semantic"
done
cmp -s "$w/installed.semantic" "$w/source-report.semantic" || fail 'installed and source rules disagree'
mkdir "$w/farm"; ln -s "$prefix/bin/shipyard-check" "$w/farm/shipyard-check"
"$w/farm/shipyard-check" --root "$w/product" > /dev/null || fail 'link-farm invocation failed'
. "$root/tests/lib/source_fixture.sh"
source_fixture "$w/source-case"
sh "$root/scripts/prepare-product-sources.sh" --root "$w/source-case/repo" --inputs inputs.tsv --out "$w/prepared" --manifest "$w/manifest" > "$w/preparation.log" 2>&1 || fail 'source fixture preparation'
"$prefix/bin/shipyard-check" --root "$w/source-case/repo" --sources "$w/prepared" --format records > "$w/installed-sources" || fail 'installed source-operation dependency closure'
awk -F '\t' '
  $1=="result" {if($3!="pass" || seen[$2]++)bad=1}
  END {exit (bad || !seen["source-inputs-verified"] || !seen["source-provenance-complete"] || !seen["patches-applied-once"])}
' "$w/installed-sources" || { cat "$w/installed-sources";fail 'installed source operation omitted a required proof'; }
git -C "$w/product" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm fixture
revision=$(git -C "$w/product" rev-parse HEAD)
remote=$prefix/share/cmake/MavericksShipyard/scripts/policy/remote.sh
sh "$remote" export --root "$w/product" --repo Mavergreen/demo --revision "$revision" > "$w/remote-desired" || fail 'installed remote export closure'
printf 'on: push\njobs: {}\n' | sh "$remote" workflow-applicable --event push --ref refs/heads/main --default-ref refs/heads/main > "$w/remote-applies" || fail 'installed workflow reader closure'
awk -F '\t' '$1=="applicable" && $2=="yes" {ok=1} END{exit !ok}' "$w/remote-applies" || fail 'installed applicability omitted decision'
printf '# Ingredients\n\n## Versioning\n\n- port\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n' > "$w/product/INGREDIENTS.md"
printf '1.2\n' > "$w/product/UPSTREAM_VERSION"
cat > "$w/release-context" <<'CONTEXT'
schema	shipyard-release-context/v1
identity	product	widget
identity	repository	Mavergreen/demo
identity	model	deliberate
identity	event	pull_request
identity	ref	refs/pull/1/merge
identity	local-release	false
identity	reconcile	false
identity	package	false
identity	modern-smoke	true
identity	releases-complete	false
end	10
CONTEXT
sh "$remote" release-plan --root "$w/product" < "$w/release-context" > "$w/release-plan" || fail 'installed release planner dependency closure'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/release-plan-format.sh" "$w/release-plan" || fail 'installed release plan validator'
awk -F '\t' '$1=="identity" {v[$2]=$3} END{exit !(v["publish"]=="no" && v["version"]=="1.2-mavericks.1" && v["execution-authority"]=="none")}' "$w/release-plan" || fail 'installed release planner changed source semantics'
# spec: scripts/release-plan.sh -- planning adapters execute from the installed helper tree.
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$w/product/release-artifacts.tsv"
git -C "$w/product" add release-artifacts.tsv
sh "$remote" release-plan --root "$w/product" < "$w/release-context" > "$w/inventory-release-plan" || fail 'installed inventory release planner'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/release-inventory.sh" --root "$w/product" --plan "$w/inventory-release-plan" --out "$w/expected-inventory" || fail 'installed expected inventory dependency closure'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/release-phase-inventory.sh" --root "$w/product" --plan "$w/inventory-release-plan" --phase before-sign --out "$w/installed-release-phase" || fail 'installed release phase dependency closure'
awk -F '\t' 'NR==1 && $2=="shipyard-release-phase/v1" {schema=1} $1=="identity" && $2=="execution-authority" && $3=="none" {authority=1} $1=="subject" && $6=="selected" {n++} END{exit !(schema && authority && n==1)}' "$w/installed-release-phase" || fail 'installed release phase lost source identity'
mv "$prefix/share/cmake/MavericksShipyard/scripts/policy/release-phase-inventory.awk" "$w/phase-parser"
rc=0;sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/release-phase-inventory.sh" --root "$w/product" --plan "$w/inventory-release-plan" --phase final --out "$w/phase-without-parser" > "$w/phase-output" 2> "$w/phase-error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/phase-without-parser" ] && [ ! -s "$w/phase-output" ] || fail 'installed phase planner bypassed missing native frame reader'
mv "$w/phase-parser" "$prefix/share/cmake/MavericksShipyard/scripts/policy/release-phase-inventory.awk"
mkdir "$w/distribution"
printf 'fixture distribution bytes\n' > "$w/distribution/widget-1.2-mavericks.1"
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/artifact-inventory.sh" --root "$w/product" --plan "$w/inventory-release-plan" --dist "$w/distribution" --out "$w/measured-inventory" || fail 'installed artifact inventory dependency closure'
awk -F '\t' '$1=="artifact" {n++;if($2!="program" || $4!="widget-1.2-mavericks.1" || length($7)!=64)bad=1} END{exit bad || n!=1}' "$w/measured-inventory" || fail 'installed artifact inventory omitted the source-planned subject'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/artifact-inventory.sh" --root "$w/product" --plan "$w/inventory-release-plan" --dist "$w/distribution" --phase before-sign --out "$w/measured-unsigned-inventory" || fail 'installed unsigned inventory dependency closure'
awk -F '\t' 'NR==1 && $2=="shipyard-artifact-inventory-before-sign/v1" {schema=1} $1=="identity" && $2=="phase" && $3=="before-sign" {phase=1} $1=="artifact" {n++} END{exit !(schema && phase && n==1)}' "$w/measured-unsigned-inventory" || fail 'installed unsigned inventory lost phase distinction'
rc=0;sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/artifact-inventory.sh" --root "$w/product" --plan "$w/inventory-release-plan" --dist "$w/distribution" --expected "$w/measured-unsigned-inventory" --out "$w/unsigned-as-final" > "$w/unsigned-output" 2> "$w/unsigned-error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/unsigned-as-final" ] && [ ! -s "$w/unsigned-output" ] || fail 'installed partial scope substituted for complete inventory even with identical physical subjects'
# spec: tests/policy-conformance-before-sign-test.sh -- installed native agreement consumes both source phase intent and selected byte observations, with its actual shared reader dependency.
SHIPYARD_TEST_SCRIPTS="$prefix/share/cmake/MavericksShipyard/scripts" sh "$root/tests/policy-conformance-before-sign-test.sh" > "$w/installed-before-sign-output" 2> "$w/installed-before-sign-error" || { cat "$w/installed-before-sign-output" "$w/installed-before-sign-error";fail 'installed before-sign native agreement dependency closure'; }
# spec: tests/policy-artifact-before-sign-test.sh -- real package/native-reader/late-feed and forgery replay roundtrips use installed helpers, not source fallback.
SHIPYARD_TEST_FINALIZATION=true SHIPYARD_TEST_SCRIPTS="$prefix/share/cmake/MavericksShipyard/scripts" sh "$root/tests/policy-artifact-before-sign-test.sh" > "$w/installed-before-sign-producer-output" 2> "$w/installed-before-sign-producer-error" || { cat "$w/installed-before-sign-producer-output" "$w/installed-before-sign-producer-error";fail 'installed real unsigned conformance producer closure'; }
NEEDS_JSON='{"build":{"result":"success"}}' sh "$prefix/share/cmake/MavericksShipyard/scripts/required-gate.sh" > "$w/gate.log" 2>&1 || fail 'installed native runtime gate dependency closure'
policy_fixture "$w/native-gate-source"
for path in .github/actions/required-gate/action.yml scripts/required-gate.sh scripts/policy/required-gate-library.awk scripts/policy/required-gate-runtime.awk scripts/policy/structured/read.sh scripts/policy/structured/json-library.awk scripts/policy/structured/json.awk scripts/policy/structured/validate.awk scripts/policy/format.sh;do
 mkdir -p "$w/native-gate-source/$(dirname "$path")"
 cp "$root/$path" "$w/native-gate-source/$path"
done
git -C "$w/native-gate-source" add .
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/snapshot.sh" --root "$w/native-gate-source" --out "$w/native-gate.snapshot" || fail 'installed native producer snapshot'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/workflow/model.sh" producer --root "$w/native-gate-source" --snapshot "$w/native-gate.snapshot" --contract required-gate/v1 --out "$w/native-gate.producer" || fail 'installed trusted producer dependency closure'
mkdir "$w/equiv-a" "$w/equiv-b" "$w/equiv-source"
printf 'installed comparison bytes\n' > "$w/equiv-a/value"
cp "$w/equiv-a/value" "$w/equiv-b/value"
sh "$prefix/share/cmake/MavericksShipyard/scripts/build-equivalence.sh" --repo "$w/equiv-source" "$w/equiv-a" "$w/equiv-b" > "$w/equivalence" 2> "$w/equivalence-error" || fail 'installed equivalence runtime dependency closure'
[ ! -s "$w/equivalence" ] || fail 'installed equivalent trees differ'
printf 'schema\tshipyard-equivalence-inputs/v1\npair\tinstalled\t%s\t%s\nend\t1\n' "$w/equiv-a" "$w/equiv-b" > "$w/equivalence-pairs"
sh "$prefix/share/cmake/MavericksShipyard/scripts/build-equivalence.sh" --repo "$w/equiv-source" --pairs "$w/equivalence-pairs" --observations "$w/equivalence-observations" > "$w/equivalence" 2> "$w/equivalence-error" || fail 'installed batch measurement'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/equivalence-result.sh" "$w/equivalence-pairs" "$w/equivalence-observations" 0 || fail 'installed equivalence consumer dependency closure'
mkdir "$w/compat-input"
printf 'not a Mach-O fixture\n' > "$w/compat-input/program"
printf 'schema\tshipyard-compatibility-inputs/v1\nartifact\tinstalled\t%s\tx86_64\t%s\nend\t1\n' "$w/compat-input/program" "$w/compat-input" > "$w/compat-frame"
rc=0
MAVERICKS_DEVIATIONS_ROOT="$w/equiv-source" sh "$prefix/share/cmake/MavericksShipyard/scripts/assert_binary_compatible.sh" --subjects "$w/compat-frame" --observations "$w/compat-observations" > "$w/compat-out" 2> "$w/compat-error" || rc=$?
[ "$rc" = 1 ] && [ -f "$w/compat-observations" ] || { cat "$w/compat-error";fail "installed native batch dependency closure ($rc)"; }
awk -F '\t' '$1=="observation" && $2=="installed" && $3=="fail" {measured=1} END{exit !measured}' "$w/compat-observations" || fail 'installed native guard did not complete its actual invalid-artifact check'
: > "$w/compat-facts"
rc=0
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/compatibility-result.sh" "$w/compat-frame" "$w/compat-facts" "$w/compat-observations" 1 || rc=$?
[ "$rc" = 1 ] || fail 'installed strict batch result consumer dependency closure'
# spec: scripts/policy/compatibility-members.sh -- installed complete discovery uses the installed slice reader and codec on an actual linked image.
cl=$(sh "$root/scripts/fetch_clang22.sh" "$root/components/clang22")
printf 'int main(void){return 99;}\n' > "$w/installed-member.c"
"$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-e,_main -Wl,-platform_version,macos,10.9,10.9 "$w/installed-member.c" -o "$w/compat-input/program"
LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;export LIPO OTOOL
sh "$prefix/share/cmake/MavericksShipyard/scripts/macho-slices.sh" --require-readable "$w/compat-input/program" > "$w/installed-member.slices" || fail 'installed complete slice reader'
shasum -a 256 < "$w/compat-input/program" > "$w/member-hash";read -r member_sha rest < "$w/member-hash"
printf 'artifact\tinstalled\tprogram\tprogram\tx86_64\n' > "$w/member-inventory"
while read -r member_arch member_type member_min member_sdk;do
 printf 'macho program program %s %s %s %s %s\n' "$member_arch" "$member_type" "$member_min" "$member_sdk" "$member_sha"
done < "$w/installed-member.slices" > "$w/member-facts"
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/compatibility-members.sh" "$w/member-inventory" "$w/member-facts" "$w/compat-input" "$w/equiv-source" "$w/installed-members" > "$w/member-out" 2> "$w/member-error" || { cat "$w/member-error";fail 'installed member discovery dependency closure'; }
awk -F '\t' 'NF==8 && $1=="installed" && $5=="program" {n++} END{exit n!=1}' "$w/installed-members/programs.tsv" || fail 'installed member discovery did not measure the program'
mkdir "$w/volume-source"
chmod 755 "$w/volume-source"
printf 'installed volume\n' > "$w/volume-source/data"
chmod 444 "$w/volume-source/data"
SOURCE_DATE_EPOCH=1700000000 sh "$prefix/share/cmake/MavericksShipyard/scripts/build_component_pkg.sh" --root "$w/volume-source" --identifier dev.mavergreen.installed-fixture --version 1.0 --install-location /opt/installed-fixture --out "$w/installed-reader.pkg" > "$w/volume-build.log" 2>&1 || fail 'installed package writer fixture'
sh "$prefix/share/cmake/MavericksShipyard/scripts/pkg_read.sh" volume "$w/installed-reader.pkg" "$w/installed-volume" > "$w/volume-out" 2> "$w/volume-error" || { cat "$w/volume-error";fail 'installed volume reader dependency closure'; }
cmp -s "$w/volume-source/data" "$w/installed-volume/opt/installed-fixture/data" && [ "$(mode "$w/installed-volume/opt/installed-fixture/data")" = -r--r--r-- ] || fail 'installed volume bytes or mode'
rm "$prefix/share/cmake/MavericksShipyard/scripts/lib/pkg-volume-namespace.awk"
rc=0
sh "$prefix/share/cmake/MavericksShipyard/scripts/pkg_read.sh" volume "$w/installed-reader.pkg" "$w/missing-volume-reader" > "$w/volume-out" 2> "$w/volume-error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/missing-volume-reader" ] || fail "missing installed volume reader returned $rc expected 2"
rm "$prefix/share/cmake/MavericksShipyard/components/drydock/version"
rc=0
MAVERICKS_DEVIATIONS_ROOT="$w/equiv-source" sh "$prefix/share/cmake/MavericksShipyard/scripts/assert_binary_compatible.sh" --subjects "$w/compat-frame" --observations "$w/missing-compat-pin" > "$w/compat-out" 2> "$w/compat-error" || rc=$?
[ "$rc" = 4 ] && [ ! -e "$w/missing-compat-pin" ] || fail 'installed analyzer pin was not a runtime dependency'
# spec: scripts/shipyard-scaffold.sh -- generation and owned checks retain their installed canonical template and facts reader.
printf 'schema\tshipyard-scaffold-facts/v1\nidentity\tproduct\tInstalled Widget\nidentity\tversioning\tport\nidentity\tupstream-version\t1.2\nidentity\trelease-model\tauto-cut\nend\t4\n' > "$w/scaffold-facts"
sh "$prefix/share/cmake/MavericksShipyard/scripts/shipyard-scaffold.sh" no-pkg widget --out "$w/scaffold-product" --facts "$w/scaffold-facts" > "$w/scaffold-result" || fail 'installed scaffold generation closure'
sh "$prefix/share/cmake/MavericksShipyard/scripts/shipyard-scaffold.sh" --check "$w/scaffold-product" > "$w/scaffold-check" || fail 'installed scaffold owned check'
cmp -s "$prefix/share/cmake/MavericksShipyard/scripts/templates/msc.sh" "$w/scaffold-product/build/msc.sh" || fail 'installed scaffold canonical discovery bytes'
git -C "$w/scaffold-product" init -q
git -C "$w/scaffold-product" add .
git -C "$w/scaffold-product" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
printf 'schema\tshipyard-release-context/v1\nidentity\tproduct\twidget\nidentity\trepository\tMavergreen/widget\nidentity\tmodel\tauto-cut\nidentity\tevent\tpull_request\nidentity\tref\trefs/pull/1/merge\nidentity\tlocal-release\tfalse\nidentity\treconcile\tfalse\nidentity\tpackage\tfalse\nidentity\tmodern-smoke\ttrue\nidentity\treleases-complete\tfalse\nend\t10\n' > "$w/scaffold-context"
SHIPYARD_SCRIPTS="$prefix/share/cmake/MavericksShipyard/scripts" sh "$w/scaffold-product/build/release-plan.sh" --context "$w/scaffold-context" --out "$w/scaffold-plan" > "$w/scaffold-planner-output" 2> "$w/scaffold-planner-error" || fail 'installed generated planner caller dependency closure'
sh "$prefix/share/cmake/MavericksShipyard/scripts/policy/release-plan-format.sh" "$w/scaffold-plan" || fail 'installed generated planner completion'
mv "$prefix/share/cmake/MavericksShipyard/scripts/policy/scaffold-facts.awk" "$w/scaffold-parser"
rc=0;SHIPYARD_SCRIPTS="$prefix/share/cmake/MavericksShipyard/scripts" sh "$w/scaffold-product/build/release-plan.sh" --context "$w/scaffold-context" --out "$w/scaffold-plan-without-parser" > "$w/scaffold-missing-plan-output" 2> "$w/scaffold-missing-plan-error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/scaffold-plan-without-parser" ] && [ ! -s "$w/scaffold-missing-plan-output" ] || fail 'installed scaffold planner bypassed its missing facts parser'
rc=0;sh "$prefix/share/cmake/MavericksShipyard/scripts/shipyard-scaffold.sh" no-pkg widget --out "$w/scaffold-without-reader" --facts "$w/scaffold-facts" > "$w/scaffold-missing-output" 2> "$w/scaffold-missing-error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/scaffold-without-reader" ] && [ ! -s "$w/scaffold-missing-output" ] || fail 'missing installed scaffold parser was accepted'
mv "$w/scaffold-parser" "$prefix/share/cmake/MavericksShipyard/scripts/policy/scaffold-facts.awk"
# spec: scripts/shipyard-scaffold.sh -- installed generation cannot bypass the shared registry validator when a runtime dependency is absent.
mv "$prefix/share/cmake/MavericksShipyard/scripts/lib/product-registry.awk" "$w/scaffold-registry-validator"
rc=0;sh "$prefix/share/cmake/MavericksShipyard/scripts/shipyard-scaffold.sh" no-pkg widget --out "$w/scaffold-without-registry" --facts "$w/scaffold-facts" > "$w/scaffold-no-registry-output" 2> "$w/scaffold-no-registry-error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/scaffold-without-registry" ] && [ ! -s "$w/scaffold-no-registry-output" ] || fail 'missing installed registry validator was bypassed by scaffolding'
mv "$w/scaffold-registry-validator" "$prefix/share/cmake/MavericksShipyard/scripts/lib/product-registry.awk"

# spec: scripts/policy/explain/retired-lines-dir.md -- installed checkout uses the same registered layout rule and cannot drop its runtime module.
policy_fixture "$w/layout-product"
mkdir "$w/layout-product/lines"
rc=0;"$prefix/bin/shipyard-check" --root "$w/layout-product" --format records > "$w/installed-layout" 2> "$w/installed-layout-error" || rc=$?
[ "$rc" = 1 ] || fail "installed retired layout returned $rc"
awk -F '\t' '$1=="result" && $2=="retired-lines-dir" && $3=="fail" {n++} END{exit n!=1}' "$w/installed-layout" || fail 'installed layout rule did not run'
mv "$prefix/share/cmake/MavericksShipyard/scripts/policy/rules/layout.sh" "$w/installed-layout-module"
rc=0;"$prefix/bin/shipyard-check" --root "$w/layout-product" --format records > "$w/installed-layout-missing" 2> "$w/installed-layout-error" || rc=$?
[ "$rc" = 2 ] || fail 'missing installed layout module was accepted'
mv "$w/installed-layout-module" "$prefix/share/cmake/MavericksShipyard/scripts/policy/rules/layout.sh"
rm "$prefix/share/cmake/MavericksShipyard/scripts/policy/registry.tsv"
rc=0; "$prefix/bin/shipyard-check" --list > /dev/null 2> "$w/error" || rc=$?
[ "$rc" = 2 ] || fail 'missing installed data must block, not fall back to source'
printf 'PASS: policy-installed\n'
