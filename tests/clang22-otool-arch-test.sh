#!/bin/sh
# platform: host-agnostic
# platform: LLVM 22's llvm-otool ignores -arch and reads the host's slice; clang22's patches/0013 fixes that
#           from 22.1.8-mavericks.52 (QUEUE 381)
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
CL="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22" 2>/dev/null)" || { echo "SKIP: no clang22 to fetch"; exit 77; }
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/otool-arch.XXXXXX")" && pwd)"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $*"; exit 1; }
cd "$w"

printf 'int f(void) { return 1; }\n' > f.c
for a in i386 x86_64; do
  "$CL/bin/clang" --no-default-config -target "$a-apple-macos10.9" -c f.c -o "$a.o"
done
"$CL/bin/llvm-lipo" -create i386.o x86_64.o -output fat.o

for want in "i386 7" "x86_64 16777223"; do
  a="${want% *}"
  got="$("$CL/bin/llvm-otool" -arch "$a" -h fat.o | awk '/^ *0xfe/ { print $2 }' | tr '\n' ' ')"
  [ "$got" = "${want#* } " ] || fail "llvm-otool -arch $a read cputype '$got', want ${want#* }: the pinned clang22 ignores -arch"
  echo "ok: llvm-otool -arch $a reads the $a slice"
done
