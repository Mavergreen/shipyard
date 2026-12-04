#!/bin/sh
# platform: host-agnostic
# spec: tests/install-products-test.sh -- use the real installer's staged prefix publication and rollback.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/install-products.sh" "$@"
