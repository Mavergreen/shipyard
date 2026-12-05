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
[ "$#" = 1 ] && [ -f "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/legacy-workflow-presence.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/model.sh" read "$1" --out "$w/model"
sh "$SELF/../structured/bind-source.sh" "$w/model" "$1" yaml
awk -f "$SELF/legacy-presence-model.awk" "$w/model" > "$w/sites"
tab=$(printf '\t')
while IFS="$tab" read -r kind role value;do
 case "$kind" in
  fact)printf 'fact\t%s\t%s\n' "$role" "$value";;
  shell)
   printf '%s' "$role" | sh "$SELF/../format.sh" decode > "$w/command"
   awk -v check=workflow-argv -f "$SELF/../../host-tools.awk" "$w/command" > "$w/arguments"
   awk -f "$SELF/legacy-presence-argv.awk" "$w/arguments";;
  *)exit 2;;
 esac
done < "$w/sites"
# spec: tests/check-family-conventions-3-test.sh -- reuse the bound workflow model for the legacy launcher scan.
if [ "$legacy_launchers" = yes ];then
 workflow=$(printf '%s' "$1" | sh "$SELF/../format.sh" encode)
 awk -v legacy=1 -f "$SELF/launcher-runs.awk" "$w/model" > "$w/launcher-runs"
 while IFS= read -r block;do
  [ -n "$block" ] || continue
  printf 'launcher\t%s\t%s\n' "$workflow" "$block"
 done < "$w/launcher-runs"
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
