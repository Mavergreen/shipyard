#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-presence-test.sh -- provide source-bound presence facts used by legacy family conventions.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
legacy_launchers=no
if [ "${1-}" = --legacy-launchers ];then legacy_launchers=yes;shift;fi
wrapper_evidence=no
if [ "${1-}" = --wrapper-evidence ];then wrapper_evidence=yes;shift;fi
legacy_notes=0
if [ "${1-}" = --notes-wrapper-evidence ];then legacy_notes=1;shift;fi
history_evidence=no
if [ "${1-}" = --shallow-history-evidence ];then history_evidence=yes;shift;fi
release_scan=0
if [ "${1-}" = --release-scan-evidence ];then release_scan=1;shift;fi
[ "$#" = 1 ] && [ -f "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/legacy-workflow-presence.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/model.sh" read "$1" --out "$w/model"
sh "$SELF/../structured/bind-source.sh" "$w/model" "$1" yaml
awk -v legacy_notes="$legacy_notes" -v release_scan="$release_scan" -f "$SELF/legacy-presence-model.awk" "$w/model" > "$w/sites"
tab=$(printf '\t')
: > "$w/tree-order"
while IFS="$tab" read -r kind role value;do
 case "$kind" in
  fact)printf 'fact\t%s\t%s\n' "$role" "$value";;
  shell|shell-notes-root|shell-notes-absolute)
   printf '%s' "$role" | sh "$SELF/../format.sh" decode > "$w/command"
   details=0
   if [ "$kind" != shell ];then details=1;fi
   awk -v check=workflow-argv -v workflow_operand_metadata="$details" -f "$SELF/../../host-tools.awk" "$w/command" > "$w/arguments"
   awk -v tree_site="$value" -v tree_out="$w/tree-order" -v scope="$kind" -v details="$details" \
     -v release_scan="$release_scan" -f "$SELF/legacy-presence-argv.awk" "$w/arguments";;
  *)exit 2;;
 esac
done < "$w/sites" > "$w/presence"
cat "$w/presence"
# spec: tests/check-family-conventions-2-test.sh -- an independent workflow cannot record a scan for this run.
if [ "$release_scan" -eq 1 ];then
 awk -F '\t' '
  $1=="fact" {found[$2]=1}
  END {
   if(found["release-sign-appcast"] && found["publish"] && !found["scan-key"] && !found["scan-key-callee-unresolved"])
    print "fact\trelease-scan-evidence-missing\t-"
  }
 ' "$w/presence"
fi
# spec: tests/check-family-conventions-tree-order-test.sh -- compare only one unambiguous direct sequence per job.
if [ -s "$w/tree-order" ];then
 workflow=$(printf '%s' "$1" | sh "$SELF/../format.sh" encode)
 awk -F '\t' -v workflow="$workflow" '
  {
   if(!job_seen[$1]++)jobs[++job_count]=$1
   count[$1,$3]++;step[$1,$3]=$2+0
  }
  END {
   for(i=1;i<=job_count;i++) {
    job=jobs[i]
    if(count[job,"record"]==1 && count[job,"build"]==1 && count[job,"assertion"]==1 &&
       !(step[job,"record"]<step[job,"build"] && step[job,"build"]<step[job,"assertion"]))
     print "fact\ttree-order-invalid\t" workflow ":" job
   }
  }
 ' "$w/tree-order"
fi
# spec: tests/check-family-conventions-3-test.sh -- reuse the bound workflow model for the legacy launcher scan.
if [ "$legacy_launchers" = yes ];then
 workflow=$(printf '%s' "$1" | sh "$SELF/../format.sh" encode)
 awk -v legacy=1 -f "$SELF/launcher-runs.awk" "$w/model" > "$w/launcher-runs"
 while IFS="$(printf '\t')" read -r shell block;do
  [ -n "$block" ] || continue
  printf 'launcher-%s\t%s\t%s\n' "$shell" "$workflow" "$block"
 done < "$w/launcher-runs"
fi
# spec: tests/check-family-conventions-2-test.sh -- reject the measured shallow cases without changing missing history proof into an ordinary failure.
if [ "$history_evidence" = yes ];then
 sh "$SELF/history-probe.sh" --ordinary "$w/model" > "$w/history"
 awk -F '\t' '$1=="fail" {print "fact\tversion-history-shallow\t" $2}' "$w/history"
fi
# spec: tests/check-family-conventions-2-test.sh -- use the same canonical wrapper query as strict checkout.
if [ "$wrapper_evidence" = yes ]; then
 wrapper_status=0
 sh "$SELF/version-wrapper-role.sh" "$w/model" || wrapper_status=$?
 case "$wrapper_status" in
  0)printf 'fact\tversion-wrapper-root\t-\n' ;;
  1|2) ;;
  *)exit 2 ;;
 esac
fi
