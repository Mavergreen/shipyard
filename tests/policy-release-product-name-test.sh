#!/bin/sh
# platform: host-agnostic
# spec: scripts/product-name.sh -- planner product subjects use the native registry's lowercase letter-or-digit short-name contract.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/release-product-name.XXXXXX");trap 'rm -rf "$w"' EXIT
printf 'schema\tshipyard-scaffold-facts/v1\nidentity\tproduct\tNumeric Widget\nidentity\tversioning\tport\nidentity\tupstream-version\t1.2\nidentity\trelease-model\tauto-cut\nend\t4\n' > "$w/facts"
sh "$here/scripts/shipyard-scaffold.sh" outside-upstream 1widget --out "$w/product" --facts "$w/facts" > "$w/scaffold"
printf 'info\tdata\t{product}-{version}.txt\t-\n' > "$w/product/release-artifacts.tsv"
git -C "$w/product" init -q;git -C "$w/product" add .
git -C "$w/product" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
context() {
 printf 'schema\tshipyard-release-context/v1\nidentity\tproduct\t%s\nidentity\trepository\tMavergreen/1widget\nidentity\tmodel\tauto-cut\nidentity\tevent\tpull_request\nidentity\tref\trefs/pull/1/merge\nidentity\tlocal-release\tfalse\nidentity\treconcile\tfalse\nidentity\tpackage\tfalse\nidentity\tmodern-smoke\ttrue\nidentity\treleases-complete\tfalse\nend\t10\n' "$1" > "$w/context"
}
context 1widget
rc=0;SHIPYARD_SCRIPTS="$here/scripts" sh "$w/product/build/release-plan.sh" --context "$w/context" --out "$w/plan" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: native-valid digit-leading short name rejected (exit $rc)";cat "$w/error";exit 1; }
[ ! -s "$w/out" ] || exit 1
sh "$here/scripts/policy/release-plan-format.sh" "$w/plan"
awk -F '\t' '$1=="identity" {v[$2]=$3} END{exit !(v["product"]=="1widget" && v["version"]=="1.2-mavericks.1" && v["publish"]=="no" && v["execution-authority"]=="none")}' "$w/plan"
sh "$here/scripts/policy/release-inventory.sh" --root "$w/product" --plan "$w/plan" --out "$w/expected-inventory"
awk -F '\t' '$1=="identity" && $2=="product" && $3=="1widget" {name=1} $1=="subject" && $2=="info" && $4=="1widget-1.2-mavericks.1.txt" {subject=1} END{exit !(name && subject)}' "$w/expected-inventory"
for product in -widget Widget widget/name widget_name '';do
 context "$product"
 rc=0;sh "$here/scripts/release-plan.sh" --root "$w/product" --context "$w/context" --out "$w/rejected" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/rejected" ] && [ ! -s "$w/out" ] || { echo "FAIL: invalid planner name $product accepted";exit 1; }
 grep -q 'invalid or incomplete release context' "$w/error" || { echo 'FAIL: invalid name was not rejected by context reader';cat "$w/error";exit 1; }
done
printf 'PASS: policy-release-product-name\n'
