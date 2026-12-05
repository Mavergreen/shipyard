#!/bin/sh
# platform: host-agnostic
# spec: tests/install-action-linux-version-test.sh -- publish build paths only after validating the selected installed prefix.
set -eu
[ "$#" -eq 2 ] || exit 2
mode=$1
prefix=$2
case "$mode" in linux|macos) ;; *) exit 2 ;; esac
nl='
'
cr=$(printf '\r')
case "$prefix" in
  *"$nl"*|*"$cr"*) exit 2 ;;
  /*/shipyard) ;;
  *) exit 2 ;;
esac
modules="$prefix/share/cmake/MavericksShipyard"
scripts="$modules/scripts"
bin="${prefix%/*}/bin"
die() { printf 'shipyard-install: %s\n' "$*" >&2; exit 1; }
[ -d "$scripts" ] && [ -s "$modules/MavericksShipyardConfig.cmake" ] ||
  die "installed scripts or CMake config missing under $modules"
for tool in shipyard-cmake shipyard-ctest shipyard-cpack; do
  [ -x "$prefix/bin/$tool" ] && [ -x "$bin/$tool" ] &&
    [ "$(readlink "$bin/$tool")" = "../shipyard/bin/$tool" ] ||
    die "launcher $bin/$tool does not resolve to the selected prefix"
done
version=$("$bin/shipyard-cmake" --version) || die "cannot run the selected shipyard-cmake"
[ -n "$version" ] || die "the selected shipyard-cmake returned no version"
printf 'SHIPYARD_SCRIPTS=%s\n' "$scripts" >> "${GITHUB_ENV:?}"
if [ "$mode" = linux ]; then
  printf 'MavericksShipyard_DIR=%s\n' "$modules" >> "$GITHUB_ENV"
fi
printf '%s\n' "$bin" >> "${GITHUB_PATH:?}"
printf '%s\n' "$version" | sed -n '1p'
