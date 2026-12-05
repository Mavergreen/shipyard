#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-test-discovery-test.sh -- report recognized mandatory suite-discovery commands in bound workflow source.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
guest=no
if [ "${1-}" = --guest ];then guest=yes;shift;fi
[ $# = 2 ] && [ "$1" = --workflow ] && [ -f "$2" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-test-discovery.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/model.sh" read "$2" --out "$w/model"
sh "$SELF/../structured/bind-source.sh" "$w/model" "$2" yaml
status=0
if [ "$guest" = yes ];then
 LC_ALL=C awk -f "$SELF/guest-suite-discovery.awk" "$w/model" > "$w/results" || status=$?
 [ -s "$w/results" ] || exit 2
else
 LC_ALL=C awk -f "$SELF/test-discovery.awk" "$w/model" > "$w/results"
fi
if [ ! -s "$w/results" ];then
 printf 'result\tworkflow-test-discovery\tnot-applicable\tworkflow\tno supported whole-suite discovery invocation observed\t-\n' > "$w/results"
fi
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tworkflow-test-discovery\nidentity\texecution-authority\tnone\n'
 awk -F '\t' '$1=="identity" && $2=="source-sha256" {print}' "$w/model"
 cat "$w/results"
 printf 'end\t%s\n' "$(awk 'END{print NR+3}' "$w/results")"
} > "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
cat "$w/report"
exit "$status"
