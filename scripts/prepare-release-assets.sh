#!/bin/sh
# platform: host-agnostic
#   usage: prepare-release-assets.sh CALLER_CHECKOUT DIST NOTES VERSION required|none true|false
# spec: tests/policy-publisher-assets-test.sh -- validate notes and publish the exact checked asset paths to GitHub Actions.
set -eu
[ "$#" = 6 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
caller=$1;dist=${2%/};notes=$3;version=$4;assets=$5;checksums=$6
[ -n "$dist" ] && [ -n "$notes" ] && [ -n "${GITHUB_OUTPUT:-}" ] || exit 2
case "$assets" in
 required)set -- ;;
 none)
  sh "$SELF/check-release-assets-declaration.sh" "$caller"
  set -- --notes-only ;;
 *)printf '::error::assets must be required or none\n' >&2;exit 1;;
esac
case "$checksums" in
 true|false) ;;
 *)printf '::error::checksums must be true or false\n' >&2;exit 1;;
esac
files=$(sh "$SELF/release-assets.sh" "$@" "$dist" "$notes")
sh "$SELF/check-release-notes.sh" "$dist/$notes" "$version"

if [ "$checksums" = true ] && [ -n "$files" ];then
 checksum=$(mktemp "$dist/.SHA256SUMS.XXXXXX")
 trap 'rm -f "$checksum"' EXIT
 expected=$(printf '%s\n' "$files" | while IFS= read -r file;do printf '%s\n' "${file#"$dist"/}";done)
 write_checksums() (
  cd "$dist" || exit 1
  while IFS= read -r file;do shasum -a 256 -- "$file" || exit 1;done
 )
 printf '%s\n' "$expected" | write_checksums > "$checksum"
 if ! (cd "$dist" && shasum -a 256 -c "${checksum##*/}");then
  printf '::error::SHA256SUMS does not verify the selected asset bytes\n' >&2;exit 1
 fi
 actual=$(sed 's/^[0-9a-f]*  //' "$checksum")
 if [ "$actual" != "$expected" ];then
  printf '::error::SHA256SUMS does not list exactly the assets supplied to the publisher\n' >&2;exit 1
 fi
 mv -f "$checksum" "$dist/SHA256SUMS"
 files="$files
$dist/SHA256SUMS"
fi
printf '=== assets ===\n%s\n=== body ===\n' "$files"
cat "$dist/$notes"
printf 'files<<EOF\n%s\nEOF\n' "$files" >> "$GITHUB_OUTPUT"
