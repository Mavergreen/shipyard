#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/product-disclaimer.sh -- require a public, standalone community-build and non-affiliation statement.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/product-disclaimer-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
check=$here/scripts/policy/product-disclaimer.sh
r=$w/README.md
run() {
 rc=0
 sh "$check" "$r" > "$w/result" 2> "$w/error" || rc=$?
 [ "$rc" = "$1" ] || { cat "$w/error";printf 'FAIL: got exit %s, expected %s\n' "$rc";exit 1; }
}
printf '%s\n' '# OpenSSH for Mavericks' '' '**Unofficial community build. Not affiliated with the OpenSSH or OpenBSD project.**' > "$r"
run 0
printf '%s\n' 'Unofficial community build, not' 'affiliated with the upstream project.' > "$r"
run 0
printf '%s\n' 'An unofficial community build.' '' 'Upstream documentation: https://example.test/' > "$r"
run 1
printf '%s\n' '~~~markdown' 'Unofficial community build. Not affiliated with upstream.' '~~~' > "$r"
run 1
printf '%s\n' '<!--' 'Unofficial community build. Not affiliated with upstream.' '-->' > "$r"
run 1
printf '%s\n' '<div hidden>' '' 'Unofficial community build. Not affiliated with upstream.' '' '</div>' > "$r"
run 1
printf '%s\n' '> Unofficial community build. Not affiliated with upstream.' > "$r"
run 1
printf '%s\n' '    Unofficial community build. Not affiliated with upstream.' > "$r"
run 1
printf '%s\n' 'Unofficial community build. Not affiliated with .' > "$r"
run 1
rm "$r"
run 2
printf 'PASS: policy-product-disclaimer\n'
