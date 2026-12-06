#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-history-complete-test.sh -- use the same history observations for strict checkout and scoped ordinary checking.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
ordinary=0
if [ "${1-}" = --ordinary ];then ordinary=1;shift;fi
[ "$#" = 1 ] && [ -r "$1" ] || exit 2
model=$1
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-history.XXXXXX");trap 'rm -rf "$w"' EXIT
awk -v history=1 -v ordinary="$ordinary" -f "$SELF/wrapper-invocations.awk" "$model" > "$w/runs"
: > "$w/observations"
tab=$(printf '\t')
while IFS="$tab" read -r step cwd command;do
 printf '%s' "$command" | sh "$SELF/../format.sh" decode > "$w/shell" || exit 2
 awk -v check=history-version-use -v history_ordinary="$ordinary" -f "$SELF/../../host-tools.awk" "$w/shell" > "$w/calls"
 [ -s "$w/calls" ] || continue
 if [ "$ordinary" = 1 ];then
  # spec: tests/check-family-conventions-2-test.sh -- a first direct version read cannot follow a shell history repair.
  awk '
   /^[[:space:]]*($|#)/ || /^[[:space:]]*set[[:space:]]+-e(u)?[[:space:]]*$/ {next}
   {
    if($0!~/[;&|<>`]/ && $0~/^[[:space:]]*(sh[[:space:]]+[^[:space:]-]|[A-Za-z_][A-Za-z0-9_]*="[$][(]sh[[:space:]]+[^[:space:]-].*[)]"[[:space:]]*$)/) {
     print NR "\t" $0
    }
    exit
   }
  ' "$w/shell" > "$w/first"
  [ -s "$w/first" ] || continue
  IFS="$tab" read -r first line < "$w/first"
  printf '%s\n' "$line" > "$w/line"
  awk -v check=workflow-argv -f "$SELF/../../host-tools.awk" "$w/line" > "$w/argv"
  if ! awk -F '\t' '$1=="start" {n++} $1=="write" {bad=1} END{exit n!=1 || bad}' "$w/argv";then continue;fi
 else
  first=
 fi
 HISTORY_STEP=$step HISTORY_CWD=$cwd awk -v first="$first" '
  first=="" || $1==first {print ENVIRON["HISTORY_STEP"] "\t" ENVIRON["HISTORY_CWD"] "\t" $0}
 ' "$w/calls" >> "$w/observations" || exit 2
done < "$w/runs"
awk -v ordinary="$ordinary" -f "$SELF/history-checkouts.awk" "$model" "$w/observations"
