#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/clang-explicit-target.sh -- require both languages and actual linked-slice measurements for each explicit target.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-clang-explicit-target.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir -p "$w/prefix/bin"
bin=$w/prefix/bin
cat > "$bin/clang" <<'DRIVER'
#!/bin/sh
set -eu
[ "$#" = 4 ] && [ "$3" = -o ] && [ -f "$2" ] || exit 99
[ -z "${CFLAGS-}${CPPFLAGS-}${SDKROOT-}${MACOSX_DEPLOYMENT_TARGET-}" ] || exit 98
mode=$(cat "$(dirname "$0")/config")
case "$1" in
 --target=x86_64-apple-macos10.9) fields='x86_64 10.9.0 10.9';;
 --target=arm64-apple-macos11.0)
  case "$mode:${0##*/}" in compile-fail:clang++)exit 77;;wrong-sdk:clang++)fields='arm64 11.0 10.9';;*)fields='arm64 11.0.0 11.3.0';;esac;;
 *)exit 2;;
esac
printf '%s\n' "$fields" > "$4"
DRIVER
cp "$bin/clang" "$bin/clang++"
cat > "$bin/llvm-lipo" <<'LIPO'
#!/bin/sh
[ "$1" = -info ] || exit 1
read -r arch floor sdk < "$2"
printf 'Non-fat file: %s is architecture: %s\n' "$2" "$arch"
LIPO
cat > "$bin/llvm-otool" <<'OTOOL'
#!/bin/sh
read -r arch floor sdk < "$2"
case "$1" in
 -hv) printf '%s\n' 'MH_MAGIC_64 fake fake fake EXECUTE';;
 -l) printf 'cmd LC_BUILD_VERSION\nminos %s\nsdk %s\n' "$floor" "$sdk";;
 *)exit 1;;
esac
OTOOL
chmod +x "$bin/clang" "$bin/clang++" "$bin/llvm-lipo" "$bin/llvm-otool"
run() {
 observed=0
 printf '%s\n' "$1" > "$bin/config"
 SDKROOT=/ambient MACOSX_DEPLOYMENT_TARGET=15.0 CFLAGS=-bad CPPFLAGS=-bad \
 sh "$SELF/scripts/policy/clang-explicit-target.sh" "$w/prefix" > "$w/receipt" 2> "$w/error" || observed=$?
 [ "$observed" = "$2" ] || { cat "$w/receipt" "$w/error";printf 'expected %s, got %s\n' "$2" "$observed" >&2;exit 1; }
 sh "$SELF/scripts/policy/format.sh" validate "$w/receipt"
}
run good 0
awk -F '\t' '$1=="result" && $2=="explicit-target-complete" && $3=="pass" {n++} END{exit n!=4}' "$w/receipt"
run wrong-sdk 1
grep -q 'records minos 11.0 sdk 10.9' "$w/receipt"
run compile-fail 1
grep -q 'clang++:arm64.*compile and link failed' "$w/receipt"
printf 'PASS: policy-clang-explicit-target\n'
