#!/bin/sh
# platform: host-agnostic
#   usage: mavericks_mode.sh
#          Prints "mavericks" when running on OS X 10.9, else "modern". The sh companion to
#          MavericksMode.cmake, for build/gate scripts. POSIX sh; no bashisms.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/build-mode.sh"
