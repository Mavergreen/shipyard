#!/bin/sh
# platform: host-agnostic
# spec: scripts/shipyard-scaffold.sh -- deterministic owned scaffolding preserves editable product seeds and never executes them.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/shipyard-scaffold-test.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: scripts/policy/registry.tsv -- publish the checked source-port version scope.
sh "$here/scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="version-derived" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: version-derived is absent from implemented policy coverage'
 exit 1
}
printf 'schema\tshipyard-scaffold-facts/v1\nidentity\tproduct\tWidget\nidentity\tversioning\tport\nidentity\tupstream-version\t1.2.3\nidentity\trelease-model\tauto-cut\nend\t4\n' > "$w/facts"
rc=0
sh "$here/scripts/shipyard-scaffold.sh" outside-upstream widget --out "$w/widget" --facts "$w/facts" > "$w/report" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: scaffold creation returned $rc";cat "$w/error";exit 1; }
[ -f "$w/widget/README.md" ] && [ -f "$w/widget/INGREDIENTS.md" ] && [ -f "$w/widget/build/msc.sh" ] || { echo 'FAIL: missing scaffold files';exit 1; }
cmp -s "$here/scripts/templates/msc.sh" "$w/widget/build/msc.sh" || { echo 'FAIL: scaffold discovery drift';exit 1; }
sh "$here/scripts/shipyard-scaffold.sh" --check "$w/widget" > "$w/check" 2> "$w/error"
# spec: scripts/shipyard-scaffold.sh -- new repositories discover the canonical marketplace without copying a skill or editing user configuration.
sh "$here/scripts/policy/structured/read.sh" read-json "$w/widget/.claude/settings.json" --out "$w/discovery-model"
awk -F '\t' '
 $1=="scalar" && $2=="$/extraKnownMarketplaces/mavergreen/source/source" && $3=="string" && $4=="github" {type=1}
 $1=="scalar" && $2=="$/extraKnownMarketplaces/mavergreen/source/repo" && $3=="string" && $4=="Mavergreen/shipyard" {repo=1}
 $1=="scalar" && $2=="$/enabledPlugins/mavergreen@mavergreen" && $3=="boolean" && $4=="true" {plugin=1}
 END{exit !(type && repo && plugin)}' "$w/discovery-model" || { echo 'FAIL: scaffold did not declare the family marketplace';exit 1; }
[ ! -e "$w/widget/.claude/skills" ] || { echo 'FAIL: scaffold copied local skill code';exit 1; }
cp -pR "$w/widget" "$w/old-scaffold"
rm "$w/old-scaffold/.claude/settings.json"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="skill-discovery" {next} $1=="end" {$2--} {print}' \
  "$w/widget/.shipyard-scaffold.tsv" > "$w/old-scaffold/.shipyard-scaffold.tsv"
sh "$here/scripts/shipyard-scaffold.sh" --check "$w/old-scaffold" > "$w/old-check"
cp "$w/widget/.claude/settings.json" "$w/settings"
printf '{}\n' > "$w/widget/.claude/settings.json"
rc=0;sh "$here/scripts/shipyard-scaffold.sh" --check "$w/widget" > "$w/discovery-drift" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && grep -qF 'owned file drift: .claude/settings.json' "$w/error" || { echo 'FAIL: scaffold accepted different marketplace settings';exit 1; }
cp "$w/settings" "$w/widget/.claude/settings.json"
# spec: scripts/product-name.sh -- new scaffolds must reject reserved names and new cross products through the shared registry authority.
for short in base mavergreen widget-cross;do
 rc=0;sh "$here/scripts/shipyard-scaffold.sh" outside-upstream "$short" --out "$w/forbidden-$short" --facts "$w/facts" > "$w/forbidden-output" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/forbidden-$short" ] && [ ! -s "$w/forbidden-output" ] || { echo "FAIL: scaffold accepted forbidden short $short (exit $rc)";exit 1; }
