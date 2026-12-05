#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-build-step-parity-test.sh -- check a shared CMake build role on both runner families without inferring a pair from unrelated jobs.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;entry=;out=;baseline=;job_id=;artifact=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || exit 2
 case "$1" in
  --root)root=$2;;--entry)entry=$2;;--out)out=$2;;
  --macos-baseline)baseline=$2;;--job)job_id=$2;;--artifact)artifact=$2;;
  *)exit 2;;
 esac
 shift 2
done
case "$entry" in .github/workflows/*.yml|.github/workflows/*.yaml);;*)exit 2;;esac
case "${entry#.github/workflows/}" in .*|*[!A-Za-z0-9_.-]*)exit 2;;esac
if [ -n "$baseline$job_id$artifact" ];then
 case "${#baseline}" in 40|64);;*)exit 2;;esac
 case "$baseline" in *[!0-9a-f]*)exit 2;;esac
 case "$job_id" in ''|[!A-Za-z_]*|*[!A-Za-z0-9_-]*)exit 2;;esac
 case "$artifact" in ''|.*|*[!A-Za-z0-9_.-]*)exit 2;;esac
fi
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(sh "$SELF/../repository-root.sh" "$root")
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-build-step-parity.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
tab=$(printf '\t');status=0
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
result() {
 printf 'result\tbuild-step-parity\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
 case "$1" in blocked)status=2;;fail)if [ "$status" = 0 ];then status=1;fi;;esac
}
has_launchers() {
 awk -F '\t' -v job="$job" '$1=="scalar" && $3=="string" && $2~("^[$]/jobs/" job "/steps/[0-9]+/run$") {print $4}' "$w/model" > "$w/programs" || return 2
 while IFS= read -r encoded;do
  printf '%s' "$encoded" | sh "$SELF/../format.sh" decode > "$w/program" || return 2
  awk -v check=workflow-argv -f "$SELF/../../host-tools.awk" "$w/program" > "$w/argv" || return 2
  if awk -F '\t' '$1=="start" && $4~/(^|\/)(shipyard-cmake|shipyard-ctest|cmake|ctest)$/ {found=1} END{exit !found}' "$w/argv";then return 0;fi
 done < "$w/programs"
 return 1
}
inspect() {
 sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$entry" "$w/workflow.yml" &&
 sh "$SELF/model.sh" read "$w/workflow.yml" --out "$w/model" &&
 sh "$SELF/../structured/bind-source.sh" "$w/model" "$w/workflow.yml" yaml &&
 awk -v platforms=1 -f "$SELF/macos-jobs.awk" "$w/model" > "$w/runner-model" || return 2
 while IFS="$tab" read -r kind job axis placement;do
  case "$kind:$placement" in matrix:single|matrix:mixed|unknown:);;*)continue;;esac
  candidate_status=0;has_launchers || candidate_status=$?
  if [ "$candidate_status" = 1 ];then continue;fi
  if [ "$candidate_status" != 0 ] || [ "$kind:$placement" != matrix:single ];then
   result blocked "$entry:$job" 'the declared build role runner or shell arguments cannot be verified' 'use one typed runner axis and direct shared launchers'
   continue
  fi
  if ! sh "$SELF/matrix.sh" --model "$w/model" --job "$job" --out "$w/matrix-$job" ||
     ! awk -v job_id="$job" -v axis="$axis" -v matrix_model="$w/matrix-$job" -f "$SELF/build-step-parity.awk" \
           "$w/matrix-$job" "$w/model" > "$w/verdict";then
   result blocked "$entry:$job" 'Linux and macOS build configurations cannot be expanded' 'restore the unchanged static build matrix'
   continue
  fi
  if IFS="$tab" read -r verdict detail < "$w/verdict";then
   case "$verdict" in
    pass)result pass "$entry:$job" "$detail" -;;
    fail)result fail "$entry:$job" "$detail" 'require the same shared recipe and configuration on both hosts';;
    *)return 2;;
   esac
  fi
 done < "$w/runner-model"
}
compare_transition() {
 subject=$entry:$job_id
 head=$(sh "$SELF/../git-read.sh" "$root" rev-parse --verify HEAD) || return 2
 if ! sh "$SELF/../git-read.sh" "$root" registry-first-parent "$head" > "$w/parents" ||
    ! awk -v head="$head" -v baseline="$baseline" '
       BEGIN {expected=head}
       $1!=expected || seen[$1]++ {bad=1;exit}
       $1==baseline {found=1;exit}
       {expected=$2}
       END{exit bad || !found}
    ' "$w/parents";then
  result blocked "$subject" 'the macOS baseline must belong to the original first-parent history' 'choose the immutable commit before the workflow migrated'
  return
 fi
 sh "$SELF/../git-read.sh" "$root" show "$baseline:$entry" > "$w/mac.yml" &&
 sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$entry" "$w/linux.yml" || return 2
 for host in mac linux;do
  sh "$SELF/model.sh" read "$w/$host.yml" --out "$w/$host.model" &&
  sh "$SELF/../structured/bind-source.sh" "$w/$host.model" "$w/$host.yml" yaml || return 2
  role_status=0
  awk -v host="$host" -v job_id="$job_id" -v artifact="$artifact" -f "$SELF/build-transition.awk" \
   "$w/$host.model" > "$w/$host.role" 2> "$w/$host.error" || role_status=$?
  case "$role_status" in
   0);;
   1)result fail "$subject" "$(cat "$w/$host.error")" 'bind the same required role, shared recipe and named artifact on both runner families';return;;
   2)result blocked "$subject" "$(cat "$w/$host.error")" 'use supported shared build commands and standard shell failure handling';return;;
   *)return 2;;
  esac
 done
 if cmp -s "$w/mac.role" "$w/linux.role";then
  result pass "$subject" "the original Mac role and current Ubuntu role use the same shared build recipe and consume $artifact through the same route" -
 else
  result fail "$subject" 'the selected role build steps or artifact consumer changed during migration' 'restore the shared steps and the same artifact route'
 fi
}
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/snapshot" || exit 2
: > "$w/results"
if [ -n "$baseline" ];then
 if ! compare_transition;then
  result blocked "$entry:$job_id" 'the baseline or candidate workflow could not be verified' 'restore supported immutable same-repository workflow source'
 fi
else
 if ! inspect;then
  result blocked "$entry" 'the tracked build workflow model could not be verified' 'restore supported unchanged workflow source'
 elif [ ! -s "$w/results" ];then
  result not-applicable "$entry" 'no paired Linux and macOS build role is declared' -
 fi
fi
if ! sh "$SELF/../snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/snapshot" "$w/after";then
 : > "$w/results"
 result blocked "$entry" 'tracked build workflow source changed during inspection' 'repeat with unchanged source'
fi
shasum -a 256 < "$w/snapshot" > "$w/hash";read -r digest rest < "$w/hash"
{
 printf 'schema\tshipyard-policy/v1\nidentity\tbuild-parity-source-snapshot-sha256\t%s\n' "$digest"
 record_count=1
 if [ -n "$baseline" ];then
  printf 'identity\tmacos-baseline-revision\t%s\n' "$baseline"
  record_count=2
 fi
 cat "$w/results"
 printf 'end\t%s\n' "$(awk -v records="$record_count" 'END{print NR+records}' "$w/results")"
} > "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
