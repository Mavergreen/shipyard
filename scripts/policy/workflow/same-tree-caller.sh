#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-same-tree-caller-test.sh -- certify authored reuse wiring from a complete frozen local workflow closure.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;snapshot=;entry=;closure=;contracts=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--entry)entry=$2;;--closure)closure=$2;;--contracts)contracts=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -d "$closure" ] && [ -n "$entry" ] && [ -n "$contracts" ] &&
 [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/same-tree-caller.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
code=$(sh "$SELF/../code-digest.sh")
cp "$snapshot" "$w/source"
sh "$SELF/validate-closure.sh" --root "$root" --snapshot "$w/source" --entry "$entry" --closure "$closure" --out "$w/verified"
sh "$SELF/graph-bindings.sh" --root "$root" --snapshot "$w/source" --entry "$entry" --closure "$w/verified" --contracts "$contracts" --out "$w/bindings"
manifest=$w/verified/manifest.tsv
awk -F '\t' '$1=="workflow" {print $5}' "$manifest" > "$w/models"
set -- "$manifest" "$w/bindings"
while IFS= read -r model;do set -- "$@" "$w/verified/$model";done < "$w/models"
rc=0
awk -v manifest="$manifest" -v bindings="$w/bindings" -v bundle="$w/verified" -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" \
 -f "$SELF/matrix-library.awk" -f "$SELF/same-tree-caller.awk" "$@" > "$w/rows" || rc=$?
case "$rc" in 0|1);;*)exit 2;;esac
[ -s "$w/rows" ] || exit 2
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current"
cmp -s "$w/source" "$w/current" || exit 2
[ "$code" = "$(sh "$SELF/../code-digest.sh")" ] || exit 2
shasum -a 256 < "$manifest" > "$w/hash";read -r source_sha rest < "$w/hash"
shasum -a 256 < "$w/bindings" > "$w/hash";read -r bindings_sha rest < "$w/hash"
subject=$(printf '%s' "$entry" | sh "$SELF/../format.sh" encode)
printf 'schema\tshipyard-policy/v1\nidentity\tworkflow-closure-sha256\t%s\nidentity\toperation-bindings-sha256\t%s\nidentity\tpolicy-code-sha256\t%s\n' "$source_sha" "$bindings_sha" "$code" > "$w/report"
awk -F '\t' -v subject="$subject" '{print "result\tsame-tree-reuse\t" $1 "\t" subject "\t" $2 "\t" ($1=="pass"?"-":"bind the shared reuse action and require every reviewed build job")} END{print "end\t" NR+3}' "$w/rows" >> "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$rc"
