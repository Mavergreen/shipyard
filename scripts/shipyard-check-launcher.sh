#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-installed-test.sh -- follow the link farm to this installation, never a source fallback.
set -eu
path=$0
case "$path" in */*) ;; *) path="$(command -v "$path")" ;; esac
links=0
while [ -L "$path" ]; do
  links=$((links+1))
  [ "$links" -le 40 ] || { echo 'shipyard-check: launcher link cycle' >&2; exit 2; }
  target="$(readlink "$path")"
  case "$target" in /*) path=$target ;; *) path="${path%/*}/$target" ;; esac
done
bin="$(CDPATH='' cd -P "$(dirname "$path")" && pwd)"
checker="${bin%/*}/share/cmake/MavericksShipyard/scripts/policy-check.sh"
[ -r "$checker" ] || { echo "shipyard-check: missing installed checker at $checker" >&2; exit 2; }
exec sh "$checker" "$@"