done
for kind in outside-upstream own-upstream no-pkg;do
 sh "$here/scripts/shipyard-scaffold.sh" "$kind" widget --out "$w/$kind" --facts "$w/facts" > "$w/generated"
 sh "$here/scripts/shipyard-scaffold.sh" --check "$w/$kind" > "$w/checked"
 grep -q 'identity.*execution-authority.*none' "$w/generated" || exit 1
 grep -q 'identity.*adoption-readiness.*incomplete' "$w/generated" || exit 1
 cmp -s "$w/widget/.github/renovate.json" "$w/$kind/.github/renovate.json" || exit 1
 sh "$here/scripts/check-readme-reviewed.sh" "$w/$kind/README.md" > "$w/readme-out" 2> "$w/readme-error" && { echo 'FAIL: generated README hid first-review marker';exit 1; }
 printf 'editable README\n' > "$w/$kind/README.md"
 printf '#!/bin/sh\ntouch "%s"\nexit 99\n' "$w/executed" > "$w/$kind/build/build.sh"
 printf 'editable ingredients\n' > "$w/$kind/INGREDIENTS.md"
 sh "$here/scripts/shipyard-scaffold.sh" --check "$w/$kind" > "$w/checked"
 [ ! -e "$w/executed" ] || { echo 'FAIL: scaffold check executed product code';exit 1; }
 [ "$(cat "$w/$kind/README.md")" = 'editable README' ] || exit 1
 rc=0;sh "$here/scripts/shipyard-scaffold.sh" "$kind" widget --out "$w/$kind" --facts "$w/facts" > "$w/duplicate" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -s "$w/duplicate" ] && [ "$(cat "$w/$kind/README.md")" = 'editable README' ] || { echo 'FAIL: second creation overwrote product';exit 1; }
done
cp "$w/widget/.gitignore" "$w/ignore"
printf 'drift\n' >> "$w/widget/.gitignore"
rc=0;sh "$here/scripts/shipyard-scaffold.sh" --check "$w/widget" > "$w/drift" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -s "$w/drift" ] || { echo 'FAIL: owned drift passed';exit 1; }
cp "$w/ignore" "$w/widget/.gitignore"
chmod 600 "$w/widget/comment-reasons"
rc=0;sh "$here/scripts/shipyard-scaffold.sh" --check "$w/widget" > "$w/mode" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] || { echo 'FAIL: owned mode drift passed';exit 1; }
chmod 644 "$w/widget/comment-reasons"
for scenario in unknown duplicate truncated unsupported kind;do
 cp "$w/facts" "$w/bad"
 case "$scenario" in
  unknown)awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="product" {$2="unknown"} {print}' "$w/facts" > "$w/bad";;
  duplicate)awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="release-model" {$2="versioning";$3="port"} {print}' "$w/facts" > "$w/bad";;
  truncated)sed '$d' "$w/facts" > "$w/bad";;
  unsupported)sed 's/auto-cut/unsupported/' "$w/facts" > "$w/bad";;
 esac
 kind=outside-upstream;[ "$scenario" != kind ] || kind=unknown
 rc=0;sh "$here/scripts/shipyard-scaffold.sh" "$kind" widget --out "$w/bad-$scenario" --facts "$w/bad" > "$w/bad-output" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/bad-$scenario" ] && [ ! -s "$w/bad-output" ] || { echo "FAIL: invalid $scenario published scaffold";exit 1; }
