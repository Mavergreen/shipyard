#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-capabilities-test.sh -- source-bound direct workflow requirements are declarations; live observations and runtime proof remain separate.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
root=;snapshot=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-capabilities.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
cp "$snapshot" "$w/snapshot"
sh "$SELF/../format.sh" validate "$w/snapshot"
code=$(sh "$SELF/../code-digest.sh")
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current";cmp -s "$w/snapshot" "$w/current" || exit 2
awk -F '\t' '$1=="subject" && $2~/^[.]github\/workflows\/[^\/]+[.](yml|yaml)$/ {if($3!="file")exit 2;print $2}' "$w/snapshot" > "$w/workflows" || exit 2
: > "$w/topology";: > "$w/requirements";number=0
while IFS= read -r path;do
 number=$((number+1));model=$w/model-$number
 sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$path" "$w/source"
 sh "$SELF/model.sh" read "$w/source" --out "$model"
 stage=$(awk -v stage=topology -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/capabilities.awk" "$model") || exit 2
 printf 'workflow\t%s\t%s\t%s\n' "$path" "$model" "$stage" >> "$w/topology"
 CAP_SOURCE=$path awk -v required_callable=0 -f "$SELF/calls.awk" "$model" > "$w/calls" || exit 2
 CAP_SOURCE=$path awk -F '\t' '$1=="local" {print "call\t" ENVIRON["CAP_SOURCE"] "\t" $3}' "$w/calls" >> "$w/topology"
 rm "$w/source"
done < "$w/workflows"
awk -f "$SELF/capability-reachability.awk" "$w/topology" > "$w/reachable" || exit 2
tab=$(printf '\t')
while IFS="$tab" read -r model callable;do
 awk -v required_callable="$callable" -f "$SELF/calls.awk" "$model" > "$w/validated-calls" || exit 2
 awk -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/capabilities.awk" "$model" >> "$w/requirements" || exit 2
done < "$w/reachable"
sort -u "$w/requirements" > "$w/unique"
shasum -a 256 < "$w/snapshot" > "$w/hash";read -r source rest < "$w/hash"
printf 'schema\tshipyard-workflow-capabilities/v1\nidentity\tscope\tdirect-workflow-declarations\nidentity\tsnapshot-sha256\t%s\nidentity\tpolicy-code-sha256\t%s\n' "$source" "$code" > "$w/report"
cat "$w/unique" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/after";cmp -s "$w/snapshot" "$w/after" || exit 2
[ "$code" = "$(sh "$SELF/../code-digest.sh")" ] || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
