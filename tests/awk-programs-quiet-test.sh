#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/read.awk -- every tracked awk program compiles silently under each available awk, since bats and policy readers capture its stderr;
#       a library fragment compiled alone may call functions its companion file defines.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/awk-programs-quiet.XXXXXX");trap 'rm -rf "$w"' EXIT
checked=0
printf 'BEGIN{exit}\nEND{exit}\n' > "$w/stop.awk"
for impl in awk gawk mawk;do
 command -v "$impl" > /dev/null 2>&1 || continue
 git -C "$here" ls-files -z -- '*.awk' | xargs -0 -n 1 printf '%s\n' > "$w/programs"
 while IFS= read -r program;do
  rc=0
  LC_ALL=C "$impl" -f "$w/stop.awk" -f "$here/$program" < /dev/null > /dev/null 2> "$w/diagnostics" || rc=$?
  grep -v 'function [A-Za-z_][A-Za-z_0-9]* never defined$' "$w/diagnostics" > "$w/warnings" || :
  if [ -s "$w/warnings" ];then
   printf 'FAIL: %s prints diagnostics compiling %s\n' "$impl" "$program";cat "$w/warnings";exit 1
  fi
  checked=$((checked + 1))
 done < "$w/programs"
done
[ "$checked" -gt 0 ] || { echo 'FAIL: no awk program was checked';exit 1; }
printf 'PASS: awk-programs-quiet\n'
