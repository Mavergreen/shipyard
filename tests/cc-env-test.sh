#!/bin/sh
# platform: host-agnostic
#   usage: cc-env-test.sh
#          cc-env.sh prints, for a script-driven C/C++ build of one arch, clang22's compilers and llvm-
#          tools, the arch's SDK, and CFLAGS/CXXFLAGS/LDFLAGS carrying its target, floor and sysroot;
#          the floor is shipyard_sdk_floor's, never the script's own; x86_64 keeps clang22's default
#          config, arm64 drops it and links with lld; i386 is refused naming the missing sdk-pins.sh
#          rule, arm64 is refused on 10.9; --sh output evals to the same values; a bad flag exits 2.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
E="$here/../scripts/cc-env.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/cc-env.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: cc-env: $1"; [ ! -f "$w/out" ] || cat "$w/out"; exit 1; }
mkdir -p "$w/cl/bin" "$w/sdk/usr/include" "$w/pins/clang22"
for t in clang clang++ llvm-ar llvm-ranlib llvm-lipo llvm-otool llvm-nm llvm-strip llvm-install-name-tool llvm-strings ld64.lld; do
  printf '#!/bin/sh\n' > "$w/cl/bin/$t"; chmod +x "$w/cl/bin/$t"
done
printf '22.1.8-mavericks.99\n' > "$w/pins/clang22/version"
want() {
  grep -qxF "$1" "$w/out" || fail "no line $1"
}
has() {
  grep "^$1=" "$w/out" | grep -qF -- "$2" || fail "$1 lacks $2"
}
hasnt() {
  if grep "^$1=" "$w/out" | grep -qF -- "$2"; then fail "$1 carries $2"; fi
}
run() {
  CC_ENV_MODE="${MODE:-modern}" sh "$E" --clang22 "$w/cl" --sdk "$w/sdk" "$@" "$w/pins/clang22"
}

test_x86_64_rows() {
  run --arch x86_64 > "$w/out" || fail "x86_64 is accepted"
  want "CC=$w/cl/bin/clang"
  want "CXX=$w/cl/bin/clang++"
  for p in AR=llvm-ar RANLIB=llvm-ranlib NM=llvm-nm STRIP=llvm-strip LIPO=llvm-lipo OTOOL=llvm-otool \
      INSTALL_NAME_TOOL=llvm-install-name-tool STRINGS=llvm-strings; do
    want "${p%%=*}=$w/cl/bin/${p#*=}"
  done
  want "SDKROOT=$w/sdk"
  want "MACOSX_DEPLOYMENT_TARGET=10.9"
  for v in CFLAGS CXXFLAGS LDFLAGS; do
    has $v "--target=x86_64-apple-macos10.9"
    has $v "-isysroot $w/sdk"
    hasnt $v "--no-default-config"
    hasnt $v "-fuse-ld"
  done
  hasnt CXXFLAGS "-nostdinc++"
  [ "$(grep -c . "$w/out")" = 15 ] || fail "x86_64 prints the fifteen variables, one line each"
  run > "$w/default" || fail "no --arch is accepted"
  cmp -s "$w/default" "$w/out" || fail "no --arch is x86_64"
}

test_arm64_rows() {
  run --arch arm64 > "$w/out" || fail "arm64 is accepted off 10.9"
  want "MACOSX_DEPLOYMENT_TARGET=11.0"
  want "SDKROOT=$w/sdk"
  want "CC=$w/cl/bin/clang"
  for v in CFLAGS CXXFLAGS LDFLAGS; do
    has $v "--target=arm64-apple-macos11.0"
    has $v "-isysroot $w/sdk"
    has $v "--no-default-config"
  done
  has LDFLAGS "-fuse-ld=lld"
  has LDFLAGS "--ld-path=$w/cl/bin/ld64.lld"
  has CXXFLAGS "-nostdinc++ -isystem $w/sdk/usr/include/c++/v1"
  hasnt CFLAGS "-nostdinc++"
  if grep -q 'x86_64\|=10\.9$' "$w/out"; then fail "arm64 prints nothing of the x86_64 target"; fi
  rm "$w/cl/bin/ld64.lld"
  if run --arch arm64 > "$w/out" 2>&1; then fail "a clang22 with no ld64.lld is refused for arm64"; fi
  grep -q 'ld64.lld' "$w/out" || fail "the refusal names ld64.lld"
  printf '#!/bin/sh\n' > "$w/cl/bin/ld64.lld"; chmod +x "$w/cl/bin/ld64.lld"
}

