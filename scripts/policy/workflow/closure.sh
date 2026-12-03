#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-closure-test.sh -- freeze all reachable local workflow source/models; remote calls require explicit trusted producer contracts.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
root=;snapshot=;entry=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--entry)entry=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -n "$entry" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || exit 2
out=$parent/$(basename "$out")
case "$out/" in "$root/"*)echo 'workflow-closure: output must be outside source root' >&2;exit 2;;esac
case "$entry" in .github/workflows/*.yml|.github/workflows/*.yaml);;*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-closure.XXXXXX");pending=;finished=0
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -rf "$pending"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
cp "$snapshot" "$w/snapshot"
sh "$SELF/../format.sh" validate "$w/snapshot"
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current"
cmp -s "$w/snapshot" "$w/current" || exit 2
hash_file() { shasum -a 256 < "$1" > "$w/hash";read -r digest rest < "$w/hash";[ "${#digest}" = 64 ] || exit 2;printf '%s' "$digest";}
snapshot_sha=$(hash_file "$w/snapshot")
entry_ep=$(printf '%s' "$entry" | sh "$SELF/../format.sh" encode)
mkdir -p "$w/publish/models" "$w/publish/sources"
cp "$w/snapshot" "$w/publish/snapshot.tsv"
printf 'schema\tshipyard-workflow-closure/v1\nidentity\tsnapshot-sha256\t%s\nidentity\tentry\t%s\n' "$snapshot_sha" "$entry_ep" > "$w/publish/manifest.tsv"
printf '%s\n' "$entry_ep" > "$w/pending"
: > "$w/seen";: > "$w/edges";number=0;gaps=0;tab=$(printf '\t')
while [ -s "$w/pending" ];do
 cp "$w/pending" "$w/batch";: > "$w/pending"
 while IFS= read -r path_ep;do
  if awk -v path="$path_ep" '$0==path {found=1} END {exit !found}' "$w/seen";then continue;fi
  number=$((number+1));name=$(printf '%08d' "$number")
  source_file=sources/$name.yml;model_file=models/$name.tsv
  sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$path_ep" "$w/publish/$source_file"
  source_sha=$(hash_file "$w/publish/$source_file")
  sh "$SELF/model.sh" read "$w/publish/$source_file" --revision "snapshot:$snapshot_sha" --out "$w/model"
  # spec: tests/policy-workflow-closure-test.sh -- Logical source identity is stable across staging directories and is bound by source_sha.
  awk -F '\t' -v path="$path_ep" '$1=="identity" && $2=="source-file" {print "identity\tsource-file\t" path;next} {print}' "$w/model" > "$w/publish/$model_file"
  rm "$w/model"
  awk -f "$SELF/../structured/validate.awk" "$w/publish/$model_file"
  model_sha=$(hash_file "$w/publish/$model_file")
  printf 'workflow\t%s\t%s\t%s\t%s\t%s\n' "$path_ep" "$source_sha" "$source_file" "$model_file" "$model_sha" >> "$w/publish/manifest.tsv"
  printf '%s\n' "$path_ep" >> "$w/seen"
  callable=1;[ "$path_ep" != "$entry_ep" ] || callable=0
  awk -v source="$path_ep" -v required_callable="$callable" -f "$SELF/calls.awk" "$w/publish/$model_file" > "$w/calls"
  while IFS="$tab" read -r kind job target line;do
   printf 'call\t%s\t%s\t%s\t%s\t%s\n' "$path_ep" "$job" "$kind" "$target" "$line" >> "$w/publish/manifest.tsv"
   case "$kind" in
    local)printf '%s\n' "$target" >> "$w/pending";printf '%s\t%s\n' "$path_ep" "$target" >> "$w/edges";;
    remote)printf 'gap\t%s\t%s\tremote-producer-contract\t%s\t%s\n' "$path_ep" "$job" "$target" "$line" >> "$w/publish/manifest.tsv";gaps=$((gaps+1));;
    *)exit 2;;
   esac
  done < "$w/calls"
 done < "$w/batch"
done
awk -F '\t' '
 function visit(node, i) {if(mark[node]==1) {print "workflow-closure: reusable workflow cycle" > "/dev/stderr";exit 2} if(mark[node]==2)return;mark[node]=1;for(i=0;i<count[node];i++)visit(edges[node,i]);mark[node]=2}
 {edges[$1,count[$1]++]=$2;nodes[$1]=1;nodes[$2]=1}
 END {for(node in nodes)visit(node)}' "$w/edges"
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/final"
cmp -s "$w/snapshot" "$w/final" || exit 2
printf 'end\t%s\n' "$(awk 'END {print NR-1}' "$w/publish/manifest.tsv")" >> "$w/publish/manifest.tsv"
pending=$(mktemp -d "$out.pending.XXXXXX")
cp -R "$w/publish/." "$pending/"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
[ "$gaps" = 0 ] || exit 2
