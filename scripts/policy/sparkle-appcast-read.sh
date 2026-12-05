#!/bin/sh
# platform: host-agnostic -- a stock Mavericks host supplies Python 2.7, and Linux release jobs use Python 3.
# spec: tests/policy-artifact-appcast-xml-test.sh -- artifact and installed-client checks use the same XML reader.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if command -v python3 >/dev/null 2>&1;then
  exec python3 "$SELF/sparkle-live-enclosure.py" "$@"
fi
if command -v python >/dev/null 2>&1;then
  exec python "$SELF/sparkle-live-enclosure.py" "$@"
fi
echo 'sparkle-appcast-read: cannot read the XML feed without Python' >&2
exit 1