done
printf 'schema\tshipyard-scaffold-facts/v1\nidentity\tproduct\tOther Widget\nidentity\tversioning\tcounter\nidentity\tupstream-version\t2.7\nidentity\trelease-model\tdeliberate\nend\t4\n' > "$w/other"
sh "$here/scripts/shipyard-scaffold.sh" no-pkg other-widget --out "$w/other-widget" --facts "$w/other" > "$w/other-result"
sh "$here/scripts/shipyard-scaffold.sh" --check "$w/other-widget" > "$w/other-check"
grep -qx -- '- counter' "$w/other-widget/INGREDIENTS.md" || exit 1
[ -f "$w/other-widget/build/build.sh" ] && [ -f "$w/other-widget/comment-reasons" ] || { echo 'FAIL: no-pkg bypassed source/build setup';exit 1; }
mv "$w/widget/build" "$w/outside-build";ln -s "$w/outside-build" "$w/widget/build"
rc=0;sh "$here/scripts/shipyard-scaffold.sh" --check "$w/widget" > "$w/linked" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] || { echo 'FAIL: owned directory symlink was followed';exit 1; }
[ -f "$w/no-pkg/build/release-plan.sh" ] || { echo 'FAIL: missing shared release planner caller';exit 1; }
sh "$here/scripts/shipyard-scaffold.sh" outside-upstream widget --out "$w/planner-product" --facts "$w/facts" > "$w/planner-scaffold"
git -C "$w/planner-product" init -q
git -C "$w/planner-product" add .
git -C "$w/planner-product" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
printf 'schema\tshipyard-release-context/v1\nidentity\tproduct\twidget\nidentity\trepository\tMavergreen/widget\nidentity\tmodel\tauto-cut\nidentity\tevent\tpull_request\nidentity\tref\trefs/pull/1/merge\nidentity\tlocal-release\tfalse\nidentity\treconcile\tfalse\nidentity\tpackage\tfalse\nidentity\tmodern-smoke\ttrue\nidentity\treleases-complete\tfalse\nend\t10\n' > "$w/context"
SHIPYARD_SCRIPTS="$here/scripts" sh "$w/planner-product/build/release-plan.sh" --context "$w/context" --out "$w/plan" > "$w/planner-out" 2> "$w/planner-error"
sh "$here/scripts/policy/release-plan-format.sh" "$w/plan"
awk -F '\t' '$1=="identity" && $2=="publish" && $3=="no" {publish=1} $1=="identity" && $2=="execution-authority" && $3=="none" {authority=1} END{exit !(publish && authority)}' "$w/plan" || { echo 'FAIL: generated caller did not preserve pure native plan';exit 1; }
[ ! -e "$w/executed" ] || exit 1
# spec: scripts/shipyard-scaffold.sh -- one root upstream version derives the repo line, shared stage group, and next Renovate cap.
cat > "$w/line-facts" <<'TSV'
schema	shipyard-scaffold-facts/v1
identity	product	Go
identity	versioning	port
identity	upstream-version	1.26.10
identity	release-model	auto-cut
identity	repository	Mavergreen/golang-126
identity	line-basis	minor
identity	group	go
identity	renovate-package	go
identity	renovate-datasource	golang-version
end	9
TSV
sh "$here/scripts/shipyard-scaffold.sh" outside-upstream go126 --out "$w/golang-126" --facts "$w/line-facts" > "$w/line-result"
sh "$here/scripts/shipyard-scaffold.sh" --check "$w/golang-126" > "$w/line-check"
printf 'go126\tgo\t126\tMavergreen/golang-126\t<1.27\n' > "$w/expected-line"
sh "$here/scripts/shipyard-scaffold.sh" --line-bindings "$w/golang-126" > "$w/line"
cmp -s "$w/expected-line" "$w/line" || { echo 'FAIL: generated group and line identity drifted'; exit 1; }
grep -qF '"matchDepNames":["go-126"],"allowedVersions":"<1.27"' "$w/golang-126/.github/renovate.json"
grep -qF '"depNameTemplate":"go-126"' "$w/golang-126/.github/renovate.json"
git -C "$w/golang-126" init -q
git -C "$w/golang-126" remote add origin https://github.com/Mavergreen/golang-126.git
git -C "$w/golang-126" add .
git -C "$w/golang-126" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
sed 's/Mavergreen\/widget/Mavergreen\/golang-126/;s/product	widget/product	go126/' "$w/context" > "$w/line-context"
SHIPYARD_SCRIPTS="$here/scripts" sh "$w/golang-126/build/release-plan.sh" --context "$w/line-context" --out "$w/line-plan"
grep -q 'identity.*version.*1.26.10-mavericks.1' "$w/line-plan"
sh "$here/scripts/policy/snapshot.sh" --root "$w/golang-126" --out "$w/line-snapshot"
sh "$here/scripts/shipyard-scaffold.sh" --check "$w/golang-126" --snapshot "$w/line-snapshot" > "$w/line-snapshot-check"
git -C "$w/golang-126" remote set-url origin https://github.com/Mavergreen/golang-127.git
rc=0;sh "$here/scripts/shipyard-scaffold.sh" --check "$w/golang-126" > "$w/wrong-origin" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && grep -qF 'origin does not match line repo' "$w/error" || { echo 'FAIL: the named line disagreed with origin';cat "$w/error";exit 1; }
git -C "$w/golang-126" remote set-url origin https://github.com/Mavergreen/golang-126.git
mkdir -p "$w/stage/usr/local/mavergreen/go126/bin"
printf 'fixture payload\n' > "$w/stage/usr/local/mavergreen/go126/bin/go"
active_stevedore=$(sh "$here/scripts/fetch_stevedore.sh")
STEVEDORE="$active_stevedore" SHIPYARD_SCRIPTS="$here/scripts" sh "$w/golang-126/build/stage-product.sh" \
  --stage "$w/stage" --scripts-out "$w/line-install" --name Go --version 1.26.10-mavericks.1
