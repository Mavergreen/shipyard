#!/bin/sh
# platform: host-agnostic
#   usage: fetch-host-libcxx-test.sh
# spec: scripts/fetch_host_libcxx.sh header -- a clang22 of another LLVM version than the llvm-project pin is refused,
#       both versions named; a cached prefix is printed with no network; on x86_64 Linux the prefix is built.
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/fetch-host-libcxx-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
T=$(CDPATH="" cd "$T" && pwd -P)
fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; [ ! -f "$T/err" ] || sed 's/^/    | /' "$T/err"; fails=$((fails + 1)); }
S="$ROOT/scripts/fetch_host_libcxx.sh"
pin=22.1.8; digest=922f1817a0df7b1489272d18134ee0087a8b068828f87ac63b9861b1a9965888
CLANG22_PINS="${FETCH_HOST_LIBCXX_TEST_CLANG22_PINS:-$ROOT/components/clang22}"
real_llvm=$(tr -d ' \t\n' <"$CLANG22_PINS/version"); real_llvm=${real_llvm%%-*}
if [ "$real_llvm" != "$pin" ]; then
  echo "FAIL: components/clang22/version is LLVM $real_llvm; this test's llvm-project pin ($pin $digest) must be bumped alongside clang22"
  exit 1
fi

mkdir -p "$T/pin" "$T/clang/bin"
printf '%s\n' '#!/bin/sh' 'printf "clang version %s\n" "${FAKE_LLVM_VERSION:-22.1.8}"' > "$T/clang/bin/clang"
cp "$T/clang/bin/clang" "$T/clang/bin/clang++"
chmod 755 "$T/clang/bin/clang" "$T/clang/bin/clang++"
printf '22.1.9-mavericks.1\n' >"$T/pin/version"
printf '%s %s\n' "$pin" "$digest" >"$T/pin/llvm-project"
rc=0; sh "$S" "$T/pin" "$T/clang" >"$T/out" 2>"$T/err" || rc=$?
if [ "$rc" = 1 ] && grep -q '22\.1\.9' "$T/err" && grep -q '22\.1\.8' "$T/err"; then
  pass 'a clang22 of another LLVM version is refused, naming both versions'
else fail "mismatch: exit $rc"; fi

printf '22.1.8-mavericks.1\n' >"$T/pin/version"
cached="$T/cache/22.1.8-mavericks.1-pic"
mkdir -p "$cached/lib" "$cached/include/c++/v1"
printf '!<arch>\n' > "$cached/lib/libc++.a"
printf '!<arch>\n' > "$cached/lib/libc++abi.a"
printf '#pragma once\n' > "$cached/include/c++/v1/__config_site"
printf '%s %s\n' "$pin" "$digest" > "$cached/.shipyard-llvm-project"
rc=0
out=$(FAKE_LLVM_VERSION=22.1.9 MAVERGREEN_HOST_LIBCXX_CACHE="$T/cache" \
  sh "$S" "$T/pin" "$T/clang" 2>"$T/err") || rc=$?
if [ "$rc" = 1 ] && [ -z "$out" ] && grep -q '22\.1\.9' "$T/err" && grep -q '22\.1\.8' "$T/err"; then
  pass 'the selected compiler must match LLVM even when a cache entry exists'
else fail "actual compiler version mismatch: exit $rc, printed '$out'"; fi
rc=0
out=$(MAVERGREEN_HOST_LIBCXX_CACHE="$T/cache" SHIPYARD_FETCH_TRIES=1 \
  sh "$S" "$T/pin" "$T/clang" 2>"$T/err") || rc=$?
if [ "$rc" = 0 ] && [ "$out" = "$cached" ]; then
  pass 'a cache entry bound to the exact llvm-project pin is printed without a fetch'
else fail "cache: exit $rc, printed '$out'"; fi
mkdir "$cached.lock"
printf '%s %064d\n' "$pin" 0 > "$cached/.shipyard-llvm-project"
rc=0
out=$(MAVERGREEN_HOST_LIBCXX_CACHE="$T/cache" SHIPYARD_FETCH_TRIES=1 \
  sh "$S" "$T/pin" "$T/clang" 2>"$T/err") || rc=$?
if [ "$rc" = 1 ] && [ -z "$out" ] && grep -q 'already building' "$T/err"; then
  pass 'a changed source digest cannot hit the cache or take over an active build'
else fail "unpinned cache: exit $rc, printed '$out'"; fi

if [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ]; then
  cp "$CLANG22_PINS/version" "$T/pin/"
  printf '%s %s\n' "$pin" "$digest" >"$T/pin/llvm-project"
  CL=$(sh "$ROOT/scripts/fetch_clang22.sh" "$T/pin" 2>"$T/err") || { fail 'fetch clang22'; CL=; }
  if [ -n "$CL" ]; then
    rc=0; out=$(MAVERGREEN_HOST_LIBCXX_CACHE="$T/full" sh "$S" "$T/pin" "$CL" 2>"$T/err") || rc=$?
    if [ "$rc" = 0 ] && [ -f "$out/lib/libc++.a" ] && [ -f "$out/lib/libc++abi.a" ] && [ -f "$out/include/c++/v1/__config_site" ]; then
      pass "the full build prints a prefix holding libc++.a and libc++abi.a"
      echo "ok: built prefix $out holds lib/libc++.a and lib/libc++abi.a"
      printf '%s\n' 'void f() { try { throw 1; } catch (int) {} }' >"$T/pic.cpp"
      if "$CL/bin/clang++" --no-default-config -rtlib=libgcc --unwindlib=libgcc -fPIC -nostdinc++ -isystem "$out/include/c++/v1" \
        -shared -fuse-ld=lld --ld-path="$CL/bin/ld.lld" -nostdlib++ "$T/pic.cpp" "$out/lib/libc++.a" "$out/lib/libc++abi.a" \
        -o "$T/pic.so" 2>"$T/err"; then
        pass "a shared object links the built libc++.a and libc++abi.a"
        echo "ok: $T/pic.so links lib/libc++.a and lib/libc++abi.a with -shared"
      else fail "a shared object cannot link the built libc++.a and libc++abi.a"; fi
    else fail "full build: exit $rc, printed '$out'"; fi
  fi
else echo "NOTE: the full build runs on x86_64 Linux only"; fi
[ "$fails" -eq 0 ]
printf 'PASS: fetch-host-libcxx\n'
