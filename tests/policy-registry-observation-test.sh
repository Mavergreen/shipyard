#!/bin/sh
# platform: host-agnostic
# spec: scripts/product-name.sh -- complete per-rule registry observations share the native validator while preserving legacy check behavior.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/registry-observation.XXXXXX");trap 'rm -rf "$w"' EXIT
printf 'widget dev.mavergreen.widget widget\nhelper dev.mavergreen.helper widget\n' > "$w/names"
printf '# none\n' > "$w/provisioners"
printf '# none\n' > "$w/retiring"
export MAVERGREEN_PRODUCT_NAMES=$w/names MAVERGREEN_PRODUCT_PROVISIONERS=$w/provisioners MAVERGREEN_RETIRING_CROSS_NAMES=$w/retiring
sh "$here/scripts/product-name.sh" check > "$w/legacy-out" 2> "$w/legacy-error"
[ ! -s "$w/legacy-out" ] && [ ! -s "$w/legacy-error" ] || { echo 'FAIL: legacy registry check output';exit 1; }
rc=0
sh "$here/scripts/product-name.sh" observe > "$w/frame" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: native registry observation returned $rc";cat "$w/error";exit 1; }
awk -F '\t' -v producer_status="$rc" -f "$here/scripts/policy/registry-observation.awk" "$w/frame" || { echo 'FAIL: complete native registry frame was not consumed';exit 1; }
awk -F '\t' 'NR==1 {if($1!="schema" || $2!="shipyard-registry-observations/v1")bad=1} $1=="result" {if(NF!=3 || $3!="pass" || seen[$2]++)bad=1;n++} $1=="end" {done=1} END{exit bad || !done || n!=4 ? 1 : 0}' "$w/frame" || { echo 'FAIL: complete registry observations';exit 1; }
cp "$w/frame" "$w/good-frame"
observe() {
 expected=$1;rule=$2;wanted=$3;rc=0
 sh "$here/scripts/product-name.sh" observe > "$w/frame" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: registry observation returned $rc expected $expected";cat "$w/error";exit 1; }
 actual=$(awk -F '\t' -v producer_status="$rc" -v selected="$rule" -f "$here/scripts/policy/registry-observation.awk" "$w/frame") || { echo 'FAIL: native registry frame disagrees with process completion';cat "$w/frame";exit 1; }
 [ "$actual" = "$wanted" ] || { echo "FAIL: $rule $actual expected $wanted";exit 1; }
}
printf 'widget dev.mavergreen.widget widget\nwidget dev.mavergreen.other widget\n' > "$w/names"
observe 1 registry-unique fail
observe 1 registry-name-safe pass
printf 'widget dev.mavergreen.widget widget\nother dev.mavergreen.widget widget\n' > "$w/names"
observe 1 registry-unique fail
for row in 'var dev.mavergreen.var widget' 'Widget dev.mavergreen.widget widget' 'widget foreign.widget widget' 'widget dev.mavergreen.base widget' 'widget dev.mavergreen.widget Bad_Repo';do
 printf '%s\n' "$row" > "$w/names";observe 1 registry-name-safe fail
done
printf 'widget1 dev.mavergreen.widget.widget1 widget-1\n' > "$w/names"
observe 0 registry-line-identity pass
printf 'widget1 dev.mavergreen.widget1 widget-1\n' > "$w/names"
observe 1 registry-line-identity fail
observe 1 registry-unique pass
printf 'widget-cross dev.mavergreen.widget-cross widget\n' > "$w/names"
observe 1 registry-cross-rows fail
observe 1 registry-name-safe pass
printf 'widget-cross\n' > "$w/retiring"
observe 0 registry-cross-rows pass
printf 'widget dev.mavergreen.widget\n' > "$w/names"
observe 2 registry-unique blocked
: > "$w/names"
observe 2 registry-name-safe blocked
sh "$here/scripts/product-name.sh" check > "$w/empty-legacy" 2> "$w/error" || { echo 'FAIL: legacy empty registry status changed';exit 1; }
[ ! -s "$w/empty-legacy" ] || { echo 'FAIL: legacy empty registry stdout changed';exit 1; }
printf 'widget dev.mavergreen.widget widget\n' > "$w/names"
printf 'widget missing-provider command\n' > "$w/provisioners"
observe 0 registry-name-safe pass
rc=0;sh "$here/scripts/product-name.sh" check > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -s "$w/out" ] || { echo 'FAIL: legacy provisioner validation changed';exit 1; }
for broken in truncated duplicate status;do
 case "$broken" in
  truncated)sed '$d' "$w/good-frame" > "$w/broken";status=0;;
  duplicate)sed 's/registry-unique/registry-name-safe/' "$w/good-frame" > "$w/broken";status=0;;
  status)cp "$w/good-frame" "$w/broken";status=1;;
 esac
 rc=0;awk -F '\t' -v producer_status="$status" -v selected=registry-name-safe -f "$here/scripts/policy/registry-observation.awk" "$w/broken" > "$w/selected" || rc=$?
 [ "$rc" = 2 ] && [ ! -s "$w/selected" ] || { echo "FAIL: $broken registry frame supplied a verdict";exit 1; }
done
mkdir "$w/installed" "$w/installed/lib"
cp "$here/scripts/product-name.sh" "$w/installed/product-name.sh"
rc=0;sh "$w/installed/product-name.sh" observe > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/out" ] || { echo 'FAIL: missing shared registry validator produced observations';exit 1; }
printf 'PASS: policy-registry-observation\n'