manifest=$w/stage/usr/local/mavergreen/go126/mavergreen.plist
[ "$("$active_stevedore" plist get "$manifest" group)" = go ] &&
[ "$("$active_stevedore" plist get "$manifest" line)" = 126 ] &&
[ "$("$active_stevedore" plist get "$manifest" identifier)" = dev.mavergreen.golang.go126 ] ||
  { echo 'FAIL: generated caller did not stage the derived product identity';exit 1; }
rc=0;SHIPYARD_SCRIPTS="$here/scripts" sh "$w/golang-126/build/stage-product.sh" --line 127 > "$w/stage-output" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && grep -qF 'scaffold owns' "$w/error" || { echo 'FAIL: generated stage caller accepted an override';exit 1; }
printf '1.26.11\n' > "$w/golang-126/UPSTREAM_VERSION"
sh "$here/scripts/shipyard-scaffold.sh" --check "$w/golang-126" > "$w/line-patch"
printf '1.27.0\n' > "$w/golang-126/UPSTREAM_VERSION"
rc=0;sh "$here/scripts/shipyard-scaffold.sh" --check "$w/golang-126" > "$w/line-minor" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -s "$w/line-minor" ] && grep -qF 'upstream line has changed' "$w/error" || { echo 'FAIL: a new minor silently reused the old repo';cat "$w/error";exit 1; }
sed 's/golang-126/golang-127/' "$w/line-facts" > "$w/wrong-repo"
rc=0;sh "$here/scripts/shipyard-scaffold.sh" outside-upstream go126 --out "$w/wrong-line" --facts "$w/wrong-repo" > "$w/wrong-line-result" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/wrong-line" ] && [ ! -s "$w/wrong-line-result" ] || { echo 'FAIL: repo suffix disagreed with the derived line';exit 1; }
sed -e 's/Go$/Clang/' -e 's/1\.26\.10/22.1.8/' -e 's/golang-126/clang-22/' -e 's/minor$/major/' \
  -e 's/group	go/group	clang/' -e 's/renovate-package	go/renovate-package	llvm\/llvm-project/' \
  -e 's/golang-version/github-tags/' -e '$d' "$w/line-facts" > "$w/clang-facts"
printf 'identity\trenovate-dependency\tllvm\nidentity\trenovate-tag-prefix\tllvmorg-\nend\t11\n' >> "$w/clang-facts"
sh "$here/scripts/shipyard-scaffold.sh" outside-upstream clang22 --out "$w/clang-22" --facts "$w/clang-facts" > "$w/clang-result"
sh "$here/scripts/shipyard-scaffold.sh" --line-bindings "$w/clang-22" > "$w/clang-line"
printf 'clang22\tclang\t22\tMavergreen/clang-22\t<23\n' > "$w/clang-expected"
cmp -s "$w/clang-expected" "$w/clang-line" || exit 1
grep -qF '"matchDepNames":["llvm-22"],"allowedVersions":"<23"' "$w/clang-22/.github/renovate.json"
grep -qF '"extractVersionTemplate":"^llvmorg-(?<version>.+)$"' "$w/clang-22/.github/renovate.json"
# spec: scripts/shipyard-scaffold.sh -- product target initialization chooses a declared modern CI host while retaining the Mavericks deployment floor.
for host in linux modern-macos;do
 sed '$d' "$w/facts" > "$w/target-facts"
 printf 'identity\tbuild-host\t%s\nend\t5\n' "$host" >> "$w/target-facts"
 sh "$here/scripts/shipyard-scaffold.sh" outside-upstream widget --out "$w/target-$host" --facts "$w/target-facts" > "$w/target-result"
 sh "$here/scripts/shipyard-scaffold.sh" --check "$w/target-$host" > "$w/target-check"
 sh "$here/scripts/policy/workflow/model.sh" read "$w/target-$host/.github/workflows/ci.yml" --out "$w/target-$host.model"
 case "$host" in linux) runner=ubuntu-latest;;modern-macos) runner=macos-latest;;esac
 awk -F '\t' -v runner="$runner" '
  $1=="scalar" && $2=="$/jobs/build/runs-on" && $3=="string" && $4==runner {host=1}
  $1=="scalar" && $2=="$/jobs/build/steps/1/env/MACOSX_DEPLOYMENT_TARGET" && $3=="string" && $4=="10.9" {floor=1}
  END {exit !(host && floor)}' "$w/target-$host.model" || { echo "FAIL: $host scaffold moved its deployment floor or used the wrong runner";exit 1; }
