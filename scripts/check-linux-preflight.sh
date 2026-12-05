#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-linux-preflight-test.sh -- local and reusable workflow callers share the three strict source-bound release gates.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if [ "$#" -ne 0 ];then
 printf '%s\n' 'usage: check-linux-preflight.sh (run from the product checkout)' >&2
 exit 2
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/shipyard-linux-preflight.XXXXXX")
trap 'rm -rf "$work"' EXIT
sh "$SELF/policy/snapshot.sh" --root . --out "$work/source"
status=0
for contract in notes-early pins-early version-linux-gate;do
 result=0
 report=$work/$contract
 sh "$SELF/policy/workflow/linux-gates.sh" --root . --snapshot "$work/source" --contract "$contract" --out "$report" || result=$?
 if [ -f "$report" ];then
  awk -F '\t' '$1=="result" {printf "%s: %s (%s) %s\n",$2,$3,$4,$5}' "$report"
 else
  printf '%s\n' "$contract: blocked (.) complete frozen workflow coverage is unavailable" >&2
  result=2
 fi
 if [ "$result" -gt "$status" ];then status=$result;fi
done
exit "$status"
