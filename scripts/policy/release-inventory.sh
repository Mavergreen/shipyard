#!/bin/sh
# platform: host-agnostic
# spec: tests/release-inventory-test.sh -- derive expected artifact subjects from frozen source declarations and the existing release decision.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
root=;plan=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--plan)plan=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$plan" ] && [ ! -L "$plan" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || exit 2
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/release-inventory.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
fail() { printf 'release-inventory: %s\n' "$1" >&2;exit 2; }
sha() { shasum -a 256 < "$1" > "$w/hash" || exit 2;read -r digest rest < "$w/hash" || exit 2;printf '%s\n' "$digest"; }
cp "$plan" "$w/plan"
sh "$SELF/release-plan-format.sh" "$w/plan" || exit 2
value() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$w/plan"; }
code=$(sh "$SELF/code-digest.sh") || exit 2
helpers=$(sh "$SELF/helper-digest.sh") || exit 2
[ "$code" = "$(value policy-code-sha256)" ] && [ "$helpers" = "$(value helper-tree-sha256)" ] || fail 'release plan belongs to another implementation'
sh "$SELF/snapshot.sh" --root "$root" --out "$w/source" || exit 2
[ "$(sha "$w/source")" = "$(value source-snapshot-sha256)" ] || fail 'source changed since release planning'
sh "$SELF/freeze-input.sh" "$root" "$w/source" release-artifacts.tsv "$w/declarations" || fail 'source-bound release-artifacts.tsv is required'
product=$(value product);version=$(value version);package=$(value package)
LC_ALL=C awk -F '\t' -v product="$product" -v version="$version" -v package="$package" '
 BEGIN{OFS="\t"}
 /^#/ || NF==0 {next}
 {
  if(NF!=4 || $1!~/^[a-z][a-z0-9-]*$/ || roles[$1]++ || $2!~/^(package|standalone|feed|notes|build-info|program|data)$/ || $4!~/^(x86_64|arm64|universal|-)$/)bad=1
  path=$3;gsub(/[{]product[}]/,product,path);gsub(/[{]version[}]/,version,path)
  if(path=="" || path!~/^[A-Za-z0-9._+\/ -]+$/ || path~/^\// || path~/(^|\/)\.\.?($|\/)/ || path~/\/\// || path~/\/$/ || paths[path]++)bad=1
  if($2=="package") {packages++;if(path!~/[.]pkg$/)bad=1}
  if($2=="standalone" && path!~/[.]tar[.]gz$/)bad=1
  if($2=="feed" && path!~/[.]xml$/)bad=1
  print "subject",$1,$2,path,$4;n++
 }
 END{if(!n || (package=="true" && !packages) || (package=="false" && packages))bad=1;exit bad ? 2 : 0}
' "$w/declarations" > "$w/subjects" || fail 'invalid or incomplete expected release inventory'
printf 'schema\tshipyard-release-inventory/v1\n' > "$w/inventory"
identity() { printf 'identity\t%s\t%s\n' "$1" "$2" >> "$w/inventory"; }
identity product "$product";identity repository "$(value repository)";identity version "$version"
identity release-plan-sha256 "$(sha "$w/plan")";identity source-snapshot-sha256 "$(sha "$w/source")"
identity declarations-sha256 "$(sha "$w/declarations")";identity policy-code-sha256 "$code";identity helper-tree-sha256 "$helpers"
identity execution-authority none
cat "$w/subjects" >> "$w/inventory"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/inventory")" >> "$w/inventory"
sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || exit 2
cmp -s "$w/source" "$w/after" && [ "$code" = "$(sh "$SELF/code-digest.sh")" ] && [ "$helpers" = "$(sh "$SELF/helper-digest.sh")" ] || fail 'release inputs changed during inventory planning'
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/inventory" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
