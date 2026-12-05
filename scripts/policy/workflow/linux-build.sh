#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-linux-build-placement-test.sh -- bind the selected published artifacts to the runner facts from their tracked release workflow.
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
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-linux-build.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
sh "$SELF/../format.sh" validate "$snapshot" || exit 2
. "$SELF/../../deviation-reason.sh"
tab=$(printf '\t');status=0;release=.
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
record() {
 case "$1" in fail)[ "$status" != 0 ] || status=1;;blocked)status=2;;esac
 printf 'result\tlinux-build\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
tracked() { awk -F '\t' -v path="$1" '$1=="subject" && $2==path && $7=="tracked" {found=1} END{exit !found}' "$snapshot"; }
freeze() { sh "$SELF/../freeze-input.sh" "$root" "$snapshot" "$1" "$2"; }
inspect() {
 for candidate in .github/workflows/release.yml .github/workflows/release.yaml;do
  if tracked "$candidate";then [ "$release" = . ] || return 2;release=$candidate;fi
 done
 if [ "$release" = . ];then
  record not-applicable . 'no tracked release workflow was observed' -;return
 fi
 freeze "$release" "$w/workflow" &&
 sh "$SELF/model.sh" read "$w/workflow" --out "$w/model" &&
 sh "$SELF/../structured/bind-source.sh" "$w/model" "$w/workflow" yaml &&
 sh "$SELF/macos-jobs.sh" --platforms "$w/workflow" > "$w/platforms" || return 2
 : > "$w/deviations"
 if tracked INGREDIENTS.md;then
  freeze INGREDIENTS.md "$w/INGREDIENTS.md" &&
   sh "$SELF/../../deviations.sh" "$w" > "$w/deviations" || return 2
 fi
 shipyard_deviation_facts < "$w/deviations" > "$w/facts" || return 2
 local_publisher=
 for variant in yml yaml;do
  path=.github/workflows/publish-release.$variant
  if tracked "$path";then
   freeze "$path" "$w/publisher.$variant" || return 2
   if sh "$SELF/publisher-retry.sh" --contract release-assets-complete --workflow "$w/publisher.$variant" \
      --out "$w/publisher-proof.$variant" > "$w/publisher-error" 2>&1;then
    [ -z "$local_publisher" ] || return 2
    local_publisher=./$path
   fi
  fi
 done
 SHIPYARD_TRUSTED_LOCAL_PUBLISHER=$local_publisher awk -f "$SELF/../structured/json-library.awk" \
  -f "$SELF/expressions.awk" -f "$SELF/linux-build-placement.awk" "$w/platforms" "$w/model" > "$w/placement" || return 2
 while IFS="$tab" read -r verdict job encoded_reason;do
  reason=$(printf '%s' "$encoded_reason" | sh "$SELF/../format.sh" decode) || return 2
  subject=$release
  if [ "$job" != - ];then subject=$release:$job;fi
  case "$verdict" in
   mac)
    exception=$(shipyard_deviation_reason "$w/facts" macos-runner "${release##*/}:$job")
    if [ -n "$exception" ];then
     record exempt-with-record "$subject" "$exception" 'retain the named blocker and its exit condition'
    else
     record fail "$subject" "$reason" 'move the release package producer or its artifact input to an Ubuntu runner'
    fi;;
   pass|not-applicable)record "$verdict" "$subject" "$reason" -;;
   fail|blocked)record "$verdict" "$subject" "$reason" 'bind the exact release artifact to a complete successful Linux producer chain';;
   *)return 2;;
  esac
 done < "$w/placement"
}
if ! inspect || [ ! -s "$w/results" ];then
 : > "$w/results";status=0
 record blocked "$release" 'the release artifact or producer runner facts could not be verified' 'restore supported tracked release and platform inputs'
fi
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/../snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
 : > "$w/results"
 record blocked "$release" 'source changed during release build provenance inspection' 'repeat with unchanged tracked source'
fi
{ printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"; } > "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
