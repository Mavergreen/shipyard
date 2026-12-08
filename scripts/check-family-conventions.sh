#!/bin/sh
# platform: host-agnostic
#   usage: check-family-conventions.sh
# spec: tests/check-family-conventions-fleet-test.sh -- the family's conventions are mavergreen-fleet
#       check's rules, run at the pin in components/fleet/version with this shipyard's scripts and
#       grandfathered lines; each finding's message is its documentation. A fleet that cannot be had
#       fails the gate, never skips it.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"   # siblings live here (.shipyard/scripts in a consumer)
REL=".github/workflows/release.yml"
[ -f "$REL" ] || { echo "check-family-conventions: no $REL — not a product repo, nothing to check"; exit 0; }
FLEET="$(sh "$SELF/fetch_fleet.sh" "$SELF/../components/fleet")" || {
  echo "check-family-conventions: could not get the pinned mavergreen-fleet (components/fleet/version) to run its check" >&2
  echo "    fix: see fetch_fleet's message above; MAVERGREEN_FLEET names a mavergreen-fleet at the pin" >&2
  exit 1
}
"$FLEET" check --shipyard "$SELF" --grandfathered "$SELF/conventions-grandfathered" . || {
  echo "check-family-conventions: mavergreen-fleet check found the problems above" >&2
  echo "    fix: fix each line; mavergreen-fleet check --rule NAME . reruns one rule" >&2
  exit 1
}
echo "check-family-conventions: ok"
