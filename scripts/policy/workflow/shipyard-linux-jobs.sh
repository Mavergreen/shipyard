#!/bin/sh
# platform: host-agnostic
# usage: shipyard-linux-jobs.sh --root ROOT --out NEW_REPORT
# spec: tests/policy-shipyard-linux-jobs-test.sh -- inspect tracked workflow/action source with the shared native workflow model.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 4 ] && [ "$1" = --root ] && [ "$3" = --out ] || exit 2
root=$(sh "$SELF/../repository-root.sh" "$2") || exit 2
[ -n "$4" ] && [ ! -e "$4" ] && [ ! -L "$4" ] || exit 2
parent=$(CDPATH='' cd "$(dirname "$4")" && pwd -P) || exit 2
out=$parent/$(basename "$4")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/shipyard-linux-jobs.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
status=0
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/snapshot" || exit 2
awk -F '\t' '
 $1=="subject" && $2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/ {
  if($2!~/^[.]github\/workflows\/[A-Za-z0-9_.-]+[.]ya?ml$/ || $3!="file" || $7!="tracked")bad=1
  print $2 "\tworkflow";workflows++
 }
 $1=="subject" && $2~/^[.]github\/actions\/.+\/action[.]ya?ml$/ {
  if($2!~/^[.]github\/actions\/[A-Za-z0-9_.-]+(\/[A-Za-z0-9_.-]+)*\/action[.]ya?ml$/ || $3!="file" || $7!="tracked")bad=1
  print $2 "\taction"
 }
 END{exit bad || !workflows}
' "$w/snapshot" > "$w/sources" || status=2
: > "$w/models"
tab=$(printf '\t')
number=0
set -- "$w/models"
if [ "$status" = 0 ];then
 while IFS="$tab" read -r source subject;do
  number=$((number+1));model=$w/model-$number
  if ! sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$source" "$w/input" ||
     ! sh "$SELF/model.sh" read "$w/input" --out "$model" ||
     ! sh "$SELF/../structured/bind-source.sh" "$model" "$w/input" yaml ||
     { [ "$subject" = workflow ] && ! awk -v source="$source" -f "$SELF/calls.awk" "$model" > "$w/calls"; };then
   status=2
   break
  fi
  rm "$w/input"
  printf '%s\t%s\t%s\n' "$source" "$model" "$subject" >> "$w/models"
  set -- "$@" "$model"
 done < "$w/sources"
fi
if [ "$status" = 0 ];then
 awk -f "$SELF/shipyard-linux-jobs.awk" "$@" > "$w/results" || status=$?
else
 printf 'result\tshipyard-linux-jobs\tblocked\t.github\tworkflow or action source is incomplete or unsupported\trestore the complete tracked source\n' > "$w/results"
fi
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current" &&
 cmp -s "$w/snapshot" "$w/current" || exit 2
shasum -a 256 < "$w/snapshot" > "$w/hash" || exit 2
read -r digest rest < "$w/hash" || exit 2
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tshipyard-linux-jobs\nidentity\tsnapshot-sha256\t%s\n' "$digest"
 sort "$w/results"
 printf 'end\t%s\n' "$(awk 'END{print NR+2}' "$w/results")"
} > "$w/report"
sh "$SELF/../format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
