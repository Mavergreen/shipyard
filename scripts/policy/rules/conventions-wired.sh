#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-conventions-wired-test.sh -- check mandatory family conventions wiring on the same pull request source.
set -eu
[ "${1-}" = conventions-wired ] || exit 2
shift
root=;snapshot=;kind=auto
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
case "$kind" in auto|product|non-product);;*)exit 2;;esac
[ -d "$root" ] && [ -r "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
result() {
 printf 'schema\tshipyard-policy/v1\nresult\tconventions-wired\t%s\t.github/workflows\t%s\t%s\nend\t1\n' "$1" "$2" "$3"
}
tracked() {
 awk -F '\t' -v wanted="$1" '$1=="subject" && $2==wanted && $7=="tracked" {found=1} END{exit !found}' "$snapshot"
}
self=0
if tracked MavericksShipyardConfig.cmake;then self=1;fi
repository=
if [ "$self" = 0 ] && tracked .github/workflows/release.yml;then
 repository=$(sh "$SELF/git-read.sh" "$root" github-repository 2>/dev/null) || repository=
 case "$repository" in
  [Mm][Aa][Vv][Ee][Rr][Gg][Rr][Ee][Ee][Nn]/*);;
  *)repository=;;
 esac
fi
if [ "$self" = 0 ] && [ -z "$repository" ];then
 result not-applicable 'no identified Shipyard product release workflow' '-';exit 0
fi
if ! tracked .github/workflows/release.yml;then
 result fail 'the conventions gate would exit without checking the Shipyard release workflow' 'restore the tracked canonical release workflow';exit 0
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-conventions-wired.XXXXXX");trap 'rm -rf "$w"' EXIT
if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" .github/workflows/release.yml "$w/release";then
 result blocked 'the required release workflow cannot be frozen' 'restore the unchanged tracked release workflow';exit 0
fi
workflow_model() {
 sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$1" "$2.yml" &&
 sh "$SELF/workflow/model.sh" read "$2.yml" --out "$2" &&
 sh "$SELF/structured/bind-source.sh" "$2" "$2.yml" yaml
}
verify_local() {
 case "$1" in local-linux)producer=.github/workflows/linux-host.yml;;local-family)producer=.github/workflows/family-conventions.yml;;*)return 2;;esac
 if [ ! -f "$w/$1" ] && ! workflow_model "$producer" "$w/$1";then return 2;fi
 awk -v mode="$1" -f "$SELF/workflow/family-gate.awk" "$w/$1"
}
awk -F '\t' '$1=="subject" && $2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/ && $7=="tracked" {print $2}' "$snapshot" > "$w/paths"
coverage=none;uncertain=0
while IFS= read -r source;do
 rm -f "$w/workflow.yml" "$w/workflow"
 if ! workflow_model "$source" "$w/workflow" ||
    ! awk -v self="$self" -f "$SELF/workflow/family-gate.awk" "$w/workflow" > "$w/jobs";then
  uncertain=1;continue
 fi
 [ -s "$w/jobs" ] || continue
 if ! sh "$SELF/workflow/model.sh" applicable --model "$w/workflow" --event pull_request \
      --ref refs/pull/1/merge --base-ref refs/heads/main > "$w/trigger";then
  uncertain=1;continue
 fi
 if ! awk -F '\t' '$1=="applicable" && $2=="yes" {found=1} END{exit !found}' "$w/trigger";then continue;fi
 while IFS= read -r role;do
  case "$role" in
   remote)coverage=shared;;
   local-*)
    status=0;verify_local "$role" || status=$?
    case "$status" in 0)coverage=local;;1);;*)uncertain=1;;esac;;
   unknown)uncertain=1;;
   *)exit 2;;
  esac
 done < "$w/jobs"
 [ "$coverage" = none ] || break
done < "$w/paths"
if ! sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$snapshot" "$w/after" ||
   { [ -n "$repository" ] && [ "$(sh "$SELF/git-read.sh" "$root" github-repository 2>/dev/null)" != "$repository" ]; };then
 result blocked 'source changed during conventions wiring inspection' 'repeat the check on unchanged Git source'
elif [ "$coverage" != none ];then
 result pass 'a required job runs the shared conventions gate on main pull requests' '-'
elif [ "$uncertain" = 1 ];then
 result blocked 'a conventions gate or its main pull-request trigger cannot be verified' 'use an unconditional shared caller in an unfiltered pull-request workflow'
else
 result fail 'no mandatory shared conventions gate runs on main pull requests' 'call the shared family-conventions workflow from a required pull-request job'
fi
