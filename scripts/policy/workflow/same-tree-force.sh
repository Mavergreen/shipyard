#!/bin/sh
# platform: host-agnostic
#   usage: same-tree-force.sh EVENT FULL_BUILD PUBLISH
# spec: tests/same-tree-action-test.sh -- force a real build before a same-tree lookup can reuse an older green run.
set -eu
[ "$#" = 3 ] || exit 2
event=$1;full_build=${2:-false};publish=$3
if [ -z "$event" ] || [ "$event" = schedule ] || [ "$full_build" != false ];then
 printf 'build-required\n'
else
 case "$publish" in
  false|no)printf 'reuse-eligible\n';;
  *)printf 'build-required\n';;
 esac
fi
