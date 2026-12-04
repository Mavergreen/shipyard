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
  if [ -x /usr/bin/readlink ];then target=$(/usr/bin/readlink "$path")
  elif [ -x /bin/readlink ];then target=$(/bin/readlink "$path")
  else echo 'shipyard-check: system readlink is unavailable' >&2;exit 2;fi
  case "$target" in /*) path=$target ;; *) path="${path%/*}/$target" ;; esac
done
case "$path" in */*)parent=${path%/*};;*)parent=.;;esac
[ -n "$parent" ] || parent=/
bin=$(CDPATH='' cd -P "$parent" && pwd)
checker="${bin%/*}/share/cmake/MavericksShipyard/scripts/policy-check.sh"
[ -r "$checker" ] || { echo "shipyard-check: missing installed checker at $checker" >&2; exit 2; }
exec /bin/sh "$checker" "$@"
