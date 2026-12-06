#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-release-model-test.sh -- classify authored publication intent from the actual shared version route and typed triggers.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;snapshot=;out=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P)
out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-release-model.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
workflow=.github/workflows/release.yml
status=0
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
result() {
 case "$1" in pass|not-applicable)status=0;;fail)status=1;;blocked)status=2;;*)exit 2;;esac
 printf 'schema\tshipyard-policy/v1\nresult\trelease-model-declared\t%s\t%s\t%s\t%s\nend\t1\n' \
  "$1" "$workflow" "$(field "$2")" "$(field "$3")" > "$w/report"
}
cannot_verify() {
 result blocked "$1" 'bind the required version job and shared publisher to the same release decision'
}
trigger_failure() {
 result fail "$1" 'declare the source event filters and exact version decision for this release model'
}
selected() {
 awk -F '\t' -v path="$1" '$1=="subject" && $2==path {found=1} END{exit !found}' "$snapshot"
}
applicable() {
 sh "$SELF/model.sh" applicable --model "$w/model" --event "$1" --ref "$2" --base-ref "$3" \
  --default-ref refs/heads/main > "$w/applicable" || return 2
 awk -F '\t' '
  $1=="applicable" {answer=$2;count++}
  END{if(count!=1 || answer!~/^(yes|no)$/)exit 2;print answer}
 ' "$w/applicable"
}
verify() {
 sh "$SELF/../format.sh" validate "$snapshot" || return 2
 if selected .github/workflows/release.yaml;then
  cannot_verify 'the typed version route expects one canonical release.yml workflow';return
 fi
 if ! selected "$workflow";then
  result not-applicable 'no authored release workflow was selected' -;return
 fi
 sh "$SELF/../freeze-input.sh" "$root" "$snapshot" "$workflow" "$w/release" &&
  sh "$SELF/model.sh" read "$w/release" --out "$w/model" &&
  sh "$SELF/../structured/bind-source.sh" "$w/model" "$w/release" yaml || return 2
 awk -F '\t' '
  $1=="scalar" && $2~/^[$]\/jobs\/[A-Za-z_][A-Za-z_0-9_-]*\/uses$/ && $3=="string" &&
   (tolower($4)~/^mavergreen\/shipyard\/[.]github\/workflows\/publish-release[.]ya?ml@v1([.][0-9]+[.][0-9]+)?$/ ||
    $4~/^[.]\/[.]github\/workflows\/publish-release[.]ya?ml$/) {split($2,p,"/");print p[3]}
 ' "$w/model" > "$w/publishers" || return 2
 if [ ! -s "$w/publishers" ];then
  cannot_verify 'no shared publisher in the authored release workflow could be bound to a version decision';return
 fi
 code=0
 sh "$SELF/linux-gates.sh" --root "$root" --snapshot "$snapshot" --contract version-linux-gate --out "$w/gate" || code=$?
 case "$code" in
  0);;
  1)result fail 'the selected version decision is not consumed by publication' 'require the shared publisher to read the same tag and decision from the version job';return;;
  2)return 2;;
  *)return 2;;
 esac
 sh "$SELF/../format.sh" validate "$w/gate" || return 2
 shasum -a 256 < "$snapshot" > "$w/digest" || return 2
 read -r source_digest remainder < "$w/digest" || return 2
 model=$(awk -F '\t' -v source="$source_digest" -v workflow="$workflow" '
  FILENAME==ARGV[1] {expected[workflow ":" $1]++;next}
  $1=="identity" && $2=="workflow-snapshot-sha256" && $3==source {bound++}
  $1=="identity" && $2=="version-publish-policy" {policy=$3;policies++}
  $1=="identity" && $2=="version-publish-product" && $3~/^[A-Za-z0-9_-]+$/ {products++}
  $1=="result" && $2=="version-linux-gate" && $3=="pass" && ($4 in expected) {expected[$4]--}
  END {
   for(publisher in expected)if(expected[publisher]!=0)bad=1
   if(bad || bound!=1 || policies!=1 || products!=1 || policy!~/^(shipping|main-dispatch|untagged-port|packaged-(manual|reconcile))$/)exit 2
   print policy
  }
 ' "$w/publishers" "$w/gate") || return 2
 code=0;description=$(awk -f "$SELF/no-tag-trigger.awk" "$w/model") || code=$?
 case "$code" in 0);;1)trigger_failure "$description";return;;*)return 2;;esac
 if [ "$model" = shipping ];then
  if ! awk -F '\t' '
   $2=="$/on" && $1=="map" {mapping++}
   $2~/^[$]\/on\/[^\/]+$/ {if($2!="$/on/push")bad=1;events++}
   $2~/^[$]\/on\/push\/[^\/]+$/ {if($2!="$/on/push/branches" || $1!="list")bad=1;filters++}
   $2~/^[$]\/on\/push\/branches\/[^\/]+$/ {if($2!="$/on/push/branches/0" || $3!="string" || $4!="main")bad=1;branches++}
   END{exit bad || mapping!=1 || events!=1 || filters!=1 || branches!=1}
  ' "$w/model";then
   trigger_failure 'the shared shipping decision requires a release workflow triggered only by pushes to main';return
  fi
  result pass 'auto-cut on main using the shared shipping decision' -;return
 fi
 if ! awk -F '\t' '
  $2=="$/on" && $1=="map" {mapping++}
  $2~/^[$]\/on\/[^\/]+$/ {
   if($2!~/^[$]\/on\/(push|pull_request|workflow_dispatch)$/)bad=1
   events++
  }
  END{exit bad || mapping!=1 || events!=3}
 ' "$w/model";then
  trigger_failure 'the version route requires push, pull_request, and workflow_dispatch';return
 fi
 push=$(applicable push refs/heads/main '') &&
 pull=$(applicable pull_request refs/pull/1/merge refs/heads/main) &&
 dispatch=$(applicable workflow_dispatch refs/heads/main '') || return 2
 if [ "$push:$pull:$dispatch" != yes:yes:yes ];then
  trigger_failure 'push, pull_request, and workflow_dispatch must reach the version gate for main';return
 fi
 case "$model" in
  main-dispatch)result pass 'deliberate publish from an explicit main workflow dispatch' -;;
  untagged-port)result pass 'auto-cut on main for an unminted port tag or an explicit local release' -;;
  packaged-manual|packaged-reconcile)
   topic_dispatch=$(applicable workflow_dispatch refs/heads/topic '') || return 2
   if [ "$topic_dispatch" != yes ];then
    trigger_failure 'the packaged version decision must reach the version gate on an explicit branch dispatch';return
   fi
   description='packaged shipping and explicit local dispatch including other branches'
   [ "$model" != packaged-reconcile ] || description="$description, with repository-bound reconciliation ingress"
   result pass "$description" -;;
 esac
}
if ! verify;then cannot_verify 'the authored version decision or release event coverage cannot be verified';fi
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
