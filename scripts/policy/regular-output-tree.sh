#!/bin/sh
# platform: host-agnostic
# spec: tests/test-evidence-artifact-test.sh and tests/policy-artifact-inventory-test.sh -- links and special files cannot disappear from a distribution measurement's ordinary-file snapshot.
set -eu
[ $# = 1 ] && [ -d "$1" ] && [ ! -L "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/regular-output-tree.XXXXXX")
trap 'rm -rf "$w"' EXIT
find "$1" ! -type d ! -type f -print > "$w/special" || exit 2
[ ! -s "$w/special" ] || { printf 'regular-output-tree: distribution contains a link or unsupported file type\n' >&2;exit 2; }
