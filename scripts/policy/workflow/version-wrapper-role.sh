#!/bin/sh
# platform: host-agnostic
# usage: version-wrapper-role.sh BOUND_WORKFLOW_MODEL
# spec: tests/policy-version-wrapper-tracked-test.sh -- scope workflow shell calls to the canonical root wrapper and consume only the exact wrapper lexer record.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" -eq 1 ] && [ -f "$1" ] || exit 3
w=$(mktemp -d "${TMPDIR:-/tmp}/version-wrapper-role.XXXXXX") || exit 3
trap 'rm -rf "$w"' EXIT
awk -f "$SELF/wrapper-invocations.awk" "$1" > "$w/runs" || exit 3
tab=$(printf '\t')
status=1
while IFS="$tab" read -r location command; do
 printf '%s' "$command" | sh "$SELF/../format.sh" decode > "$w/shell" || exit 3
 awk -f "$SELF/../../host-tools.awk" -v check=version-wrapper-use "$w/shell" > "$w/calls" || exit 3
 wrapper_line=$(awk -F '\t' '$1~/^[0-9]+$/ && $2=="build/version.sh" {print $1; exit}' "$w/calls") || exit 3
 [ -n "$wrapper_line" ] || continue
 if [ "$location" = root ]; then
  # spec: tests/check-family-conventions-2-test.sh -- a literal command that may change the
  #       shell directory before the wrapper leaves the checkout root unresolved.
  awk -f "$SELF/../../host-tools.awk" -v check=workflow-argv "$w/shell" > "$w/arguments" || exit 3
  directory_status=0
  awk -F '\t' -v line="$wrapper_line" '
   function changes_directory(command) {return command~/^(cd|pushd|popd)$/}
   $1=="start" && $3<=line {
    if(changes_directory($4))changed=1
    if($4=="builtin")builtin[$2]=1
   }
   $1=="arg" && ($2 in builtin) && $3!="--" {
    if(changes_directory($3))changed=1
    delete builtin[$2]
   }
   END {exit changed?0:1}
  ' "$w/arguments" || directory_status=$?
  case "$directory_status" in
   0) ;;
   1)exit 0 ;;
   *)exit 3 ;;
  esac
 fi
 status=2
done < "$w/runs"
exit "$status"
