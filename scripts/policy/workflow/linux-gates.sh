#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-linux-gate-first-test.sh -- bind runner and prerequisite facts to frozen authored workflow bytes.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;snapshot=;repository=;out=;topology_only=0;contract=linux-gate-first
while [ $# -gt 0 ];do
 if [ "$1" = --topology-only ];then topology_only=1;shift;continue;fi
 [ $# -ge 2 ] || exit 2
 case "$1" in --contract)contract=$2;;--root)root=$2;;--snapshot)snapshot=$2;;--repo)repository=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
case "$contract:$topology_only" in linux-gate-first:0|linux-gate-first:1|notes-early:0|pins-early:0|version-linux-gate:0);;*)exit 2;;esac
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-linux-gate.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/source"
if [ -n "$snapshot" ];then cmp -s "$w/source" "$snapshot" || exit 2;fi
if [ -z "$repository" ];then
 repo_url=$(sh "$SELF/../git-read.sh" "$root" github-repository 2>/dev/null) || repo_url=
 case "$repo_url" in Mavergreen/*)repository=${repo_url#*/};;esac
fi
case "$repository" in *[!A-Za-z0-9_.-]*)exit 2;;esac
: > "$w/headers"
awk -F '\t' '$1=="subject" && $2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/ {print $2}' "$w/source" > "$w/paths"
status=0;subject=.;i=0
grandfather_file=$SELF/../../conventions-grandfathered
grandfather_present=0
: > "$w/grandfathered"
if [ -e "$grandfather_file" ] || [ -L "$grandfather_file" ];then
 [ -f "$grandfather_file" ] && [ ! -L "$grandfather_file" ] || exit 2
 cp "$grandfather_file" "$w/grandfathered"
 grandfather_present=1
fi
set -- "$w/headers" "$w/grandfathered"
while IFS= read -r path;do
 i=$((i+1));base=$w/workflow-$i
 if ! sh "$SELF/../freeze-input.sh" "$root" "$w/source" "$path" "$base.yml" --allow-candidate ||
    ! sh "$SELF/model.sh" read "$base.yml" --out "$base.model" ||
    ! sh "$SELF/../structured/bind-source.sh" "$base.model" "$base.yml" yaml ||
    ! sh "$SELF/macos-jobs.sh" --platforms "$base.yml" > "$w/runners";then
  status=2;subject=$path;break
 fi
 printf 'model\t%s\t%s\n' "$path" "$base.model" >> "$w/headers"
 SHIPYARD_WORKFLOW_PATH=$path awk -F '\t' '{print "platform\t" ENVIRON["SHIPYARD_WORKFLOW_PATH"] "\t" $0}' "$w/runners" >> "$w/headers"
 set -- "$@" "$base.model"
done < "$w/paths"
caller=;release=.github/workflows/release.yml;self_version=0
if [ "$contract" = version-linux-gate ];then
 if [ -f "$root/MavericksShipyardConfig.cmake" ] && [ ! -L "$root/MavericksShipyardConfig.cmake" ];then
  self_version=1
  for helper in release-version.sh check-release-version.sh;do
   if ! sh "$SELF/../freeze-input.sh" "$root" "$w/source" "scripts/$helper" "$w/$helper" ||
      ! cmp -s "$w/$helper" "$SELF/../../$helper";then self_version=0;fi
  done
 fi