test_floor_from_sdk_pins() {
  mkdir -p "$w/stub"
  cp "$E" "$w/stub/cc-env.sh"
  printf 'shipyard_sdk_floor() { case "$1" in x86_64) echo 10.6 ;; *) return 1 ;; esac; }\n' > "$w/stub/sdk-pins.sh"
  CC_ENV_MODE=modern sh "$w/stub/cc-env.sh" --arch x86_64 --clang22 "$w/cl" --sdk "$w/sdk" "$w/pins/clang22" > "$w/out" \
    || fail "a stubbed floor is accepted"
  want "MACOSX_DEPLOYMENT_TARGET=10.6"
  has CFLAGS "--target=x86_64-apple-macos10.6"
  has LDFLAGS "--target=x86_64-apple-macos10.6"
}

test_i386_refused() {
  rc=0; run --arch i386 > /dev/null 2> "$w/err" || rc=$?
  [ "$rc" -eq 1 ] || fail "i386 exits 1 (got $rc)"
  grep -q 'i386' "$w/err" || fail "the refusal names i386"
  grep -q 'sdk-pins.sh' "$w/err" || fail "the refusal names the sdk-pins.sh rule it lacks"
}

test_arm64_refused_on_mavericks() {
  rc=0; MODE=mavericks run --arch arm64 > /dev/null 2> "$w/err" || rc=$?
  [ "$rc" -eq 1 ] || fail "arm64 on 10.9 exits 1 (got $rc)"
  grep -q 'AArch64' "$w/err" || fail "the refusal names the missing AArch64 backend"
  MODE=mavericks run --arch x86_64 > /dev/null || fail "x86_64 is accepted on 10.9"
}

test_sh_quoting() {
  q="$w/o'clock"
  mkdir -p "$q"; cp -R "$w/cl" "$q/"
  CC_ENV_MODE=modern sh "$E" --sh --clang22 "$q/cl" --sdk "$w/sdk" "$w/pins/clang22" > "$w/sh" || fail "--sh is accepted"
  [ "$(grep -c '^export [A-Z_]*=' "$w/sh")" = 15 ] || fail "--sh prints one export per variable"
  ( eval "$(cat "$w/sh")"
    [ "$CC" = "$q/cl/bin/clang" ] && [ "$SDKROOT" = "$w/sdk" ] && [ "$MACOSX_DEPLOYMENT_TARGET" = 10.9 ] \
      && [ "$CFLAGS" = "--target=x86_64-apple-macos10.9 -isysroot $w/sdk" ] ) \
    || fail "--sh evals to the same values, a ' included"
}

test_usage() {
  rc=0; run --bogus > /dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "an unknown flag is a usage error (exit 2, got $rc)"
  rc=0; run --arch ppc > /dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "an arch the family does not name is a usage error (exit 2, got $rc)"
  rc=0; CC_ENV_MODE=modern sh "$E" --clang22 "$w/cl" --sdk "$w/sdk" "$w/nowhere" > /dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "a pin dir that is not a directory is a usage error (exit 2, got $rc)"
}

test_x86_64_rows
test_arm64_rows
test_floor_from_sdk_pins
test_i386_refused
test_arm64_refused_on_mavericks
test_sh_quoting
test_usage
echo "PASS: cc-env"
