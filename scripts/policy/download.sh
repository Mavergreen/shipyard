#!/bin/sh
# platform: host-agnostic
# spec: tests/mavericks_fetch.bats -- inspect the same verified fetch, progress, retry and publication path as product fetches.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$SELF/mavericks_fetch.sh"
case "${1:-}" in
  --verified) shift; [ "$#" -eq 4 ] || exit 2; shipyard_fetch_verified "$@" ;;
  --extract) shift; [ "$#" -ge 4 ] || exit 2; shipyard_fetch_extract "$@" ;;
  *) shipyard_curl "$@" ;;
esac
