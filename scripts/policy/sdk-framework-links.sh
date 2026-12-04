#!/bin/sh
# platform: host-agnostic
# spec: tests/fetch-sdk-test.sh -- fetch an SDK with the shared framework restoration boundary.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/fetch_sdk.sh" "$@"
