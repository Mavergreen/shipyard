#!/bin/sh
# platform: host-agnostic
# spec: tests/mavericks-presets-test.sh -- compare both the authored path and the resolved directory against the source checkout.
set -eu
[ "$#" = 2 ] || exit 2
source=$1;build=$2
case "$source" in /*);;*)exit 2;;esac
case "$build" in /*);;*)exit 2;;esac
[ -d "$source" ] && [ -d "$build" ] || exit 2
physical=$(CDPATH='' cd "$build" && pwd -P)
if [ / -ef "$source" ];then exit 1;fi
for directory in "$build" "$physical";do
 while [ -n "$directory" ];do
  if [ "$directory" -ef "$source" ];then exit 1;fi
  directory=${directory%/*}
 done
done
