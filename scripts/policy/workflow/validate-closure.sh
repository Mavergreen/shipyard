#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-closure-validation-test.sh -- publish a freshly rederived closure only when every supplied byte and subject agrees with current source.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
root=;snapshot=;entry=;closure=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--entry)entry=$2;;--closure)closure=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -n "$entry" ] && [ -d "$closure" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P);closure=$(CDPATH='' cd "$closure" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*|"$closure/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/closure-consumer.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -rf "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
# spec: tests/policy-workflow-closure-validation-test.sh -- Neither the caller's manifest hashes nor its parsed models confer trust. Reuse the sole closure builder and source reader to derive the expected bundle.

sh "$SELF/closure.sh" --root "$root" --snapshot "$snapshot" --entry "$entry" --out "$w/expected" || exit 2
(cd "$closure" && find . ! -type d ! -type f -print) > "$w/special" || exit 2
[ ! -s "$w/special" ] || exit 2
(cd "$closure" && find . -print) > "$w/actual-paths" || exit 2
(cd "$w/expected" && find . -print) > "$w/expected-paths" || exit 2
sort "$w/actual-paths" > "$w/actual-sorted";sort "$w/expected-paths" > "$w/expected-sorted"
cmp -s "$w/actual-sorted" "$w/expected-sorted" || exit 2
while IFS= read -r path;do
 if [ -f "$w/expected/$path" ];then cmp -s "$w/expected/$path" "$closure/$path" || exit 2;fi
done < "$w/expected-sorted"
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current" || exit 2
cmp -s "$w/expected/snapshot.tsv" "$w/current" || exit 2
pending=$(mktemp -d "$out.pending.XXXXXX")
cp -R "$w/expected/." "$pending/" || exit 2
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out" || exit 2
pending=;finished=1
