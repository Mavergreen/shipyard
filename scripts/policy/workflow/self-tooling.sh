#!/bin/sh
# platform: host-agnostic
#   usage: self-tooling.sh [--contract ID] [--snapshot FILE] --root ROOT --out NEW_REPORT
# spec: tests/policy-self-tooling-test.sh -- bind release-tooling consumers to their own tested source version.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
contract=self-tooling-tested;bound_snapshot=
while [ "${1-}" = --contract ] || [ "${1-}" = --snapshot ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || exit 2
 case "$1" in --contract)contract=$2;;--snapshot)bound_snapshot=$2;;esac
 shift 2
done
case "$contract" in self-tooling-tested)expected=3;;self-policy-tested)expected=1;;*)exit 2;;esac
[ "$#" = 4 ] && [ "$1" = --root ] && [ "$3" = --out ] || exit 2
root=$(sh "$SELF/../repository-root.sh" "$2")
[ -n "$4" ] && [ ! -e "$4" ] && [ ! -L "$4" ] || exit 2
parent=$(CDPATH='' cd "$(dirname "$4")" && pwd -P)
out=$parent/$(basename "$4")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-self-tooling.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
result() {
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$contract" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/report"
}
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
status=0
entry=.github/workflows/release.yml
read_snapshot() {
 if [ -n "$bound_snapshot" ];then
  sh "$SELF/../format.sh" validate "$bound_snapshot" && cp "$bound_snapshot" "$w/snapshot"
 else
  sh "$SELF/../snapshot.sh" --root "$root" --out "$w/snapshot"
 fi
}
if read_snapshot &&
   { sh "$SELF/model.sh" closure --root "$root" --snapshot "$w/snapshot" --entry "$entry" --out "$w/closure" > "$w/output" 2> "$w/error" || [ -f "$w/closure/manifest.tsv" ]; };then
 if [ "$contract" = self-policy-tested ];then
  shasum -a 256 < "$w/snapshot" > "$w/hash";read -r digest rest < "$w/hash"
  printf 'identity\tsource-snapshot-sha256\t%s\n' "$digest" >> "$w/report"
 fi
 manifest=$w/closure/manifest.tsv
 shasum -a 256 < "$manifest" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\tworkflow-closure-sha256\t%s\n' "$digest" >> "$w/report"
 awk -F '\t' '$1=="workflow" {print $5}' "$manifest" > "$w/models"
 set -- "$manifest"
 while IFS= read -r model;do set -- "$@" "$w/closure/$model";done < "$w/models"
 awk -v contract="$contract" -v bundle="$w/closure" -v manifest="$manifest" -v release="$entry" \
  -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/self-tooling.awk" "$@" > "$w/rows" 2> "$w/error" || status=$?
 case "$status" in
  0)
   if ! awk -F '\t' -v expected="$expected" 'NF!=2 || $1=="" || $2=="" || seen[$1]++ {bad=1} END{exit bad || NR!=expected}' "$w/rows";then exit 2;fi
   tab=$(printf '\t')
   while IFS="$tab" read -r name message;do result pass "$name" "$message" -;done < "$w/rows";;
  1)result fail "$entry" "$(cat "$w/error")" 'restore the same-commit local publish and scan workflow plus their required strict host suite';;
  *)status=2;result blocked "$entry" "$(cat "$w/error")" 'restore the complete source-bound release graph';;
 esac
else
 status=2
 result blocked "$entry" 'the frozen release workflow graph could not be read' 'restore tracked readable release workflow sources'
fi
if [ -f "$w/snapshot" ] &&
   { ! sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current" || ! cmp -s "$w/snapshot" "$w/current"; };then
 status=2
 result blocked "$entry" 'release source changed during inspection' 'check an unchanged source snapshot'
fi
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
