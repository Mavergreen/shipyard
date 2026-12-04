#!/bin/sh
# platform: host-agnostic
# spec: tests/sparkle-comparison-key-test.sh -- one validated key feeds both the native updater template and the appcast.
set -eu
[ $# = 1 ] || { echo 'usage: sparkle-comparison-key.sh VERSION' >&2; exit 2; }
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$SELF/lib/vercmp.sh"
# spec: tests/sparkle-comparison-key-test.sh -- packaging and OpenSSH patch counters occupy numeric fields
#       because Sparkle reads 1.2.3-mavericks.3 and 1.2.3-mavericks.4 as equal.
key=$(comparison_key "$1") || exit 2
if ! numeric "$key"; then
  printf "Sparkle comparison key '%s' (from version '%s') is not purely dotted-numeric\n" "$key" "$1" >&2
  exit 1
fi
printf '%s\n' "$key"
