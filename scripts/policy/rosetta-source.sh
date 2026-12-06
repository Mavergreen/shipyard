#!/bin/sh
# platform: host-agnostic
# spec: tests/check-family-conventions-4-test.sh -- read explicit shell, CMake and workflow calls without executing them.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 1 ] && [ -f "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/rosetta-source.XXXXXX")
trap 'rm -rf "$w"' EXIT
shell_calls() {
 awk -v check=workflow-argv -f "$SELF/../host-tools.awk" < "$1" > "$w/argv" &&
 awk -f "$SELF/rosetta-operands.awk" "$w/argv"
}
case "$1" in
 *.sh|*.bash|*.bats) shell_calls "$1";;
 *.cmake|*/CMakeLists.txt|CMakeLists.txt)
  awk -v fetch_pins=1 -f "$SELF/cmake-packager.awk" "$1" > "$w/argv" &&
  awk -f "$SELF/rosetta-operands.awk" "$w/argv";;
 .github/workflows/*.yml|.github/workflows/*.yaml|action.yml|action.yaml|*/action.yml|*/action.yaml)
  sh "$SELF/workflow/model.sh" read "$1" --out "$w/model" &&
  sh "$SELF/structured/bind-source.sh" "$w/model" "$1" yaml &&
  awk -F '\t' -f "$SELF/workflow/fetch-sites.awk" "$w/model" > "$w/sites" || exit 2
  tab=$(printf '\t')
  while IFS="$tab" read -r kind origin encoded;do
   [ "$kind" = shell ] || continue
   printf '%s' "$encoded" | sh "$SELF/format.sh" decode > "$w/shell" || exit 2
   shell_calls "$w/shell" > "$w/lines" || exit 2
   awk -v origin="$origin" '{print origin+$1-1}' "$w/lines"
  done < "$w/sites";;
 *) exit 0;;
esac
