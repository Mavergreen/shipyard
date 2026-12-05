#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-install-hook-status-test.sh -- inspect Installer hook syntax and status constructs without executing the author input.
set -eu
LC_ALL=C; export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
if [ "$#" -ne 1 ] || [ ! -f "$1" ] || [ ! -r "$1" ] || [ -L "$1" ]; then
  echo 'usage: install-hook-status.sh REGULAR_HOOK_FILE' >&2
  exit 2
fi
hook=$1
case "$hook" in /*) ;; *) hook=$PWD/$hook ;; esac
if ! sh -n "$hook"; then
  printf 'install-hook-status: %s is not valid sh\n' "$hook" >&2
  exit 1
fi
findings=$(awk -v check=installer-hook -f "$SELF/host-tools.awk" < "$hook") || exit 2
tab=$(printf '\t')
if [ -n "$findings" ]; then
  while IFS="$tab" read -r line operation text; do
    printf 'install-hook-status: %s:%s: %s bypasses the hook status contract\n' "$hook" "$line" "$operation" >&2
  done <<FINDINGS
$findings
FINDINGS
  echo 'install-hook-status: record essential command failures and return the final explicit status' >&2
  exit 1
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/install-hook-status.XXXXXX")
trap 'rm -rf "$w"' EXIT
awk 'BEGIN{print "@@unit\t1"} {print NR "\t" $0}' "$hook" > "$w/units"
if ! sh "$SELF/check-shell-portability.sh" --inspect-hook-tail "$w/units" > "$w/parsed" ||
   ! grep -qx "1${tab}complete" "$w/parsed"; then
  printf 'install-hook-status: could not establish the final status of %s\n' "$hook" >&2
  exit 2
fi
line=$(awk -F '\t' '$3=="hook-tail" {print $2}' "$w/parsed")
if [ -n "$line" ]; then
  printf 'install-hook-status: %s:%s: terminal ROOT guard can fail on an alternate volume\n' "$hook" "$line" >&2
  echo 'install-hook-status: use an if block and return the explicit hook status' >&2
  exit 1
fi