done
sed '$d' "$w/facts" > "$w/unsupported-host"
printf 'identity\tbuild-host\tmavericks\nend\t5\n' >> "$w/unsupported-host"
rc=0;sh "$here/scripts/shipyard-scaffold.sh" outside-upstream widget --out "$w/native-build" --facts "$w/unsupported-host" > "$w/native-build-report" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/native-build" ] && [ ! -s "$w/native-build-report" ] || { echo 'FAIL: scaffold accepted a Mavericks CI runner';exit 1; }
# spec: scripts/shipyard-scaffold.sh -- a shared port is source-only, publishes a checksummed archive and carries tracked rationale.
cat > "$w/port-facts" <<'TSV'
schema	shipyard-scaffold-facts/v1
identity	product	Shared Go Port
identity	versioning	semver
identity	upstream-version	0.1.0
identity	release-model	deliberate
end	4
TSV
port=$w/golang-port
sh "$here/scripts/shipyard-scaffold.sh" shared-port golang-port --out "$port" --facts "$w/port-facts" > "$w/port-scaffold"
sh "$here/scripts/shipyard-scaffold.sh" --check "$port" > "$w/port-check"
[ -f "$port/PORT.md" ] && [ ! -e "$port/build/stage-product.sh" ] || { echo 'FAIL: source port emitted the wrong product shape';exit 1; }
sh "$here/scripts/policy/workflow/model.sh" read "$port/.github/workflows/release.yml" --out "$w/port-workflow"
awk -F '\t' '
 $1=="scalar" && $2=="$/jobs/publish/uses" && $4=="Mavergreen/shipyard/.github/workflows/publish-release.yml@v1" {publisher=1}
 $1=="scalar" && $2=="$/jobs/publish/with/checksums" && $3=="boolean" && $4=="true" {hash=1}
 $1=="scalar" && $2=="$/jobs/publish/with/artifact" && $4=="golang-port-source" {source=1}
 END{exit !(publisher && hash && source)}' "$w/port-workflow" || { echo 'FAIL: port workflow does not check and publish the source artifact';exit 1; }
git -C "$port" init -q
git -C "$port" remote add origin https://github.com/Mavergreen/golang-port.git
git -C "$port" add .
git -C "$port" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm scaffold
# spec: scripts/policy/explain/version-derived.md -- one generated and preflight-validated tag routes through the archive, release notes and publisher.
sh "$here/scripts/policy/workflow/linux-gates.sh" --contract version-linux-gate --root "$port" --out "$w/port-version-gate" ||
 { echo 'FAIL: generated port version route does not pass the native Linux gate';cat "$w/port-version-gate";exit 1; }
awk -F '\t' '
 $1=="result" && $2=="version-linux-gate" && $3=="pass" && $4~/release.yml:version-check$/ {producer++}
 $1=="result" && $2=="version-linux-gate" && $3=="pass" && $4~/release.yml:publish$/ {publisher++}
 END{exit !(producer==1 && publisher==1)}' "$w/port-version-gate"
awk -F '\t' '
 $1=="scalar" && $2~/^[$]\/jobs\/build\/steps\/[0-9]+\/env\/VERSION$/ {
  if($4!="${{ needs.version-check.outputs.tag }}")bad=1
  routes++
 }
 $1=="scalar" && $2=="$/jobs/publish/with/release-mode" && $4=="${{ needs.version-check.outputs.mode }}" {mode++}
 END{exit bad || routes!=2 || mode!=1}' "$w/port-workflow"
