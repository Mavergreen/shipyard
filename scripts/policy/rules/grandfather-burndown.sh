#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-grandfather-burndown-test.sh -- every adopted grandfather tuple remains exact or is removed in the original first-parent history.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1:-}" = legacy-grandfather-burndown ] || exit 2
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
. "$SELF/first-parent-window.sh"
file=scripts/conventions-grandfathered
emit() {
 printf 'schema\tshipyard-policy/v1\nresult\tlegacy-grandfather-burndown\t%s\t%s\t%s\t%s\nend\t1\n' "$1" "$file" "$2" "$3"
}
if ! awk -F '\t' '
 $1=="subject" && $2=="MavericksShipyardConfig.cmake" {package=1}
 $1=="subject" && $2=="scripts/gen-conventions-grandfathered.sh" {generator=1}
 $1=="subject" && $2=="scripts/conventions-grandfathered" {table=1}
 END{exit !(package && (generator || table))}
 ' "$snapshot";then
 emit not-applicable 'this checkout does not own the authored grandfathering table' -;exit 0
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-grandfather-burndown.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: scripts/policy/explain/legacy-grandfather-burndown.md -- the frozen conventions inventory fixes the allowance independently of edits to the measured list.
anchor=d8f9943b21b86173d1d504a82fb9c46e414de12f
export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null
git_read() { sh "$SELF/git-read.sh" "$root" "$@"; }
if ! awk -F '\t' '$1=="identity" && $2=="mode" && $3=="git" {found=1} END{exit !found}' "$snapshot" ||
   ! head=$(git_read rev-parse --verify 'HEAD^{commit}') ||
   ! shipyard_first_parent_window "$root" "$anchor" "$head" grandfathered-change-commits "$w" > "$w/revisions";then
 emit blocked 'the original first-parent grandfathering history is unavailable' 'provide complete Git history through the frozen conventions baseline';exit 0
fi
if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$file" "$w/list" ||
   ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" scripts/product-names "$w/registry";then
 emit blocked 'the tracked grandfathering table or product registry cannot be frozen' 'restore both complete regular tracked inputs';exit 0
fi
verdict=pass
compare() {
 if [ -f "$w/previous" ];then
  comm -13 "$w/previous" "$w/next" > "$w/new" || return 2
  if [ -s "$w/new" ];then return 1;fi
 fi
 mv "$w/next" "$w/previous" || return 2
}
if ! awk -f "$SELF/grandfathered-list.awk" "$w/registry" "$w/list";then
 verdict=invalid
else
 while IFS= read -r revision;do
  if ! git_read ls-tree "$revision" -- "$file" > "$w/tree" ||
     ! awk -v path="$file" '$1~/^100(644|755)$/ && $2=="blob" && $4==path {ok++} END{exit !(NR==1 && ok==1)}' "$w/tree" ||
     ! git_read show "$revision:$file" > "$w/next" || ! sort -c "$w/next" >/dev/null 2>&1;then
   verdict=blocked;break
  fi
  status=0;compare || status=$?
  case "$status" in 0);;1)verdict=fail;break;;*)verdict=blocked;break;;esac
 done < "$w/revisions"
 if [ "$verdict" = pass ];then
  cp "$w/list" "$w/next" || exit 2
  status=0;compare || status=$?
  case "$status" in 0);;1)verdict=fail;;*)verdict=blocked;;esac
 fi
fi
if ! sh "$SELF/snapshot.sh" --root "$root" --out "$w/current" ||
   ! cmp -s "$snapshot" "$w/current" || [ "$(git_read rev-parse --verify 'HEAD^{commit}')" != "$head" ];then
 emit blocked 'source or HEAD changed during grandfathering inspection' 'repeat the audit on a fresh complete source snapshot';exit 0
fi
case "$verdict" in
 pass)emit pass 'the authored table is valid and first-parent history only retires existing allowances' -;;
 fail)emit fail 'a measured grandfathering state introduces or restores a previously absent allowance' 'remove the new or restored row from the proposed history and table';;
 invalid)emit fail 'the tracked table violates the exact grandfathering record grammar, ordering, or registry ownership' 'sort unique well-formed entries and bind standalone subjects to their registered repositories';;
 blocked)emit blocked 'a grandfathering history state could not be measured' 'restore complete regular table history from the frozen baseline';;
esac
