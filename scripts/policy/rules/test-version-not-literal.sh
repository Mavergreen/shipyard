#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-test-version-not-literal-test.sh -- inspect tracked product test version comparisons without running the checkout's programs.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1:-}" = test-version-not-literal ] || exit 2
shift
root=;snapshot=;kind=auto;ordinary=0
while [ "$#" -gt 0 ];do
 if [ "$1" = --ordinary ];then ordinary=1;shift;continue;fi
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
if [ "$ordinary" = 1 ];then
 [ -z "$snapshot" ] || exit 2
else
 [ -f "$snapshot" ] && sh "$SELF/format.sh" validate "$snapshot" || exit 2
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-test-version.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
. "$SELF/root-preserving-locator.sh"
tab=$(printf '\t')
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
record() { printf 'result\ttest-version-not-literal\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }
trace() {
 awk -v check=test-version-argv -f "$SELF/../host-tools.awk" "$1" > "$w/argv" &&
 awk -v mode="$2" -f "$SELF/test-version-source.awk" "$w/products" "$3" "$w/argv"
}
inspect() {
 repository=$(sh "$SELF/git-read.sh" "$root" github-repository 2>/dev/null) || repository=
 repository=$(printf '%s\n' "$repository" | tr '[:upper:]' '[:lower:]') || return 2
 case "$repository" in mavergreen/*);;*)return 0;;esac
 registry=$SELF/../product-names
 [ -f "$registry" ] && [ ! -L "$registry" ] || return 2
 lookup=0
 MAVERGREEN_PRODUCT_NAMES=$registry sh "$SELF/../product-name.sh" shorts "${repository#*/}" > "$w/products" || lookup=$?
 case "$lookup" in 0);;1)return 0;;*)return 2;;esac
 # spec: tests/policy-test-version-not-literal-test.sh -- non-product source
 #       requires no snapshot for the ordinary product assertion check.
 if [ "$ordinary" = 1 ];then
  snapshot=$w/snapshot
  sh "$SELF/snapshot.sh" --root "$root" --tracked-only --out "$snapshot" || return 2
 fi
 if ! awk -F '\t' '$1=="subject" && $2=="UPSTREAM_VERSION" && $7=="tracked" {found=1} END{exit !found}' "$snapshot";then return 0;fi
 sh "$SELF/freeze-input.sh" "$root" "$snapshot" UPSTREAM_VERSION "$w/upstream" || return 2
 sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored" || return 2
 awk -F '\t' '
 $1=="subject" && $7=="tracked" {
  if($2~/^(test|tests)\/.+[.](sh|bash|bats)$/)print "test\t" $2 "\t" $5
  else if($2~/^build\/(versions|lib|msc)[.]sh$/)print "helper\t" $2 "\t" $5
 }
 ' "$w/authored" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/inventory" || return 2
 : > "$w/no-pins";: > "$w/library";: > "$w/pins"
 if [ -f "$w/staged/build/lib.sh" ] && [ -f "$w/staged/build/msc.sh" ] &&
    shipyard_root_preserving_locator "$w/staged/build/msc.sh";then
  trace "$w/staged/build/lib.sh" library "$w/no-pins" > "$w/library" || return 2
 fi
 if [ -f "$w/staged/build/versions.sh" ];then
  trace "$w/staged/build/versions.sh" helper "$w/library" > "$w/pins" || return 2
 fi
 while IFS="$tab" read -r role encoded digest;do
  [ "$role" = test ] || continue
  path=$(policy_decode_path "$encoded") || return 2
  trace "$w/staged/$path" test "$w/pins" > "$w/assertions" || return 2
  while IFS="$tab" read -r verdict line;do
   case "$verdict" in
    pass)record pass "$path:$line" 'the product version assertion reads its expectation from UPSTREAM_VERSION' -;;
    fail)record fail "$path:$line" 'the product version assertion hardcodes the expected upstream version' 'read the tracked root UPSTREAM_VERSION for the assertion';;
    blocked)record blocked "$path:$line" 'the product version expectation cannot be bound to UPSTREAM_VERSION' 'use the rooted version reader or read the tracked pin directly';;
    *)return 2;;
   esac
  done < "$w/assertions"
 done < "$w/subjects"
}
if [ "$kind" = non-product ];then
 record not-applicable . 'no declared product checkout context' -
elif ! inspect;then
 : > "$w/results"
 record blocked . 'the tracked product test inputs could not be inspected' 'restore regular tracked test and upstream inputs'
elif [ ! -s "$w/results" ];then
 record not-applicable . 'no recognized product upstream-version assertion was observed' -
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
