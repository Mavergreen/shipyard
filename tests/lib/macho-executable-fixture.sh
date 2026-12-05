#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-toolchain-fat-driver-test.sh tests/policy-artifact-adaptive-updater-test.sh -- preserve actual Mach-O inputs with an X86-only host compiler.
set -eu
[ "$#" = 5 ] || exit 2
prefix=$1;arch=$2;sdk=$3;result=$4;out=$5
case "$arch:$sdk:$result" in
  x86_64:10.9:0|x86_64:10.9:17)floor=10.9;;
  arm64:11.3:0|arm64:12.0:0)floor=11.0;;
  *)exit 2;;
esac
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/macho-executable-fixture.XXXXXX")
trap 'rm -rf "$work"' EXIT
if [ "$arch" = arm64 ];then
  "$prefix/bin/clang" -print-targets > "$work/targets" || exit 2
  if ! grep -Eq '^[[:space:]]*aarch64[[:space:]]+-' "$work/targets";then
    # spec: components/clang22/version -- retained bytes were generated with the Linux .37 pin by the same compiler/linker command below, then gzip -n.
    case "$sdk" in
      11.3)expected=f3743ab58063b5e71ae52fe46611d27aaf535c1542be94a7ed1d9523467a373a;;
      12.0)expected=9f4bf42495601f2f63d9be3d1a339bc0a224b5882c58ab1c34ede5ed6d47a4b0;;
    esac
    gzip -dc "$here/fixtures/policy/arm64-executable-sdk$sdk.gz" > "$work/arm64" || exit 2
    sha=$(shasum -a 256 < "$work/arm64") || exit 2
    [ "${sha%% *}" = "$expected" ] || { printf 'Mach-O fixture digest mismatch for arm64 SDK %s\n' "$sdk" >&2;exit 2; }
    chmod 755 "$work/arm64"
    mv "$work/arm64" "$out"
    exit 0
  fi
fi
printf 'int main(void) { return %s; }\n' "$result" > "$work/main.c"
TMPDIR="$work" "$prefix/bin/clang" --no-default-config -nostdlib -fuse-ld=lld --ld-path="$prefix/bin/ld64.lld" \
  --target="$arch-apple-macos$floor" -Wl,-e,_main "-Wl,-platform_version,macos,$floor,$sdk" "$work/main.c" -o "$out"
