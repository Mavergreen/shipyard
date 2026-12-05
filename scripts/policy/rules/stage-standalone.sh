#!/bin/sh
# platform: host-agnostic
# spec: tests/stage-standalone-test.sh -- create the release archive with the public staging operation.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
exec /bin/sh "$SELF/stage_standalone.sh" "$@"
