#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-inputs-test.sh -- verify recursive typed input bindings in a rederived closure; unavailable producer contexts block.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
root=;snapshot=;entry=;closure=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--entry)entry=$2;;--closure)closure=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -d "$closure" ] && [ -n "$entry" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-input-contracts.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
code=$(sh "$SELF/../code-digest.sh") || exit 2
cp "$snapshot" "$w/snapshot"
sh "$SELF/validate-closure.sh" --root "$root" --snapshot "$w/snapshot" --entry "$entry" --closure "$closure" --out "$w/verified" || exit 2
awk -F '\t' '$1=="workflow" {print $5}' "$w/verified/manifest.tsv" > "$w/models"
set -- "$w/verified/manifest.tsv"
while IFS= read -r model;do set -- "$@" "$w/verified/$model";done < "$w/models"
rc=0
SHIPYARD_INPUT_MANIFEST=$w/verified/manifest.tsv SHIPYARD_INPUT_BUNDLE=$w/verified \
 awk -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/input-library.awk" -f "$SELF/call-inputs.awk" "$@" > "$w/rows" || rc=$?
case "$rc" in 0|1);;*)exit 2;;esac
[ -s "$w/rows" ] || exit 2
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current" || exit 2
cmp -s "$w/snapshot" "$w/current" || exit 2
[ "$code" = "$(sh "$SELF/../code-digest.sh")" ] || exit 2
shasum -a 256 < "$w/verified/manifest.tsv" > "$w/hash";read -r closure_sha rest < "$w/hash"
printf 'schema\tshipyard-workflow-inputs/v1\nidentity\tscope\trecursive-call-input-bindings\nidentity\tclosure-sha256\t%s\nidentity\tpolicy-code-sha256\t%s\n' "$closure_sha" "$code" > "$w/report"
cat "$w/rows" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
exit "$rc"
