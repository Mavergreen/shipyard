#!/bin/sh
# platform: host-agnostic
# spec: tests/resolve-action-version-test.sh -- action installs use the registered consumer-ref resolver.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/resolve-action-version.sh" "$@"
