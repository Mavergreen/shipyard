#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-comment-golden-test.sh -- observed conversion evidence retains the diagnostic selected for the original rationale.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
case "${1-}" in
 mutation)shift;exec sh "$SELF/comment-mutation.sh" "$@";;
 wire)shift;exec sh "$SELF/comment-golden.sh" "$@";;
 *)echo 'usage: comment-conversion.sh mutation|wire [operation options]' >&2;exit 2;;
esac
