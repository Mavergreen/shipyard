#!/bin/sh
# platform: host-agnostic
# spec: scripts/shipyard-scaffold.sh -- deterministic owned scaffolding preserves editable product seeds and never executes them.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/shipyard-scaffold-test.XXXXXX");trap 'rm -rf "$w"' EXIT
printf 'schema\tshipyard-scaffold-facts/v1\nidentity\tproduct\tWidget\nidentity\tversioning\tport\nidentity\tupstream-version\t1.2.3\nidentity\trelease-model\tauto-cut\nend\t4\n' > "$w/facts"
rc=0
sh "$here/scripts/shipyard-scaffold.sh" outside-upstream widget --out "$w/widget" --facts "$w/facts" > "$w/report" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: scaffold creation returned $rc";cat "$w/error";exit 1; }
[ -f "$w/widget/README.md" ] && [ -f "$w/widget/INGREDIENTS.md" ] && [ -f "$w/widget/build/msc.sh" ] || { echo 'FAIL: missing scaffold files';exit 1; }
cmp -s "$here/scripts/templates/msc.sh" "$w/widget/build/msc.sh" || { echo 'FAIL: scaffold discovery drift';exit 1; }
sh "$here/scripts/shipyard-scaffold.sh" --check "$w/widget" > "$w/check" 2> "$w/error"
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
printf 'PASS: shipyard-scaffold\n'
