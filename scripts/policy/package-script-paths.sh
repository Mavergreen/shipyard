#!/bin/sh
# platform: host-agnostic -- Mavericks supplies Python 2.7, and Linux release inputs use Python 3.
# spec: tests/kext-facts-test.sh and tests/policy-pkg-volume-test.sh -- use one parser for PackageInfo script references.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if command -v python3 >/dev/null 2>&1;then
  exec python3 "$SELF/package-script-paths.py" "$@"
fi
if command -v python >/dev/null 2>&1;then
  exec python "$SELF/package-script-paths.py" "$@"
fi
echo 'package-script-paths: cannot read PackageInfo without Python' >&2
exit 1