awk -F '\t' '$1=="scalar" && $2=="$/jobs/version-check/steps/2/run" {print $4}' "$w/port-workflow" > "$w/port-version-encoded"
sh "$here/scripts/policy/format.sh" decode < "$w/port-version-encoded" > "$w/port-version-step"
# spec: scripts/policy/explain/publish-predicted.md -- the plan agrees with the generated release workflow.
port_plan() {
 plan_event=$1;plan_ref=$2
 printf 'schema\tshipyard-release-context/v1\nidentity\tproduct\tgolang-port\nidentity\trepository\tMavergreen/golang-port\nidentity\tmodel\tdeliberate\nidentity\tevent\t%s\nidentity\tref\t%s\nidentity\tlocal-release\tfalse\nidentity\treconcile\tfalse\nidentity\tpackage\tfalse\nidentity\tmodern-smoke\tfalse\nidentity\treleases-complete\ttrue\nend\t10\n' \
  "$plan_event" "$plan_ref" > "$w/port-plan-context"
 rm -f "$w/port-plan"
 SHIPYARD_SCRIPTS="$here/scripts" sh "$port/build/release-plan.sh" --context "$w/port-plan-context" --out "$w/port-plan"
}
port_head=$(git -C "$port" rev-parse HEAD)
for event in pull_request push workflow_dispatch; do
 case "$event" in pull_request)ref=refs/pull/7/merge;;push)ref=refs/heads/main;;workflow_dispatch)ref=refs/heads/topic;;esac
 : > "$w/port-version-output"
 (
  cd "$port"
  GITHUB_EVENT_NAME=$event GITHUB_REF=$ref GITHUB_SHA=$port_head GITHUB_OUTPUT="$w/port-version-output" \
   LOCAL_RELEASE= SHIPYARD_SCRIPTS="$here/scripts" sh "$w/port-version-step"
 ) > "$w/port-version-log" 2> "$w/error" || { cat "$w/error";exit 1; }
 printf 'tag=v0.0.1\nmode=auto\npublishing=no\n' > "$w/port-version-expected"
 cmp -s "$w/port-version-output" "$w/port-version-expected" || { cat "$w/port-version-output";exit 1; }
 port_plan "$event" "$ref"
 awk -F '\t' '$1=="identity" && $2=="publish" && $3=="no" {decision=1}
   $1=="identity" && $2=="version" && $3=="v0.0.1" {version=1}
   END{exit !(decision && version)}' "$w/port-plan" ||
   { echo "FAIL: the plan disagrees with nonpublishing $event on $ref";cat "$w/port-plan";exit 1; }
done
rc=0;sh "$port/build/source-archive.sh" v0.1.0 "$w/port-dist" > "$w/archive" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$w/port-dist/golang-port-0.1.0.tar.gz" ] &&
grep -qF 'complete all four change rationale sections' "$w/error" ||
  { echo 'FAIL: the initial rationale placeholder produced a release archive';cat "$w/error";exit 1; }
cat > "$port/PORT.md" <<'PORT'
# Shared port changes

## What changes

Use the compatibility implementation in both Go toolchain branches.

## Why

The host syscall contract is identical across those branches.

## What has to stay true

Every line needs the same initializer ABI.

## When to reconsider

