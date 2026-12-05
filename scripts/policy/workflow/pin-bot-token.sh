#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-pin-bot-token-test.sh -- source-bound permissions and checked-pin handoff without executing workflow code.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
[ $# = 2 ] && [ "$1" = --workflow ] && [ -f "$2" ] && [ ! -L "$2" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/pin-bot-token.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/model.sh" read "$2" --out "$w/model" || exit 2
sh "$SELF/../structured/bind-source.sh" "$w/model" "$2" yaml || exit 2
rc=0
awk -f "$SELF/pin-bot-token.awk" "$w/model" > "$w/result" || rc=$?
sh "$SELF/../format.sh" validate "$w/result" || exit 2
cat "$w/result"
exit "$rc"
