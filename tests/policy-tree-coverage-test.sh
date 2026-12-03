#!/bin/sh
# platform: host-agnostic
# spec: scripts/build-equivalence.sh and scripts/check-standalone-archive.sh -- unsupported filesystem entries cannot disappear from complete comparisons or validated extracted trees.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/tree-coverage.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir -p "$w/a" "$w/b" "$w/repo" "$w/input/widget-1.2"
mkfifo "$w/a/pipe" "$w/b/pipe" "$w/input/widget-1.2/pipe"
failed=0;rc=0
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" "$w/a" "$w/b" > "$w/out" 2> "$w/error" || rc=$?
if [ "$rc" != 2 ];then echo "FAIL: equivalence ignored FIFO subjects ($rc)";failed=1;fi
(cd "$w/input" && COPYFILE_DISABLE=1 tar czf "$w/widget-1.2-macos-x86_64.tar.gz" widget-1.2) || exit 1
rc=0
sh "$here/scripts/check-standalone-archive.sh" --repo "$w/repo" --extract-out "$w/extracted" "$w/widget-1.2-macos-x86_64.tar.gz" > "$w/out" 2> "$w/error" || rc=$?
if [ "$rc" != 2 ] || [ -e "$w/extracted" ];then echo "FAIL: extraction exposed unmeasurable FIFO ($rc)";failed=1;fi
[ "$failed" = 0 ] || exit 1
printf 'PASS: policy-tree-coverage\n'
