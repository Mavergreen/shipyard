#!/bin/sh
# platform: host-agnostic
# spec: tests/build-updater-test.sh -- preserve the public updater entry point and the shared build inputs.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd -P)"
exec /bin/sh "$SELF/policy/rules/build-updater.sh" "$@"
