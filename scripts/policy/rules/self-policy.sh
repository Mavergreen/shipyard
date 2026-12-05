#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-self-policy-test.sh -- apply same-source checkout gate evidence when evaluating Shipyard itself.
# spec: explain/legacy-gate-coverage.md -- retain default shared gate and regression suite reachability during policy adoption.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
contract=${1-}
case "$contract" in self-policy-tested|legacy-gate-coverage);;*)exit 2;;esac
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-self-checkout.XXXXXX");trap 'rm -rf "$w"' EXIT
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'schema\tshipyard-policy/v1\nresult\t%s\t%s\t%s\t%s\t%s\nend\t1\n' \
  "$contract" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")"
}
retain_legacy() {
 for helper in run-repo-tests.sh host-of.sh;do
  path=scripts/$helper
  if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/$helper" ||
     ! cmp -s "$w/$helper" "$SELF/../$helper";then
   result blocked "$path" 'the shared strict test runner or its host reader cannot be verified' 'restore the matching tracked runner and host reader'
   exit 0
  fi
 done
 # spec: 1d94a834357dcc53857b40a45eaf7ea5b93dd2b3, tests/check-family-conventions-*-test.sh -- retain the original strict Linux regression entry points during migration.
 for number in 1 2 3 4 5 7 8 9 10;do
  path=tests/check-family-conventions-$number-test.sh
  if ! awk -F '\t' -v path="$path" '$1=="subject" && $2==path && $7=="tracked" {found=1} END{exit !found}' "$snapshot";then
   result fail "$path" 'an original legacy regression suite is no longer tracked' 'restore the discoverable legacy regression suite'
   exit 0
  fi
  if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/suite-$number";then
   result blocked "$path" 'the original legacy regression suite cannot be read' 'restore unchanged tracked regression source'
   exit 0
  fi
  if ! host=$(sh "$SELF/../host-of.sh" "$w/suite-$number") || [ "$host" != host-agnostic ];then
   result fail "$path" 'the legacy regression suite must declare host-agnostic execution' 'keep the suite required on the Linux strict host runner'
   exit 0
  fi
 done
 path=.github/workflows/family-conventions.yml
 if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/family.yml" ||
    ! sh "$SELF/workflow/model.sh" read "$w/family.yml" --out "$w/family" ||
    ! sh "$SELF/structured/bind-source.sh" "$w/family" "$w/family.yml" yaml;then
  result blocked "$path" 'the default reusable family gate source cannot be verified' 'restore the tracked reusable family conventions workflow'
  exit 0
 fi
 family_status=0
 awk -v mode=local-family -f "$SELF/workflow/family-gate.awk" "$w/family" || family_status=$?
 case "$family_status" in
  0);;
  1)result fail "$path" 'the default reusable family gate must require the legacy checker from the shared checkout' 'restore the mandatory default legacy gate';exit 0;;
  *)result blocked "$path" 'the default reusable family gate model is unsupported' 'restore the supported workflow structure';exit 0;;
 esac
}
policy_root=$(CDPATH='' cd "$SELF/../.." && pwd -P)
if [ "$root" != "$policy_root" ] &&
   ! { sh "$SELF/git-read.sh" "$root" github-repository > "$w/origin" 2>/dev/null &&
       grep -ixq 'Mavergreen/shipyard' "$w/origin"; };then
 result not-applicable . 'this contract applies to Shipyard checkout source' -
 exit 0
fi
for gate in policy-check.sh check-family-conventions.sh;do
 if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "scripts/$gate" "$w/$gate";then
  result blocked "scripts/$gate" 'the required same-tree checkout gate is unavailable' 'restore the tracked checkout gate'
  exit 0
 fi
done
if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" .github/workflows/release.yml "$w/release";then
 result blocked .github/workflows/release.yml 'Shipyard release workflow is unavailable' 'restore the tracked release workflow'
 exit 0
fi
if [ "$contract" = legacy-gate-coverage ];then retain_legacy;fi
status=0
sh "$SELF/workflow/self-tooling.sh" --contract self-policy-tested --snapshot "$snapshot" --root "$root" --out "$w/proof" || status=$?
if [ "$status" -gt 2 ] || [ ! -f "$w/proof" ] || ! sh "$SELF/format.sh" validate "$w/proof";then
 result blocked . 'the same-source checkout gate proof is unavailable' 'restore the native release workflow verifier'
 exit 0
fi
shasum -a 256 < "$snapshot" > "$w/hash"
read -r digest rest < "$w/hash"
if ! awk -F '\t' -v digest="$digest" '
 $1=="identity" && $2=="source-snapshot-sha256" && $3==digest {bound++}
 $1=="result" && $2=="self-policy-tested" && $3~/^(pass|fail|blocked)$/ {results++}
 END{exit bound!=1 || results<1}
' "$w/proof";then
 result blocked . 'the checkout gate proof could not be bound to the original snapshot' 'restore complete unchanged release workflow source'
else
 if [ "$contract" = legacy-gate-coverage ] && [ "$status" = 0 ];then
  result pass .github/workflows/family-conventions.yml 'the default reusable legacy gate and nine original strict Linux regression suites remain required' -
 else
  awk -F '\t' -v contract="$contract" 'BEGIN{OFS=FS} $1=="schema" {print} $1=="result" {$2=contract;print;n++} END{print "end",n}' "$w/proof"
 fi
fi
