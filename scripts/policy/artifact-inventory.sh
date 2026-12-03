#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-artifact-inventory-test.sh -- measure the complete source-planned set of distribution files; saved measurements must revalidate against current bytes and modes.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
root=;plan=;dist=;out=;expected=;phase=final
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--plan)plan=$2;;--dist)dist=$2;;--out)out=$2;;--expected)expected=$2;;--phase)phase=$2;;*)exit 2;;esac
 shift 2
done
case "$phase" in before-sign|final);;*)exit 2;;esac
[ -d "$root" ] && [ -f "$plan" ] && [ -d "$dist" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
[ -z "$expected" ] || { [ -f "$expected" ] && [ ! -L "$expected" ]; } || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || exit 2
dist=$(CDPATH='' cd "$dist" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*|"$dist/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-inventory.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
fail() { printf 'artifact-inventory: %s\n' "$1" >&2;exit 2; }
sha() { shasum -a 256 < "$1" > "$w/hash" || exit 2;read -r digest rest < "$w/hash" || exit 2;printf '%s\n' "$digest"; }
regular_outputs() { sh "$SELF/regular-output-tree.sh" "$dist"; }
cp "$plan" "$w/plan"
[ -z "$expected" ] || cp "$expected" "$w/expected"
# spec: tests/policy-artifact-phase-test.sh -- unsigned measurement uses the complete source-owned phase request and retains its deferred intent binding.
planned_inventory() {
 if [ "$phase" = before-sign ];then
  sh "$SELF/release-phase-inventory.sh" --root "$root" --plan "$w/plan" --phase before-sign --out "$1"
 else
  sh "$SELF/release-inventory.sh" --root "$root" --plan "$w/plan" --out "$1"
 fi
}
planned_inventory "$w/planned" || exit 2
regular_outputs || fail 'distribution contains a link or unsupported file type'
sh "$SELF/snapshot.sh" --tree --root "$dist" --out "$w/dist" || exit 2
awk -F '\t' -v phase="$phase" '
 BEGIN{OFS="\t"}
 FILENAME==ARGV[1] {if($1=="subject" && (phase!="before-sign" || $6=="selected")) {role[$4]=$2;kind[$4]=$3;target[$4]=$5;order[++n]=$4};next}
 $1=="subject" {if($3!="file" || !($2 in role) || seen[$2]++)bad=1;mode[$2]=$4;digest[$2]=$5}
 END{for(i=1;i<=n;i++) {p=order[i];if(!seen[p])bad=1;print "artifact",role[p],kind[p],p,target[p],mode[p],digest[p]};exit (bad || !n) ? 2 : 0}
' "$w/planned" "$w/dist" > "$w/artifacts" || fail 'distribution differs from source-planned artifact subjects'
inventory_schema=shipyard-artifact-inventory/v1
[ "$phase" != before-sign ] || inventory_schema=shipyard-artifact-inventory-before-sign/v1
printf 'schema\t%s\n' "$inventory_schema" > "$w/inventory"
awk -F '\t' '$1=="identity" {print}' "$w/planned" >> "$w/inventory"
printf 'identity\texpected-inventory-sha256\t%s\nidentity\tdist-content-sha256\t%s\n' "$(sha "$w/planned")" "$(sha "$w/dist")" >> "$w/inventory"
cat "$w/artifacts" >> "$w/inventory"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/inventory")" >> "$w/inventory"
regular_outputs || fail 'distribution file types changed during measurement'
sh "$SELF/snapshot.sh" --tree --root "$dist" --out "$w/after" || exit 2
cmp -s "$w/dist" "$w/after" || fail 'distribution bytes or file modes changed during measurement'
planned_inventory "$w/replanned" || exit 2
cmp -s "$w/planned" "$w/replanned" || fail 'expected release inventory changed during measurement'
[ -z "$expected" ] || cmp -s "$w/expected" "$w/inventory" || fail 'saved artifact inventory does not match current release subjects'
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/inventory" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
