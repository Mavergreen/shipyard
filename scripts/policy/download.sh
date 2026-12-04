#!/bin/sh
# platform: host-agnostic
# spec: tests/mavericks_fetch.bats -- use the same retry and publication path as product fetches.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$SELF/mavericks_fetch.sh"
shipyard_curl "$@"
