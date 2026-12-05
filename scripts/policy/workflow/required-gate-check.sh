#!/bin/sh
# platform: host-agnostic
# spec: tests/required-checks.bats -- expose the same required-check discovery verdict when a source contract is checked.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
[ "${1:-}" = required-gate-complete ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -r "$snapshot" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-required-gate.XXXXXX");trap 'rm -rf "$w"' EXIT
rc=0
sh "$SELF/required-checks.sh" --snapshot "$snapshot" "$root" > "$w/checks" 2> "$w/errors" || rc=$?
case "$rc" in
 0)
  if grep -Eq '^required \(.*\)$' "$w/checks";then
   verdict=pass;reason='all pull-request aggregate gates have complete required job and action bindings';fix=-
  else
   verdict=not-applicable;reason='no workflow requires a pull-request aggregate gate';fix=-
  fi ;;
 1)verdict=fail;reason='a tracked workflow does not meet the required-check contract';fix='run required-checks.sh for the exact workflow and missing binding' ;;
 *)verdict=blocked;reason='required-check source proof is incomplete or changed';fix='restore the complete source-bound workflow and shared action producer' ;;
esac
printf 'schema\tshipyard-policy/v1\nresult\trequired-gate-complete\t%s\t.\t%s\t%s\nend\t1\n' "$verdict" "$reason" "$fix"
