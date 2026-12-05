#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-release-runtime-host-test.sh -- recognize the native Intel Mavericks host from both OS and kernel identity.
set -eu
[ "$#" = 5 ] || exit 2
[ "$1" = Darwin ] && [ "$4" = x86_64 ] && [ "$5" = x86_64 ] || exit 1
case "$2:$3" in 10.9:13.*|10.9.*:13.*);;*)exit 1;;esac
LC_ALL=C awk -v version="$2" -v kernel="$3" '
 BEGIN {exit !(version~/^10[.]9([.][0-9]+)?$/ && kernel~/^13([.][0-9]+)+$/)}
'
