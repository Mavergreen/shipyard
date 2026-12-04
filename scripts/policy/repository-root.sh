#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-tier-composition-test.sh tests/policy-remote-test.sh -- authenticated repository obligations require the complete physical Git root before local or remote interpretation.
set -eu
[ $# = 1 ] && [ -d "$1" ] || exit 2
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
root=$(CDPATH='' cd "$1" && pwd -P) || exit 2
repository_root=$(sh "$SELF/git-read.sh" "$root" rev-parse --show-toplevel) || exit 2
repository_root=$(CDPATH='' cd "$repository_root" && pwd -P) || exit 2
[ "$root" = "$repository_root" ] || { echo 'policy-remote: configuration requires the complete Git repository root' >&2;exit 2; }
printf '%s\n' "$root"
