#!/bin/sh
# platform: host-agnostic
# spec: scripts/macho-slices.sh -- optional complete-read mode preserves default tuples and exposes failed candidate reads before packed-member selection.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/packed-reader.XXXXXX");trap 'rm -rf "$w"' EXIT
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;export LIPO OTOOL
printf 'int main(void){return 99;}\n' > "$w/main.c"
"$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-e,_main -Wl,-platform_version,macos,10.9,10.9 "$w/main.c" -o "$w/program"
sh "$here/scripts/macho-slices.sh" "$w/program" > "$w/default"
rc=0;sh "$here/scripts/macho-slices.sh" --require-readable "$w/program" > "$w/complete" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] && cmp -s "$w/default" "$w/complete" || { echo "FAIL: complete reader changed valid default tuple (exit $rc)";cat "$w/error";exit 1; }
printf '#!/bin/sh\nexit 1\n' > "$w/failed-lipo";chmod 755 "$w/failed-lipo"
rc=0;LIPO="$w/failed-lipo" sh "$here/scripts/macho-slices.sh" "$w/program" > "$w/legacy-failed" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -s "$w/legacy-failed" ] || { echo 'FAIL: default failed-read contract changed';exit 1; }
rc=0;LIPO="$w/failed-lipo" sh "$here/scripts/macho-slices.sh" --require-readable "$w/program" > "$w/required-failed" 2> "$w/error" || rc=$?
[ "$rc" = 4 ] && [ ! -s "$w/required-failed" ] || { echo "FAIL: candidate reader failure returned $rc";exit 1; }
printf 'ordinary data\n' > "$w/data"
rc=0;sh "$here/scripts/macho-slices.sh" --require-readable "$w/data" > "$w/non-native" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -s "$w/non-native" ] || { echo 'FAIL: ordinary data became a native image';exit 1; }
rc=0;OTOOL="$w/missing-otool" sh "$here/scripts/macho-slices.sh" --require-readable "$w/program" > "$w/no-reader" 2> "$w/error" || rc=$?
[ "$rc" = 4 ] && [ ! -s "$w/no-reader" ] || { echo 'FAIL: missing native reader was hidden';exit 1; }
printf '\312\376\272\276' > "$w/ambiguous"
rc=0;sh "$here/scripts/macho-slices.sh" --require-readable "$w/ambiguous" > "$w/ambiguous-out" 2> "$w/error" || rc=$?
[ "$rc" = 4 ] && [ ! -s "$w/ambiguous-out" ] || { echo 'FAIL: unreadable ambiguous candidate vanished';exit 1; }
# spec: scripts/macho-slices.sh -- a successful process with no architecture record is still an unreadable candidate.
printf '#!/bin/sh\nexit 0\n' > "$w/empty-lipo";chmod 755 "$w/empty-lipo"
rc=0;LIPO="$w/empty-lipo" sh "$here/scripts/macho-slices.sh" --require-readable "$w/program" > "$w/empty-result" 2> "$w/error" || rc=$?
[ "$rc" = 4 ] && [ ! -s "$w/empty-result" ] || { echo "FAIL: empty successful reader hid native candidate ($rc)";exit 1; }
# spec: scripts/macho-cxxabi.sh -- byte-swapped fat headers are native candidates too; failed reads cannot vanish during discovery.
header_failed=0
for header in '\276\272\376\312' '\277\272\376\312';do
 printf '%b' "$header" > "$w/swapped"
 rc=0;LIPO="$w/failed-lipo" sh "$here/scripts/macho-slices.sh" --require-readable "$w/swapped" > "$w/swapped-out" 2> "$w/error" || rc=$?
 if [ "$rc" != 4 ] || [ -s "$w/swapped-out" ];then echo "FAIL: swapped candidate vanished ($rc)";header_failed=1;fi
done
[ "$header_failed" = 0 ] || exit 1
printf 'PASS: policy-packed-reader\n'
