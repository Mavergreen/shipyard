#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-darwin-guest-test.sh -- require the explicit guest runner mode to execute inside the Mavericks VM on an Ubuntu job.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;entry=;out=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || exit 2
 case "$1" in --root)root=$2;;--entry)entry=$2;;--out)out=$2;;--snapshot)snapshot=$2;;*)exit 2;;esac
 shift 2
done
case "$entry" in .github/workflows/*.yml|.github/workflows/*.yaml);;*)exit 2;;esac
case "${entry#.github/workflows/}" in .*|*[!A-Za-z0-9_.-]*)exit 2;;esac
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(sh "$SELF/../repository-root.sh" "$root")
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-darwin-guest.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
tab=$(printf '\t');status=0
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
result() {
 printf 'result\tdarwin-guest\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
 case "$1" in blocked)status=2;;fail)if [ "$status" = 0 ];then status=1;fi;;esac
}
inspect_suite() {
 remedy='run explicit tracked suites inside the required Mavericks VM on Ubuntu'
 case "$kind" in
  unbound-runner)result blocked "$subject" 'the declared guest suite uses an unverified test runner' "$remedy";return;;
  unknown-suite)result blocked "$subject" 'the explicit guest suite is not a literal supported test path' "$remedy";return;;
  suite);;
  *)return 2;;
 esac
 case "$scope" in
  host)result fail "$subject" "the required guest suite $suite is declared in a host shell" "$remedy";return;;
  cached)result fail "$subject" "cached prepare can skip the required guest suite $suite" "$remedy";return;;
  optional)result fail "$subject" "the required guest suite $suite has a tolerated failure" "$remedy";return;;
  unknown-vm|unknown-shell)result blocked "$subject" "the guest route for $suite is not supported by the authored workflow" "$remedy";return;;
  guest);;
  *)return 2;;
 esac
 if ! awk -F '\t' -v suite="$suite" '$1=="subject" && $2==suite && $3=="file" && $7=="tracked" {found=1} END{exit !found}' "$w/snapshot";then
  result fail "$subject" "the required guest route lacks the regular tracked suite $suite" "$remedy"
 elif awk -F '\t' -v job="$job" '$1=="linux" && $2==job {found=1} END{exit !found}' "$w/platforms";then
  result pass "$subject" "the required guest suite $suite uses the Mavericks VM on an Ubuntu runner" -
 elif awk -F '\t' -v job="$job" '$1=="mac" && $2==job {found=1} END{exit !found}' "$w/platforms";then
  result fail "$subject" "the required guest suite $suite needs an Ubuntu runner for its Mavericks VM" "$remedy"
 else result blocked "$subject" "the Ubuntu runner for the required guest suite $suite cannot be verified" "$remedy";fi
}
inspect() {
 sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$entry" "$w/workflow.yml" &&
 sh "$SELF/model.sh" read "$w/workflow.yml" --out "$w/model" &&
 sh "$SELF/../structured/bind-source.sh" "$w/model" "$w/workflow.yml" yaml &&
 sh "$SELF/macos-jobs.sh" --platforms "$w/workflow.yml" > "$w/platforms" &&
 awk -f "$SELF/darwin-guest.awk" "$w/model" > "$w/sites" || return 2
 while IFS="$tab" read -r scope job step encoded;do
  subject=$entry:$job/steps/$step
  if ! printf '%s' "$encoded" | sh "$SELF/../format.sh" decode > "$w/program" ||
     ! awk -v check=workflow-argv -f "$SELF/../../host-tools.awk" "$w/program" > "$w/argv" ||
     ! awk -v mode=argv -v self="$self" -f "$SELF/darwin-guest.awk" "$w/argv" > "$w/suites";then
   result blocked "$subject" 'the authored guest command could not be parsed' 'use the explicit shared guest test runner form'
   continue
  fi
  while IFS="$tab" read -r kind suite;do inspect_suite || return 2;done < "$w/suites"
 done < "$w/sites"
}
if [ -n "$snapshot" ];then
 sh "$SELF/../format.sh" validate "$snapshot" && cp "$snapshot" "$w/snapshot" || exit 2
else sh "$SELF/../snapshot.sh" --root "$root" --out "$w/snapshot" || exit 2;fi
self=0;policy_root=$(CDPATH='' cd "$SELF/../../.." && pwd -P)
if [ "$root" = "$policy_root" ] ||
   { sh "$SELF/../git-read.sh" "$root" github-repository > "$w/repository" 2>/dev/null && grep -ixq 'Mavergreen/shipyard' "$w/repository"; };then self=1;fi
: > "$w/results"
if ! inspect;then
 result blocked "$entry" 'the tracked workflow or its guest model could not be verified' 'restore supported regular workflow source'
elif [ ! -s "$w/results" ];then
 result not-applicable "$entry" 'no explicit required guest suite was declared in the authored workflow' -
fi
if ! sh "$SELF/../snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/snapshot" "$w/after";then
 : > "$w/results"
 result blocked "$entry" 'tracked source changed during guest placement inspection' 'repeat with unchanged source'
fi
shasum -a 256 < "$w/snapshot" > "$w/hash";read -r digest rest < "$w/hash"
{
 printf 'schema\tshipyard-policy/v1\nidentity\tdarwin-guest-source-snapshot-sha256\t%s\n' "$digest"
 cat "$w/results"
 printf 'end\t%s\n' "$(awk 'END{print NR+1}' "$w/results")"
} > "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
