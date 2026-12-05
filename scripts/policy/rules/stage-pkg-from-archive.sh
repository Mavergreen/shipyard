#!/bin/sh
# platform: host-agnostic
# spec: tests/stage-pkg-from-archive-test.sh -- stage the package only from the validated archive and declared differences.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
exec /bin/sh "$SELF/stage_pkg_from_archive.sh" "$@"
