#!/bin/sh
# platform: host-agnostic
# spec: tests/check-standalone-archive-test.sh -- run the standalone reader's scoped observation.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" -ge 2 ] && [ "$#" -le 4 ] &&
  { [ "$#" = 2 ] || { [ "$#" = 4 ] && [ "$3" = --repo ]; }; } ||
  { echo 'usage: archive-native-execution.sh ARCHIVE NEW_REPORT [--repo DIR]' >&2;exit 2; }
archive=$1;report=$2;shift 2
exec sh "$SELF/../check-standalone-archive.sh" --native-execution-out "$report" "$@" "$archive"
