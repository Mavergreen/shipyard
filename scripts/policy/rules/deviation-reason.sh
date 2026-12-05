#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-deviation-reason-test.sh -- authored exceptions must carry a reason before checkout policy can pass.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1:-}" = deviation-reason ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ]; do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -r "$snapshot" ] || exit 2
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-deviation-reason.XXXXXX");trap 'rm -rf "$w"' EXIT
result() {
 printf 'schema\tshipyard-policy/v1\nresult\tdeviation-reason\t%s\tINGREDIENTS.md\t%s\t%s\nend\t1\n' "$@"
}
if ! awk -F '\t' '$1=="subject" && $2=="INGREDIENTS.md" && $7=="tracked" {found=1} END{exit !found}' "$snapshot";then
 result not-applicable 'no tracked ingredient declarations' -
elif ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/INGREDIENTS.md";then
 result blocked 'ingredient declarations cannot be frozen' 'restore the regular tracked declaration file'
else
 status=0
 sh "$SELF/../deviations.sh" "$w" > "$w/reasons" 2> "$w/errors" || status=$?
 case "$status" in
  0)
   if [ -s "$w/reasons" ];then result pass 'the shared parser verified the authored declaration reasons' -
   else result not-applicable 'the ingredient file declares no deviations' -;fi;;
  1)result fail 'the shared parser refused an authored deviation' 'give the exception a valid scope and written reason';;
  *)result blocked 'the declaration reader could not complete' 'restore readable tracked declarations and the native reader';;
 esac
fi
