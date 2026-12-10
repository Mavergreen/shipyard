#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
# spec: scripts/drift-decisions -- mavergreen-fleet drift refuses the whole file over one malformed line,
#       so every line that is not blank or a comment must parse.
F="$here/../scripts/drift-decisions"
[ -f "$F" ] || { echo "FAIL: scripts/drift-decisions is missing"; exit 1; }
bad="$(awk '
  /^[ \t]*(#|$)/ { next }
  NF < 4 || $2 !~ /^(conform|declared|fine)$/ || $3 !~ /^[0-9][0-9][0-9][0-9]-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$/ \
    || ($4 != "-" && $4 !~ /^[A-Za-z0-9._-]+(,[A-Za-z0-9._-]+)*$/) { print NR": "$0 }
' "$F")"
[ -z "$bad" ] || { echo "FAIL: scripts/drift-decisions lines are not '<id> <conform|declared|fine> <YYYY-MM-DD> <repo,repo,...|-> [note...]': $bad"; exit 1; }
echo "PASS: drift-decisions"
