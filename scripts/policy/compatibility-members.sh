#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-compatibility-packed-test.sh -- expand validated containers with existing readers, independently enumerate native files, and reconcile every slice with conformance before constructing complete strict subjects.
set -eu
[ $# = 5 ] || exit 2
inventory=$1;facts=$2;dist=$3;root=$4;out=$5
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$(CDPATH='' cd "$SELF/.." && pwd -P)
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mkdir "$out" "$out/roots"
trap 'rc=$?;[ "$rc" = 0 ] || rm -rf "$out";exit "$rc"' EXIT
encode() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
sha() { shasum -a 256 < "$1" > "$out/hash" || exit 2;read -r digest rest < "$out/hash" || exit 2;printf '%s\n' "$digest"; }
tab=$(printf '\t')
awk -F '\t' '$1=="artifact" {
 if($3!~/^(program|package|standalone|feed|notes|build-info|data)$/)bad=1
 if($3~/^(program|package|standalone)$/){if($5!~/^(x86_64|arm64|universal)$/)bad=1;n++}
 print $2 "\t" $3 "\t" $4 "\t" $5
} END{if(!bad && !n)print "compatibility-members: no program or container compatibility subjects were declared" > "/dev/stderr";exit bad || !n ? 2 : 0}' "$inventory" > "$out/assets" || exit 2
: > "$out/programs.tsv";: > "$out/trees.tsv";: > "$out/actual-facts"
while IFS="$tab" read -r role kind asset target;do
 prefix=;root_kind=tree
 case "$kind" in
  program|feed|notes|build-info|data)member_root=$dist;printf '%s\n' "$asset" > "$out/files";;
  package)
   member_root=$out/roots/$role;root_kind=volume
   sh "$scripts/pkg_read.sh" volume "$dist/$asset" "$member_root" > "$out/$role.reader.log" 2>&1 || { cat "$out/$role.reader.log" >&2;exit 2; };;
  standalone)
   member_root=$out/roots/$role
   sh "$scripts/check-standalone-archive.sh" --repo "$root" --defer-unused --extract-out "$member_root" "$dist/$asset" > "$out/$role.reader.log" 2>&1 || { cat "$out/$role.reader.log" >&2;exit 2; }
   prefix=${asset%-macos-*.tar.gz}/;;
 esac
 if [ "$kind" = package ] || [ "$kind" = standalone ];then
  sh "$SELF/snapshot.sh" --tree --root "$member_root" --out "$out/$role.tree" || exit 2
  tree_digest=$(sha "$out/$role.tree") || exit 2
  printf '%s\t%s\n' "$role" "$tree_digest" >> "$out/trees.tsv"
  (cd "$member_root" && find . -type f -print) > "$out/found" || exit 2
  LC_ALL=C sed 's|^./||' "$out/found" | LC_ALL=C sort > "$out/files"
 fi
 while IFS= read -r member;do
  rc=0
  sh "$scripts/macho-slices.sh" --require-readable "$member_root/$member" > "$out/slices" || rc=$?
  case "$rc" in 0);;1)[ "$kind" != program ] || exit 2;continue;;4)exit 4;;*)exit 2;;esac
  case "$kind" in
   program|package|standalone);;
   *)echo "compatibility-members: native image $asset is declared as $kind; declare a measured program" >&2;exit 2;;
  esac
  [ -s "$out/slices" ] || exit 2
  member_digest=$(sha "$member_root/$member")
  legacy_path=$(printf '%s' "$prefix$member" | sed -e 's/%/%25/g' -e 's/ /%20/g')
  while read -r arch filetype minimum sdk;do
   printf 'macho %s %s %s %s %s %s %s\n' "$asset" "$legacy_path" "$arch" "$filetype" "$minimum" "$sdk" "$member_digest" >> "$out/actual-facts"
  done < "$out/slices"
  if [ "$kind" = program ];then id=$role;else
   printf '%s\t%s' "$role" "$member" > "$out/member-key"
   id=member-$(sha "$out/member-key")
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$role" "$kind" "$asset" "$(encode "$member")" "$target" "$root_kind" "$member_digest" >> "$out/programs.tsv"
 done < "$out/files"
done < "$out/assets"
# spec: scripts/artifact-facts.sh -- compare its existing path codec verbatim, avoiding a second decoder and preserving literal percent sequences.
awk '$1=="macho" {print}' "$facts" | LC_ALL=C sort > "$out/expected-facts"
LC_ALL=C sort "$out/actual-facts" > "$out/sorted-facts"
cmp -s "$out/expected-facts" "$out/sorted-facts" || { echo 'compatibility-members: complete native inventory differs from conformance' >&2;exit 2; }
[ -s "$out/programs.tsv" ] || { echo 'compatibility-members: no native compatibility subjects were discovered' >&2;exit 2; }
awk -F '\t' 'NF!=8 || seen[$1]++ {bad=1} END{exit bad || !NR ? 2 : 0}' "$out/programs.tsv" || exit 2
