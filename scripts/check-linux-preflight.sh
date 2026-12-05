#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-linux-preflight-test.sh -- local and reusable workflow callers share strict source-bound release gates.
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
for contract in notes-early pins-early version-linux-gate release-model-declared;do
 result=0
 report=$work/$contract
 if [ "$contract" = release-model-declared ];then
  sh "$SELF/policy/workflow/release-model.sh" --root . --snapshot "$work/source" --out "$report" || result=$?
 else
  sh "$SELF/policy/workflow/linux-gates.sh" --root . --snapshot "$work/source" --contract "$contract" --out "$report" || result=$?
 fi
 if [ -f "$report" ];then
  awk -F '\t' '$1=="result" {printf "%s: %s (%s) %s\n",$2,$3,$4,$5}' "$report"
 else
  printf '%s\n' "$contract: blocked (.) complete frozen workflow coverage is unavailable" >&2
  result=2
 fi
 if [ "$result" -gt "$status" ];then status=$result;fi
done
exit "$status"
