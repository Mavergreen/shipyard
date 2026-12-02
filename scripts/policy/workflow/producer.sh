#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-trusted-producer-test.sh -- only built-in versioned source contracts can establish producer source identity; source is never executed.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
root=;snapshot=;contract=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--contract)contract=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
case "$contract" in required-gate/v1)catalog=$SELF/../producers/required-gate-v1.tsv;;*)exit 2;;esac
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/trusted-producer.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
cp "$snapshot" "$w/snapshot";cp "$catalog" "$w/catalog"
code=$(sh "$SELF/../code-digest.sh") || exit 2
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current"
cmp -s "$w/snapshot" "$w/current" || exit 2
awk -F '\t' '
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-producer-sources/v1")bad=1;next}
 {if(done)bad=1;if($1=="end") {if(NF!=2 || $2!=n || $2!~/^[0-9]+$/)bad=1;done=1;next};n++
  if($1=="identity") {if(NF!=3 || $2!="contract" || $3!="required-gate/v1" || identity++)bad=1}
  else if($1=="source") {if(NF!=3 || $2!~/^[.A-Za-z0-9_\/-]+$/ || $2~/^\/|(^|\/)\.\.?($|\/)|\/\// || seen[$2]++ || length($3)!=64 || $3!~/^[a-f0-9]+$/)bad=1;print $2 "\t" $3;sources++}
  else bad=1
 } END{if(bad || identity!=1 || sources!=9 || !done)exit 2}' "$w/catalog" > "$w/files" || exit 2
printf 'schema\tshipyard-trusted-producer/v1\nidentity\tcontract\t%s\nidentity\tscope\tregistered-source-match\nidentity\tpolicy-code-sha256\t%s\n' "$contract" "$code" > "$w/report"
for kind in snapshot catalog;do
 shasum -a 256 < "$w/$kind" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\t%s-sha256\t%s\n' "$kind" "$digest" >> "$w/report"
done
tab=$(printf '\t')
while IFS="$tab" read -r file expected;do
 parent_path=$root;remaining=$file
 while [ "${remaining#*/}" != "$remaining" ];do
  parent_path=$parent_path/${remaining%%/*};remaining=${remaining#*/}
  [ ! -L "$parent_path" ] || { echo 'trusted-producer: linked source ancestry changes action-relative resolution' >&2;exit 2; }
 done
 sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$file" "$w/source" || exit 2
 shasum -a 256 < "$w/source" > "$w/hash";read -r actual rest < "$w/hash"
 [ "$actual" = "$expected" ] || { echo "trusted-producer: source differs from registered $contract: $file" >&2;exit 2; }
 printf 'source\t%s\t%s\n' "$file" "$actual" >> "$w/report";rm "$w/source"
done < "$w/files"
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/after";cmp -s "$w/snapshot" "$w/after" || exit 2
[ "$code" = "$(sh "$SELF/../code-digest.sh")" ] || exit 2
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
