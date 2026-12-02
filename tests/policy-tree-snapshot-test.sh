#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/tree-digest.sh -- prepared-source identity covers names, bytes, modes and link targets without Git.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-tree.XXXXXX")"; trap 'rm -rf "$w"' EXIT
mkdir "$w/tree"; printf 'one\n' > "$w/tree/a file"; chmod 644 "$w/tree/a file"
ln -s 'a file' "$w/tree/link"
S="$here/scripts/policy/tree-digest.sh"
a="$(sh "$S" "$w/tree")"; b="$(sh "$S" "$w/tree")"; [ "$a" = "$b" ] && [ "${#a}" = 64 ] || exit 1
chmod 755 "$w/tree/a file"; b="$(sh "$S" "$w/tree")"; [ "$a" != "$b" ] || exit 1
chmod 644 "$w/tree/a file"; printf 'two\n' > "$w/tree/a file"; b="$(sh "$S" "$w/tree")"; [ "$a" != "$b" ] || exit 1
printf 'one\n' > "$w/tree/a file"; rm "$w/tree/link"; ln -s nowhere "$w/tree/link"
b="$(sh "$S" "$w/tree")"; [ "$a" != "$b" ] || exit 1
mkdir "$w/tree/.superpowers"
printf 'private upstream bytes\n' > "$w/tree/.superpowers/file"
a="$(sh "$S" "$w/tree")"
printf 'changed upstream bytes\n' > "$w/tree/.superpowers/file"
b="$(sh "$S" "$w/tree")"; [ "$a" != "$b" ] || { echo 'FAIL: tree digest omitted scratch-named upstream files'; exit 1; }
printf 'PASS: policy-tree-snapshot\n'
