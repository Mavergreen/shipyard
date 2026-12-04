#!/bin/sh
# platform: host-agnostic
# spec: tests/fetch-verify-stamp-test.sh -- fetch and validate the same cached tree as the public product fetcher.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/fetch_product_tar.sh" "$@"
