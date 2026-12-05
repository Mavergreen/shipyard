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
for contract in notes-early pins-early version-linux-gate release-model-declared linux-build toolchain-pinned darwin-guest;do
 result=0
 report=$work/$contract
 case "$contract" in
  release-model-declared)sh "$SELF/policy/workflow/release-model.sh" --root . --snapshot "$work/source" --out "$report" || result=$?;;
  linux-build)sh "$SELF/policy/workflow/linux-build.sh" --root . --snapshot "$work/source" --out "$report" || result=$?;;
  toolchain-pinned)sh "$SELF/policy/workflow/model.sh" toolchain-pins --root . --entry .github/workflows/release.yml --snapshot "$work/source" --out "$report" || result=$?;;
  darwin-guest)sh "$SELF/policy/workflow/model.sh" darwin-guest --root . --entry .github/workflows/release.yml --snapshot "$work/source" --out "$report" || result=$?;;
  *)sh "$SELF/policy/workflow/linux-gates.sh" --root . --snapshot "$work/source" --contract "$contract" --out "$report" || result=$?;;
 esac
 if [ -f "$report" ];then
  awk -F '\t' '$1=="result" {printf "%s: %s (%s) %s\n",$2,$3,$4,$5}' "$report"
 else
  printf '%s\n' "$contract: blocked (.) complete frozen workflow coverage is unavailable" >&2
  result=2
 fi
 if [ "$result" -gt "$status" ];then status=$result;fi
done
exit "$status"
