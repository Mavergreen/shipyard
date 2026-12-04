#!/bin/sh
# platform: host-agnostic
# spec: tests/mavericks-mode-test.sh -- classify only a completed native 10.9 version observation as Mavericks.
set -eu
# platform: guarded macOS-only call -- uname on the same condition keeps sw_vers off Linux.
if host=$(uname -s) && [ "$host" = Darwin ] && version=$(sw_vers -productVersion 2>/dev/null) &&
   printf '%s\n' "$version" | LC_ALL=C grep -Eq '^10\.9(\.[0-9]+)?$'; then
  printf '%s\n' mavericks
else
  printf '%s\n' modern
fi