fi
if [ "$status" = 0 ] && [ "$contract" != linux-gate-first ];then
 tab=$(printf '\t')
 awk -F '\t' '$1=="model" {print $2 "\t" $3}' "$w/headers" > "$w/models"
 if [ "$contract" = pins-early ];then
  : > "$w/callers"
  while IFS="$tab" read -r path model;do
   if ! awk -v inspect=discover -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" \
      -f "$SELF/repackage-caller.awk" "$model" > "$w/roles";then status=2;subject=$path;break;fi
   if [ -s "$w/roles" ];then printf '%s\t%s\n' "$path" "$model" >> "$w/callers";fi
  done < "$w/models"
  if [ "$status" = 0 ] && [ -s "$w/callers" ];then
   if ! awk -F '\t' '
    $1==".github/workflows/repackage-on-ingredient-bump.yml" {canonical=$0}
    {count++;only=$0}
    END{if(canonical!="")print canonical;else if(count==1)print only;else exit 2}
   ' "$w/callers" > "$w/caller";then status=2
   else
    IFS="$tab" read -r caller_path caller_model < "$w/caller"
    caller=$(printf '%s' "$caller_path" | sh "$SELF/../format.sh" decode)
    if awk -v inspect=caller -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" \
       -f "$SELF/repackage-caller.awk" "$caller_model" > "$w/target";then
     IFS="$tab" read -r release_file dispatch_key < "$w/target"
     release=.github/workflows/$release_file
    else status=2;subject=$caller_path;fi
   fi
  fi
 fi
 if [ "$status" = 0 ];then
  while IFS="$tab" read -r path model;do
   SHIPYARD_SELF_VERSION=$self_version SHIPYARD_EARLY_CALLER=$caller awk -v contract="$contract" -f "$SELF/../structured/json-library.awk" \
      -f "$SELF/expressions.awk" -f "$SELF/linux-early-steps.awk" -f "$SELF/version-linux-steps.awk" "$model" > "$w/roles" || { status=2;subject=$path;break; }
   SHIPYARD_WORKFLOW_PATH=$path awk -F '\t' '$1=="early" {print "early\t" ENVIRON["SHIPYARD_WORKFLOW_PATH"] "\t" $2}' "$w/roles" >> "$w/headers"
  done < "$w/models"
 fi
fi
if [ "$status" = 0 ];then
 SHIPYARD_LINUX_GATE_REPO=$repository SHIPYARD_EARLY_CALLER=$caller SHIPYARD_EARLY_RELEASE=$release \
  awk -v contract="$contract" -v topology_only="$topology_only" -v headers="$w/headers" -v grandfathering="$w/grandfathered" \
  -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/linux-gates.awk" "$@" > "$w/raw" || status=$?
 if ! awk -F '\t' '
  $1=="result" && NF==6 && !done {print;n++;next}
  $1=="complete" && NF==2 && !done && $2==n {done=1;next}
  {bad=1}
  END{exit bad || !done || !n ? 2 : 0}
 ' "$w/raw" > "$w/rows";then status=2;: > "$w/rows";fi
fi
grandfather_unchanged() {
 if [ "$grandfather_present" = 1 ];then
  [ -f "$grandfather_file" ] && [ ! -L "$grandfather_file" ] && cmp -s "$w/grandfathered" "$grandfather_file"
 else [ ! -e "$grandfather_file" ] && [ ! -L "$grandfather_file" ];fi
}
if ! sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current" || ! cmp -s "$w/source" "$w/current" || ! grandfather_unchanged;then
 status=2;subject=.;: > "$w/rows"
fi
if [ "$status" = 2 ] && { [ "$subject" != . ] || [ ! -s "$w/rows" ]; };then
 printf 'result\t%s\tblocked\t%s\tcomplete frozen workflow coverage is unavailable\trestore regular supported workflows and runner facts\n' "$contract" "$subject" > "$w/rows"
fi
shasum -a 256 < "$w/source" > "$w/hash";read -r source_sha rest < "$w/hash"
shasum -a 256 < "$w/grandfathered" > "$w/hash";read -r grandfather_sha rest < "$w/hash"
printf 'schema\tshipyard-policy/v1\nidentity\tworkflow-snapshot-sha256\t%s\nidentity\tgrandfathered-sha256\t%s\n' "$source_sha" "$grandfather_sha" > "$w/report"
LC_ALL=C sort "$w/rows" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR+2}' "$w/rows")" >> "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
