#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-toolchain-sdk-dependencies-test.sh -- measure unconditional SDK dependencies from the registered toolchain manifest.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "$#" = 2 ] && [ -f "$2" ] && [ ! -L "$2" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/toolchain-sdk-dependencies.XXXXXX")
trap 'rm -rf "$w"' EXIT
blocked() { printf 'toolchain-sdk-dependencies: %s\n' "$1" >&2;exit 2; }
case "$1" in
 --manifest) cp "$2" "$w/manifest" || blocked 'cannot read the manifest';;
 --package) sh "$SELF/pkg_read.sh" manifest "$2" "$w/manifest" || blocked 'cannot read a unique package manifest';;
 *) printf '%s\n' 'usage: toolchain-sdk-dependencies.sh --manifest FILE | --package PKG' >&2;exit 2;;
esac
reader=$(sh "$SELF/fetch_stevedore.sh") || blocked 'cannot find the pinned plist reader'
"$reader" plist xml1 "$w/manifest" > "$w/canonical" || blocked 'cannot read the manifest plist'
product=$("$reader" plist get "$w/manifest" product) || blocked 'the manifest lacks a product'
[ "$product" = clang22 ] || blocked 'this check expects the registered clang22 toolchain'
identifier=$("$reader" plist get "$w/manifest" identifier) || blocked 'the manifest lacks an identifier'
expected=$(sh "$SELF/product-name.sh" identifier "$product") || blocked 'cannot read the registered toolchain identity'
[ "$identifier" = "$expected" ] || blocked 'the toolchain manifest identifier does not match its registry entry'
# spec: tests/policy-toolchain-sdk-dependencies-test.sh -- the pinned reader indents canonical XML with one tab per level.
awk '
 $0=="\t<key>requires</key>" {next_line=1;next}
 next_line {reading=($0=="\t<array>");next_line=0;next}
 reading && $0=="\t</array>" {reading=0;next}
 reading && /^\t\t<string>sdk10-9(&gt;=[A-Za-z0-9._-]+)?<\/string>$/ {sdk109++}
 reading && /^\t\t<string>sdk11-3(&gt;=[A-Za-z0-9._-]+)?<\/string>$/ {sdk113++}
 END {
  if(sdk109!=1)print "sdk10-9"
  if(sdk113!=1)print "sdk11-3"
 }
' "$w/canonical" > "$w/missing"
status=0
while IFS= read -r sdk;do
 printf 'toolchain-sdk-dependencies: clang22 must require exactly one %s for every host\n' "$sdk" >&2
 status=1
done < "$w/missing"
exit "$status"
