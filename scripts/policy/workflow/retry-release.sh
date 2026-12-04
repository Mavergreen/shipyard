#!/bin/sh
# platform: host-agnostic
#   usage: retry-release.sh --caller CALLER_YAML --workflow RETRY_YAML --out NEW_REPORT [--entry WORKFLOW_FILE]
# spec: tests/policy-publish-retry-scoped-test.sh -- inspect both authored sides of the bounded release retry without dispatching anything.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
case "$#:${7-}" in
 6:)entry=release.yml;;
 8:--entry)entry=$8;;
 *)exit 2;;
esac
case "$entry" in *[!A-Za-z0-9_.-]*|.*)exit 2;;*.yml|*.yaml);;*)exit 2;;esac
[ "$1" = --caller ] && [ "$3" = --workflow ] && [ "$5" = --out ] || exit 2
caller=$2;workflow=$4;out=$6
[ -f "$caller" ] && [ ! -L "$caller" ] && [ -f "$workflow" ] && [ ! -L "$workflow" ] &&
 [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-retry-release.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
cp "$caller" "$w/caller";cp "$workflow" "$w/reusable"
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
result() {
 printf 'result\tpublish-retry-scoped\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/report"
}
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
status=0
for source in caller reusable;do
 shasum -a 256 < "$w/$source" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\t%s-sha256\t%s\n' "$source" "$digest" >> "$w/report"
 if ! sh "$SELF/model.sh" read "$w/$source" --out "$w/$source.model" > "$w/output" 2> "$w/error" ||
    ! sh "$SELF/../structured/bind-source.sh" "$w/$source.model" "$w/$source" yaml 2>> "$w/error";then
  result blocked "$source" "cannot read the frozen retry source: $(cat "$w/error")" 'restore supported complete YAML'
  status=2
  break
 fi
done
if [ "$status" = 0 ];then
 awk -v caller="$w/caller.model" -v entry="$entry" -f "$SELF/../structured/json-library.awk" \
  -f "$SELF/expressions.awk" -f "$SELF/retry-release.awk" "$w/caller.model" "$w/reusable.model" > "$w/rows" 2> "$w/error" || status=$?
 case "$status" in
  0)
   awk -F '\t' 'NF!=2 || $1!~/^(caller|reusable)$/ || $2=="" || seen[$1]++ {bad=1} END{exit bad || NR!=2}' "$w/rows" || exit 2
   tab=$(printf '\t')
   while IFS="$tab" read -r subject reason;do result pass "$subject" "$reason" -;done < "$w/rows" ;;
  1)result fail workflow "$(cat "$w/error")" 'restore the exact failed publication trigger and main reconcile dispatch' ;;
  *)status=2;result blocked workflow "$(cat "$w/error")" 'restore the supported retry producer and caller conditions' ;;
 esac
fi
if ! cmp -s "$caller" "$w/caller" || ! cmp -s "$workflow" "$w/reusable";then
 status=2
 result blocked workflow 'retry source changed during inspection' 'check unchanged caller and retry definitions'
fi
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
