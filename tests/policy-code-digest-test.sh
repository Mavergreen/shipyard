#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/code-digest.sh -- one location-independent code/data identity is shared by policy consumers.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
a=$(sh "$here/scripts/policy/code-digest.sh")
b=$(sh "$here/scripts/policy/remote.sh" version)
[ "$a" = "$b" ] && [ "${#a}" = 64 ] || { echo 'FAIL: policy consumers use different code identities';exit 1; }
printf '%s\n' "$a" | awk '/^[0-9a-f]+$/ {ok=1} END{exit !ok}'
printf 'PASS: policy-code-digest\n'
