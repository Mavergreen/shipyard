#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-presence-test.sh -- provide source-bound presence facts used by legacy family conventions.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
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
