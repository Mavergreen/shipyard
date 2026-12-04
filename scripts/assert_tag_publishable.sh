#!/bin/sh
# platform: host-agnostic
# spec: tests/assert_tag_publishable.bats -- use the native publication tag guard.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/assert-tag-publishable.sh" "$@"