Remove this overlay after both upstream lines support the same SDK.
PORT
git -C "$port" add PORT.md
git -C "$port" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm rationale
# spec: scripts/templates/scaffold-port-release.yml.in -- the deliberate release runs both real consumers with the freshly derived and validated tag.
mkdir -p "$port/release-notes/v0.1.0/changes" "$w/port-release-payload"
printf 'minor\n' > "$port/release-notes/v0.1.0/kind"
printf 'Publish a shared source overlay.\n' > "$port/release-notes/v0.1.0/changes/port"
git -C "$port" add release-notes
git -C "$port" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm notes
port_head=$(git -C "$port" rev-parse HEAD)
: > "$w/port-version-output"
(
 cd "$port"
 GITHUB_EVENT_NAME=workflow_dispatch GITHUB_REF=refs/heads/main GITHUB_SHA=$port_head GITHUB_OUTPUT="$w/port-version-output" \
  LOCAL_RELEASE= SHIPYARD_SCRIPTS="$here/scripts" sh "$w/port-version-step"
) > "$w/port-version-log" 2> "$w/error" || { cat "$w/error";exit 1; }
printf 'tag=v0.1.0\nmode=auto\npublishing=yes\n' > "$w/port-version-expected"
cmp -s "$w/port-version-output" "$w/port-version-expected" || { cat "$w/port-version-output";exit 1; }
port_tag=$(sed -n 's/^tag=//p' "$w/port-version-output")
port_plan workflow_dispatch refs/heads/main
awk -F '\t' '$1=="identity" && $2=="publish" && $3=="yes" {decision=1}
 $1=="identity" && $2=="version" && $3=="v0.1.0" {version=1}
 END{exit !(decision && version)}' "$w/port-plan"
cp "$port/.github/workflows/release.yml" "$w/port-release-source"
for drift in main-guard dispatch-trigger mode-input wrong-archive-version wrong-notes-tag wrong-version-output;do
 case "$drift" in
  main-guard) edit='s/refs\/heads\/main ]; then publishing=yes/refs\/heads\/topic ]; then publishing=yes/' ;;
  dispatch-trigger) edit='/^  workflow_dispatch:$/d' ;;
  mode-input) edit='s/release-mode: .*/release-mode: auto/' ;;
  wrong-archive-version) edit='s|build/source-archive.sh "$VERSION"|build/source-archive.sh "v99.0.0"|' ;;
  wrong-notes-tag) edit='s/--tag "$VERSION"/--tag "v99.0.0"/' ;;
  wrong-version-output) edit='s|VERSION: ${{ needs.version-check.outputs.tag }}|VERSION: ${{ needs.version-check.outputs.mode }}|' ;;
 esac
 sed "$edit" "$w/port-release-source" > "$port/.github/workflows/release.yml"
 if port_plan workflow_dispatch refs/heads/topic > "$w/plan-output" 2> "$w/error"; then
  echo "FAIL: the planner trusted shared-port release workflow drift in $drift"
  exit 1
 fi
 [ ! -e "$w/port-plan" ] && grep -qF 'shared-port release workflow' "$w/error"
done
awk '{print} /run-repo-tests.sh/ {print "      - run: sh \"$SHIPYARD_SCRIPTS/resolve-version.sh\""}' "$w/port-release-source" > "$port/.github/workflows/release.yml"
if port_plan workflow_dispatch refs/heads/main > "$w/plan-output" 2> "$w/error";then
 echo 'FAIL: the planner trusted an alternate source-port version deriver'
 exit 1
fi
[ ! -e "$w/port-plan" ] && grep -qF 'shared-port release workflow' "$w/error"
cp "$w/port-release-source" "$port/.github/workflows/release.yml"
cp "$port/build/source-archive.sh" "$w/archive-source"
printf '\nexit 99\n' >> "$port/build/source-archive.sh"
if port_plan workflow_dispatch refs/heads/main > "$w/plan-output" 2> "$w/error";then
 echo 'FAIL: the planner trusted a substituted archive version consumer'
 exit 1
fi
[ ! -e "$w/port-plan" ] && grep -qF 'shared-port release workflow' "$w/error"
cp "$w/archive-source" "$port/build/source-archive.sh"
for step in 4 5;do
 awk -F '\t' -v step="$step" '$1=="scalar" && $2=="$/jobs/build/steps/" step "/run" {print $4}' \
  "$w/port-workflow" > "$w/port-build-encoded"
 sh "$here/scripts/policy/format.sh" decode < "$w/port-build-encoded" > "$w/port-build-step"
 (
  cd "$port"
  VERSION=$port_tag PRODUCT_NAME='Shared Go Port' RUNNER_TEMP="$w/port-release-payload" SHIPYARD_SCRIPTS="$here/scripts" sh "$w/port-build-step"
 ) > "$w/port-build-log" 2> "$w/error" || { cat "$w/error";exit 1; }
