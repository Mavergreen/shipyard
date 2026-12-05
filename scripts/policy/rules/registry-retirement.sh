#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-registry-retirement-test.sh -- pair retirement is checked against the adoption commit and every first-parent change before the frozen checkout.
set -eu
LC_ALL=C;export LC_ALL
[ "${1-}" = registry-no-new-cross ] || exit 2
shift
root=;snapshot=;kind=auto
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
case "$kind" in auto|product|non-product);;*)exit 2;;esac
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
emit() {
 printf 'schema\tshipyard-policy/v1\nresult\tregistry-no-new-cross\t%s\tscripts/retiring-cross-names\t%s\t%s\nend\t1\n' "$1" "$2" "$3"
}
# spec: scripts/policy/explain/registry-no-new-cross.md -- these source landmarks identify the family registry owner, including candidates that delete registry files.
if ! awk -F '\t' '$1=="subject" && ($2=="MavericksShipyardConfig.cmake" || $2=="scripts/product-name.sh") {found=1} END{exit !found}' "$snapshot";then
 emit not-applicable 'this source does not own the family product registry' '-';exit 0
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-registry-retirement.XXXXXX");trap 'rm -rf "$w"' EXIT
names=scripts/product-names;retiring=scripts/retiring-cross-names
# spec: scripts/policy/explain/registry-no-new-cross.md -- the change that adopted the retirement list fixes its original allowance independently of checkout edits.
anchor=1f102bde3b05be8bdac71853776788b67f596337
GIT_NO_REPLACE_OBJECTS=1;GIT_GRAFT_FILE=/dev/null
export GIT_NO_REPLACE_OBJECTS GIT_GRAFT_FILE
git_read() { sh "$SELF/git-read.sh" "$root" "$@"; }
if ! awk -F '\t' '$1=="identity" && $2=="mode" && $3=="git" {found=1} END{exit !found}' "$snapshot" ||
   ! head=$(git_read rev-parse --verify 'HEAD^{commit}') ||
   ! git_read registry-first-parent "$head" > "$w/ancestry" ||
   ! awk -v head="$head" -v anchor="$anchor" '
     NR==1 {expected=head}
     $1!=expected || seen[$1]++ {exit 2}
     {expected=$2;print $1}
     $1==anchor {found=1;exit}
     END{if(!found)exit 2}
   ' "$w/ancestry" > "$w/chain" ||
   ! git_read registry-change-commits "$anchor" "$head" > "$w/changed" ||
   ! awk -v changed="$w/changed" -v anchor="$anchor" '
     FILENAME==changed {if(pending[$1]++ || NF!=1 || $1==anchor)bad=1;next}
     $1==anchor || ($1 in pending) {picked[++n]=$1;delete pending[$1]}
     END {for(commit in pending)bad=1;if(bad)exit 2;for(i=n;i>0;i--)print picked[i]}
   ' "$w/changed" "$w/chain" > "$w/commits";then
 emit blocked 'the original first-parent registry history is unavailable' 'provide a Git checkout with complete first-parent history through adoption';exit 0
fi
if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$names" "$w/checkout-names" ||
   ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$retiring" "$w/checkout-retiring";then
 emit blocked 'the registry collection is missing or cannot be frozen' 'restore the two tracked registry files';exit 0
fi
history_pair() {
 git_read ls-tree "$1" -- "$names" "$retiring" > "$w/tree" &&
 awk -v names="$names" -v retiring="$retiring" '
  NF!=4 || $1 !~ /^100(644|755)$/ || $2!="blob" || ($4!=names && $4!=retiring) || seen[$4]++ {bad=1}
  END{exit !(NR==2 && !bad)}
 ' "$w/tree" && git_read show "$1:$names" > "$w/names" && git_read show "$1:$retiring" > "$w/retiring"
}
measure_pair() {
 # spec: tests/policy-registry-retirement-test.sh -- both declarations must agree at each revision; every retained tuple must come from the preceding revision.
 awk -v names="$1" '
  /^[ \t]*(#|$)/ {next}
  FILENAME==names {
   rows++
   if(NF!=3){malformed=1;next}
   if($1 ~ /-cross$/) {
    if($1 !~ /^[a-z0-9][a-z0-9-]*$/ || registered[$1]!="")malformed=1
    registered[$1]=$1 " " $2 " " $3
   }
   next
  }
  NF!=1 || $1 !~ /^[a-z0-9][a-z0-9-]*-cross$/ || allowances[$1]++ {malformed=1}
  END {
   if(malformed || !rows)exit 2
   for(name in allowances)if(!(name in registered))mismatch=1
   for(name in registered)if(!(name in allowances))mismatch=1;else print registered[name]
   exit mismatch?1:0
  }
 ' "$1" "$2" > "$w/pairs" && sort "$w/pairs" > "$w/next"
}
verdict=pass
while IFS= read -r commit;do
 if ! history_pair "$commit";then verdict=blocked;break;fi
 if measure_pair "$w/names" "$w/retiring";then :;else
  case "$?" in 1)verdict=fail;;*)verdict=blocked;;esac
  break
 fi
 if [ -f "$w/previous" ];then
  comm -13 "$w/previous" "$w/next" > "$w/added" || exit 2
  if [ -s "$w/added" ];then verdict=fail;break;fi
 fi
 mv "$w/next" "$w/previous"
done < "$w/commits"
if [ "$verdict" = pass ];then
 if measure_pair "$w/checkout-names" "$w/checkout-retiring";then
  comm -13 "$w/previous" "$w/next" > "$w/added" || exit 2
  if [ -s "$w/added" ];then verdict=fail;fi
 else
  case "$?" in 1)verdict=fail;;*)verdict=blocked;;esac
 fi
fi
if ! sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$snapshot" "$w/after" ||
   [ "$(git_read rev-parse --verify 'HEAD^{commit}')" != "$head" ];then
 emit blocked 'source or HEAD changed during registry inspection' 'repeat the check on unchanged source';exit 0
fi
case "$verdict" in
 pass)emit pass 'every measured registry state retains or retires only existing cross product pairs' '-';;
 fail)emit fail 'a registry state introduces a cross product pair or retires only one declaration' 'retire an existing pair by removing its rows from both files together';;
 blocked)emit blocked 'a registry state could not be measured from its complete declarations' 'restore complete regular registry inputs and readable history';;
esac
