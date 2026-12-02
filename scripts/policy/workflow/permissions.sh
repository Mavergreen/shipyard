#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-permissions-test.sh -- complete requested-permission graph from a rederived local closure; no runtime credential proof is asserted.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
root=;snapshot=;entry=;closure=;defaults=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--entry)entry=$2;;--closure)closure=$2;;--defaults)defaults=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -d "$closure" ] && [ -n "$entry" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-permissions.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
code=$(sh "$SELF/../code-digest.sh") || exit 2
cp "$snapshot" "$w/snapshot"
sh "$SELF/validate-closure.sh" --root "$root" --snapshot "$w/snapshot" --entry "$entry" --closure "$closure" --out "$w/verified" || exit 2
default_model=/dev/null;have_defaults=0;default_sha=-
if [ -n "$defaults" ];then
 [ -f "$defaults" ] && cp "$defaults" "$w/defaults.json" || exit 2
 sh "$SELF/../structured/read.sh" read-json "$w/defaults.json" --out "$w/defaults.model" || exit 2
 default_model=$w/defaults.model;have_defaults=1
 shasum -a 256 < "$w/defaults.json" > "$w/hash";read -r default_sha rest < "$w/hash"
fi
awk -F '\t' '$1=="workflow" {print $5}' "$w/verified/manifest.tsv" > "$w/models"
set -- "$SELF/permissions.tsv" "$w/verified/manifest.tsv" "$default_model"
while IFS= read -r model;do set -- "$@" "$w/verified/$model";done < "$w/models"
rc=0
SHIPYARD_PERM_REGISTRY=$SELF/permissions.tsv SHIPYARD_PERM_MANIFEST=$w/verified/manifest.tsv SHIPYARD_PERM_DEFAULTS=$default_model SHIPYARD_PERM_BUNDLE=$w/verified SHIPYARD_PERM_HAVE_DEFAULTS=$have_defaults \
 awk -f "$SELF/permissions.awk" "$@" > "$w/rows" || rc=$?
case "$rc" in 0|1);;*)exit 2;;esac
[ -s "$w/rows" ] || exit 2
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current" || exit 2
cmp -s "$w/snapshot" "$w/current" || exit 2
[ "$code" = "$(sh "$SELF/../code-digest.sh")" ] || exit 2
shasum -a 256 < "$w/verified/manifest.tsv" > "$w/hash";read -r closure_sha rest < "$w/hash"
printf 'schema\tshipyard-workflow-permissions/v1\nidentity\tscope\trequested-permission-ceilings\nidentity\tclosure-sha256\t%s\nidentity\tdefaults-sha256\t%s\nidentity\tpolicy-code-sha256\t%s\n' "$closure_sha" "$default_sha" "$code" > "$w/report"
cat "$w/rows" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
exit "$rc"
