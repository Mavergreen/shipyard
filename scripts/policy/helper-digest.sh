#!/bin/sh
# platform: host-agnostic
# spec: tests/test-plan-code-identity-test.sh -- executable helper dependencies cannot escape the whole bound trusted tree.
set -eu
[ $# = 0 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
SCRIPTS=$(CDPATH='' cd "$SELF/.." && pwd -P)
w=$(mktemp "${TMPDIR:-/tmp}/helper-special.XXXXXX");trap 'rm -f "$w"' EXIT
(cd "$SCRIPTS" && find . ! -type f ! -type d -print) > "$w" || exit 2
[ ! -s "$w" ] || { echo 'policy-helper: trusted helper tree contains a special file' >&2;exit 2; }
sh "$SELF/tree-digest.sh" "$SCRIPTS"
