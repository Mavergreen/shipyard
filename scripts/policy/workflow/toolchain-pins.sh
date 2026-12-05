#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-toolchain-pins-test.sh -- check frozen same-checkout toolchain pins through authored compiler and install operands.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;entry=;out=;provided=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || exit 2
 case "$1" in --root)root=$2;;--entry)entry=$2;;--out)out=$2;;--snapshot)provided=$2;;*)exit 2;;esac
 shift 2
done
case "$entry" in .github/workflows/*.yml|.github/workflows/*.yaml);;*)exit 2;;esac
case "${entry#.github/workflows/}" in .*|*[!A-Za-z0-9_.-]*)exit 2;;esac
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(sh "$SELF/../repository-root.sh" "$root")
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-toolchain-pins.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
tab=$(printf '\t');status=0
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
result() {
 printf 'result\ttoolchain-pinned\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/report"
 case "$1" in blocked)status=2;;fail)if [ "$status" = 0 ];then status=1;fi;;esac
}
tracked() {
 awk -F '\t' -v wanted="$1" '$1=="subject" && $2==wanted && $7=="tracked" {found=1} END{exit !found}' "$w/snapshot"
}
freeze() { sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$1" "$2"; }
json_model() {
 sh "$SELF/../structured/read.sh" read-json "$1" --out "$2" && sh "$SELF/../structured/bind-source.sh" "$2" "$1" json
}
manager_model() {
 [ -f "$w/renovate" ] || { freeze .github/renovate.json "$w/renovate.json" && json_model "$w/renovate.json" "$w/renovate"; }
}
manager_valid() {
 awk -v pin="$file" -v repository="$repo" -v inherited="$1" -f "$SELF/toolchain-pin-managers.awk" "$2"
}
check_declarations() {
 component=${file#components/};pin_input=$w/pin-${component%/version}
 if ! tracked "$file";then
  result fail "$location" "$file is required as a tracked pin" 'restore the regular release pin file';return
 fi
 if [ ! -f "$pin_input" ] && ! freeze "$file" "$pin_input";then
  result blocked "$location" "$file could not be frozen as a tracked regular pin" 'restore unchanged regular pin source';return
 fi
 if ! awk 'NR==1 && /^[A-Za-z0-9][A-Za-z0-9._-]*[ \t\r]*$/ {valid=1;next} /[^ \t\r]/ {bad=1} END{exit bad || !valid}' "$pin_input";then
  result fail "$location" "$file must contain one release tag" 'put one explicit release tag in the tracked pin';return
 fi
 if ! tracked .github/renovate.json;then
  result fail "$location" "$file needs a tracked github-releases manager or the shared preset" 'track the canonical .github/renovate.json configuration';return
 fi
 if ! manager_model;then
  result blocked "$location" 'the tracked Renovate model could not be read' 'restore the unchanged canonical JSON configuration';return
 fi
 repo=$(awk -v product="$product" '$1==product && NF>=3 {print "Mavergreen/" $3;n++} END{if(n!=1)exit 2}' "$SELF/../../product-names") || {
  result blocked "$location" "the shared registry has no unique toolchain repository for $product" 'use an exact registered toolchain name';return
 }
 manager_status=0
 if [ "$product" = recaulk ];then
  manager_valid 1 "$w/renovate" || manager_status=$?
  if [ "$manager_status" = 0 ];then
   if [ ! -f "$w/preset" ] && ! json_model "$SELF/../../../default.json" "$w/preset";then manager_status=2
   else manager_valid 0 "$w/preset" || manager_status=$?;fi
  fi
  manager_detail="$file must use the shared preset without a duplicate local manager"
 else
  manager_valid 0 "$w/renovate" || manager_status=$?
  manager_detail="$file needs one github-releases manager for $repo"
 fi
 case "$manager_status" in
  0)result pass "$location" "$file feeds $product from $repo with release update coverage" -;;
  1)result fail "$location" "$manager_detail" 'restore the exact Renovate coverage for this tracked pin';;
  *)result blocked "$location" "$manager_detail; the manager selector cannot be verified" 'use a supported exact file selector and release capture';;
 esac
}
if [ -z "$provided" ];then
 sh "$SELF/../snapshot.sh" --root "$root" --out "$w/snapshot" || exit 2
else
 sh "$SELF/../format.sh" validate "$provided" && cp "$provided" "$w/snapshot" || exit 2
fi
shasum -a 256 < "$w/snapshot" > "$w/hash";read -r digest rest < "$w/hash"
printf 'schema\tshipyard-policy/v1\nidentity\ttoolchain-source-snapshot-sha256\t%s\n' "$digest" > "$w/report"
self=0;policy_root=$(CDPATH='' cd "$SELF/../../.." && pwd -P)
if [ "$root" = "$policy_root" ] ||
   { sh "$SELF/../git-read.sh" "$root" github-repository > "$w/repository" 2>/dev/null && grep -ixq 'Mavergreen/shipyard' "$w/repository"; };then self=1;fi
if ! freeze "$entry" "$w/workflow.yml" ||
   ! sh "$SELF/model.sh" read "$w/workflow.yml" --out "$w/workflow" ||
   ! sh "$SELF/../structured/bind-source.sh" "$w/workflow" "$w/workflow.yml" yaml ||
   ! awk -v self="$self" -f "$SELF/toolchain-pin-library.awk" -f "$SELF/toolchain-pin-sites.awk" "$w/workflow" > "$w/sites";then
 result blocked "$entry" 'the tracked workflow source could not be verified' 'restore the original supported workflow source'
else
 : > "$w/pins"
 while IFS="$tab" read -r type first second third fourth fifth;do
  case "$type" in
   pin)printf 'pin\t%s\t%s\t%s\t%s\t%s\n' "$first" "$second" "$third" "$fourth" "$fifth" >> "$w/pins";;
   shell)
    if ! printf '%s' "$fourth" | sh "$SELF/../format.sh" decode > "$w/program" ||
       ! awk -v check=test-version-argv -f "$SELF/../../host-tools.awk" "$w/program" > "$w/argv" ||
       ! awk -v self="$self" -v subject="$first" -v root_source="$second" -v installed="$third" -v program_file="$w/program" \
             -f "$SELF/toolchain-pin-library.awk" -f "$SELF/toolchain-pin-argv.awk" "$w/program" "$w/argv" >> "$w/pins";then
     result blocked "$entry:$first" 'the shell command operands could not be parsed' 'keep direct calls to the shared toolchain helpers'
    fi;;
   *)exit 2;;
  esac
 done < "$w/sites"
 if [ -s "$w/pins" ];then
  while IFS="$tab" read -r type state subject product file detail;do
   [ "$type" = pin ] || exit 2
   location=$entry:$subject
   case "$state" in
    check)check_declarations;;
    fail|blocked)result "$state" "$location" "$detail ($file)" 'feed the shared helper the same-checkout tracked version pin';;
    *)exit 2;;
   esac
  done < "$w/pins"
 elif [ "$status" = 0 ];then
  result not-applicable "$entry" 'no supported shared toolchain use in the authored workflow' -
 fi
fi
if ! sh "$SELF/../snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/snapshot" "$w/after";then
 result blocked "$entry" 'checkout source changed during toolchain inspection' 'check an unchanged source snapshot'
fi
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