done
[ -s "$w/port-release-payload/dist/golang-port-0.1.0.tar.gz" ]
grep -qF 'Publish a shared source overlay.' "$w/port-release-payload/dist/RELEASE_NOTES.md"
printf 'excluded fixture\n' > "$port/untracked.txt"
sh "$port/build/source-archive.sh" v0.1.0 "$w/port-dist" > "$w/archive"
archive=$(cat "$w/archive")
tar -tf "$archive" > "$w/archive-members"
grep -qxF 'golang-port-0.1.0/PORT.md' "$w/archive-members"
if grep -q 'untracked.txt' "$w/archive-members";then echo 'FAIL: the archive included uncommitted product material';exit 1;fi
sh "$port/build/source-archive.sh" v0.1.0 "$w/second-port-dist" > "$w/second-archive"
cmp -s "$archive" "$(cat "$w/second-archive")" || { echo 'FAIL: same port commit produced different archive bytes';exit 1; }
sh "$here/scripts/shipyard-scaffold.sh" --check "$port" > "$w/edited-port-check"
sed 's/Mavergreen\/widget/Mavergreen\/golang-port/;s/product	widget/product	golang-port/;s/auto-cut/deliberate/;s/package	false/package	true/' \
  "$w/context" > "$w/pkg-port-context"
rc=0;SHIPYARD_SCRIPTS="$here/scripts" sh "$port/build/release-plan.sh" --context "$w/pkg-port-context" --out "$w/port-pkg-plan" > "$w/pkg-port-result" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/port-pkg-plan" ] && grep -qF 'source-only scaffold cannot request a package' "$w/error" ||
  { echo 'FAIL: shared port planner accepted package output';cat "$w/error";exit 1; }
sed '$d' "$w/line-facts" > "$w/line-with-port-facts"
printf 'identity\tshared-port-version\t0.1.0\nend\t10\n' >> "$w/line-with-port-facts"
line_port=$w/line-with-port
sh "$here/scripts/shipyard-scaffold.sh" outside-upstream go126 --out "$line_port" --facts "$w/line-with-port-facts" > "$w/line-port-result"
sh "$here/scripts/shipyard-scaffold.sh" --check "$line_port" > "$w/line-port-check"
git -C "$line_port" init -q; git -C "$line_port" add .
grep -qF '"depNameTemplate":"Mavergreen/golang-port","datasourceTemplate":"github-releases"' "$line_port/.github/renovate.json"
rc=0;watched=$(cd "$line_port" && sh "$here/scripts/ingredient-pins.sh") || rc=$?
[ "$rc" = 0 ] && [ "$watched" = components/golang-port/version ] || { echo 'FAIL: repackage caller does not watch its shared port pin';exit 1; }
release_fixture="$w/releases/Mavergreen/golang-port/releases/download/v0.1.0"
mkdir -p "$release_fixture"
cp "$archive" "$release_fixture/golang-port-0.1.0.tar.gz"
(cd "$release_fixture" && shasum -a 256 golang-port-0.1.0.tar.gz > SHA256SUMS) || exit 1
SHIPYARD_SCRIPTS="$here/scripts" MAVERGREEN_RELEASES="file://$w/releases" sh "$line_port/build/resolve-port-source.sh" "$w/verified" > "$w/verified-port"
cmp -s "$archive" "$(cat "$w/verified-port")" || { echo 'FAIL: line did not consume the verified shared port archive';exit 1; }
printf 'tampered\n' >> "$release_fixture/golang-port-0.1.0.tar.gz"
rc=0;SHIPYARD_SCRIPTS="$here/scripts" MAVERGREEN_RELEASES="file://$w/releases" sh "$line_port/build/resolve-port-source.sh" "$w/unverified" > "$w/bad-port" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -s "$w/bad-port" ] && [ ! -e "$w/unverified/golang-port-0.1.0.tar.gz" ] ||
  { echo 'FAIL: consumer accepted the tampered port archive';cat "$w/error";exit 1; }
printf 'latest\n' > "$line_port/components/golang-port/version"
rc=0;sh "$here/scripts/shipyard-scaffold.sh" --check "$line_port" > "$w/moving-port" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && grep -qF 'pinned to a bare semver release' "$w/error" || { echo 'FAIL: line accepted a moving shared port tag';exit 1; }
printf 'PASS: shipyard-scaffold\n'
