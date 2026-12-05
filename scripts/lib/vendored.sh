#!/bin/sh
# platform: host-agnostic
#   usage: vendored.sh <repo>          copies stdin to stdout, dropping each line whose path (the whole
#                                      line, or what follows its last tab, as in git ls-files -s) lies
#                                      within a tracked vendored tree whose ownership is verified
#          vendored.sh --list <repo>   parses "<path> <component>" declarations without authorizing exclusion.
#          vendored.sh --verified-list <repo> lists only verified scopes.
#          vendored.sh --check-declarations <repo> verifies tracked directories and component pins.
#          A declaration is "- vendored:<path>: <component>: <reason>" under "## Conformance deviations".
#          When deviations.sh refuses INGREDIENTS.md, the filter drops nothing and exits 2, so no gate
#          skips a tree on a declaration it cannot read.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Vendored upstream trees"
set -eu
here="$(CDPATH='' cd "$(dirname "$0")" && pwd -P)"
mode=filter
case "${1:-}" in
 --list)mode=list;shift;;
 --verified-list)mode=verified;shift;;
 --check-declarations)mode=declarations;shift;;
esac
[ $# -eq 1 ] || { echo "usage: vendored.sh [--list|--verified-list|--check-declarations] <repo>" >&2; exit 2; }
root=$(CDPATH='' cd "$1" && pwd -P) || exit 2
refuse() {
 echo 'vendored.sh: ownership is unverified, so no vendored tree is skipped' >&2
 [ "$mode" != filter ] || cat
 exit 2
}
devs=$(sh "$here/../deviations.sh" "$root") || refuse
trees="$(printf '%s\n' "$devs" | awk '$1 == "vendored" {
  line=$0; sub(/^vendored /,"",line); i=index(line,":"); head=substr(line,1,i-1)
  component=head; sub(/^.* /,"",component)
  path=substr(head,1,length(head)-length(component)-1)
  print path " " component
}')"
if [ "$mode" = list ];then
 [ -z "$trees" ] || printf '%s\n' "$trees"
 exit 0
fi
if [ -z "$trees" ];then
 [ "$mode" != filter ] || cat
 exit 0
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/vendored-scope.XXXXXX");trap 'rm -rf "$w"' EXIT
policy=$here/../policy
if [ "$mode" = declarations ];then
 if ! sh "$policy/snapshot.sh" --root "$root" --out "$w/source" ||
    ! sh "$policy/source-scope.sh" "$root" "$w/source" --check-declarations > "$w/declared" ||
    ! sh "$policy/snapshot.sh" --root "$root" --out "$w/current" ||
    ! cmp -s "$w/source" "$w/current";then
  refuse
 fi
 tab=$(printf '\t')
 status=0
 while IFS="$tab" read -r encoded verdict reason;do
  path=$(printf '%s' "$encoded" | sh "$policy/format.sh" decode) || refuse
  case "$verdict" in
   pass)continue;;
   fail)[ "$status" != 0 ] || status=1;;
   blocked)status=2;;
   *)refuse;;
  esac
  printf 'vendored:%s %s\n' "$path" "$reason" >&2
 done < "$w/declared"
 exit "$status"
fi
if ! sh "$policy/snapshot.sh" --root "$root" --out "$w/source" ||
   ! sh "$policy/source-scope.sh" "$root" "$w/source" --list-verified > "$w/verified" ||
   ! sh "$policy/snapshot.sh" --root "$root" --out "$w/current" ||
   ! cmp -s "$w/source" "$w/current";then
 refuse
fi
if [ "$mode" = verified ];then
 cat "$w/verified"
else
 SHIPYARD_VENDORED_SCOPES=$(cat "$w/verified") awk -f "$here/vendored-filter.awk"
fi
