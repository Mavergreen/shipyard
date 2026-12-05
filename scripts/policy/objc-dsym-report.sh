#!/bin/sh
# platform: host-agnostic
# spec: tests/objc-dsym-evidence-test.sh -- a strict report must bind the supplied dSYM's DWARF bytes.
set -eu
[ "$#" = 2 ] || exit 2
dsym=$1; report=$2
if [ -d "$dsym" ];then
  dwarf=
  for member in "$dsym"/Contents/Resources/DWARF/*;do
    [ -f "$member" ] || continue
    [ -z "$dwarf" ] || exit 4
    dwarf=$member
  done
else
  dwarf=$dsym
fi
[ -f "$dwarf" ] && [ -f "$report" ] || exit 4
digest=$(shasum -a 256 < "$dwarf") || exit 4
grep -qF "\"dsym\": {\"sha256\": \"${digest%% *}\"}" "$report" || exit 4
