#!/bin/sh
# platform: host-agnostic
# spec: scripts/assert_binary_compatible.sh -- an invalid caller-supplied denial expression cannot hide a real forbidden import behind a grep error and return clean.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-pattern.XXXXXX");trap 'rm -rf "$w"' EXIT
mkdir "$w/repo"
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
printf 'extern int clock_gettime(void);int main(void){return clock_gettime();}\n' > "$w/main.c"
"$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-e,_main -Wl,-undefined,dynamic_lookup -Wl,-platform_version,macos,10.9,10.9 "$w/main.c" -o "$w/program"
run() {
 expected=$1;shift;rc=0
 env -i PATH="$PATH" HOME="$HOME" MAVERICKS_DEVIATIONS_ROOT="$w/repo" NM="$cl/bin/llvm-nm" LIPO="$cl/bin/llvm-lipo" OTOOL="$cl/bin/llvm-otool" STRINGS="$cl/bin/llvm-strings" "$@" sh "$here/scripts/assert_binary_compatible.sh" "$w/program" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: compatibility pattern returned $rc expected $expected";cat "$w/out" "$w/error";exit 1; }
}
run 1
run 1 'MAVERICKS_POST_10_9_SYMBOLS=--help'
run 2 'MAVERICKS_POST_10_9_SYMBOLS=['
run 2 'MAVERICKS_POST_10_9_SYMBOLS=)@|('
printf 'PASS: policy-compatibility-pattern\n'
