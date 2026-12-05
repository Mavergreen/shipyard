#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-arm64-eligibility-test.sh -- verify the declared CMake bin use from a direct Apple Silicon Mavericks build route.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 3 ] || { printf '%s\n' 'usage: arm64-cmake-use.sh CMAKE_ROOT CONSUMER_ROOT WORKFLOW' >&2;exit 2; }
w=$(mktemp -d "${TMPDIR:-/tmp}/arm64-cmake-use.XXXXXX")
trap 'rm -rf "$w"' EXIT
ingredients=$1/INGREDIENTS.md
presets=$2/CMakePresets.json
workflow=$3
freeze() {
 [ -f "$1" ] && [ ! -L "$1" ] && cp "$1" "$2"
}
status=2;job=;identities=0
if freeze "$ingredients" "$w/INGREDIENTS.md" &&
   freeze "$presets" "$w/presets.json" &&
   freeze "$workflow" "$w/workflow.yml" &&
   sh "$SELF/../deviations.sh" "$w" > "$w/deviations" &&
   sh "$SELF/structured/read.sh" read-json "$w/presets.json" --out "$w/presets" &&
   sh "$SELF/workflow/model.sh" read "$w/workflow.yml" --out "$w/workflow" &&
   cmp -s "$ingredients" "$w/INGREDIENTS.md" &&
   cmp -s "$presets" "$w/presets.json" &&
   cmp -s "$workflow" "$w/workflow.yml";then
 for input in ingredients presets workflow;do
  case "$input" in ingredients) frozen=INGREDIENTS.md;;presets) frozen=presets.json;;workflow) frozen=workflow.yml;;esac
  shasum -a 256 < "$w/$frozen" > "$w/hash" || exit 2
  read -r hash rest < "$w/hash" || exit 2
  printf 'identity\t%s-sha256\t%s\n' "$input" "$hash" >> "$w/identity"
 done
 identities=3;status=0
 job=$(awk -f "$SELF/arm64-cmake-use.awk" "$w/deviations" "$w/presets" "$w/workflow") || status=$?
fi
case "$status" in
 0)verdict=pass;reason="eligible CMake use in $job";remedy=-;;
 1)verdict=fail;reason='no eligible CMake bin declaration and Apple Silicon Mavericks build route';remedy='bind the scoped CMake bin declaration to an installed CMake used by a direct Mavericks build';;
 *)status=2;verdict=blocked;reason='package or consumer source could not be measured';remedy='supply stable readable declaration preset and workflow source';;
esac
{
 printf 'schema\tshipyard-policy/v1\n'
 if [ "$identities" -ne 0 ];then cat "$w/identity";fi
 printf 'result\tarm64-eligibility\t%s\tusr/local/mavergreen/cmake/bin/*\t%s\t%s\n' "$verdict" "$reason" "$remedy"
 printf 'end\t%s\n' "$((identities+1))"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$status"
