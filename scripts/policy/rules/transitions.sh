#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-transition-exit-test.sh -- source-bound temporary decisions need executable exit plans.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "$#" -ge 1 ] || exit 2
id=$1; shift
case "$id" in transition-exit-task|transition-plan-current) ;; *) exit 2 ;; esac
root=; snapshot=
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || exit 2
  case "$1" in --root) root=$2 ;; --snapshot) snapshot=$2 ;; --kind) : ;; *) exit 2 ;; esac
  shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
sh "$SELF/format.sh" validate "$snapshot"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-transitions.XXXXXX")
trap 'rm -rf "$w"' EXIT
: > "$w/results"

freeze_optional() {
  path=$1; out=$2
  if [ -e "$root/$path" ] || [ -L "$root/$path" ] ||
    awk -F '\t' -v path="$path" '$1 == "subject" && $2 == path {found=1} END {exit !found}' "$snapshot"; then
    sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$out"
  else
    : > "$out"
  fi
}
if ! freeze_optional compatibility-decisions.tsv "$w/decisions" ||
   ! freeze_optional transition-decisions.tsv "$w/transitions" ||
   ! freeze_optional transition-exits.tsv "$w/plan"; then
  printf 'result\t%s\tblocked\ttransition-exits.tsv\ta transition input changed or is not regular tracked source\trestore the frozen plan and decision records\n' "$id" > "$w/results"
else
  LC_ALL=C awk -F '\t' -v id="$id" -f "$SELF/transition-exits.awk" \
    "$snapshot" "$w/decisions" "$w/transitions" "$w/plan" > "$w/results"
fi
printf 'schema\tshipyard-policy/v1\n'
cat "$w/results"
printf 'end\t%s\n' "$(awk 'END { print NR }' "$w/results")"
